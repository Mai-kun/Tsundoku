using System.Globalization;
using System.Text.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

/// <summary>
/// Parser for the SocialLib ecosystem (MangaLib, AnimeLib, RanobeLib, SlashLib / YaoiLib, HentaiLib).
/// Supports:
/// 1. api.cdnlibs.org JSON bookmark response (with nested 'media', 'item' / 'progress' and folder objects)
/// 2. Tsundoku instant collector flat JSON
/// 3. Old 'Lib to Shikimori' JSON / CSV exports
/// 4. Legacy MangaLib Tampermonkey CSV & flat JSON
/// </summary>
public static class MangalibParser
{
    private static readonly HashSet<string> StandardFolderTitles = new(StringComparer.OrdinalIgnoreCase)
    {
        "Читаю",
        "В планах",
        "Брошено",
        "Прочитано",
        "Любимые",
        "Жду",
        "Удалено",
        "Смотрю",
        "Запланировано",
        "Пересматриваю",
        "Отложено"
    };
    public static IReadOnlyList<ParsedMediaItemDto> Parse(
        string content,
        int? defaultSiteId = null,
        int? defaultStatusId = null,
        string? defaultFolderName = null,
        bool? defaultIsCustomFolder = null)
    {
        var trimmed = content.TrimStart();
        if (trimmed.StartsWith('[') || trimmed.StartsWith('{'))
        {
            try
            {
                return ParseJson(trimmed, defaultSiteId, defaultStatusId, defaultFolderName, defaultIsCustomFolder);
            }
            catch (JsonException)
            {
                // Fall back to CSV if JSON parse fails
            }
        }

        return ParseCsv(content, defaultSiteId, defaultStatusId, defaultFolderName, defaultIsCustomFolder);
    }

    private static readonly string[] WrapperKeys = ["data", "items", "list", "entries"];

    private static IReadOnlyList<ParsedMediaItemDto> ParseJson(
        string json,
        int? defaultSiteId,
        int? defaultStatusId = null,
        string? defaultFolderName = null,
        bool? defaultIsCustomFolder = null)
    {
        using var doc = JsonDocument.Parse(json);
        var root = doc.RootElement;

        if (root.ValueKind == JsonValueKind.Object)
        {
            foreach (var wrapper in WrapperKeys)
            {
                if (root.TryGetProperty(wrapper, out var nested) && nested.ValueKind == JsonValueKind.Array)
                {
                    root = nested;
                    break;
                }
            }

            if (root.ValueKind != JsonValueKind.Array)
            {
                var single = MapJsonElement(root, defaultSiteId, defaultStatusId, defaultFolderName, defaultIsCustomFolder);
                return single is not null && !string.IsNullOrWhiteSpace(single.Title) ? [single] : [];
            }
        }

        if (root.ValueKind != JsonValueKind.Array)
            return [];

        var list = new List<ParsedMediaItemDto>(root.GetArrayLength());
        foreach (var elem in root.EnumerateArray())
        {
            var item = MapJsonElement(elem, defaultSiteId, defaultStatusId, defaultFolderName, defaultIsCustomFolder);
            if (item is not null && !string.IsNullOrWhiteSpace(item.Title))
            {
                list.Add(item);
            }
        }
        return list;
    }

    private static ParsedMediaItemDto? MapJsonElement(
        JsonElement elem,
        int? defaultSiteId,
        int? defaultStatusId = null,
        string? defaultFolderName = null,
        bool? defaultIsCustomFolder = null)
    {
        if (elem.ValueKind != JsonValueKind.Object) return null;

        var hasMedia = elem.TryGetProperty("media", out var media) && media.ValueKind == JsonValueKind.Object;
        var hasTitleFields = elem.TryGetProperty("slug_url", out _)
            || elem.TryGetProperty("chap_count", out _)
            || elem.TryGetProperty("rus_name", out _)
            || elem.TryGetProperty("eng_name", out _)
            || elem.TryGetProperty("site_id", out _)
            || elem.TryGetProperty("target_id", out _)
            || elem.TryGetProperty("target_title_ru", out _);

        if (!hasMedia && !hasTitleFields)
            return null;

        var hasProgress = (elem.TryGetProperty("item", out var progress) && progress.ValueKind == JsonValueKind.Object)
                       || (elem.TryGetProperty("progress", out progress) && progress.ValueKind == JsonValueKind.Object);

        // Site ID & Media Type determination
        var siteId = GetJsonInt(elem, "site_id", "site")
            ?? (hasMedia ? GetJsonInt(media, "site_id", "site") : null)
            ?? defaultSiteId;

        var rawType = GetJsonString(elem, "type", "model")
            ?? (hasMedia ? GetJsonString(media, "model", "type") : null);

        var (type, source) = DetermineTypeAndSource(siteId, rawType);

        // Title & Romaji
        var rusName = GetJsonString(elem, "rus_name", "target_title_ru")
            ?? (hasMedia ? GetJsonString(media, "rus_name") : null);

        var altName = GetJsonString(elem, "name", "eng_name", "title", "target_title")
            ?? (hasMedia ? GetJsonString(media, "name", "eng_name", "title") : null);

        var title = !string.IsNullOrWhiteSpace(rusName) ? rusName : altName ?? "";
        if (string.IsNullOrWhiteSpace(title) || StandardFolderTitles.Contains(title.Trim()))
            return null;
        var romaji = GetJsonString(elem, "eng_name", "target_title", "romaji", "romaji_name")
            ?? (hasMedia ? GetJsonString(media, "eng_name", "romaji") : null);

        if (string.IsNullOrWhiteSpace(romaji) && !string.IsNullOrWhiteSpace(altName) && altName != title && MediaTitleHelper.IsLatin(altName))
        {
            romaji = altName;
        }

        if (!string.IsNullOrWhiteSpace(romaji) && romaji.Contains('-') && !romaji.Contains(' '))
        {
            romaji = romaji.Replace('-', ' ');
        }

        // Status: explicit item fields always take precedence over caller defaults so a status-filtered
        // folder query never masks a mismatched item status.
        var explicitFolderName = GetJsonString(elem, "folder_name")
            ?? (elem.TryGetProperty("folder", out var folderObj) && folderObj.ValueKind == JsonValueKind.Object ? GetJsonString(folderObj, "name") : null);

        var explicitStatusName = explicitFolderName
            ?? GetJsonString(elem, "status_name")
            ?? (elem.TryGetProperty("status", out var statusObj) && statusObj.ValueKind == JsonValueKind.Object ? GetJsonString(statusObj, "name") : null)
            ?? (elem.TryGetProperty("status", out var statusProp) && statusProp.ValueKind == JsonValueKind.String ? statusProp.GetString() : null);

        var rawCode = GetJsonString(elem, "folder_id", "status_id")
            ?? (elem.TryGetProperty("folder", out folderObj) && folderObj.ValueKind == JsonValueKind.Object ? GetJsonString(folderObj, "id") : null)
            ?? (elem.TryGetProperty("status", out statusObj) && statusObj.ValueKind == JsonValueKind.Object ? GetJsonString(statusObj, "id") : null)
            ?? GetJsonString(elem, "status");

        int? numCode = null;
        if (!string.IsNullOrWhiteSpace(rawCode) && int.TryParse(rawCode.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsedCode))
        {
            numCode = parsedCode;
        }

        var folderName = explicitFolderName;
        if (string.IsNullOrWhiteSpace(folderName) && !string.IsNullOrWhiteSpace(defaultFolderName)
            && (string.IsNullOrWhiteSpace(explicitStatusName) && (!numCode.HasValue || !defaultStatusId.HasValue || numCode.Value == defaultStatusId.Value)))
        {
            folderName = NullIfEmpty(defaultFolderName);
        }

        var statusName = explicitStatusName
            ?? (string.IsNullOrWhiteSpace(rawCode) || (!IsStandardFolderCode(numCode ?? 0) && defaultStatusId.HasValue && numCode == defaultStatusId)
                ? folderName
                : null);

        bool? isCustomFolder = null;
        if (elem.TryGetProperty("is_custom_folder", out var customProp) &&
            (customProp.ValueKind is JsonValueKind.True or JsonValueKind.False))
        {
            isCustomFolder = customProp.GetBoolean();
        }

        if (!string.IsNullOrWhiteSpace(statusName) && IsStandardStatusName(statusName))
        {
            isCustomFolder = false;
        }
        else if (!isCustomFolder.HasValue)
        {
            if (numCode.HasValue)
            {
                isCustomFolder = !IsStandardFolderCode(numCode.Value);
            }
            else if (defaultIsCustomFolder.HasValue)
            {
                isCustomFolder = defaultIsCustomFolder.Value;
            }
            else if (!string.IsNullOrWhiteSpace(statusName))
            {
                isCustomFolder = !IsStandardStatusName(statusName);
            }
        }

        if (isCustomFolder == true)
        {
            folderName ??= statusName;
        }

        var status = MapStatus(statusName, rawCode, defaultStatusId);
        var sourceListName = ResolveSourceListName(folderName, statusName, numCode ?? defaultStatusId, status, type);

        // Progress & Counts
        var progressNum = hasProgress ? GetJsonDouble(progress, "number", "chapter", "episode") : null;
        var progressFallback = GetJsonDouble(elem, "user_chapters", "read_chapters", "chapters_read", "chapter", "episodes_read", "episodes_watched", "progress");
        var currentProgress = progressNum.HasValue
            ? (int)Math.Floor(progressNum.Value)
            : (progressFallback.HasValue ? (int)Math.Floor(progressFallback.Value) : 0);

        var currentVol = hasProgress ? GetJsonInt(progress, "volume") : null;
        currentVol ??= GetJsonInt(elem, "volumes", "volume", "user_volumes");
        var totalVol = hasMedia ? GetJsonInt(media, "volumes_count") : null;
        totalVol ??= GetJsonInt(elem, "volumes_count", "total_volumes");

        var total = hasMedia ? GetJsonInt(media, "chap_count", "chapters_count", "episodes_count", "chapters", "episodes") : null;
        total ??= GetJsonInt(elem, "chap_count", "chapters", "total_chapters", "episodes_count", "chapters_count", "episodes", "totalCount");
        if (total is not > 0 && hasMedia && media.TryGetProperty("items_count", out var itemsCountObj) && itemsCountObj.ValueKind == JsonValueKind.Object)
        {
            var itemsTotal = GetJsonInt(itemsCountObj, "total");
            total = itemsTotal is > 0 ? itemsTotal : GetJsonInt(itemsCountObj, "uploaded");
        }

        // Score
        var scoreVal = hasProgress ? GetJsonInt(progress, "rating", "score", "user_rating") : null;
        scoreVal ??= GetJsonInt(elem, "user_rating", "rating", "score");
        var score = MapScore(scoreVal);

        // Cover
        var cover = ExtractJsonCover(elem) ?? (hasMedia ? ExtractJsonCover(media) : null);

        // Description, Genres, Author
        var desc = GetJsonString(elem, "summary", "description", "desc", "синопсис", "описание")
            ?? (hasMedia ? GetJsonString(media, "summary", "description") : null);

        var genres = ExtractJsonList(elem, "genres", "genre", "жанры", "жанр")
            ?? (hasMedia ? ExtractJsonList(media, "genres", "genre") : null);

        var author = ExtractJsonList(elem, "author", "authors", "автор", "авторы", "artist")
            ?? (hasMedia ? ExtractJsonList(media, "authors", "author", "artist") : null);

        var extId = (hasMedia ? GetJsonString(media, "slug_url") : null)
            ?? GetJsonString(elem, "slug_url", "target_id")
            ?? (hasMedia ? GetJsonString(media, "id") : null)
            ?? GetJsonString(elem, "media_id", "id");

        var releaseDate = GetJsonString(elem, "releaseDate", "releaseDateString", "release_date", "aired_at")
            ?? (hasMedia ? GetJsonString(media, "releaseDate", "releaseDateString", "release_date", "aired_at") : null);
        var releaseYear = GetJsonInt(elem, "releaseYear", "release_year", "year")
            ?? (hasMedia ? GetJsonInt(media, "releaseYear", "release_year", "year") : null)
            ?? ParseYear(releaseDate);
        var externalUrl = GetJsonString(elem, "url", "site_url", "external_url")
            ?? (hasMedia ? GetJsonString(media, "url", "site_url") : null);

        var rawAltNames = new List<string?> { rusName, altName, romaji };
        AddJsonStringList(elem, rawAltNames, "otherNames", "other_names", "alternative_names", "synonyms", "alt_titles");
        if (hasMedia)
        {
            rawAltNames.Add(GetJsonString(media, "name"));
            AddJsonStringList(media, rawAltNames, "otherNames", "other_names", "alternative_names", "synonyms", "alt_titles");
        }
        var alternativeTitles = MediaTitleHelper.CollectAlternativeTitles(title, [.. rawAltNames]);

        var createdAt = ExtractJsonDateTime(elem, "created_at", "createdAt");
        var updatedAt = ExtractJsonDateTime(elem, "updated_at", "updatedAt")
            ?? (hasProgress ? ExtractJsonDateTime(progress, "updated_at", "updatedAt") : null);
        var completedAt = ExtractJsonDateTime(elem, "completed_at", "completedAt", "finished_at", "finishedAt");

        return new ParsedMediaItemDto(
            Title: title,
            Type: type,
            Status: status,
            Score: score,
            CurrentProgress: currentProgress,
            TotalCount: total,
            Author: author,
            ReleaseYear: releaseYear,
            ExternalSource: source,
            ExternalId: extId,
            CoverUrl: cover,
            Description: desc,
            Genres: genres,
            ReleaseDate: releaseDate,
            RomajiTitle: romaji,
            CurrentVolumes: currentVol,
            TotalVolumes: totalVol,
            FolderName: folderName,
            IsCustomFolder: isCustomFolder,
            SourceProvider: "mangalib",
            SourceSiteName: source,
            SourceListName: sourceListName,
            AlternativeTitles: alternativeTitles,
            ExternalUrl: externalUrl,
            CompletedAt: completedAt,
            UpdatedAt: updatedAt,
            CreatedAt: createdAt);
    }

    private static IReadOnlyList<ParsedMediaItemDto> ParseCsv(
        string csv,
        int? defaultSiteId,
        int? defaultStatusId = null,
        string? defaultFolderName = null,
        bool? defaultIsCustomFolder = null) =>
        CsvHelperMini.ReadRecords(csv)
            .Select(row => MapCsvRow(row, defaultSiteId, defaultStatusId, defaultFolderName, defaultIsCustomFolder))
            .Where(item => item is not null && !string.IsNullOrWhiteSpace(item.Title) && !StandardFolderTitles.Contains(item.Title.Trim()))
            .Select(item => item!)
            .ToArray();

    private static ParsedMediaItemDto? MapCsvRow(
        Dictionary<string, string> row,
        int? defaultSiteId,
        int? defaultStatusId = null,
        string? defaultFolderName = null,
        bool? defaultIsCustomFolder = null)
    {
        var siteId = Number(row, "site_id", "site") ?? defaultSiteId;
        var rawType = Get(row, "type", "model");
        var (type, source) = DetermineTypeAndSource(siteId, rawType);

        var rusName = Get(row, "rus_name", "target_title_ru");
        var altName = Get(row, "name", "eng_name", "title", "target_title");
        var title = !string.IsNullOrWhiteSpace(rusName) ? rusName : altName;

        if (string.IsNullOrWhiteSpace(title) || StandardFolderTitles.Contains(title.Trim()))
            return null;

        var folderName = NullIfEmpty(Get(row, "folder_name")) ?? NullIfEmpty(defaultFolderName);
        var statusName = folderName ?? NullIfEmpty(Get(row, "status_name")) ?? NullIfEmpty(Get(row, "status"));
        var rawStatus = Get(row, "status", "folder_id", "status_id");
        var status = MapStatus(statusName, rawStatus, defaultStatusId);

        var isCustomStr = Get(row, "is_custom_folder");
        bool? isCustomFolder = bool.TryParse(isCustomStr, out var bVal) ? bVal : null;
        int? numCode = int.TryParse(rawStatus, NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsedCode) ? parsedCode : null;

        if (!string.IsNullOrWhiteSpace(statusName) && IsStandardStatusName(statusName))
        {
            isCustomFolder = false;
        }
        else if (!isCustomFolder.HasValue)
        {
            if (defaultIsCustomFolder.HasValue)
            {
                isCustomFolder = defaultIsCustomFolder.Value;
            }
            else if (numCode.HasValue)
            {
                isCustomFolder = !IsStandardFolderCode(numCode.Value);
            }
            else if (!string.IsNullOrWhiteSpace(statusName))
            {
                isCustomFolder = !IsStandardStatusName(statusName);
            }
        }

        if (isCustomFolder == true)
        {
            folderName ??= statusName;
        }

        var sourceListName = ResolveSourceListName(folderName, statusName, numCode ?? defaultStatusId, status, type);

        var progress = Number(row, "user_chapters", "read_chapters", "chapters_read", "chapter", "episodes_read", "episodes_watched", "progress");
        var currentVol = Number(row, "volumes", "volume", "user_volumes");
        var totalVol = Number(row, "total_volumes", "volumes_count");
        var total = Number(row, "chapters", "total_chapters", "episodes_count", "chapters_count", "episodes");
        var score = MapScore(Number(row, "user_rating", "rating", "score"));

        var cover = NullIfEmpty(Get(row, "cover", "img", "poster", "thumbnail", "image", "cover_url"));
        var desc = NullIfEmpty(Get(row, "summary", "description", "desc", "синопсис", "описание"));
        var genres = NullIfEmpty(Get(row, "genres", "genre", "жанры", "жанр"));
        var author = NullIfEmpty(Get(row, "author", "authors", "автор", "авторы", "artist"));
        var romaji = NullIfEmpty(Get(row, "eng_name", "target_title", "romaji", "romaji_name"));
        var extId = NullIfEmpty(Get(row, "slug_url", "target_id", "media_id", "id"));
        var releaseYear = Number(row, "release_year", "year");
        var externalUrl = NullIfEmpty(Get(row, "url", "site_url", "external_url"));
        var altTitlesRaw = NullIfEmpty(Get(row, "other_names", "alternative_names", "synonyms", "alt_titles"));
        var altCandidates = new List<string?> { rusName, altName, romaji };
        if (altTitlesRaw is not null)
        {
            altCandidates.AddRange(altTitlesRaw.Split([';', '|', ','], StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries));
        }
        var alternativeTitles = MediaTitleHelper.CollectAlternativeTitles(title, [.. altCandidates]);

        var createdAt = ParseDateTimeUtc(Get(row, "created_at", "createdAt"));
        var updatedAt = ParseDateTimeUtc(Get(row, "updated_at", "updatedAt"));
        var completedAt = ParseDateTimeUtc(Get(row, "completed_at", "completedAt", "finished_at", "finishedAt"));

        return new ParsedMediaItemDto(
            Title: title,
            Type: type,
            Status: status,
            Score: score,
            CurrentProgress: progress ?? 0,
            TotalCount: total,
            Author: author,
            ReleaseYear: releaseYear,
            ExternalSource: source,
            ExternalId: extId,
            CoverUrl: cover,
            Description: desc,
            Genres: genres,
            RomajiTitle: romaji,
            CurrentVolumes: currentVol,
            TotalVolumes: totalVol,
            FolderName: folderName,
            IsCustomFolder: isCustomFolder,
            SourceProvider: "mangalib",
            SourceSiteName: source,
            SourceListName: sourceListName,
            AlternativeTitles: alternativeTitles,
            ExternalUrl: externalUrl,
            CompletedAt: completedAt,
            UpdatedAt: updatedAt,
            CreatedAt: createdAt);
    }

    public static (string Type, string Source) DetermineTypeAndSource(int? siteId, string? rawType)
    {
        var normType = rawType?.Trim().ToLowerInvariant();

        if (siteId == 5 || normType == "anime")
            return ("anime", "AnimeLib");

        if (siteId == 3 || normType is "ranobe" or "book" or "novel")
            return ("book", "RanobeLib");

        if (siteId == 2)
            return ("manga", "SlashLib");

        if (siteId == 4)
            return ("manga", "HentaiLib");

        if (siteId == 1)
            return ("manga", "MangaLib");

        return ("manga", "MangaLib");
    }

    public static MediaStatus MapStatus(string? statusName, string? rawCodeOrStatus, int? defaultStatusId = null)
    {
        // 1. Check string status name first (status_name, folder_name, or if status was provided as text)
        if (!string.IsNullOrWhiteSpace(statusName))
        {
            var matched = MatchStatusWord(statusName);
            if (matched.HasValue) return matched.Value;
        }

        if (!string.IsNullOrWhiteSpace(rawCodeOrStatus))
        {
            var matched = MatchStatusWord(rawCodeOrStatus);
            if (matched.HasValue) return matched.Value;
        }

        // 2. Next check numeric codes
        var codeToTest = rawCodeOrStatus;
        if (string.IsNullOrWhiteSpace(codeToTest) && defaultStatusId.HasValue)
        {
            codeToTest = defaultStatusId.Value.ToString(CultureInfo.InvariantCulture);
        }

        if (!string.IsNullOrWhiteSpace(codeToTest) &&
            int.TryParse(codeToTest.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var code))
        {
            return code switch
            {
                1 or 21 or 26 => MediaStatus.InProgress,
                2 or 22 => MediaStatus.Planned,
                3 or 23 => MediaStatus.Dropped,
                4 or 5 or 24 or 25 => MediaStatus.Completed,
                6 or 27 => MediaStatus.OnHold,
                _ => MediaStatus.Planned
            };
        }

        return MediaStatus.Planned;
    }

    internal static bool IsStandardFolderCode(int code) =>
        code is (>= 1 and <= 6) or (>= 21 and <= 27);

    private static string ResolveSourceListName(
        string? folderName,
        string? statusName,
        int? code,
        MediaStatus status,
        string type)
    {
        if (!string.IsNullOrWhiteSpace(folderName))
            return folderName;

        if (!string.IsNullOrWhiteSpace(statusName) && !int.TryParse(statusName.Trim(), out _))
            return statusName;

        if (code.HasValue)
        {
            return code.Value switch
            {
                1 => "Читаю",
                2 => "В планах",
                3 => "Брошено",
                4 => "Прочитано",
                5 => "Любимые",
                6 => "Отложено",
                21 => "Смотрю",
                22 => "Запланировано",
                23 => "Брошено",
                24 => "Просмотрено",
                25 => "Любимые",
                26 => "Пересматриваю",
                27 => "Отложено",
                _ => DefaultListNameForStatus(status, type)
            };
        }

        return DefaultListNameForStatus(status, type);
    }

    internal static string DefaultListNameForStatus(MediaStatus status, string type) => status switch
    {
        MediaStatus.Completed => type is "anime" or "movie" or "tvshow" ? "Просмотрено" : (type == "game" ? "Пройдено" : "Прочитано"),
        MediaStatus.InProgress => type is "anime" or "movie" or "tvshow" ? "Смотрю" : (type == "game" ? "Играю" : "Читаю"),
        MediaStatus.OnHold => "Отложено",
        MediaStatus.Dropped => "Брошено",
        _ => "В планах"
    };

    private static MediaStatus? MatchStatusWord(string text)
    {
        var s = text.Trim().ToLowerInvariant();
        if (s.Contains("читаю") || s.Contains("смотрю") || s.Contains("пересматрива") ||
            s == "reading" || s == "watching" || s == "rewatching" || s == "in_progress" || s == "in progress")
            return MediaStatus.InProgress;
        if (s.Contains("план") || s.Contains("запланировано") || s.Contains("буду") ||
            s == "planned" || s == "plan_to_watch")
            return MediaStatus.Planned;
        if (s.Contains("прочитано") || s.Contains("просмотрено") || s.Contains("любим") ||
            s == "completed" || s == "finished" || s.Contains("favorite") || s == "watched")
            return MediaStatus.Completed;
        if (s.Contains("брошен") || s.Contains("удален") || s == "dropped")
            return MediaStatus.Dropped;
        if (s.Contains("жду") || s.Contains("ожида") || s.Contains("отложен") || s.Contains("hold") || s.Contains("pause"))
            return MediaStatus.OnHold;

        return null;
    }

    public static bool IsStandardStatusName(string text)
    {
        var s = text.Trim().ToLowerInvariant();
        if (s.Contains("читаю") || s.Contains("смотрю") || s.Contains("пересматрива") ||
            s == "reading" || s == "watching" || s == "rewatching" || s == "in_progress" || s == "in progress")
            return true;
        if (s.Contains("план") || s.Contains("запланировано") || s.Contains("буду") ||
            s == "planned" || s == "plan_to_watch")
            return true;
        if (s.Contains("прочитано") || s.Contains("просмотрено") || s.Contains("любим") ||
            s == "completed" || s == "finished" || s.Contains("favorite") || s == "watched")
            return true;
        if (s.Contains("брошен") || s == "dropped")
            return true;
        if (s.Contains("отложен") || s == "on_hold" || s == "on hold" || s == "paused")
            return true;

        return false;
    }

    private static int? MapScore(int? value)
    {
        if (value is null or <= 0) return null;
        if (value.Value <= 10) return Math.Clamp(value.Value, 1, 10);
        if (value.Value <= 100) return Math.Clamp((int)Math.Round(value.Value / 10.0), 1, 10);
        return 10;
    }

    private static string? ExtractJsonCover(JsonElement elem)
    {
        foreach (var propName in new[] { "cover", "img", "poster", "thumbnail", "image", "cover_url" })
        {
            if (!elem.TryGetProperty(propName, out var prop)) continue;
            if (prop.ValueKind == JsonValueKind.String)
            {
                var str = SocialLibMetadataProvider.NormalizeCoverUrl(prop.GetString());
                if (!string.IsNullOrWhiteSpace(str)) return str;
            }
            else if (prop.ValueKind == JsonValueKind.Object)
            {
                foreach (var sub in new[] { "default", "md", "thumbnail" })
                {
                    if (prop.TryGetProperty(sub, out var subProp) && subProp.ValueKind == JsonValueKind.String)
                    {
                        var str = SocialLibMetadataProvider.NormalizeCoverUrl(subProp.GetString());
                        if (!string.IsNullOrWhiteSpace(str)) return str;
                    }
                }
            }
        }
        return null;
    }

    private static string? ExtractJsonList(JsonElement elem, params string[] propertyNames)
    {
        foreach (var propName in propertyNames)
        {
            if (!elem.TryGetProperty(propName, out var prop)) continue;
            if (prop.ValueKind == JsonValueKind.String)
            {
                var str = prop.GetString();
                if (!string.IsNullOrWhiteSpace(str)) return str.Trim();
            }
            else if (prop.ValueKind == JsonValueKind.Array)
            {
                var list = new List<string>();
                foreach (var item in prop.EnumerateArray())
                {
                    if (item.ValueKind == JsonValueKind.String)
                    {
                        var s = item.GetString();
                        if (!string.IsNullOrWhiteSpace(s)) list.Add(s.Trim());
                    }
                    else if (item.ValueKind == JsonValueKind.Object &&
                             item.TryGetProperty("name", out var nameProp) &&
                             nameProp.ValueKind == JsonValueKind.String)
                    {
                        var s = nameProp.GetString();
                        if (!string.IsNullOrWhiteSpace(s)) list.Add(s.Trim());
                    }
                }
                if (list.Count > 0) return string.Join(", ", list);
            }
        }
        return null;
    }

    private static string? GetJsonString(JsonElement elem, params string[] propertyNames)
    {
        foreach (var propName in propertyNames)
        {
            if (!elem.TryGetProperty(propName, out var prop)) continue;
            if (prop.ValueKind == JsonValueKind.String)
            {
                var s = prop.GetString();
                if (!string.IsNullOrWhiteSpace(s)) return s.Trim();
            }
            else if (prop.ValueKind == JsonValueKind.Number)
            {
                return prop.ToString();
            }
        }
        return null;
    }

    private static int? GetJsonInt(JsonElement elem, params string[] propertyNames)
    {
        foreach (var propName in propertyNames)
        {
            if (!elem.TryGetProperty(propName, out var prop)) continue;
            if (prop.ValueKind == JsonValueKind.Number && prop.TryGetInt32(out var n)) return n;
            if (prop.ValueKind == JsonValueKind.String && int.TryParse(prop.GetString(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsed))
                return parsed;
        }
        return null;
    }

    private static double? GetJsonDouble(JsonElement elem, params string[] propertyNames)
    {
        foreach (var propName in propertyNames)
        {
            if (!elem.TryGetProperty(propName, out var prop)) continue;
            if (prop.ValueKind == JsonValueKind.Number && prop.TryGetDouble(out var d)) return d;
            if (prop.ValueKind == JsonValueKind.String && double.TryParse(prop.GetString(), NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed))
                return parsed;
        }
        return null;
    }

    private static string? NullIfEmpty(string? value) => string.IsNullOrWhiteSpace(value) ? null : value.Trim();

    private static string Get(Dictionary<string, string> row, params string[] keys) =>
        keys.Select(key => row.GetValueOrDefault(key, "")).FirstOrDefault(value => !string.IsNullOrWhiteSpace(value)) ?? "";

    private static int? Number(Dictionary<string, string> row, params string[] keys) =>
        int.TryParse(Get(row, keys), NumberStyles.Integer, CultureInfo.InvariantCulture, out var n) ? n : null;

    private static DateTime? ExtractJsonDateTime(JsonElement elem, params string[] propertyNames)
    {
        foreach (var propName in propertyNames)
        {
            if (!elem.TryGetProperty(propName, out var prop) || prop.ValueKind == JsonValueKind.Null) continue;
            if (prop.ValueKind == JsonValueKind.Number && prop.TryGetInt64(out var unix) && unix > 0)
            {
                return unix > 100_000_000_000L
                    ? DateTimeOffset.FromUnixTimeMilliseconds(unix).UtcDateTime
                    : DateTimeOffset.FromUnixTimeSeconds(unix).UtcDateTime;
            }
            if (prop.ValueKind == JsonValueKind.String)
            {
                var parsed = ParseDateTimeUtc(prop.GetString());
                if (parsed is not null) return parsed;
            }
        }
        return null;
    }

    private static DateTime? ParseDateTimeUtc(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return null;
        var text = raw.Trim();
        if (long.TryParse(text, NumberStyles.Integer, CultureInfo.InvariantCulture, out var unix) && unix > 0)
        {
            return unix > 100_000_000_000L
                ? DateTimeOffset.FromUnixTimeMilliseconds(unix).UtcDateTime
                : DateTimeOffset.FromUnixTimeSeconds(unix).UtcDateTime;
        }
        if (DateTime.TryParse(text, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal | DateTimeStyles.AdjustToUniversal, out var dt))
        {
            return dt;
        }
        return null;
    }

    private static int? ParseYear(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return null;
        if (DateTime.TryParse(value, CultureInfo.InvariantCulture, DateTimeStyles.None, out var date))
            return date.Year;
        return Common.Utilities.SpanParserExtensions.ParseYearFromDateString(value.AsSpan().Trim());
    }

    private static void AddJsonStringList(JsonElement elem, List<string?> target, params string[] propertyNames)
    {
        foreach (var propName in propertyNames)
        {
            if (!elem.TryGetProperty(propName, out var prop)) continue;
            if (prop.ValueKind == JsonValueKind.String)
            {
                var s = prop.GetString()?.Trim();
                if (!string.IsNullOrWhiteSpace(s)) target.Add(s);
            }
            else if (prop.ValueKind == JsonValueKind.Array)
            {
                foreach (var item in prop.EnumerateArray())
                {
                    if (item.ValueKind == JsonValueKind.String)
                    {
                        var s = item.GetString()?.Trim();
                        if (!string.IsNullOrWhiteSpace(s)) target.Add(s);
                    }
                    else if (item.ValueKind == JsonValueKind.Object)
                    {
                        var s = GetJsonString(item, "name", "title");
                        if (!string.IsNullOrWhiteSpace(s)) target.Add(s);
                    }
                }
            }
        }
    }
}
