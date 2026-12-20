using System.Globalization;
using System.Text.Json;
using MediaTracker.Server.Common.Utilities;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

public static class MalJsonParser
{
    public static IReadOnlyList<ParsedMediaItemDto> Parse(string json, bool mangaFile, CancellationToken ct = default)
    {
        using var document = JsonDocument.Parse(json);
        var root = document.RootElement;
        if (root.ValueKind == JsonValueKind.Object && root.TryGetProperty("data", out var data)) root = data;
        if (root.ValueKind != JsonValueKind.Array) throw new FormatException("MAL JSON must contain a data array.");
        return root.EnumerateArray().Select(entry =>
        {
            ct.ThrowIfCancellationRequested();
            if (entry.ValueKind != JsonValueKind.Object) throw new FormatException("MAL entries must be objects.");
            var node = entry.TryGetProperty("node", out var nested) ? nested : entry;
            if (node.ValueKind != JsonValueKind.Object) throw new FormatException("Invalid MAL node.");
            var list = entry.TryGetProperty("list_status", out var listStatus) ? listStatus : entry;
            static string? Get(JsonElement value, string key) =>
                value.ValueKind == JsonValueKind.Object && value.TryGetProperty(key, out var field) && field.ValueKind != JsonValueKind.Null
                    ? field.ToString()
                    : null;
            static int? Number(JsonElement value, string key) =>
                int.TryParse(Get(value, key), NumberStyles.Integer, CultureInfo.InvariantCulture, out var number) ? number : null;

            var isPublicLoadFormat = entry.TryGetProperty("anime_title", out _) || entry.TryGetProperty("manga_title", out _);
            var isManga = mangaFile
                || node.TryGetProperty("num_chapters", out _)
                || node.TryGetProperty("num_volumes", out _)
                || entry.TryGetProperty("manga_title", out _)
                || entry.TryGetProperty("manga_id", out _);
            var type = isManga ? "manga" : "anime";

            MediaStatus status;
            if (isPublicLoadFormat && Number(entry, "status") is { } statusNum)
            {
                status = statusNum switch
                {
                    1 => MediaStatus.InProgress,
                    2 => MediaStatus.Completed,
                    3 => MediaStatus.OnHold,
                    4 => MediaStatus.Dropped,
                    _ => MediaStatus.Planned
                };
            }
            else
            {
                var statusText = (Get(list, "status") ?? "").ToLowerInvariant().Replace(' ', '_');
                status = statusText switch
                {
                    "watching" or "reading" => MediaStatus.InProgress,
                    "completed" => MediaStatus.Completed,
                    "on_hold" => MediaStatus.OnHold,
                    "dropped" => MediaStatus.Dropped,
                    _ => MediaStatus.Planned
                };
            }

            var title = isPublicLoadFormat
                ? (Get(entry, isManga ? "manga_title" : "anime_title") ?? Get(entry, isManga ? "manga_title_eng" : "anime_title_eng") ?? "")
                : (Get(node, "title") ?? Get(node, "title_english") ?? "");
            var engTitle = isPublicLoadFormat
                ? Get(entry, isManga ? "manga_title_eng" : "anime_title_eng")
                : Get(node, "title_english");
            var altCandidates = new List<string?> { engTitle };
            if (node.ValueKind == JsonValueKind.Object && node.TryGetProperty("alternative_titles", out var altObj) && altObj.ValueKind == JsonValueKind.Object)
            {
                altCandidates.Add(Get(altObj, "en"));
                altCandidates.Add(Get(altObj, "ja"));
                if (altObj.TryGetProperty("synonyms", out var synArr) && synArr.ValueKind == JsonValueKind.Array)
                {
                    foreach (var s in synArr.EnumerateArray())
                    {
                        if (s.ValueKind == JsonValueKind.String) altCandidates.Add(s.GetString());
                    }
                }
            }
            var alternativeTitles = MediaTitleHelper.CollectAlternativeTitles(title, [.. altCandidates]);
            var progress = isPublicLoadFormat
                ? Number(entry, isManga ? "num_read_chapters" : "num_watched_episodes")
                : Number(list, isManga ? "num_chapters_read" : "num_episodes_watched");
            var total = isPublicLoadFormat
                ? Number(entry, isManga ? "manga_num_chapters" : "anime_num_episodes")
                : Number(node, isManga ? "num_chapters" : "num_episodes");
            var extId = isPublicLoadFormat
                ? Get(entry, isManga ? "manga_id" : "anime_id")
                : Get(node, "id");
            var cover = isPublicLoadFormat
                ? Get(entry, isManga ? "manga_image_path" : "anime_image_path")
                : null;
            var year = ParseYear(Get(node, isPublicLoadFormat ? (isManga ? "manga_start_date_string" : "anime_start_date_string") : "start_date"));

            return new ParsedMediaItemDto(
                title,
                type,
                status,
                Number(list, "score") is > 0 and var score ? score : null,
                progress,
                total,
                ReleaseYear: year,
                ExternalId: extId,
                ExternalSource: "mal",
                CoverUrl: cover,
                RomajiTitle: engTitle,
                CurrentVolumes: isManga ? Number(list, isPublicLoadFormat ? "num_read_volumes" : "num_volumes_read") : null,
                TotalVolumes: isManga ? Number(node, isPublicLoadFormat ? "manga_num_volumes" : "num_volumes") : null,
                SourceProvider: "mal",
                SourceSiteName: "MyAnimeList",
                SourceListName: MangalibParser.DefaultListNameForStatus(status, type),
                AlternativeTitles: alternativeTitles,
                MalId: extId);
        }).Where(item => !string.IsNullOrWhiteSpace(item.Title)).ToArray();
    }

    private static int? ParseYear(string? value) => DateTime.TryParse(value, CultureInfo.InvariantCulture, out var date)
        ? date.Year
        : SpanParserExtensions.ParseYearFromDateString(value.AsSpan().Trim());
}
