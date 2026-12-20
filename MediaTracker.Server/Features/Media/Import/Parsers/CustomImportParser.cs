using System.Globalization;
using MediaTracker.Server.Common.Utilities;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

/// <summary>
/// Universal import for user-made JSON/CSV files. Column names and values are matched
/// case-insensitively with Russian aliases, so the template is a suggestion rather than a contract.
/// Rows without a title or a resolvable type are skipped instead of failing the whole import.
/// </summary>
public static class CustomImportParser
{
    public static IReadOnlyList<ParsedMediaItemDto> Parse(string content, CancellationToken ct = default) =>
        ParseFile(content, ct).Items;

    internal static ParsedImportFile ParseFile(string content, CancellationToken ct)
    {
        const int rejectionLimit = 50;
        ct.ThrowIfCancellationRequested();
        var trimmed = content.TrimStart().TrimStart('\uFEFF').TrimStart();
        var json = trimmed.StartsWith('[') || trimmed.StartsWith('{');
        IEnumerable<Dictionary<string, string>?> rows = json
            ? CsvHelperMini.ReadJsonRecords(trimmed, ct)
            : CsvHelperMini.ReadRecords(CsvHelperMini.Parse(content, keepEmptyRecords: true, ct), ct);
        var items = new List<ParsedMediaItemDto>();
        var errors = new List<ImportRejectedRowDto>();
        var count = 0;
        foreach (var row in rows)
        {
            ct.ThrowIfCancellationRequested();
            count++;
            var title = row is null ? "" : Get(row, "title", "name", "название");
            var type = row is null ? null : Type(Get(row, "type", "тип"));
            if (row is not null && !string.IsNullOrWhiteSpace(title) && type is not null)
            {
                items.Add(Map(row, title, type));
                continue;
            }

            if (errors.Count >= rejectionLimit) continue;
            var reason = row is null ? "invalidRecord"
                : string.IsNullOrWhiteSpace(title) ? "missingTitle" : "unknownType";
            errors.Add(new ImportRejectedRowDto(json ? count - 1 : count, reason));
        }
        return new ParsedImportFile(items,
            new ImportFileReportDto(json ? "json" : "csv", count, items.Count, count - items.Count, errors));
    }

    private static ParsedMediaItemDto Map(Dictionary<string, string> row, string title, string type)
    {
        var author = NullIfEmpty(Get(row, "author", "автор", "artist", "creator"));
        var studio = NullIfEmpty(Get(row, "studio", "студия", "developer", "разработчик", "publisher"));
        var director = NullIfEmpty(Get(row, "director", "режиссёр", "режиссер"));
        var effectiveAuthor = author ?? director ?? studio;

        var cover = NullIfEmpty(Get(row, "coverurl", "cover_url", "cover", "image", "poster", "обложка"));
        var desc = NullIfEmpty(Get(row, "description", "summary", "desc", "синопсис", "описание"));
        var genres = NullIfEmpty(Get(row, "genres", "genre", "жанры", "жанр"));
        var notes = NullIfEmpty(Get(row, "notes", "note", "заметки", "заметка"));
        var releaseDate = NullIfEmpty(Get(row, "releasedate", "release_date", "дата_выхода", "датавыхода"));
        var endDate = NullIfEmpty(Get(row, "enddate", "end_date", "дата_окончания", "датаокончания"));
        var releaseStatus = NullIfEmpty(Get(row, "releasestatus", "release_status", "статус_релиза", "статусрелиза"));
        var romaji = NullIfEmpty(Get(row, "romaji", "romaji_title", "romajititle", "english_title", "eng_name"));
        var originalTitle = NullIfEmpty(Get(row, "originaltitle", "original_title", "native_title", "нативное"));
        var externalId = NullIfEmpty(Get(row, "externalid", "external_id", "id_источника"));
        var externalSource = NullIfEmpty(Get(row, "externalsource", "external_source", "источник"));
        var externalUrl = NullIfEmpty(Get(row, "externalurl", "external_url", "url", "ссылка"));
        var altRaw = NullIfEmpty(Get(row, "alternativetitles", "alternative_titles", "alttitles", "alt_titles", "synonyms", "альтернативные_названия"));
        var altList = new List<string?> { romaji, originalTitle };
        if (altRaw is not null)
        {
            if (altRaw.StartsWith('['))
            {
                try
                {
                    var parsedAlts = global::System.Text.Json.JsonSerializer.Deserialize(altRaw, Common.Json.AppJsonSerializerContext.Default.ListString);
                    if (parsedAlts is not null) altList.AddRange(parsedAlts);
                }
                catch
                {
                    altList.AddRange(altRaw.Split([';', '|'], StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries));
                }
            }
            else
            {
                altList.AddRange(altRaw.Split([';', '|'], StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries));
            }
        }
        var alternativeTitles = MediaTitleHelper.CollectAlternativeTitles(title, [.. altList]);

        var rating = Double(row, "rating", "external_rating", "externalrating", "рейтинг");
        var score = Number(row, "score", "оценка");
        if (score is null && rating is { } r and >= 1 and <= 10)
        {
            score = (int)Math.Round(r);
        }

        var year = Number(row, "releaseyear", "year", "год") ?? ParseYear(releaseDate);

        var status = Status(Get(row, "status", "статус"));
        var folderName = NullIfEmpty(Get(row, "folder", "foldername", "folder_name", "list", "список", "папка"));

        return new ParsedMediaItemDto(
            Title: title,
            Type: type,
            Status: status,
            Score: score is > 0 ? Math.Clamp(score.Value, 1, 10) : null,
            CurrentProgress: Number(row, "progress", "прогресс"),
            TotalCount: Number(row, "totalcount", "total_count", "всего"),
            Author: effectiveAuthor,
            ReleaseYear: year,
            CoverUrl: cover,
            Description: desc,
            Genres: genres,
            ReleaseDate: releaseDate,
            EndDate: endDate,
            ReleaseStatus: releaseStatus,
            RomajiTitle: romaji,
            OriginalTitle: originalTitle,
            ExternalId: externalId,
            ExternalSource: externalSource,
            Notes: notes,
            Rating: rating,
            Studio: studio,
            Director: director,
            FolderName: folderName,
            SourceProvider: "custom",
            SourceSiteName: externalSource ?? "Custom",
            SourceListName: folderName ?? MangalibParser.DefaultListNameForStatus(status, type),
            AlternativeTitles: alternativeTitles,
            ExternalUrl: externalUrl);
    }

    private static string? Type(string value) => value.Trim().ToLowerInvariant() switch
    {
        "game" or "games" or "игра" or "игры" => "game",
        "movie" or "film" or "фильм" or "фильмы" => "movie",
        "tvshow" or "tv" or "show" or "сериал" or "сериалы" => "tvshow",
        "anime" or "аниме" => "anime",
        "manga" or "манга" => "manga",
        "book" or "books" or "книга" or "книги" => "book",
        _ => null
    };

    private static MediaStatus Status(string value)
    {
        var normalized = value.Trim().ToLowerInvariant().Replace(' ', '_').Replace('-', '_');
        if (int.TryParse(normalized, NumberStyles.Integer, CultureInfo.InvariantCulture, out var code) && code is >= 0 and <= 4)
            return (MediaStatus)code;
        return normalized switch
        {
            "completed" or "прочитано" or "завершено" or "просмотрено" => MediaStatus.Completed,
            "in_progress" or "inprogress" or "watching" or "reading" or "в_процессе" or "смотрю" or "читаю" => MediaStatus.InProgress,
            "on_hold" or "onhold" or "отложено" => MediaStatus.OnHold,
            "dropped" or "брошено" or "дропнуто" => MediaStatus.Dropped,
            _ => MediaStatus.Planned
        };
    }

    private static string Get(Dictionary<string, string> row, params string[] keys) =>
        keys.Select(key => row.GetValueOrDefault(key, "")).FirstOrDefault(value => !string.IsNullOrWhiteSpace(value)) ?? "";

    private static int? Number(Dictionary<string, string> row, params string[] keys) =>
        int.TryParse(Get(row, keys), NumberStyles.Integer, CultureInfo.InvariantCulture, out var n) ? n : null;

    private static double? Double(Dictionary<string, string> row, params string[] keys) =>
        double.TryParse(Get(row, keys), NumberStyles.Float, CultureInfo.InvariantCulture, out var n) ? n : null;

    private static string? NullIfEmpty(string value) => string.IsNullOrWhiteSpace(value) ? null : value.Trim();

    private static int? ParseYear(string? value) => DateTime.TryParse(value, CultureInfo.InvariantCulture, DateTimeStyles.None, out var date)
        ? date.Year
        : SpanParserExtensions.ParseYearFromDateString(value.AsSpan().Trim());
}
