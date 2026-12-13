using System.Globalization;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Xml;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Media.Import.Parsers;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.PendingMatches;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Options;
using Microsoft.Data.Sqlite;

using MediaTracker.Server.Common.Json;

using MediaTracker.Server.Common.Utilities;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.AniList;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;

using MediaTracker.Server.Features.Franchises;

namespace MediaTracker.Server.Features.Media.Import;

public sealed class ImportMediaHandler(
    AppDbContext db,
    IHttpClientFactory clients,
    IConfiguration configuration,
    IOptions<ExternalApiOptions> apiOptions,
    IEncryptionService? encryption = null,
    IJobManager? jobs = null,
    AppPaths? appPaths = null,
    FranchiseGroupingService? grouping = null)
{
    public async Task<Result<ImportPreviewResponseDto>> PreviewFileAsync(ImportFileRequest request, CancellationToken ct)
    {
        var provider = NormalizeProvider(request.Provider);
        var content = await ReadImportFileAsync(request.File, provider, ct);

        var items = ParseFileContent(
            provider,
            content,
            request.File.FileName,
            request.CustomFolderStatus,
            request.CreateCustomLists);

        var filtered = FilterItemsBySelection(items, request.StatusIds, null);
        return Result<ImportPreviewResponseDto>.Success(
            await BuildPreviewResponseAsync(provider, filtered, null, null, request.StatusIds, null, ct));
    }

    private static async Task<string> ReadImportFileAsync(IFormFile file, string provider, CancellationToken ct)
    {
        const int maxSize = 25 * 1024 * 1024;
        if (file.Length == 0) throw new FormatException("The uploaded file is empty.");
        if (file.Length > maxSize) throw new FormatException("The file must be smaller than 25 MB.");

        using var upload = file.OpenReadStream();
        if (provider == "mal" && file.FileName.EndsWith(".gz", StringComparison.OrdinalIgnoreCase))
        {
            try
            {
                using var gzip = new GZipStream(upload, CompressionMode.Decompress, leaveOpen: true);
                using var data = new MemoryStream();
                var buffer = new byte[8192];
                int count;
                while ((count = await gzip.ReadAsync(buffer, ct)) != 0)
                {
                    if (data.Length + count > maxSize)
                        throw new FormatException("The decompressed file must be smaller than 25 MB.");
                    data.Write(buffer, 0, count);
                }
                data.Position = 0;
                using var decoded = new StreamReader(data);
                return await decoded.ReadToEndAsync(ct);
            }
            catch (InvalidDataException error)
            {
                throw new FormatException("The compressed MyAnimeList export is invalid.", error);
            }
        }

        using var reader = new StreamReader(upload);
        return await reader.ReadToEndAsync(ct);
    }

    public async Task<Result<ImportPreviewResponseDto>> PreviewAsync(ImportPreviewRequest request, CancellationToken ct)
    {
        var provider = NormalizeProvider(request.Provider);
        IReadOnlyList<ParsedMediaItemDto> items;
        string? dumpUrl = null;
        string? dumpFileName = null;
        string? steamId64 = null;

        if (!string.IsNullOrWhiteSpace(request.Content))
        {
            items = ParseFileContent(
                provider,
                request.Content,
                request.FileName ?? string.Empty,
                request.CustomFolderStatus,
                request.CreateCustomLists);
        }
        else
        {
            switch (provider)
            {
                case "anilist":
                    {
                        var fetched = await FetchAniListProfileItemsAsync(request.Username, ct);
                        if (!fetched.TryGetValue(out var aniItems))
                            return Result<ImportPreviewResponseDto>.Failure(fetched.Error!);
                        items = aniItems;
                        break;
                    }
                case "mangalib":
                    {
                        var mlReq = new MangaLibProfileRequest(
                            ProfileUrlOrId: request.ProfileUrlOrId ?? request.Username,
                            SiteIds: request.SiteIds,
                            BearerToken: request.BearerToken,
                            StatusIds: request.StatusIds,
                            IncludeCustomFolders: request.IncludeCustomFolders,
                            Category: request.Category);
                        var fetched = await FetchSocialLibProfileAsync(mlReq, request.SelectedLists, request.SaveDump, ct);
                        if (!fetched.TryGetValue(out var mlResult))
                            return Result<ImportPreviewResponseDto>.Failure(fetched.Error!);
                        items = mlResult.Items;
                        dumpUrl = mlResult.DumpUrl;
                        dumpFileName = mlResult.DumpFileName;
                        break;
                    }
                case "steam":
                    {
                        var (resolvedSteamId, games) = await FetchSteamProfileItemsAsync(
                            request.SteamId ?? request.ProfileUrlOrId ?? request.Username,
                            request.ProfileUrl,
                            request.SteamApiKey,
                            request.MinPlaytimeMinutes,
                            ct);
                        steamId64 = resolvedSteamId;
                        items = games;
                        break;
                    }
                case "mal":
                    {
                        var fetched = await FetchMalProfileItemsAsync(request.Username ?? request.ProfileUrlOrId, ct);
                        if (!fetched.TryGetValue(out var malItems))
                            return Result<ImportPreviewResponseDto>.Failure(fetched.Error!);
                        items = malItems;
                        break;
                    }
                case "shikimori":
                    {
                        var fetched = await FetchShikimoriProfileItemsAsync(request.Username ?? request.ProfileUrlOrId, ct);
                        if (!fetched.TryGetValue(out var shikiItems))
                            return Result<ImportPreviewResponseDto>.Failure(fetched.Error!);
                        items = shikiItems;
                        break;
                    }
                default:
                    return Result<ImportPreviewResponseDto>.Failure(
                        Error.Validation($"Провайдер '{request.Provider}' требует загрузки файла."));
            }
        }

        // For non-SocialLib providers (SocialLib already filters folders during fetch), apply optional list/status filter.
        if (provider != "mangalib" || !string.IsNullOrWhiteSpace(request.Content))
        {
            items = FilterItemsBySelection(items, request.StatusIds, request.SelectedLists);
        }

        var preview = await BuildPreviewResponseAsync(provider, items, dumpUrl, dumpFileName, request.StatusIds, request.SelectedLists, ct);
        return Result<ImportPreviewResponseDto>.Success(preview with { SteamId64 = steamId64 });
    }

    public Task<ImportResultDto> CommitAsync(ImportCommitRequest request, CancellationToken ct)
    {
        var hasItems = request.Items is { Count: > 0 };
        var hasSkipped = request.SkippedItems is { Count: > 0 };
        if (!hasItems && !hasSkipped)
        {
            return Task.FromResult(new ImportResultDto(request.TotalPreviewCount ?? 0, 0, 0, request.TargetListId, null, [], Items: []));
        }

        var hasSteamItems = request.Items?.Any(item =>
            string.Equals(item.ExternalSource, "steam", StringComparison.OrdinalIgnoreCase)) == true;
        var steamId = request.SteamId64 is { Length: 17 } id && id.All(char.IsAsciiDigit) ? id : null;
        var steamAchievements = hasSteamItems
            ? new SteamImportAchievements(steamId, ResolveSteamApiKey(request.SteamApiKey), request.SyncSteamPlayer)
            : null;
        return ImportAsync(
            request.Items ?? [],
            request.SkipDuplicates,
            request.TargetListId,
            request.NewListName,
            ct,
            request.CreateCustomLists,
            request.CustomFolderStatus,
            request.CustomFolderConfigs,
            request.TotalPreviewCount,
            request.SkippedItems,
            steamAchievements);
    }

    private static string NormalizeProvider(string? provider) =>
        (provider ?? string.Empty).Trim().ToLowerInvariant() switch
        {
            "sociallib" or "animelib" or "ranobelib" or "slashlib" or "hentailib" => "mangalib",
            var p => p,
        };

    private static IReadOnlyList<ParsedMediaItemDto> ParseFileContent(
        string provider,
        string content,
        string fileName,
        MediaStatus? customFolderStatus,
        bool createCustomLists)
    {
        try
        {
            var isMangaFile = fileName.Contains("manga", StringComparison.OrdinalIgnoreCase);
            return provider switch
            {
                "mal" => content.TrimStart().StartsWith('<')
                    ? MalXmlParser.Parse(content, isMangaFile)
                    : MalJsonParser.Parse(content, isMangaFile),
                "shikimori" => content.TrimStart().StartsWith('<')
                    ? MalXmlParser.Parse(content, isMangaFile)
                        .Select(item => item with { ExternalSource = "shikimori", SourceProvider = "shikimori", SourceSiteName = "Shikimori" }).ToArray()
                    : ShikimoriImportParser.Parse(content),
                "letterboxd" => LetterboxdCsvParser.Parse(content),
                "goodreads" => GoodreadsCsvParser.Parse(content),
                "steam" => SteamLibraryParser.Parse(content, collectionsByAppId: SteamCollectionReader.ReadLocalCollections()),
                "anilist" => AniListImportParser.Parse(content, isMangaFile),
                "mangalib" => MangalibParser.Parse(content),
                "anixart" => AnixartCsvParser.Parse(content, customFolderStatus, createCustomLists),
                "custom" => CustomImportParser.Parse(content),
                _ => throw new FormatException("Unsupported import provider.")
            };
        }
        catch (XmlException error) { throw new FormatException("The XML file is malformed.", error); }
        catch (JsonException error) { throw new FormatException("The JSON file is malformed.", error); }
    }

    private async Task<ImportPreviewResponseDto> BuildPreviewResponseAsync(
        string provider,
        IReadOnlyList<ParsedMediaItemDto> rawItems,
        string? dumpUrl,
        string? dumpFileName,
        int[]? statusIds,
        string[]? selectedLists,
        CancellationToken ct)
    {
        var existingLibrary = await db.LoadAllMediaItemsAsync(ct);
        var duplicateIndex = LibraryDuplicateDetector.BuildIndex(existingLibrary);

        var occurrenceMap = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        var enrichedItems = new List<ParsedMediaItemDto>(rawItems.Count);
        var countsByList = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        var countsBySite = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        var existingCount = 0;
        var probableDuplicateCount = 0;

        foreach (var raw in rawItems)
        {
            var sourceProvider = !string.IsNullOrWhiteSpace(raw.SourceProvider) ? raw.SourceProvider : provider;
            var sourceSiteName = !string.IsNullOrWhiteSpace(raw.SourceSiteName)
                ? raw.SourceSiteName
                : (!string.IsNullOrWhiteSpace(raw.ExternalSource) ? raw.ExternalSource : DefaultSiteName(sourceProvider));
            var sourceListName = !string.IsNullOrWhiteSpace(raw.SourceListName)
                ? raw.SourceListName
                : (!string.IsNullOrWhiteSpace(raw.FolderName)
                    ? raw.FolderName
                    : MangalibParser.DefaultListNameForStatus(raw.Status, raw.Type));

            var detection = LibraryDuplicateDetector.FindMatch(raw, duplicateIndex);
            var isExisting = detection.Status == DuplicateStatusNames.ExactMatch;
            if (isExisting) existingCount++;
            else if (detection.Status == DuplicateStatusNames.ProbableDuplicate) probableDuplicateCount++;

            var baseIdentity = $"{sourceProvider}|{raw.Type}|{raw.ExternalId ?? ""}|{raw.Title.Trim()}|{sourceListName}";
            var occ = occurrenceMap.GetValueOrDefault(baseIdentity, 0) + 1;
            occurrenceMap[baseIdentity] = occ;
            var previewId = ComputePreviewId($"{baseIdentity}|{occ}");

            var matched = detection.MatchedItem;
            enrichedItems.Add(raw with
            {
                PreviewId = previewId,
                SourceProvider = sourceProvider,
                SourceSiteName = sourceSiteName,
                SourceListName = sourceListName,
                IsExistingInLibrary = isExisting,
                DuplicateStatus = detection.Status,
                MatchedLibraryItemId = matched?.Id,
                MatchedLibraryTitle = matched?.Title,
                MatchedLibraryOriginalTitle = matched?.OriginalTitle,
                MatchedLibraryAuthor = matched is not null ? LibraryDuplicateDetector.GetItemAuthor(matched) : null,
                MatchedLibraryReleaseYear = matched?.ReleaseYear,
                MatchedLibraryTotalCount = matched is not null ? LibraryDuplicateDetector.GetItemPrimaryCount(matched) : null,
                MatchedLibraryScore = matched?.Score,
                DuplicateMatchReason = detection.MatchReason,
                DuplicateConfidence = detection.Confidence > 0 ? detection.Confidence : null,
            });

            countsByList[sourceListName] = countsByList.GetValueOrDefault(sourceListName, 0) + 1;
            if (!string.IsNullOrWhiteSpace(sourceSiteName))
            {
                countsBySite[sourceSiteName] = countsBySite.GetValueOrDefault(sourceSiteName, 0) + 1;
            }
        }

        return new ImportPreviewResponseDto(
            Provider: provider,
            Items: enrichedItems,
            TotalCount: enrichedItems.Count,
            NewCount: enrichedItems.Count - existingCount - probableDuplicateCount,
            ExistingCount: existingCount,
            CountsByList: countsByList,
            CountsBySite: countsBySite,
            DumpUrl: dumpUrl,
            DumpFileName: dumpFileName,
            ProbableDuplicateCount: probableDuplicateCount);
    }

    private static string ComputePreviewId(string seed)
    {
        var hash = SHA256.HashData(Encoding.UTF8.GetBytes(seed));
        return Convert.ToHexStringLower(hash.AsSpan(0, 8));
    }

    private static string DefaultSiteName(string provider) => provider switch
    {
        "mangalib" => "MangaLib",
        "anilist" => "AniList",
        "mal" => "MyAnimeList",
        "shikimori" => "Shikimori",
        "steam" => "Steam",
        "letterboxd" => "Letterboxd",
        "goodreads" => "Goodreads",
        "anixart" => "Anixart",
        _ => "Custom"
    };

    private static IReadOnlyList<ParsedMediaItemDto> FilterItemsBySelection(
        IReadOnlyList<ParsedMediaItemDto> items,
        int[]? statusIds,
        string[]? selectedLists)
    {
        var hasStatuses = statusIds is { Length: > 0 };
        var hasLists = selectedLists is { Length: > 0 };
        if (!hasStatuses && !hasLists) return items;

        var allowedStatuses = new HashSet<MediaStatus>();
        if (hasStatuses)
        {
            foreach (var code in statusIds!)
            {
                allowedStatuses.Add(MangalibParser.MapStatus(null, code.ToString(CultureInfo.InvariantCulture)));
            }
        }

        var allowedNames = hasLists
            ? new HashSet<string>(selectedLists!.Where(s => !string.IsNullOrWhiteSpace(s)).Select(s => s.Trim()), StringComparer.OrdinalIgnoreCase)
            : null;

        return items.Where(item =>
        {
            if (item.IsCustomFolder == true && string.Equals(item.SourceProvider, "mangalib", StringComparison.OrdinalIgnoreCase))
                return true;
            if (allowedStatuses.Count > 0 && allowedStatuses.Contains(item.Status))
                return true;
            if (allowedNames is not null)
            {
                var listName = !string.IsNullOrWhiteSpace(item.SourceListName)
                    ? item.SourceListName
                    : MangalibParser.DefaultListNameForStatus(item.Status, item.Type);
                if (allowedNames.Contains(listName) || (!string.IsNullOrWhiteSpace(item.FolderName) && allowedNames.Contains(item.FolderName)))
                    return true;
                if (allowedNames.Any(name => MangalibParser.MapStatus(name, name) == item.Status))
                    return true;
            }
            return false;
        }).ToArray();
    }

    private async Task<Result<IReadOnlyList<ParsedMediaItemDto>>> FetchMalProfileItemsAsync(string? rawUsername, CancellationToken ct)
    {
        var username = rawUsername?.Trim();
        if (string.IsNullOrWhiteSpace(username))
            return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation("Укажите имя пользователя MyAnimeList."));

        var client = clients.CreateClient("Import");
        var all = new List<ParsedMediaItemDto>();

        foreach (var (endpointKind, isManga) in new[] { ("animelist", false), ("mangalist", true) })
        {
            var offset = 0;
            while (offset < 6000)
            {
                var url = $"https://myanimelist.net/{endpointKind}/{Uri.EscapeDataString(username)}/load.json?status=7&offset={offset}";
                using var req = new HttpRequestMessage(HttpMethod.Get, url);
                req.Headers.TryAddWithoutValidation("Accept", "application/json");
                req.Headers.TryAddWithoutValidation("User-Agent", "Tsundoku/1.0");
                using var res = await client.SendAsync(req, ct);
                if ((int)res.StatusCode == 400 || (int)res.StatusCode == 404)
                {
                    break;
                }
                if (!res.IsSuccessStatusCode)
                {
                    if (all.Count == 0 && endpointKind == "animelist" && offset == 0)
                        return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation($"MAL вернул ошибку {(int)res.StatusCode} для '{username}'."));
                    break;
                }

                var json = await res.Content.ReadAsStringAsync(ct);
                var page = MalJsonParser.Parse(json, mangaFile: isManga);
                if (page.Count == 0) break;
                all.AddRange(page);
                if (page.Count < 300) break;
                offset += 300;
            }
        }

        if (all.Count == 0)
            return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation($"У пользователя MAL '{username}' не найдено публичных списков."));

        return Result<IReadOnlyList<ParsedMediaItemDto>>.Success(all);
    }

    private async Task<Result<IReadOnlyList<ParsedMediaItemDto>>> FetchShikimoriProfileItemsAsync(string? rawUsername, CancellationToken ct)
    {
        var username = rawUsername?.Trim();
        if (string.IsNullOrWhiteSpace(username))
            return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation("Укажите никнейм или ID пользователя Shikimori."));

        var client = clients.CreateClient("Import");
        string? activeDomain = null;
        string? userId = null;

        var domains = new[] { ShikimoriMirrors.ActiveDomain }
            .Concat(ShikimoriMirrors.Mirrors)
            .Distinct(StringComparer.OrdinalIgnoreCase);

        foreach (var domain in domains)
        {
            try
            {
                using var userReq = new HttpRequestMessage(HttpMethod.Get, $"https://{domain}/api/users/{Uri.EscapeDataString(username)}");
                userReq.Headers.TryAddWithoutValidation("User-Agent", "MediaTracker/1.0 (Tsundoku)");
                using var userRes = await client.SendAsync(userReq, ct);
                if (!userRes.IsSuccessStatusCode) continue;

                var userJson = await userRes.Content.ReadAsStringAsync(ct);
                using var userDoc = JsonDocument.Parse(userJson);
                if (userDoc.RootElement.ValueKind == JsonValueKind.Object &&
                    userDoc.RootElement.TryGetProperty("id", out var idProp))
                {
                    userId = idProp.ToString();
                    activeDomain = domain;
                    ShikimoriMirrors.SetActive(domain);
                    break;
                }
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch
            {
                // Try next mirror
            }
        }

        if (string.IsNullOrWhiteSpace(activeDomain) || string.IsNullOrWhiteSpace(userId))
            return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation($"Пользователь Shikimori '{username}' не найден."));

        var all = new List<ParsedMediaItemDto>();
        foreach (var rateType in new[] { "anime_rates", "manga_rates" })
        {
            var page = 1;
            while (page <= 20)
            {
                var url = $"https://{activeDomain}/api/users/{Uri.EscapeDataString(userId)}/{rateType}?limit=500&page={page}";
                using var req = new HttpRequestMessage(HttpMethod.Get, url);
                req.Headers.TryAddWithoutValidation("User-Agent", "MediaTracker/1.0 (Tsundoku)");
                using var res = await client.SendAsync(req, ct);
                if (!res.IsSuccessStatusCode) break;

                var json = await res.Content.ReadAsStringAsync(ct);
                var parsed = ShikimoriImportParser.Parse(json);
                if (parsed.Count == 0) break;
                all.AddRange(parsed);
                if (parsed.Count < 500) break;
                page++;
            }
        }

        if (all.Count == 0)
            return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation($"У пользователя Shikimori '{username}' нет записей в списках."));

        return Result<IReadOnlyList<ParsedMediaItemDto>>.Success(all);
    }

    public async Task<ImportResultDto> ImportFileAsync(ImportFileRequest request, CancellationToken ct)
    {
        var provider = NormalizeProvider(request.Provider);
        var content = await ReadImportFileAsync(request.File, provider, ct);
        var items = ParseFileContent(
            provider,
            content,
            request.File.FileName,
            request.CustomFolderStatus,
            request.CreateCustomLists);

        string? dumpUrl = null;
        string? dumpFileName = null;
        if (provider == "mangalib" && items.Count > 0)
        {
            try
            {
                var dataDir = appPaths?.DataDirectory ?? Path.Combine(AppPaths.GetAppDirectory(), "data");
                var importsDir = Path.Combine(dataDir, "imports");
                Directory.CreateDirectory(importsDir);
                dumpFileName = $"tsundoku-sociallib-{DateTime.UtcNow:yyyyMMdd-HHmmss}.json";
                var dumpPath = Path.Combine(importsDir, dumpFileName);
                await File.WriteAllTextAsync(dumpPath, content, ct);
                dumpUrl = $"/api/media/import/dump/{dumpFileName}";
                Console.WriteLine($"[SocialLib] Сохранён дамп закладок из файла: {dumpPath}");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[SocialLib] Ошибка при сохранении дампа: {ex.Message}");
            }
        }

        var result = await ImportAsync(
            items,
            request.SkipDuplicates,
            request.TargetListId,
            request.NewListName,
            ct,
            request.CreateCustomLists,
            provider == "anixart" ? null : request.CustomFolderStatus,
            request.CustomFolderConfigs);

        return result with { DumpUrl = dumpUrl, DumpFileName = dumpFileName };
    }

    public async Task<ImportResultDto> ImportSteamAsync(SteamImportRequest request, CancellationToken ct)
    {
        var (steamId, games) = await FetchSteamProfileItemsAsync(
            request.SteamId,
            request.ProfileUrl,
            request.SteamApiKey,
            request.MinPlaytimeMinutes,
            ct);
        var achievements = new SteamImportAchievements(steamId, ResolveSteamApiKey(request.SteamApiKey), request.SyncAchievements);
        return await ImportAsync(games, request.SkipDuplicates, request.TargetListId, request.NewListName, ct,
            steamAchievements: achievements);
    }

    private string? ResolveSteamApiKey(string? requestKey)
    {
        var key = !string.IsNullOrWhiteSpace(requestKey)
            ? requestKey
            : apiOptions.Value.GetKey("steam");
        return string.IsNullOrWhiteSpace(key) ? configuration["Steam:ApiKey"] : key;
    }

    internal static (string? SteamId64, string? VanityName) ParseSteamInput(string? rawInput)
    {
        var input = rawInput?.Trim();
        if (string.IsNullOrWhiteSpace(input)) return (null, null);

        if (input.Length == 17 && input.All(char.IsDigit))
        {
            return (input, null);
        }

        if (input.Contains("steamcommunity.com", StringComparison.OrdinalIgnoreCase))
        {
            var candidate = input.StartsWith("http://", StringComparison.OrdinalIgnoreCase) ||
                            input.StartsWith("https://", StringComparison.OrdinalIgnoreCase)
                ? input
                : $"https://{input}";
            if (!Uri.TryCreate(candidate, UriKind.Absolute, out var uri) ||
                !uri.Host.EndsWith("steamcommunity.com", StringComparison.OrdinalIgnoreCase))
            {
                throw new FormatException("Enter a valid Steam profile URL, vanity name, or SteamID64.");
            }

            var segments = uri.AbsolutePath.Split('/', StringSplitOptions.RemoveEmptyEntries);
            if (segments.Length >= 2 && segments[0].Equals("profiles", StringComparison.OrdinalIgnoreCase))
            {
                return (segments[1], null);
            }
            if (segments.Length >= 2 && segments[0].Equals("id", StringComparison.OrdinalIgnoreCase))
            {
                return (null, segments[1]);
            }
            throw new FormatException("Enter a valid Steam profile URL, vanity name, or SteamID64.");
        }

        if (!input.Contains('/') && !input.Contains(' '))
        {
            return (null, input);
        }

        throw new FormatException("Enter a valid Steam profile URL, vanity name, or SteamID64.");
    }

    private async Task<(string SteamId, IReadOnlyList<ParsedMediaItemDto> Games)> FetchSteamProfileItemsAsync(
        string? rawSteamId,
        string? profileUrl,
        string? requestApiKey,
        int? minPlaytimeMinutesOption,
        CancellationToken ct)
    {
        var rawInput = !string.IsNullOrWhiteSpace(rawSteamId) ? rawSteamId : profileUrl;
        var (steamId, vanityName) = ParseSteamInput(rawInput);

        var api = clients.CreateClient("steam");
        var key = ResolveSteamApiKey(requestApiKey);

        if (string.IsNullOrWhiteSpace(steamId) && !string.IsNullOrWhiteSpace(vanityName))
        {
            if (!string.IsNullOrWhiteSpace(key))
            {
                var vanityRes = await api.GetAsync(
                    $"https://api.steampowered.com/ISteamUser/ResolveVanityURL/v0001/?key={Uri.EscapeDataString(key)}&vanityurl={Uri.EscapeDataString(vanityName)}",
                    ct);
                if (vanityRes.IsSuccessStatusCode)
                {
                    var vanityJson = await vanityRes.Content.ReadAsStringAsync(ct);
                    using var doc = JsonDocument.Parse(vanityJson);
                    if (doc.RootElement.TryGetProperty("response", out var resp) &&
                        resp.TryGetProperty("success", out var successProp) &&
                        successProp.TryGetInt32(out var success) &&
                        success == 1 &&
                        resp.TryGetProperty("steamid", out var sidProp) &&
                        sidProp.ValueKind == JsonValueKind.String)
                    {
                        steamId = sidProp.GetString();
                    }
                }
            }

            if (string.IsNullOrWhiteSpace(steamId))
            {
                var response = await api.GetAsync($"https://steamcommunity.com/id/{Uri.EscapeDataString(vanityName)}/?xml=1", ct);
                response.EnsureSuccessStatusCode();
                var xml = await response.Content.ReadAsStringAsync(ct);
                var match = Regex.Match(xml, "<steamID64>(\\d+)</steamID64>");
                steamId = match.Success ? match.Groups[1].Value : null;
            }
        }

        if (string.IsNullOrWhiteSpace(steamId) || steamId.Length != 17 || !steamId.All(char.IsDigit))
            throw new FormatException("Could not resolve this profile to a SteamID64.");

        var keyParameter = string.IsNullOrWhiteSpace(key) ? "" : $"&key={Uri.EscapeDataString(key)}";
        var result = await api.GetAsync(
            $"https://api.steampowered.com/IPlayerService/GetOwnedGames/v0001/?steamid={Uri.EscapeDataString(steamId)}&include_appinfo=1&include_played_free_games=1&include_free_sub=1&skip_unvetted_apps=0{keyParameter}",
            ct);
        result.EnsureSuccessStatusCode();
        var json = await result.Content.ReadAsStringAsync(ct);
        var minPlaytimeMinutes = minPlaytimeMinutesOption is > 0 ? minPlaytimeMinutesOption.Value : 0;
        var localData = SteamCollectionReader.ReadLocalAccountData(steamId);
        var ownedAppIds = SteamLibraryParser.ExtractOwnedAppIds(json);
        var missingAppIds = localData.CollectionsByAppId.Keys
            .Where(id => !ownedAppIds.Contains(id))
            .ToList();
        var resolvedNames = await ResolveMissingSteamAppNamesAsync(api, localData.SteamRoot, missingAppIds, ct);
        var games = SteamLibraryParser.Parse(
            json,
            minPlaytimeMinutes,
            localData.CollectionsByAppId,
            localData.AppStatsByAppId,
            resolvedNames,
            includeMissingCollectionApps: true);
        if (games.Count == 0) throw new FormatException("Steam returned no games. Check that the profile and game details are public.");
        return (steamId, games);
    }

    private static async Task<IReadOnlyDictionary<string, string>> ResolveMissingSteamAppNamesAsync(
        HttpClient api,
        string? steamRoot,
        IEnumerable<string> missingAppIds,
        CancellationToken ct)
    {
        var missing = missingAppIds
            .Where(id => !string.IsNullOrWhiteSpace(id))
            .Distinct(StringComparer.Ordinal)
            .ToList();
        if (missing.Count == 0)
        {
            return new Dictionary<string, string>(StringComparer.Ordinal);
        }

        var resolved = new Dictionary<string, string>(
            SteamCollectionReader.ReadInstalledAppNames(steamRoot, missing),
            StringComparer.Ordinal);

        var remaining = missing.Where(id => !resolved.ContainsKey(id)).ToList();
        if (remaining.Count == 0)
        {
            return resolved;
        }

        var fetched = new global::System.Collections.Concurrent.ConcurrentDictionary<string, string>(StringComparer.Ordinal);
        await Parallel.ForEachAsync(
            remaining,
            new ParallelOptions { MaxDegreeOfParallelism = 4, CancellationToken = ct },
            async (appId, token) =>
            {
                var name = await FetchSteamStoreAppNameAsync(api, appId, token);
                if (!string.IsNullOrWhiteSpace(name))
                {
                    fetched[appId] = name;
                }
            });

        foreach (var kvp in fetched)
        {
            resolved[kvp.Key] = kvp.Value;
        }

        return resolved;
    }

    internal static async Task<string?> FetchSteamStoreAppNameAsync(HttpClient api, string appId, CancellationToken ct)
    {
        try
        {
            using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
            timeoutCts.CancelAfter(TimeSpan.FromSeconds(10));
            using var req = new HttpRequestMessage(
                HttpMethod.Get,
                $"https://store.steampowered.com/api/appdetails?appids={Uri.EscapeDataString(appId)}");
            req.Headers.TryAddWithoutValidation("Cookie", "birthtime=283996801; mature_content=1;");
            using var res = await api.SendAsync(req, timeoutCts.Token);
            if (!res.IsSuccessStatusCode) return null;

            var dict = await res.Content.ReadFromJsonAsync(
                AppJsonSerializerContext.Default.DictionaryStringSteamAppDetailsWrapper,
                timeoutCts.Token);
            if (dict is not null &&
                dict.TryGetValue(appId, out var wrapper) &&
                wrapper.Success &&
                !string.IsNullOrWhiteSpace(wrapper.Data?.Name))
            {
                return wrapper.Data.Name.Trim();
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch
        {
            // Store API unavailable or app delisted; caller falls back gracefully.
        }

        return null;
    }

    /// <summary>
    /// AniList's public GraphQL endpoint answers MediaListCollection without an API key, so the
    /// username flow reuses the file parser: one ANIME and one MANGA query, entries flattened into
    /// the same ParsedMediaItemDto pipeline.
    /// </summary>
    public async Task<Result<ImportResultDto>> ImportAniListProfileAsync(AniListProfileRequest request, CancellationToken ct)
    {
        var fetched = await FetchAniListProfileItemsAsync(request.Username, ct);
        if (!fetched.TryGetValue(out var items))
            return Result<ImportResultDto>.Failure(fetched.Error!);

        var importResult = await ImportAsync(items, request.SkipDuplicates, request.TargetListId, request.NewListName, ct);
        return Result<ImportResultDto>.Success(importResult);
    }

    private async Task<Result<IReadOnlyList<ParsedMediaItemDto>>> FetchAniListProfileItemsAsync(string? rawUsername, CancellationToken ct)
    {
        var username = rawUsername?.Trim();
        if (string.IsNullOrWhiteSpace(username))
            return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation("Enter an AniList username."));

        // Named so the external-call logger (AddHttpMessageHandler on "Import") sees the traffic.
        var client = clients.CreateClient("Import");
        var items = new List<ParsedMediaItemDto>();
        foreach (var type in new[] { "ANIME", "MANGA" })
        {
            var payload = JsonSerializer.Serialize(new AniListProfileGraphQlPayload(
                    "query ($userName: String, $type: MediaType) { MediaListCollection(userName: $userName, type: $type) { lists { name isCustomList entries { progress progressVolumes status score startedAt { year month day } completedAt { year month day } updatedAt createdAt media { id idMal type format title { romaji english native } synonyms description coverImage { extraLarge large } startDate { year month day } endDate { year month day } status averageScore genres chapters volumes episodes duration siteUrl studios(isMain: true) { nodes { name } } staff(perPage: 10) { edges { role node { name { full } } } } } } } } }",
                    new AniListProfileVariables(username, type)), AppJsonSerializerContext.Default.AniListProfileGraphQlPayload);
            using var content = new StringContent(payload, global::System.Text.Encoding.UTF8, "application/json");
            using var response = await client.PostAsync("https://graphql.anilist.co", content, ct);
            var json = await response.Content.ReadAsStringAsync(ct);

            if (response.StatusCode == global::System.Net.HttpStatusCode.TooManyRequests)
            {
                return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(
                    Error.Validation("AniList rate limit exceeded. Please wait a minute and try again."));
            }

            if (!response.IsSuccessStatusCode)
            {
                var errMsg = AniListError(json) ?? $"AniList request failed ({(int)response.StatusCode}).";
                return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation($"AniList error: {errMsg}"));
            }

            try
            {
                using var document = JsonDocument.Parse(json);
                var root = document.RootElement;
                bool hasErrors = root.TryGetProperty("errors", out var errors) && errors.ValueKind == JsonValueKind.Array && errors.GetArrayLength() > 0;
                bool dataIsNull = !root.TryGetProperty("data", out var data) || data.ValueKind == JsonValueKind.Null;

                if (hasErrors && dataIsNull)
                {
                    string msg = "Unknown error";
                    if (errors[0].ValueKind == JsonValueKind.Object &&
                        errors[0].TryGetProperty("message", out var msgProp) &&
                        msgProp.ValueKind == JsonValueKind.String)
                    {
                        msg = msgProp.GetString() ?? "Unknown error";
                    }
                    return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation($"AniList error: {msg}"));
                }
            }
            catch (JsonException)
            {
                return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation("AniList returned a malformed response."));
            }

            try
            {
                items.AddRange(AniListImportParser.Parse(json, mangaFile: type == "MANGA"));
            }
            catch (FormatException ex)
            {
                return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation(ex.Message));
            }
            catch (JsonException)
            {
                return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation("AniList returned a malformed response."));
            }
        }

        if (items.Count == 0)
            return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation($"AniList has no public lists for '{username}'."));

        return Result<IReadOnlyList<ParsedMediaItemDto>>.Success(items);
    }

    private static string? AniListError(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            if (document.RootElement.TryGetProperty("errors", out var errors) &&
                errors.ValueKind == JsonValueKind.Array &&
                errors.GetArrayLength() > 0 &&
                errors[0].ValueKind == JsonValueKind.Object &&
                errors[0].TryGetProperty("message", out var message) &&
                message.ValueKind == JsonValueKind.String)
            {
                return message.GetString();
            }
        }
        catch (JsonException) { /* non-JSON error body: fall back to the status code */ }
        return null;
    }

    private sealed record SocialLibFetchResult(
        IReadOnlyList<ParsedMediaItemDto> Items,
        string? DumpUrl,
        string? DumpFileName);

    /// <summary>
    /// Direct SocialLib ecosystem import (MangaLib, AnimeLib, RanobeLib, SlashLib, HentaiLib).
    /// Queries https://api.cdnlibs.org/api/bookmarks for each selected site_id.
    /// </summary>
    public async Task<Result<ImportResultDto>> ImportMangaLibProfileAsync(MangaLibProfileRequest request, CancellationToken ct)
    {
        var fetched = await FetchSocialLibProfileAsync(request, selectedLists: null, saveDump: true, ct);
        if (!fetched.TryGetValue(out var payload))
            return Result<ImportResultDto>.Failure(fetched.Error!);

        var importResult = await ImportAsync(payload.Items, request.SkipDuplicates, request.TargetListId, request.NewListName, ct);
        return Result<ImportResultDto>.Success(importResult with { DumpUrl = payload.DumpUrl, DumpFileName = payload.DumpFileName });
    }

    private async Task<Result<SocialLibFetchResult>> FetchSocialLibProfileAsync(
        MangaLibProfileRequest request,
        string[]? selectedLists,
        bool saveDump,
        CancellationToken ct)
    {
        var client = clients.CreateClient("Import");
        // A token captured by the desktop auth flow is stored as the source key;
        // the request-level token (browser collector path) takes precedence.
        var bearerToken = await ResolveSocialLibBearerTokenAsync(request.BearerToken, ct);

        var rawInput = request.ProfileUrlOrId?.Trim();
        var userId = ExtractSocialLibUserId(rawInput);

        if (string.IsNullOrWhiteSpace(userId) && !string.IsNullOrWhiteSpace(bearerToken))
        {
            var resolvedId = await BrowserSessionDetector.ResolveSocialLibUserIdAsync(client, bearerToken, ct);
            if (resolvedId is > 0)
            {
                userId = resolvedId.Value.ToString(CultureInfo.InvariantCulture);
            }
        }

        if (string.IsNullOrWhiteSpace(userId))
        {
            var msg = string.IsNullOrWhiteSpace(rawInput) || rawInput == "0"
                ? "Укажите ссылку на профиль или числовой ID пользователя SocialLib."
                : "Не удалось определить ID пользователя из указанной ссылки.";
            return Result<SocialLibFetchResult>.Failure(Error.Validation(msg));
        }

        var siteIds = request.SiteIds is { Length: > 0 } ? request.SiteIds : [1, 5, 3, 2, 4];
        if (string.Equals(request.Category, "book", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(request.Category, "books", StringComparison.OrdinalIgnoreCase))
        {
            siteIds = siteIds.Where(id => id != 5).ToArray();
        }
        if (siteIds.Length == 0)
        {
            return Result<SocialLibFetchResult>.Failure(Error.Validation("Выберите хотя бы один сайт SocialLib для импорта."));
        }

        var jobId = Guid.NewGuid();
        jobs?.ReportProgress(jobId, "Импорт SocialLib", 0, "Загрузка закладок SocialLib...", JobStatus.Running);

        try
        {
            var result = await FetchSocialLibSitesAsync(client, request, siteIds, selectedLists, saveDump,
                bearerToken, userId, jobId, ct);
            if (result.TryGetValue(out var payload))
                jobs?.ReportProgress(jobId, "Импорт SocialLib", 100,
                    $"Загрузка закладок SocialLib... Загружено {payload.Items.Count} тайтлов", JobStatus.Completed);
            else
                jobs?.ReportProgress(jobId, "Импорт SocialLib", 0, "Загрузка не выполнена", JobStatus.Failed);
            return result;
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            jobs?.ReportProgress(jobId, "Импорт SocialLib", 0, "Загрузка отменена", JobStatus.Cancelled);
            throw;
        }
        catch
        {
            jobs?.ReportProgress(jobId, "Импорт SocialLib", 0, "Ошибка загрузки", JobStatus.Failed);
            throw;
        }
    }

    private async Task<Result<SocialLibFetchResult>> FetchSocialLibSitesAsync(
        HttpClient client, MangaLibProfileRequest request, int[] siteIds, string[]? selectedLists,
        bool saveDump, string? bearerToken, string userId, Guid jobId, CancellationToken ct)
    {
        var siteResults = new (List<ParsedMediaItemDto> Items, List<JsonElement> RawElements, bool HadAuthError)[siteIds.Length];
        for (var i = 0; i < siteResults.Length; i++)
        {
            siteResults[i] = ([], [], false);
        }
        var loadedCount = 0;

        await Parallel.ForEachAsync(
            Enumerable.Range(0, siteIds.Length),
            new ParallelOptions
            {
                MaxDegreeOfParallelism = Math.Min(siteIds.Length, 3),
                CancellationToken = ct,
            },
            async (siteIndex, token) =>
            {
                var siteId = siteIds[siteIndex];
                var siteItems = new List<ParsedMediaItemDto>();
                var siteRaw = new List<JsonElement>();
                var siteAuthErrors = 0;

                try
                {
                    var fetchedFolders = await FetchSocialLibFoldersAsync(client, userId, siteId, bearerToken, token);
                    var folderTargets = ResolveSocialLibFolderTargets(
                        siteId,
                        fetchedFolders,
                        request.StatusIds,
                        selectedLists,
                        request.IncludeCustomFolders);

                    foreach (var folder in folderTargets)
                    {
                        jobs?.ReportProgress(
                            jobId,
                            "Импорт SocialLib",
                            folder.IsCustom ? 50 : 10,
                            $"Загрузка закладок SocialLib... Загружено {Volatile.Read(ref loadedCount)} тайтлов (папка {folder.Name})",
                            JobStatus.Running);

                        var page = 1;
                        var folderCount = 0;
                        var seenKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

                        while (page <= 200)
                        {
                            await Task.Delay(250, token);

                            var url = $"https://api.cdnlibs.org/api/bookmarks?user_id={Uri.EscapeDataString(userId)}&site_id={siteId}&status={folder.Id}&page={page}&fields[]=summary&fields[]=genres&fields[]=authors&fields[]=chap_count&fields[]=rate";
                            var (success, json, authErr, _) = await SendSocialLibBookmarksPageAsync(
                                client, url, siteId, bearerToken, token);

                            if (authErr) siteAuthErrors++;
                            if (!success || string.IsNullOrWhiteSpace(json))
                                break;

                            IReadOnlyList<ParsedMediaItemDto> pageItems;
                            try
                            {
                                pageItems = MangalibParser.Parse(
                                    json,
                                    defaultSiteId: siteId,
                                    defaultStatusId: folder.Id,
                                    defaultFolderName: folder.Name,
                                    defaultIsCustomFolder: folder.IsCustom);
                            }
                            catch
                            {
                                break;
                            }

                            if (pageItems.Count == 0) break;

                            var addedOnPage = 0;
                            foreach (var rawItem in pageItems)
                            {
                                // Strict status isolation: when the user selected specific lists (e.g. only "Прочитано"),
                                // never let titles with a mismatched status from another folder slip through.
                                if (folder.StrictExpectedStatus is { } expectedStatus && rawItem.Status != expectedStatus)
                                {
                                    continue;
                                }

                                var item = rawItem with
                                {
                                    SourceProvider = "mangalib",
                                    SourceSiteName = !string.IsNullOrWhiteSpace(rawItem.SourceSiteName)
                                        ? rawItem.SourceSiteName
                                        : rawItem.ExternalSource,
                                    SourceListName = folder.Name,
                                    FolderName = folder.IsCustom ? folder.Name : rawItem.FolderName,
                                    IsCustomFolder = folder.IsCustom,
                                };

                                var dedupKey = $"{item.Type}\u001f{item.ExternalId ?? item.Title}";
                                if (!seenKeys.Add(dedupKey))
                                    continue;

                                siteItems.Add(item);
                                addedOnPage++;
                                folderCount++;
                            }

                            TryCollectRawElements(json, siteRaw);
                            var currentTotal = Interlocked.Add(ref loadedCount, addedOnPage);

                            jobs?.ReportProgress(
                                jobId,
                                "Импорт SocialLib",
                                folder.IsCustom ? 50 : 10,
                                $"Загрузка закладок SocialLib... Загружено {currentTotal} тайтлов (папка {folder.Name})",
                                JobStatus.Running);

                            if (addedOnPage == 0 || !HasMoreSocialLibPages(json))
                                break;
                            page++;
                        }

                        Console.WriteLine($"[SocialLib] site_id={siteId} папка {folder.Id}: загружено {folderCount} закладок (страниц: {page})");
                    }
                }
                catch (OperationCanceledException) when (token.IsCancellationRequested)
                {
                    throw;
                }
                catch (Exception ex)
                {
                    // Isolate single-mirror failures so other SocialLib sites still complete.
                    Console.WriteLine($"[SocialLib] Ошибка при загрузке site_id={siteId}: {ex.GetType().Name}");
                }

                siteResults[siteIndex] = (siteItems, siteRaw, siteAuthErrors > 0 && siteItems.Count == 0);
            });

        var allItems = new List<ParsedMediaItemDto>();
        var rawElements = new List<JsonElement>();
        var totalSitesQueried = siteIds.Length;
        var authErrorCount = 0;

        foreach (var result in siteResults)
        {
            allItems.AddRange(result.Items);
            rawElements.AddRange(result.RawElements);
            if (result.HadAuthError) authErrorCount++;
        }

        ct.ThrowIfCancellationRequested();
        if (allItems.Count == 0)
        {
            if (totalSitesQueried > 0 && authErrorCount == totalSitesQueried)
            {
                return Result<SocialLibFetchResult>.Failure(Error.Validation(
                    "Соединение с SocialLib отклонено или профиль приватный. Подключите аккаунт либо загрузите файл с закладками."));
            }

            return Result<SocialLibFetchResult>.Failure(Error.Validation($"У пользователя {userId} не найдено закладок на выбранных сайтах SocialLib."));
        }

        string? dumpUrl = null;
        string? dumpFileName = null;
        if (saveDump)
        {
            try
            {
                var dataDir = appPaths?.DataDirectory ?? Path.Combine(AppPaths.GetAppDirectory(), "data");
                var importsDir = Path.Combine(dataDir, "imports");
                Directory.CreateDirectory(importsDir);
                dumpFileName = $"tsundoku-sociallib-{DateTime.UtcNow:yyyyMMdd-HHmmss}.json";
                var dumpPath = Path.Combine(importsDir, dumpFileName);

                using (var stream = File.Create(dumpPath))
                using (var writer = new Utf8JsonWriter(stream, new JsonWriterOptions { Indented = true }))
                {
                    writer.WriteStartArray();
                    foreach (var elem in rawElements)
                    {
                        elem.WriteTo(writer);
                    }
                    writer.WriteEndArray();
                }

                dumpUrl = $"/api/media/import/dump/{dumpFileName}";
                Console.WriteLine($"[SocialLib] Сохранён полный дамп закладок: {dumpPath}");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[SocialLib] Ошибка при автосохранении дампа закладок: {ex.Message}");
            }
        }

        return Result<SocialLibFetchResult>.Success(new SocialLibFetchResult(allItems, dumpUrl, dumpFileName));
    }

    private async Task<string?> ResolveSocialLibBearerTokenAsync(string? requestToken, CancellationToken ct)
    {
        if (!string.IsNullOrWhiteSpace(requestToken)) return requestToken;

        var fromOptions = apiOptions.Value.GetKey(ImportOnlyKeySources.MangaLib);
        if (!string.IsNullOrWhiteSpace(fromOptions)) return fromOptions;

        fromOptions = apiOptions.Value.GetKey("sociallib");
        if (!string.IsNullOrWhiteSpace(fromOptions)) return fromOptions;

        foreach (var settingKey in new[] { "ApiKey_mangalib", "ApiKey_sociallib" })
        {
            var stored = await db.GetSettingAsync(settingKey, ct);
            if (string.IsNullOrWhiteSpace(stored)) continue;
            try
            {
                var decrypted = encryption?.Decrypt(stored) ?? stored;
                if (!string.IsNullOrWhiteSpace(decrypted)) return decrypted;
            }
            catch
            {
                return stored;
            }
        }

        return null;
    }

    private static async Task<(bool Success, string? Json, bool AuthError, bool Is422)> SendSocialLibBookmarksPageAsync(
        HttpClient client,
        string url,
        int siteId,
        string? bearerToken,
        CancellationToken ct,
        int maxAttempts = 3)
    {
        for (var attempt = 1; attempt <= maxAttempts; attempt++)
        {
            HttpResponseMessage? response = null;
            try
            {
                using var msg = CreateSocialLibMessage(url, siteId, bearerToken);
                response = await client.SendAsync(msg, ct);

                if ((int)response.StatusCode is 401 or 403)
                {
                    return (false, null, true, false);
                }

                if ((int)response.StatusCode == 422)
                {
                    Serilog.Log.Warning("SocialLib rejected a bookmarks request (HTTP 422)");
                    return (false, null, false, true);
                }

                if ((int)response.StatusCode == 429 || !response.IsSuccessStatusCode)
                {
                    if (attempt < maxAttempts)
                    {
                        await Task.Delay(2000, ct);
                        continue;
                    }
                    return (false, null, false, false);
                }

                var json = await response.Content.ReadAsStringAsync(ct);
                return (true, json, false, false);
            }
            catch (HttpRequestException) when (attempt < maxAttempts)
            {
                await Task.Delay(2000, ct);
            }
            catch (HttpRequestException)
            {
                return (false, null, false, false);
            }
            catch (TaskCanceledException) when (!ct.IsCancellationRequested && attempt < maxAttempts)
            {
                await Task.Delay(2000, ct);
            }
            catch (TaskCanceledException) when (!ct.IsCancellationRequested)
            {
                return (false, null, false, false);
            }
            finally
            {
                response?.Dispose();
            }
        }

        return (false, null, false, false);
    }

    private static void TryCollectRawElements(string json, List<JsonElement> target)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (root.ValueKind == JsonValueKind.Object)
            {
                foreach (var wrapper in new[] { "data", "items", "list", "entries" })
                {
                    if (root.TryGetProperty(wrapper, out var nested) && nested.ValueKind == JsonValueKind.Array)
                    {
                        root = nested;
                        break;
                    }
                }
            }

            if (root.ValueKind == JsonValueKind.Array)
            {
                foreach (var elem in root.EnumerateArray())
                {
                    if (elem.ValueKind != JsonValueKind.Object) continue;
                    var hasMedia = elem.TryGetProperty("media", out var media) && media.ValueKind == JsonValueKind.Object;
                    var hasTitleFields = elem.TryGetProperty("slug_url", out _)
                        || elem.TryGetProperty("chap_count", out _)
                        || elem.TryGetProperty("rus_name", out _)
                        || elem.TryGetProperty("eng_name", out _)
                        || elem.TryGetProperty("site_id", out _)
                        || elem.TryGetProperty("target_id", out _)
                        || elem.TryGetProperty("target_title_ru", out _);

                    if (hasMedia || hasTitleFields)
                    {
                        target.Add(elem.Clone());
                    }
                }
            }
        }
        catch
        {
        }
    }

    internal static string? ExtractSocialLibUserId(string? input)
    {
        if (string.IsNullOrWhiteSpace(input)) return null;
        var trimmed = input.Trim();

        static string? PositiveDigits(string candidate) =>
            long.TryParse(candidate, NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsed) && parsed > 0
                ? parsed.ToString(CultureInfo.InvariantCulture)
                : null;

        if (trimmed.All(char.IsDigit) && trimmed.Length > 0)
            return PositiveDigits(trimmed);

        foreach (var pattern in new[]
        {
            @"/(?:ru/)?user[s]?/(\d+)",
            @"\buser[s]?/(\d+)",
            @"[?&]user_id=(\d+)",
            @"@(\d+)",
            @"\b(\d{3,})\b"
        })
        {
            var match = Regex.Match(trimmed, pattern, RegexOptions.IgnoreCase);
            if (match.Success)
            {
                var valid = PositiveDigits(match.Groups[1].Value);
                if (valid is not null) return valid;
            }
        }

        return null;
    }

    private static HttpRequestMessage CreateSocialLibMessage(string url, int siteId, string? bearerToken)
    {
        var msg = new HttpRequestMessage(HttpMethod.Get, url);
        msg.Headers.TryAddWithoutValidation("Site-Id", siteId.ToString(CultureInfo.InvariantCulture));
        msg.Headers.TryAddWithoutValidation("Accept", "application/json");
        msg.Headers.TryAddWithoutValidation("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36");
        // Browser-like SEC headers: Cloudflare scores bare library HTTP clients lower than
        // same-shape browser traffic, which is what causes the 403 Forbidden walls.
        msg.Headers.TryAddWithoutValidation("Origin", "https://mangalib.me");
        msg.Headers.TryAddWithoutValidation("Referer", "https://mangalib.me/");
        msg.Headers.TryAddWithoutValidation("Sec-Ch-Ua", "\"Chromium\";v=\"124\", \"Not-A.Brand\";v=\"99\"");
        msg.Headers.TryAddWithoutValidation("Sec-Ch-Ua-Mobile", "?0");
        msg.Headers.TryAddWithoutValidation("Sec-Ch-Ua-Platform", "\"Linux\"");
        msg.Headers.TryAddWithoutValidation("Sec-Fetch-Dest", "empty");
        msg.Headers.TryAddWithoutValidation("Sec-Fetch-Mode", "cors");
        msg.Headers.TryAddWithoutValidation("Sec-Fetch-Site", "cross-site");

        if (!string.IsNullOrWhiteSpace(bearerToken))
        {
            var token = bearerToken.Trim();
            if (token.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase))
                token = token["Bearer ".Length..].Trim();
            msg.Headers.TryAddWithoutValidation("Authorization", $"Bearer {token}");
        }

        return msg;
    }

    private sealed record SocialLibFolderInfo(int Id, string Name, int? Count);
    private sealed record SocialLibFolderTarget(int Id, string Name, bool IsCustom, MediaStatus? StrictExpectedStatus);

    private static string GetStandardStatusName(int statusId) => statusId switch
    {
        1 => "Читаю",
        2 => "В планах",
        3 => "Брошено",
        4 => "Прочитано",
        5 => "Любимое",
        6 => "Отложено",
        21 => "Смотрю",
        22 => "Запланировано",
        23 => "Брошено",
        24 => "Просмотрено",
        25 => "Любимые",
        26 => "Пересматриваю",
        27 => "Отложено",
        _ => $"Статус {statusId}"
    };

    private static int CanonicalSocialLibStatusId(int folderId) => folderId switch
    {
        21 or 26 => 1,
        22 => 2,
        23 => 3,
        24 => 4,
        25 => 5,
        27 => 6,
        _ => folderId
    };

    private static MediaStatus? CanonicalExpectedMediaStatus(int folderId) => CanonicalSocialLibStatusId(folderId) switch
    {
        1 => MediaStatus.InProgress,
        2 => MediaStatus.Planned,
        3 => MediaStatus.Dropped,
        4 or 5 => MediaStatus.Completed,
        6 => MediaStatus.OnHold,
        _ => null
    };

    internal static bool HasMoreSocialLibPages(string json)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object) return false;

            if (root.TryGetProperty("meta", out var meta) && meta.ValueKind == JsonValueKind.Object)
            {
                if (meta.TryGetProperty("next_page_url", out var npu))
                {
                    return npu.ValueKind switch
                    {
                        JsonValueKind.True => true,
                        JsonValueKind.False or JsonValueKind.Null => false,
                        JsonValueKind.String => !string.IsNullOrWhiteSpace(npu.GetString()),
                        _ => false
                    };
                }

                if (meta.TryGetProperty("current_page", out var cp) && cp.TryGetInt32(out var cur) &&
                    meta.TryGetProperty("last_page", out var lp) && lp.TryGetInt32(out var last))
                {
                    return cur < last;
                }
            }

            if (root.TryGetProperty("links", out var links) && links.ValueKind == JsonValueKind.Object &&
                links.TryGetProperty("next", out var nextLink))
            {
                return nextLink.ValueKind == JsonValueKind.String && !string.IsNullOrWhiteSpace(nextLink.GetString());
            }
        }
        catch
        {
            return false;
        }

        // Stub/minimal responses in tests lack meta/links: advance until an empty page is returned.
        return true;
    }

    private static IReadOnlyList<SocialLibFolderTarget> ResolveSocialLibFolderTargets(
        int siteId,
        IReadOnlyList<SocialLibFolderInfo> fetchedFolders,
        int[]? statusIds,
        string[]? selectedLists,
        bool includeCustomFolders)
    {
        var requestedStatusIds = statusIds is { Length: > 0 } ? new HashSet<int>(statusIds) : [];
        var requestedNames = selectedLists is { Length: > 0 }
            ? new HashSet<string>(selectedLists.Where(s => !string.IsNullOrWhiteSpace(s)).Select(s => s.Trim()), StringComparer.OrdinalIgnoreCase)
            : [];

        // Map list name aliases in selectedLists into canonical status IDs as well.
        foreach (var name in requestedNames)
        {
            var mappedId = name.Trim().ToLowerInvariant() switch
            {
                "читаю" or "смотрю" or "пересматриваю" or "reading" or "watching" => 1,
                "в планах" or "запланировано" or "planned" => 2,
                "брошено" or "dropped" => 3,
                "прочитано" or "просмотрено" or "completed" => 4,
                "любимые" or "любимое" or "favorites" => 5,
                "отложено" or "on_hold" or "hold" => 6,
                _ => 0
            };
            if (mappedId > 0) requestedStatusIds.Add(mappedId);
            else if (int.TryParse(name, NumberStyles.Integer, CultureInfo.InvariantCulture, out var numId) && numId > 0)
                requestedStatusIds.Add(numId);
        }

        var hasFilter = requestedStatusIds.Count > 0 || requestedNames.Count > 0;

        if (fetchedFolders.Count > 0)
        {
            var targets = new List<SocialLibFolderTarget>();
            foreach (var folder in fetchedFolders)
            {
                if (folder.Count is 0) continue;

                var isCustom = !MangalibParser.IsStandardFolderCode(folder.Id);
                if (!isCustom && !folder.Count.HasValue)
                {
                    // When API did not supply counts, avoid querying AnimeLib IDs on non-Anime sites and vice versa.
                    if (siteId == 5 && folder.Id is >= 1 and <= 6) continue;
                    if (siteId != 5 && folder.Id is >= 21 and <= 27) continue;
                }

                var canonicalId = CanonicalSocialLibStatusId(folder.Id);
                if (hasFilter)
                {
                    var matchesId = requestedStatusIds.Contains(folder.Id) || (!isCustom && requestedStatusIds.Contains(canonicalId));
                    var matchesName = requestedNames.Contains(folder.Name) || (!isCustom && requestedNames.Contains(GetStandardStatusName(canonicalId)));
                    var includeUnspecifiedCustomFolder = isCustom && includeCustomFolders && requestedNames.Count == 0;
                    if (!matchesId && !matchesName && !includeUnspecifiedCustomFolder) continue;
                }
                else if (isCustom && !includeCustomFolders)
                {
                    continue;
                }

                var strictStatus = hasFilter && !isCustom ? CanonicalExpectedMediaStatus(folder.Id) : null;
                targets.Add(new SocialLibFolderTarget(folder.Id, folder.Name, isCustom, strictStatus));
            }
            return targets;
        }

        // Fallback when folder discovery returned empty (e.g. unit test stubs or network fallback).
        var fallbackIds = siteId == 5
            ? new[] { 21, 22, 24, 23, 27, 25, 26 }
            : new[] { 1, 2, 4, 3, 6, 5 };

        var result = new List<SocialLibFolderTarget>();
        foreach (var id in fallbackIds)
        {
            var canonical = CanonicalSocialLibStatusId(id);
            if (hasFilter && !requestedStatusIds.Contains(id) && !requestedStatusIds.Contains(canonical)
                && !requestedNames.Contains(GetStandardStatusName(id))
                && !requestedNames.Contains(GetStandardStatusName(canonical)))
            {
                continue;
            }
            result.Add(new SocialLibFolderTarget(id, GetStandardStatusName(id), false, hasFilter ? CanonicalExpectedMediaStatus(id) : null));
        }

        return result;
    }

    private static async Task<IReadOnlyList<SocialLibFolderInfo>> FetchSocialLibFoldersAsync(
        HttpClient client, string userId, int siteId, string? bearerToken, CancellationToken ct)
    {
        try
        {
            var url = $"https://api.cdnlibs.org/api/bookmarks/folder/{Uri.EscapeDataString(userId)}?site_id={siteId}";
            using var msg = CreateSocialLibMessage(url, siteId, bearerToken);
            using var res = await client.SendAsync(msg, ct);
            if (res.IsSuccessStatusCode)
            {
                var json = await res.Content.ReadAsStringAsync(ct);
                using var doc = JsonDocument.Parse(json);
                var root = doc.RootElement;
                if (root.ValueKind == JsonValueKind.Object && root.TryGetProperty("data", out var data))
                    root = data;
                if (root.ValueKind == JsonValueKind.Array)
                {
                    var list = new List<SocialLibFolderInfo>();
                    foreach (var elem in root.EnumerateArray())
                    {
                        if (elem.TryGetProperty("id", out var idProp) && idProp.TryGetInt32(out var id))
                        {
                            var name = elem.TryGetProperty("name", out var nameProp) ? nameProp.GetString() : null;
                            int? count = elem.TryGetProperty("count", out var countProp) && countProp.TryGetInt32(out var c) ? c : null;
                            list.Add(new SocialLibFolderInfo(id, !string.IsNullOrWhiteSpace(name) ? name : GetStandardStatusName(id), count));
                        }
                    }
                    if (list.Count > 0) return list;
                }
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch
        {
        }

        return [];
    }

    private async Task<ImportResultDto> ImportAsync(
        IReadOnlyList<ParsedMediaItemDto> parsed,
        bool skipDuplicates,
        Guid? targetListId,
        string? newListName,
        CancellationToken ct,
        bool createCustomLists = false,
        MediaStatus? customFolderStatus = null,
        string? customFolderConfigs = null,
        int? totalPreviewCount = null,
        IReadOnlyList<ParsedMediaItemDto>? preSkippedItems = null,
        SteamImportAchievements? steamAchievements = null)
    {
        // Match outside the SQLite writer lock. Rebuild once if another connection
        // committed during matching. A second conflict must not apply a stale merge.
        await db.EnsureSchemaAsync(ct);
        ImportPlan plan;
        CustomList? list;
        for (var attempt = 0; ; attempt++)
        {
            ct.ThrowIfCancellationRequested();
            var version = await DataVersionAsync(null, ct);
            plan = Reconcile(await db.LoadAllMediaItemsAsync(ct), parsed, skipDuplicates, createCustomLists,
                customFolderStatus, customFolderConfigs, totalPreviewCount, preSkippedItems, ct);
            if (BeforeImportWrite is not null) await BeforeImportWrite();
            using var transaction = await db.BeginWriteTransactionAsync(ct);
            if (version != await DataVersionAsync(transaction, ct))
            {
                if (attempt == 0) continue;
                throw new FormatException("The library changed during import. Please retry.");
            }
            list = await PersistAsync(plan, targetListId, newListName, steamAchievements?.SteamId64, transaction, ct);
            ct.ThrowIfCancellationRequested();
            transaction.Commit();
            break;
        }

        var (toAdd, healedMatches, _, importedToEnrich, mergedIdsToEnrich, result) = plan;
        if (toAdd.Concat(healedMatches).Any(item => item is VideoGame { SteamLastPlayedAt: not null }))
        {
            MediaListCache.Invalidate();
        }

        var totalEnrichCount = importedToEnrich.Count + mergedIdsToEnrich.Count;
        if (totalEnrichCount > 0)
        {
            var importedIds = importedToEnrich.Select(item => item.Id).ToList();
            var mergedIds = mergedIdsToEnrich.Select(item => item.Id).ToList();
            try
            {
                jobs!.Enqueue(
                    null,
                    $"Обогащение импорта ({totalEnrichCount} тайтлов)",
                    (sp, token, progress) => BatchImportEnrichmentJob.RunAsync(
                        sp, importedIds, token, progress, mergedIds, steamAchievements: steamAchievements));
            }
            catch (InvalidOperationException)
            {
                // A background queue refusal cannot undo the already committed import.
                Serilog.Log.Warning("Import committed but enrichment was rejected for {Count} rows", totalEnrichCount);
                await ClearRejectedEnrichmentAsync(importedIds.Concat(mergedIds));
            }
        }

        if (grouping is not null)
        {
            await grouping.SuggestForAsync(toAdd.Concat(healedMatches)
                .Where(item => item.SyncStatus != SyncStatus.NeedsReview)
                .Select(item => item.Id).Distinct().ToArray(), ct);
        }
        return result with { TargetListId = list?.Id, TargetListName = list?.Name };
    }

    private async Task ClearRejectedEnrichmentAsync(IEnumerable<Guid> ids)
    {
        try
        {
            using var transaction = await db.BeginWriteTransactionAsync(CancellationToken.None);
            using var command = db.Connection.CreateCommand();
            command.Transaction = transaction;
            command.CommandText = "UPDATE MediaItems SET SyncStatus = @ready WHERE Id = @id AND SyncStatus = @syncing;";
            command.Parameters.AddWithValue("@ready", (int)SyncStatus.Ready);
            command.Parameters.AddWithValue("@syncing", (int)SyncStatus.Syncing);
            var id = command.Parameters.Add("@id", SqliteType.Text);
            foreach (var item in ids)
            {
                id.Value = item.ToString().ToUpperInvariant();
                await command.ExecuteNonQueryAsync(CancellationToken.None);
            }
            transaction.Commit();
            MediaListCache.Invalidate();
        }
        catch (SqliteException error)
        {
            Serilog.Log.Warning("Could not clear rejected import enrichment, SQLite code {Code}", error.SqliteErrorCode);
        }
    }

    internal Func<Task>? BeforeImportWrite { get; set; }

    private async Task<long> DataVersionAsync(SqliteTransaction? transaction, CancellationToken ct)
    {
        using var command = db.Connection.CreateCommand();
        command.Transaction = transaction;
        command.CommandText = "PRAGMA data_version;";
        return (long)(await command.ExecuteScalarAsync(ct))!;
    }

    private sealed record ImportPlan(
        List<MediaItem> Added,
        List<MediaItem> Updated,
        List<(string FolderName, MediaItem Item)> Folders,
        List<MediaItem> NewToEnrich,
        List<MediaItem> MergedToEnrich,
        ImportResultDto Result);

    private ImportPlan Reconcile(
        List<MediaItem> existingLibrary,
        IReadOnlyList<ParsedMediaItemDto> parsed,
        bool skipDuplicates,
        bool createCustomLists,
        MediaStatus? customFolderStatus,
        string? customFolderConfigs,
        int? totalPreviewCount,
        IReadOnlyList<ParsedMediaItemDto>? preSkippedItems,
        CancellationToken ct)
    {
        Dictionary<string, CustomFolderSetting>? folderConfigs = null;
        if (!string.IsNullOrWhiteSpace(customFolderConfigs))
        {
            try
            {
                folderConfigs = JsonSerializer.Deserialize(customFolderConfigs, AppJsonSerializerContext.Default.DictionaryStringCustomFolderSetting);
            }
            catch
            {
            }
        }

        var duplicateIndex = LibraryDuplicateDetector.BuildIndex(existingLibrary);
        var batchIndex = new LibraryDuplicateIndex();
        var toAdd = new List<MediaItem>();
        var healedMatches = new List<MediaItem>();
        var mergedToEnrich = new List<MediaItem>();
        var resultItems = new List<ImportResultItemDto>(parsed.Count);
        var cleanImportedCount = 0;
        var duplicateCount = 0;
        var mergedCount = 0;
        var clarificationCount = 0;
        var skippedTitles = new List<string>();
        var customFolderAssignments = new List<(string FolderName, MediaItem Item)>();

        foreach (var originalDto in parsed)
        {
            ct.ThrowIfCancellationRequested();
            var dto = originalDto;
            CustomFolderSetting? folderSetting = null;
            if (dto.IsCustomFolder == true && !string.IsNullOrWhiteSpace(dto.FolderName) && folderConfigs != null)
            {
                folderConfigs.TryGetValue(dto.FolderName.Trim(), out folderSetting);
            }

            if (folderSetting is { Skip: true })
            {
                continue;
            }
            if (folderSetting?.Status != null &&
                (folderSetting.Status.Equals("skip", StringComparison.OrdinalIgnoreCase) ||
                 folderSetting.Status.Equals("ignore", StringComparison.OrdinalIgnoreCase)))
            {
                continue;
            }

            if (folderSetting?.Status != null &&
                Enum.TryParse<MediaStatus>(folderSetting.Status, true, out var customStatus))
            {
                dto = dto with { Status = customStatus };
            }
            else if (customFolderStatus.HasValue && dto.IsCustomFolder == true)
            {
                dto = dto with { Status = customFolderStatus.Value };
            }

            var shouldCreateList = folderSetting != null
                ? folderSetting.CreateList
                : createCustomLists;

            var action = dto.ResolutionAction?.Trim();
            if (string.Equals(action, DuplicateResolutionActions.Skip, StringComparison.OrdinalIgnoreCase))
            {
                Skip(dto);
                continue;
            }

            var forceCreateNew = string.Equals(action, DuplicateResolutionActions.CreateNew, StringComparison.OrdinalIgnoreCase);
            var explicitMerge = string.Equals(action, DuplicateResolutionActions.Merge, StringComparison.OrdinalIgnoreCase);

            DuplicateDetectionResult detection = DuplicateDetectionResult.None();
            if (!forceCreateNew)
            {
                if (explicitMerge &&
                    dto.MatchedLibraryItemId is { } explicitTargetId &&
                    duplicateIndex.ByItemId.TryGetValue(explicitTargetId, out var explicitTarget))
                {
                    detection = new DuplicateDetectionResult(
                        DuplicateStatusNames.ExactMatch,
                        explicitTarget.Item,
                        100,
                        "explicit_merge");
                }
                else
                {
                    detection = LibraryDuplicateDetector.FindMatch(dto, duplicateIndex);

                    // Only exact matches may refer to another row from this import.
                    if (detection.Status != DuplicateStatusNames.ExactMatch && !explicitMerge)
                    {
                        detection = LibraryDuplicateDetector.FindExactBatchMatch(dto, batchIndex) ?? detection;
                    }
                }
            }

            if (detection.MatchedItem is { } match)
            {
                var existingMatch = duplicateIndex.ByItemId.ContainsKey(match.Id);
                var applyFolderList = () =>
                {
                    if (shouldCreateList && dto.IsCustomFolder == true && !string.IsNullOrWhiteSpace(dto.FolderName))
                    {
                        customFolderAssignments.Add((dto.FolderName.Trim(), match));
                    }
                };

                if (detection.Status == DuplicateStatusNames.ExactMatch)
                {
                    if (skipDuplicates && !explicitMerge)
                    {
                        // Heal missing metadata fields (cover, synopsis, genres, etc.) + attach link
                        // without altering user rating, status, or progress.
                        HealExisting(match, dto);
                        EnsureLinkedSourceAttached(match, dto);
                        MergeAlternativeTitlesOnly(match, dto);
                        if (existingMatch) healedMatches.Add(match);
                        else batchIndex.RefreshSources(match);
                        applyFolderList();
                        duplicateCount++;
                        skippedTitles.Add(dto.Title);
                        resultItems.Add(new ImportResultItemDto(
                            MediaItemId: match.Id,
                            Title: dto.Title,
                            Type: dto.Type,
                            ResultKind: ImportResultKinds.SkippedDuplicate,
                            CoverUrl: dto.CoverUrl ?? match.CoverUrl,
                            Author: dto.Author ?? dto.Studio,
                            SourceListName: dto.SourceListName,
                            Status: (int)dto.Status,
                            MatchedLibraryItemId: match.Id,
                            MatchedLibraryTitle: match.Title,
                            MatchPercentage: detection.Confidence));
                        continue;
                    }

                    SafeMerge(match, dto);
                    ApplyCustomFolderStatus(match, dto, folderSetting, customFolderStatus);
                    if (existingMatch)
                    {
                        healedMatches.Add(match);
                        mergedToEnrich.Add(match);
                    }
                    else batchIndex.RefreshSources(match);
                    mergedCount++;
                    applyFolderList();
                    resultItems.Add(new ImportResultItemDto(
                        MediaItemId: match.Id,
                        Title: dto.Title,
                        Type: dto.Type,
                        ResultKind: ImportResultKinds.MergedDuplicate,
                        CoverUrl: dto.CoverUrl ?? match.CoverUrl,
                        Author: dto.Author ?? dto.Studio,
                        SourceListName: dto.SourceListName,
                        Status: (int)match.Status,
                        MatchedLibraryItemId: match.Id,
                        MatchedLibraryTitle: match.Title,
                        MatchPercentage: detection.Confidence));
                    continue;
                }

                if (detection.Status == DuplicateStatusNames.ProbableDuplicate)
                {
                    if (explicitMerge)
                    {
                        SafeMerge(match, dto);
                        ApplyCustomFolderStatus(match, dto, folderSetting, customFolderStatus);
                        healedMatches.Add(match);
                        mergedToEnrich.Add(match);
                        mergedCount++;
                        applyFolderList();
                        resultItems.Add(new ImportResultItemDto(
                            MediaItemId: match.Id,
                            Title: dto.Title,
                            Type: dto.Type,
                            ResultKind: ImportResultKinds.MergedDuplicate,
                            CoverUrl: dto.CoverUrl ?? match.CoverUrl,
                            Author: dto.Author ?? dto.Studio,
                            SourceListName: dto.SourceListName,
                            Status: (int)match.Status,
                            MatchedLibraryItemId: match.Id,
                            MatchedLibraryTitle: match.Title,
                            MatchPercentage: detection.Confidence));
                        continue;
                    }

                    // Suspicious match (< 100% auto-merge): park in NeedsReview so the user
                    // sees the exact match % and side-by-side comparison in "Уточнить".
                    var conflictItem = CreateItem(dto);
                    conflictItem.SyncStatus = SyncStatus.NeedsReview;
                    conflictItem.PendingMatchesJson = JsonSerializer.Serialize(
                        LibraryDuplicateDetector.CreateDuplicateConflict(match, dto, detection.Confidence, detection.MatchReason),
                        AppJsonSerializerContext.Default.DuplicateConflictDto);
                    toAdd.Add(conflictItem);
                    batchIndex.Add(conflictItem);
                    clarificationCount++;
                    if (shouldCreateList && dto.IsCustomFolder == true && !string.IsNullOrWhiteSpace(dto.FolderName))
                    {
                        customFolderAssignments.Add((dto.FolderName.Trim(), conflictItem));
                    }
                    resultItems.Add(new ImportResultItemDto(
                        MediaItemId: conflictItem.Id,
                        Title: conflictItem.Title,
                        Type: dto.Type,
                        ResultKind: ImportResultKinds.NeedsClarification,
                        CoverUrl: conflictItem.CoverUrl,
                        Author: dto.Author ?? dto.Studio,
                        SourceListName: dto.SourceListName,
                        Status: (int)conflictItem.Status,
                        MatchedLibraryItemId: match.Id,
                        MatchedLibraryTitle: match.Title,
                        MatchPercentage: detection.Confidence));
                    continue;
                }
            }

            var item = CreateItem(dto);
            toAdd.Add(item);
            batchIndex.Add(item);
            cleanImportedCount++;
            resultItems.Add(new ImportResultItemDto(
                MediaItemId: item.Id,
                Title: item.Title,
                Type: dto.Type,
                ResultKind: ImportResultKinds.Imported,
                CoverUrl: item.CoverUrl,
                Author: dto.Author ?? dto.Studio,
                SourceListName: dto.SourceListName,
                Status: (int)item.Status));

            if (shouldCreateList && dto.IsCustomFolder == true && !string.IsNullOrWhiteSpace(dto.FolderName))
            {
                customFolderAssignments.Add((dto.FolderName.Trim(), item));
            }
        }

        if (preSkippedItems is { Count: > 0 })
        {
            foreach (var skippedDto in preSkippedItems)
            {
                ct.ThrowIfCancellationRequested();
                Skip(skippedDto);
            }
        }

        var importedToEnrich = jobs is not null
            ? toAdd.Where(item => item.SyncStatus != SyncStatus.NeedsReview && NeedsEnrichment(item)).ToList()
            : [];
        var mergedIdsToEnrich = jobs is not null
            ? mergedToEnrich.Where(item => item.SyncStatus != SyncStatus.NeedsReview).DistinctBy(item => item.Id).ToList()
            : [];
        foreach (var item in importedToEnrich)
        {
            item.SyncStatus = SyncStatus.Syncing;
        }
        foreach (var item in mergedIdsToEnrich)
        {
            item.SyncStatus = SyncStatus.Syncing;
        }

        var totalFound = Math.Max(totalPreviewCount ?? 0, parsed.Count + (preSkippedItems?.Count ?? 0));
        var result = new ImportResultDto(totalFound, cleanImportedCount, duplicateCount, null, null, skippedTitles,
            MergedCount: mergedCount, ClarificationCount: clarificationCount, Items: resultItems);
        return new ImportPlan(toAdd, healedMatches.DistinctBy(item => item.Id).ToList(), customFolderAssignments,
            importedToEnrich, mergedIdsToEnrich, result);

        void Skip(ParsedMediaItemDto dto)
        {
            var skipDetection = dto.MatchedLibraryItemId is { } preId && duplicateIndex.ByItemId.TryGetValue(preId, out var preTarget)
                ? new DuplicateDetectionResult(DuplicateStatusNames.ExactMatch, preTarget.Item, dto.DuplicateConfidence ?? 100, dto.DuplicateMatchReason)
                : LibraryDuplicateDetector.FindMatch(dto, duplicateIndex);
            if (skipDetection.MatchedItem is { } skipMatch)
            {
                if (MergeSkippedDuplicate(skipMatch, dto))
                {
                    healedMatches.Add(skipMatch);
                }
                resultItems.Add(new ImportResultItemDto(
                    MediaItemId: skipMatch.Id,
                    Title: dto.Title,
                    Type: dto.Type,
                    ResultKind: ImportResultKinds.SkippedDuplicate,
                    CoverUrl: dto.CoverUrl ?? skipMatch.CoverUrl,
                    Author: dto.Author ?? dto.Studio,
                    SourceListName: dto.SourceListName,
                    Status: (int)dto.Status,
                    MatchedLibraryItemId: skipMatch.Id,
                    MatchedLibraryTitle: skipMatch.Title,
                    MatchPercentage: skipDetection.Confidence > 0 ? skipDetection.Confidence : (dto.DuplicateConfidence ?? 100)));
            }
            else
            {
                resultItems.Add(new ImportResultItemDto(
                    MediaItemId: dto.MatchedLibraryItemId,
                    Title: dto.Title,
                    Type: dto.Type,
                    ResultKind: ImportResultKinds.SkippedDuplicate,
                    CoverUrl: dto.CoverUrl,
                    Author: dto.Author ?? dto.Studio,
                    SourceListName: dto.SourceListName,
                    Status: (int)dto.Status,
                    MatchedLibraryItemId: dto.MatchedLibraryItemId,
                    MatchedLibraryTitle: dto.MatchedLibraryTitle,
                    MatchPercentage: dto.DuplicateConfidence));
            }

            duplicateCount++;
            skippedTitles.Add(dto.Title);
        }
    }

    private async Task<CustomList?> PersistAsync(
        ImportPlan plan, Guid? targetListId, string? newListName, string? steamId64,
        SqliteTransaction transaction, CancellationToken ct)
    {
        CustomList? list = null;
        if (!string.IsNullOrWhiteSpace(newListName))
        {
            list = new CustomList { Name = newListName.Trim(), UpdatedAt = DateTime.UtcNow };
            await db.CreateCustomListAsync(list, ct, transaction);
        }
        else if (targetListId is { } id)
        {
            list = await db.GetCustomListAsync(id, ct, transaction)
                ?? throw new FormatException("The selected list does not exist.");
        }

        foreach (var item in plan.Added)
        {
            ct.ThrowIfCancellationRequested();
            await db.InsertMediaItemAsync(item, ct, transaction);
            await SaveSeasonsAsync(item);
        }
        foreach (var item in plan.Updated)
        {
            ct.ThrowIfCancellationRequested();
            if (await db.UpdateMediaItemAsync(item, ct, transaction: transaction) != 1)
                throw new InvalidOperationException("The imported row was no longer present.");
            await SaveSeasonsAsync(item);
        }
        if (list is not null)
        {
            foreach (var item in plan.Added)
                await AddToListAsync(list, item);
            if (plan.Added.Count == 0) await db.UpdateCustomListAsync(list, ct, transaction);
        }

        if (plan.Folders.Count > 0)
        {
            // Existing list lookup is case-insensitive, just like the assignment groups.
            var lists = (await db.GetCustomListsAsync(ct, transaction))
                .GroupBy(l => l.Name, StringComparer.OrdinalIgnoreCase)
                .ToDictionary(g => g.Key, g => g.First(), StringComparer.OrdinalIgnoreCase);
            foreach (var group in plan.Folders.GroupBy(x => x.FolderName, StringComparer.OrdinalIgnoreCase))
            {
                if (!lists.TryGetValue(group.Key, out var customList))
                {
                    customList = new CustomList { Name = group.Key, UpdatedAt = DateTime.UtcNow };
                    await db.CreateCustomListAsync(customList, ct, transaction);
                }
                foreach (var item in group.Select(x => x.Item).DistinctBy(x => x.Id))
                    await AddToListAsync(customList, item);
            }
        }

        if (steamId64 is not null)
            await AppSettingStore.WriteAsync(db, transaction, new() { ["Steam_SteamId64"] = steamId64 }, ct);
        return list;

        async Task SaveSeasonsAsync(MediaItem item)
        {
            if (item is not TvShow show) return;
            foreach (var season in show.Seasons)
            {
                ct.ThrowIfCancellationRequested();
                await db.InsertTvSeasonAsync(season, ct, transaction);
            }
        }

        async Task AddToListAsync(CustomList target, MediaItem item)
        {
            ct.ThrowIfCancellationRequested();
            if (!await db.AddCustomListItemAsync(target.Id, item.Id, ct, transaction))
                throw new InvalidOperationException("The imported list membership could not be saved.");
        }
    }

    private static void ApplyCustomFolderStatus(
        MediaItem match,
        ParsedMediaItemDto dto,
        CustomFolderSetting? folderSetting,
        MediaStatus? customFolderStatus)
    {
        if (folderSetting?.Status != null &&
            Enum.TryParse<MediaStatus>(folderSetting.Status, true, out var customMatchStatus))
        {
            match.SetStatus(customMatchStatus);
        }
        else if (customFolderStatus.HasValue && dto.IsCustomFolder == true)
        {
            match.SetStatus(customFolderStatus.Value);
        }
    }

    private static bool EnsureLinkedSourceAttached(MediaItem existing, ParsedMediaItemDto parsed)
    {
        var sourceName = !string.IsNullOrWhiteSpace(parsed.ExternalSource)
            ? parsed.ExternalSource
            : (!string.IsNullOrWhiteSpace(parsed.SourceSiteName) ? parsed.SourceSiteName : parsed.SourceProvider);
        if (string.IsNullOrWhiteSpace(sourceName) || string.IsNullOrWhiteSpace(parsed.ExternalId))
        {
            return false;
        }

        var before = existing.LinkedSourcesJson;
        var initial = LinkedSourceCatalog.GetFor(existing);
        if (string.IsNullOrWhiteSpace(existing.LinkedSourcesJson) && initial.Count > 0)
        {
            LinkedSourceCatalog.SaveFor(existing, initial);
        }

        LinkedSourceCatalog.AppendFromExternal(
            existing,
            sourceName,
            parsed.ExternalId,
            parsed.Title,
            providedFields: null,
            url: parsed.ExternalUrl);

        if (!string.Equals(before, existing.LinkedSourcesJson, StringComparison.Ordinal))
        {
            existing.MarkUpdated();
            return true;
        }

        return false;
    }

    private static bool MergeSkippedDuplicate(MediaItem existing, ParsedMediaItemDto parsed)
    {
        var dateUpdated = parsed.SteamLastPlayedAt.HasValue && !string.IsNullOrWhiteSpace(parsed.ExternalId) &&
            parsed.ExternalId == GameAchievementEnrichment.GetSteamAppId(existing) && MergeSteamLastPlayed(existing, parsed);
        return EnsureLinkedSourceAttached(existing, parsed) | MergeAlternativeTitlesOnly(existing, parsed) | dateUpdated;
    }

    private static bool MergeAlternativeTitlesOnly(MediaItem existing, ParsedMediaItemDto parsed)
    {
        var before = existing.AltTitles;
        var candidates = new List<string?> { parsed.Title, parsed.RomajiTitle, parsed.OriginalTitle };
        if (parsed.AlternativeTitles is { Count: > 0 })
        {
            candidates.AddRange(parsed.AlternativeTitles);
        }
        MediaMetadataApplier.UpdateAltTitles(existing, [.. candidates]);
        if (!string.Equals(before, existing.AltTitles, StringComparison.Ordinal))
        {
            existing.MarkUpdated();
            return true;
        }
        return false;
    }

    /// <summary>
    /// Lossless merge of an imported record into an existing library item:
    /// preserves existing user rating, never downgrades Completed status, takes max progress,
    /// attaches the incoming source to <c>LinkedSourcesJson</c>, unions <c>AltTitles</c>,
    /// and fills only empty metadata fields.
    /// </summary>
    public static void SafeMerge(MediaItem existing, ParsedMediaItemDto parsed)
    {
        // 1. User rating: keep existing score; take incoming score only when library has none.
        if (existing.Score is null or <= 0 && parsed.Score is >= 1 and <= 10)
        {
            existing.Score = parsed.Score;
        }

        // 2. CompletionStatus: never downgrade Completed (or any active/finished status to Planned).
        if (existing.Status != MediaStatus.Completed)
        {
            if (parsed.Status == MediaStatus.Completed && existing.Status != MediaStatus.Dropped)
            {
                existing.SetStatus(MediaStatus.Completed);
            }
            else if (existing.Status == MediaStatus.Planned &&
                     parsed.Status is MediaStatus.InProgress or MediaStatus.OnHold or MediaStatus.Dropped)
            {
                existing.SetStatus(parsed.Status);
            }
        }

        // 3. Fill missing metadata fields first so totals are known before clamping progress.
        HealExisting(existing, parsed);

        // 4. Max progress across both records.
        switch (existing)
        {
            case Manga manga:
                if (parsed.CurrentProgress is > 0 && parsed.CurrentProgress.Value > manga.CurrentChapter)
                {
                    manga.CurrentChapter = manga.TotalChapters is > 0
                        ? Math.Min(parsed.CurrentProgress.Value, manga.TotalChapters.Value)
                        : parsed.CurrentProgress.Value;
                }
                if (parsed.CurrentVolumes is > 0 && parsed.CurrentVolumes.Value > manga.CurrentVolume)
                {
                    manga.CurrentVolume = parsed.CurrentVolumes.Value;
                }
                break;

            case Book book:
                if (book.Format is "light_novel" or "web_novel")
                {
                    if (parsed.CurrentProgress is > 0 && parsed.CurrentProgress.Value > (book.CurrentChapter ?? 0))
                    {
                        book.CurrentChapter = parsed.CurrentProgress.Value;
                    }
                    if (parsed.CurrentVolumes is > 0 && parsed.CurrentVolumes.Value > (book.CurrentVolume ?? 0))
                    {
                        book.CurrentVolume = parsed.CurrentVolumes.Value;
                    }
                }
                else if (parsed.CurrentProgress is > 0 && parsed.CurrentProgress.Value > book.CurrentPage)
                {
                    book.CurrentPage = parsed.CurrentProgress.Value;
                }
                break;

            case TvShow show when show.Seasons.Count > 0 && parsed.CurrentProgress is > 0:
                var season = show.Seasons[0];
                if (parsed.CurrentProgress.Value > season.CurrentEpisode)
                {
                    var clamped = TvSeason.Clamp(parsed.CurrentProgress.Value, season.TotalEpisodes);
                    var nextSeasonStatus = existing.Status == MediaStatus.Completed
                        ? MediaStatus.Completed
                        : TvSeason.ResolveStatus(clamped, season.TotalEpisodes);
                    season.ApplyProgress(nextSeasonStatus, clamped);
                }
                break;

            case VideoGame game:
                {
                    var incomingHours = ResolveGameHours(parsed);
                    if (incomingHours > 0 && incomingHours > (game.HoursPlayed ?? 0))
                    {
                        game.HoursPlayed = incomingHours;
                    }
                    break;
                }
        }

        // 5. LinkedSourcesJson & AltTitles union + reading/completion timestamps.
        EnsureLinkedSourceAttached(existing, parsed);
        MergeAlternativeTitlesOnly(existing, parsed);
        MergeReadingDates(existing, parsed, allowMoreSpecificOverwrite: true);
        if (parsed.UpdatedAt is { } incomingUpdated)
        {
            existing.MarkUpdated(incomingUpdated);
        }
        else
        {
            existing.MarkUpdated();
        }
    }

    /// <summary>
    /// Rows worth a background lookup: an AniList-profile import already carries cover, synopsis and
    /// genres, so queueing it would only burn a pass. MangaLib / Custom / MAL / Goodreads / Steam rows
    /// are missing at least one of those three, which is what the job is for.
    /// </summary>
    private static bool NeedsEnrichment(MediaItem item) =>
        string.IsNullOrWhiteSpace(item.CoverUrl)
        || MediaMetadataApplier.IsExternalUrl(item.CoverUrl)
        || string.IsNullOrWhiteSpace(item.Description)
        || string.IsNullOrWhiteSpace(item.Genres)
        || (item is VideoGame && GameAchievementEnrichment.GetSteamAppId(item) is not null);

    private static void HealExisting(MediaItem existing, ParsedMediaItemDto parsed)
    {
        var modified = false;

        if (string.IsNullOrEmpty(existing.CoverUrl) && !string.IsNullOrWhiteSpace(parsed.CoverUrl))
        {
            existing.CoverUrl = parsed.CoverUrl;
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.Description) && !string.IsNullOrWhiteSpace(parsed.Description))
        {
            existing.Description = parsed.Description;
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.Genres))
        {
            var healedGenres = GenreNormalizer.NormalizeToCommaString(parsed.Genres);
            if (healedGenres is not null)
            {
                existing.Genres = healedGenres;
                modified = true;
            }
        }

        var releaseDate = ParseDate(parsed.ReleaseDate);
        if (existing.ReleaseDate is null && releaseDate is not null)
        {
            existing.SetReleaseDate(releaseDate, parsed.ReleaseYear ?? existing.ReleaseYear);
            modified = true;
        }
        else if (existing.ReleaseYear is null or <= 0 && parsed.ReleaseYear is > 0)
        {
            existing.SetReleaseDate(existing.ReleaseDate, parsed.ReleaseYear);
            modified = true;
        }

        var endDate = ParseDate(parsed.EndDate);
        if (existing.EndDate is null && endDate is not null)
        {
            existing.EndDate = endDate;
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.ReleaseStatus) && !string.IsNullOrWhiteSpace(parsed.ReleaseStatus))
        {
            existing.ReleaseStatus = parsed.ReleaseStatus;
            modified = true;
        }

        if (existing.ExternalRating is null && parsed.Rating is > 0)
        {
            existing.ExternalRating = parsed.Rating;
            existing.ExternalRatingVotes = parsed.RatingVotes ?? existing.ExternalRatingVotes;
            if (string.IsNullOrWhiteSpace(existing.ExternalRatingsJson))
            {
                existing.ExternalRatingsJson = SerializeExternalRating(parsed.ExternalSource, parsed.Rating.Value, parsed.RatingVotes);
            }
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.ExternalId) && !string.IsNullOrWhiteSpace(parsed.ExternalId))
        {
            existing.ExternalId = parsed.ExternalId;
            existing.ExternalSource ??= parsed.ExternalSource;
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.ImportSource) && !string.IsNullOrWhiteSpace(parsed.ExternalSource))
        {
            existing.ImportSource = parsed.ExternalSource;
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.OriginalTitle) && !string.IsNullOrWhiteSpace(parsed.OriginalTitle))
        {
            existing.OriginalTitle = parsed.OriginalTitle;
            modified = true;
        }

        switch (existing)
        {
            case Book book:
                if (string.IsNullOrWhiteSpace(book.Author) && !string.IsNullOrWhiteSpace(parsed.Author))
                {
                    book.Author = parsed.Author;
                    modified = true;
                }
                if (book.TotalPages <= 0 && parsed.TotalCount is > 0)
                {
                    book.TotalPages = parsed.TotalCount.Value;
                    modified = true;
                }
                break;

            case Manga manga:
                if (string.IsNullOrWhiteSpace(manga.Author) && !string.IsNullOrWhiteSpace(parsed.Author))
                {
                    manga.Author = parsed.Author;
                    modified = true;
                }
                if (string.IsNullOrWhiteSpace(manga.RomajiTitle) && !string.IsNullOrWhiteSpace(parsed.RomajiTitle))
                {
                    manga.RomajiTitle = parsed.RomajiTitle;
                    modified = true;
                }
                if (manga.TotalChapters is not > 0 && parsed.TotalCount is > 0)
                {
                    manga.RecordTotalChapters(parsed.TotalCount.Value);
                    modified = true;
                }
                if (manga.TotalVolumes is not > 0 && parsed.TotalVolumes is > 0)
                {
                    manga.RecordTotalVolumes(parsed.TotalVolumes.Value);
                    modified = true;
                }
                break;

            case Movie movie:
                if (string.IsNullOrWhiteSpace(movie.Studio) && !string.IsNullOrWhiteSpace(parsed.Studio))
                {
                    movie.Studio = parsed.Studio;
                    modified = true;
                }
                if (string.IsNullOrWhiteSpace(movie.Director) && !string.IsNullOrWhiteSpace(parsed.Director))
                {
                    movie.Director = parsed.Director;
                    modified = true;
                }
                if (string.IsNullOrWhiteSpace(movie.RomajiTitle) && !string.IsNullOrWhiteSpace(parsed.RomajiTitle))
                {
                    movie.RomajiTitle = parsed.RomajiTitle;
                    modified = true;
                }
                if (movie.DurationMinutes <= 0 && parsed.DurationMinutes is > 0)
                {
                    movie.DurationMinutes = parsed.DurationMinutes.Value;
                    modified = true;
                }
                break;

            case TvShow show:
                if (string.IsNullOrWhiteSpace(show.Studio) && !string.IsNullOrWhiteSpace(parsed.Studio))
                {
                    show.Studio = parsed.Studio;
                    show.Network ??= parsed.Studio;
                    modified = true;
                }
                if (string.IsNullOrWhiteSpace(show.RomajiTitle) && !string.IsNullOrWhiteSpace(parsed.RomajiTitle))
                {
                    show.RomajiTitle = parsed.RomajiTitle;
                    modified = true;
                }
                if (show.Seasons.Count > 0 && parsed.TotalCount is > 0)
                {
                    var season = show.Seasons[0];
                    if (season.TotalEpisodes <= 0)
                    {
                        season.TotalEpisodes = parsed.TotalCount.Value;
                        modified = true;
                    }
                }
                break;

            case VideoGame game:
                if ((string.IsNullOrWhiteSpace(game.Platform) || game.Platform == "Steam") && !string.IsNullOrWhiteSpace(parsed.Platform))
                {
                    game.Platform = parsed.Platform;
                    modified = true;
                }
                if (string.IsNullOrWhiteSpace(game.Studio) && !string.IsNullOrWhiteSpace(parsed.Studio))
                {
                    game.Studio = parsed.Studio;
                    modified = true;
                }
                break;
        }

        if (MergeReadingDates(existing, parsed, allowMoreSpecificOverwrite: false))
        {
            modified = true;
        }

        if (modified)
        {
            existing.MarkUpdated();
        }
    }

    private static bool MergeReadingDates(MediaItem existing, ParsedMediaItemDto parsed, bool allowMoreSpecificOverwrite)
    {
        var modified = false;

        var incomingStarted = parsed.StartedAt ?? parsed.WatchedAt;
        if (incomingStarted is { } start &&
            (existing.StartedAt is null || (allowMoreSpecificOverwrite && IsMoreSpecificDate(start, existing.StartedAt.Value))))
        {
            existing.StartedAt = start;
            modified = true;
        }

        var incomingCompleted = parsed.CompletedAt ?? parsed.WatchedAt;
        if (incomingCompleted is { } completed &&
            (existing.FinishedAt is null || (allowMoreSpecificOverwrite && IsMoreSpecificDate(completed, existing.FinishedAt.Value))))
        {
            existing.FinishedAt = completed;
            modified = true;
        }

        if (parsed.UpdatedAt is { } updatedAt &&
            (existing.LastActivityAt is null || updatedAt > existing.LastActivityAt.Value))
        {
            existing.LastActivityAt = updatedAt;
            modified = true;
        }

        return MergeSteamLastPlayed(existing, parsed) || modified;
    }

    private static bool MergeSteamLastPlayed(MediaItem existing, ParsedMediaItemDto parsed)
    {
        if (existing is not VideoGame game || parsed.SteamLastPlayedAt is not { } lastPlayed ||
            game.SteamLastPlayedAt >= lastPlayed)
            return false;

        game.SteamLastPlayedAt = lastPlayed;
        return true;
    }

    private static bool IsMoreSpecificDate(DateTime candidate, DateTime current)
    {
        if (current.Year == candidate.Year && current.Month == 1 && current.Day == 1 && current.TimeOfDay == TimeSpan.Zero &&
            (candidate.Month != 1 || candidate.Day != 1 || candidate.TimeOfDay != TimeSpan.Zero))
        {
            return true;
        }

        if (current.Year == candidate.Year && current.Month == candidate.Month && current.Day == 1 && current.TimeOfDay == TimeSpan.Zero &&
            (candidate.Day != 1 || candidate.TimeOfDay != TimeSpan.Zero))
        {
            return true;
        }

        if (current.Date == candidate.Date && current.TimeOfDay == TimeSpan.Zero && candidate.TimeOfDay != TimeSpan.Zero)
        {
            return true;
        }

        return false;
    }

    private static int ResolveGameHours(ParsedMediaItemDto dto) =>
        dto.PlaytimeMinutes is { } minutes
            ? Math.Max(0, (int)Math.Round(minutes / 60.0))
            : Math.Max(0, dto.CurrentProgress ?? 0);

    private static MediaItem CreateItem(ParsedMediaItemDto dto)
    {
        MediaItem item = dto.Type switch
        {
            "book" => new Book { Title = dto.Title, Author = dto.Author ?? "", TotalPages = Math.Max(0, dto.TotalCount ?? 0), CurrentPage = dto.Status == MediaStatus.Completed ? Math.Max(0, dto.TotalCount ?? 0) : 0 },
            "manga" => new Manga { Title = dto.Title, Author = dto.Author, RomajiTitle = dto.RomajiTitle ?? MediaTitleHelper.ExtractLatinFromTitle(dto.Title), TotalChapters = dto.TotalCount is > 0 ? dto.TotalCount : null, CurrentChapter = Math.Max(0, dto.CurrentProgress ?? 0), CurrentVolume = Math.Max(0, dto.CurrentVolumes ?? 0), TotalVolumes = dto.TotalVolumes is > 0 ? dto.TotalVolumes : null },
            "game" => new VideoGame { Title = dto.Title, Platform = dto.Platform ?? "PC", Studio = dto.Studio, HoursPlayed = ResolveGameHours(dto) },
            "anime" => CreateAnime(dto),
            "movie" => new Movie { Title = dto.Title, Studio = dto.Studio, Director = dto.Director, RomajiTitle = dto.RomajiTitle ?? MediaTitleHelper.ExtractLatinFromTitle(dto.Title), DurationMinutes = dto.DurationMinutes ?? 0 },
            "tvshow" => new TvShow { Title = dto.Title, Studio = dto.Studio, RomajiTitle = dto.RomajiTitle ?? MediaTitleHelper.ExtractLatinFromTitle(dto.Title), EpisodeDurationMinutes = dto.DurationMinutes is > 0 ? dto.DurationMinutes : null },
            _ => throw new FormatException($"Unsupported media type: {dto.Type}")
        };
        item.SetStatus(dto.Status);
        item.Score = dto.Score is >= 1 and <= 10 ? dto.Score : null;
        item.CoverUrl = dto.CoverUrl;
        item.Description = dto.Description;
        item.Genres = GenreNormalizer.NormalizeToCommaString(dto.Genres) ?? item.Genres;
        var parsedReleaseDate = ParseDate(dto.ReleaseDate);
        item.SetReleaseDate(parsedReleaseDate, dto.ReleaseYear ?? ParseYear(dto.ReleaseDate));
        item.EndDate = ParseDate(dto.EndDate);
        item.ReleaseStatus = !string.IsNullOrWhiteSpace(dto.ReleaseStatus)
            ? dto.ReleaseStatus
            : ReleaseStatusRules.FromDates(item.ReleaseDate, item.EndDate);
        item.ExternalId = dto.ExternalId;
        item.ExternalSource = dto.ExternalSource;
        item.ImportSource = dto.ExternalSource;
        item.OriginalTitle = dto.OriginalTitle ?? (!string.IsNullOrWhiteSpace(dto.RomajiTitle) && item is Book ? dto.RomajiTitle : null);
        item.Notes = dto.Notes;
        item.ExternalRating = dto.Rating;
        item.ExternalRatingVotes = dto.RatingVotes;
        if (dto.Rating is > 0)
        {
            item.ExternalRatingsJson = SerializeExternalRating(dto.ExternalSource, dto.Rating.Value, dto.RatingVotes);
        }
        var altTitleCandidates = new List<string?> { dto.RomajiTitle, dto.OriginalTitle };
        if (dto.AlternativeTitles is { Count: > 0 })
        {
            altTitleCandidates.AddRange(dto.AlternativeTitles);
        }
        MediaMetadataApplier.UpdateAltTitles(item, [.. altTitleCandidates]);
        item.SyncStatus = SyncStatus.Ready;
        if (dto.CreatedAt is { } createdAt)
        {
            item.CreatedAt = createdAt;
        }
        if (dto.UpdatedAt is { } updatedAt)
        {
            item.LastActivityAt = updatedAt;
            item.UpdatedAt = updatedAt;
        }
        if (item is VideoGame game)
        {
            game.SteamLastPlayedAt = dto.SteamLastPlayedAt;
        }
        var startedAt = dto.StartedAt ?? dto.WatchedAt;
        if (startedAt is { } started)
        {
            item.StartedAt = started;
        }
        var completedAt = dto.CompletedAt ?? dto.WatchedAt;
        if (completedAt is { } completed)
        {
            item.FinishedAt = completed;
        }
        if (item is Manga manga && dto.Status == MediaStatus.Completed && manga.TotalChapters is > 0) manga.CurrentChapter = manga.TotalChapters.Value;
        return item;
    }

    private static TvShow CreateAnime(ParsedMediaItemDto dto)
    {
        var show = new TvShow
        {
            Title = dto.Title,
            IsAnime = true,
            Studio = dto.Studio,
            RomajiTitle = dto.RomajiTitle ?? MediaTitleHelper.ExtractLatinFromTitle(dto.Title),
            EpisodeDurationMinutes = dto.DurationMinutes is > 0 ? dto.DurationMinutes : null
        };
        var season = TvSeason.CreateFirst(Math.Max(0, dto.TotalCount ?? 0), null, dto.Status, show.Id);
        season.SetEpisode(Math.Max(0, dto.CurrentProgress ?? 0));
        if (dto.Status == MediaStatus.Completed) season.MarkCompleted();
        else season.ApplyProgress(dto.Status, Math.Max(0, dto.CurrentProgress ?? 0));
        season.Score = dto.Score;
        show.Seasons.Add(season);
        return show;
    }

    private static string SerializeExternalRating(string? source, double score, int? votes = null)
    {
        var src = string.IsNullOrWhiteSpace(source) ? "Unknown" : source;
        return votes.HasValue
            ? JsonSerializer.Serialize(new List<MediaRatingSerializer.MediaRatingRow> { new(src, score, votes.Value) }, AppJsonSerializerContext.Default.ListMediaRatingRow)
            : JsonSerializer.Serialize(new List<MediaRatingSerializer.MediaRatingRow> { new(src, score, null) }, AppJsonSerializerContext.Default.ListMediaRatingRow);
    }

    private static DateTime? ParseDate(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return null;
        return DateTime.TryParse(value, CultureInfo.InvariantCulture, DateTimeStyles.None, out var date) && value.Trim().Length >= 8
            ? date
            : null;
    }

    private static int? ParseYear(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return null;
        if (DateTime.TryParse(value, CultureInfo.InvariantCulture, DateTimeStyles.None, out var date) && value.Trim().Length >= 8)
            return date.Year;
        return SpanParserExtensions.ParseYearFromDateString(value.AsSpan().Trim());
    }
}
