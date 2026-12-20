using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;
using MediaTracker.Server.Common.Utilities;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

public static class ShikimoriImportParser
{
    public static IReadOnlyList<ParsedMediaItemDto> Parse(string json, CancellationToken ct = default)
    {
        using var doc = JsonDocument.Parse(json);
        var root = doc.RootElement;
        if (root.ValueKind == JsonValueKind.Object && root.TryGetProperty("data", out var data)) root = data;
        if (root.ValueKind != JsonValueKind.Array) throw new FormatException("Shikimori JSON must contain an array of list entries.");

        return root.EnumerateArray()
            .Select(entry =>
            {
                ct.ThrowIfCancellationRequested();
                if (entry.ValueKind != JsonValueKind.Object)
                    throw new FormatException("Shikimori entries must be objects.");
                return MapEntry(entry);
            })
            .Where(item => !string.IsNullOrWhiteSpace(item.Title))
            .ToArray();
    }

    /// <summary>
    /// Keeps a single clean Latin title out of the raw value: some legacy payloads carry a
    /// slash-joined synonyms blob ("a / b / c") in the name field, and only the first Latin
    /// entry belongs in RomajiTitle.
    /// </summary>
    private static string? FirstLatinTitle(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return raw;

        var candidates = raw.Split('/', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        if (candidates.Length <= 1) return raw.Trim();

        foreach (var candidate in candidates)
        {
            if (candidate.Length == 0 || !IsMostlyLatin(candidate)) continue;
            return candidate;
        }

        return candidates[0];
    }

    private static bool IsMostlyLatin(string value)
    {
        var hasLetter = false;
        foreach (var c in value)
        {
            if (!char.IsLetter(c)) continue;
            hasLetter = true;
            if (c > (char)0x024F) return false;
        }

        return hasLetter;
    }

    private static ParsedMediaItemDto MapEntry(JsonElement entry)
    {
        var target = entry.TryGetProperty("anime", out var a) ? a : entry.TryGetProperty("manga", out var m) ? m : entry;
        if (target.ValueKind != JsonValueKind.Object) throw new FormatException("Invalid Shikimori target.");
        var export = entry.TryGetProperty("target_title", out _) || entry.TryGetProperty("target_title_ru", out _);
        var isManga = entry.TryGetProperty("manga", out _)
            || string.Equals(String(entry, "target_type"), "Manga", StringComparison.OrdinalIgnoreCase)
            || String(target, "kind") is "manga" or "manhwa" or "manhua" or "one_shot" or "doujin";
        var statusText = (String(entry, "status") ?? "").ToLowerInvariant();
        var status = statusText switch
        {
            "watching" or "reading" => MediaStatus.InProgress,
            "completed" => MediaStatus.Completed,
            "on_hold" => MediaStatus.OnHold,
            "dropped" => MediaStatus.Dropped,
            _ => MediaStatus.Planned
        };

        var rusName = String(target, "russian") ?? String(entry, "target_title_ru");
        var romajiName = FirstLatinTitle(String(target, "name") ?? String(entry, "target_title"));
        var title = !string.IsNullOrWhiteSpace(rusName) ? rusName : romajiName ?? "";
        var origName = String(target, "japanese") ?? romajiName;

        var cover = ExtractCover(target);
        var genres = ExtractGenres(target);
        var releaseDate = String(target, "aired_on");
        var endDate = String(target, "released_on");
        var releaseStatus = export ? null : MapReleaseStatus(String(target, "status"));
        var rating = !export && double.TryParse(String(target, "score"), NumberStyles.Float, CultureInfo.InvariantCulture, out var sc) && sc > 0
            ? Math.Round(sc, 1)
            : (double?)null;

        var progress = Number(entry, isManga ? "chapters" : "episodes");
        var total = export ? null : Number(target, isManga ? "chapters" : "episodes");
        var currentVolumes = isManga ? Number(entry, "volumes") : null;
        var totalVolumes = isManga && !export ? Number(target, "volumes") : null;
        var userScore = Number(entry, "score") is > 0 and var s ? Math.Clamp(s, 1, 10) : (int?)null;
        var description = CleanDescription(String(target, "description") ?? String(target, "description_html"));

        var type = isManga ? "manga" : "anime";
        var externalId = export ? String(entry, "target_id") : String(target, "id");
        var rawUrl = String(target, "url");
        var externalUrl = !string.IsNullOrWhiteSpace(rawUrl)
            ? (rawUrl.StartsWith('/') ? $"https://shikimori.one{rawUrl}" : rawUrl)
            : (!string.IsNullOrWhiteSpace(externalId) ? $"https://shikimori.one/{(isManga ? "mangas" : "animes")}/{externalId}" : null);
        var altList = new List<string?> { rusName, romajiName, origName, String(target, "name") };
        AddStringArray(target, "english", altList);
        AddStringArray(target, "synonyms", altList);
        var alternativeTitles = MediaTitleHelper.CollectAlternativeTitles(title, [.. altList]);

        return new ParsedMediaItemDto(
            Title: title,
            Type: type,
            Status: status,
            Score: userScore,
            CurrentProgress: progress,
            TotalCount: total,
            ReleaseYear: ParseYear(releaseDate),
            ExternalId: externalId,
            ExternalSource: "shikimori",
            CoverUrl: cover,
            Description: description,
            Genres: genres,
            ReleaseDate: releaseDate,
            EndDate: endDate,
            ReleaseStatus: releaseStatus,
            RomajiTitle: romajiName,
            OriginalTitle: origName,
            Rating: rating,
            CurrentVolumes: currentVolumes,
            TotalVolumes: totalVolumes,
            SourceProvider: "shikimori",
            SourceSiteName: "Shikimori",
            SourceListName: MangalibParser.DefaultListNameForStatus(status, type),
            AlternativeTitles: alternativeTitles,
            MalId: externalId,
            ExternalUrl: externalUrl);
    }

    private static string? ExtractCover(JsonElement target)
    {
        if (target.TryGetProperty("image", out var image))
        {
            string? url = null;
            if (image.ValueKind == JsonValueKind.Object)
            {
                url = String(image, "original") ?? String(image, "preview");
            }
            else if (image.ValueKind == JsonValueKind.String)
            {
                url = image.GetString();
            }

            if (!string.IsNullOrWhiteSpace(url))
            {
                if (url.StartsWith('/')) return $"https://shikimori.io{url}";
                return url;
            }
        }
        return null;
    }

    private static string? ExtractGenres(JsonElement target)
    {
        if (target.TryGetProperty("genres", out var g) && g.ValueKind == JsonValueKind.Array)
        {
            var list = g.EnumerateArray()
                .Select(item =>
                {
                    if (item.ValueKind == JsonValueKind.Object)
                        return String(item, "russian") ?? String(item, "name");
                    if (item.ValueKind == JsonValueKind.String)
                        return item.GetString();
                    return null;
                })
                .Where(s => !string.IsNullOrWhiteSpace(s));
            var joined = string.Join(", ", list);
            return string.IsNullOrWhiteSpace(joined) ? null : joined;
        }
        return null;
    }

    private static string? CleanDescription(string? desc)
    {
        if (string.IsNullOrWhiteSpace(desc)) return null;
        var text = Regex.Replace(desc, @"<br\s*/?>", "\n", RegexOptions.IgnoreCase);
        text = Regex.Replace(text, @"<.*?>", string.Empty);
        text = global::System.Net.WebUtility.HtmlDecode(text).Trim();
        return string.IsNullOrWhiteSpace(text) ? null : text;
    }

    private static string? MapReleaseStatus(string? status) => (status ?? "").ToLowerInvariant() switch
    {
        "released" => "FINISHED",
        "ongoing" => "RELEASING",
        "anons" => "NOT_YET_RELEASED",
        _ => string.IsNullOrWhiteSpace(status) ? null : status
    };

    private static int? ParseYear(string? value) => DateTime.TryParse(value, CultureInfo.InvariantCulture, DateTimeStyles.None, out var date)
        ? date.Year
        : SpanParserExtensions.ParseYearFromDateString(value.AsSpan().Trim());

    private static string? String(JsonElement el, string key) =>
        el.ValueKind == JsonValueKind.Object && el.TryGetProperty(key, out var v) ? v.ToString() : null;

    private static int? Number(JsonElement el, string key) =>
        int.TryParse(String(el, key), CultureInfo.InvariantCulture, out var n) ? n : null;

    private static void AddStringArray(JsonElement el, string key, List<string?> target)
    {
        if (el.ValueKind != JsonValueKind.Object || !el.TryGetProperty(key, out var arr) || arr.ValueKind != JsonValueKind.Array)
            return;
        foreach (var item in arr.EnumerateArray())
        {
            if (item.ValueKind == JsonValueKind.String)
            {
                var s = item.GetString()?.Trim();
                if (!string.IsNullOrWhiteSpace(s)) target.Add(s);
            }
        }
    }
}
