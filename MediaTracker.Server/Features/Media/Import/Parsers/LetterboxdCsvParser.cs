using System.Globalization;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

public static class LetterboxdCsvParser
{
    internal static IReadOnlyList<ParsedMediaItemDto> ParseFile(string csv, string fileName, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        // The watched and watchlist exports can have identical headers.
        if (Path.GetFileName(fileName.Replace('\\', '/')).Contains("watchlist", StringComparison.OrdinalIgnoreCase))
            throw new FormatException("Letterboxd watchlists cannot be imported as watched films.");
        return Parse(csv, ct);
    }

    public static IReadOnlyList<ParsedMediaItemDto> Parse(string csv, CancellationToken ct = default)
    {
        var rows = CsvHelperMini.ReadRecords(CsvHelperMini.Parse(csv, ct), ct);
        if (rows.Count == 0) return [];
        var first = rows[0];
        // Older diary exports can lack the URI column. A title alone also matches book exports.
        var diary = first.ContainsKey("Rating") && first.ContainsKey("Watched Date");
        if ((!first.ContainsKey("Name") && !first.ContainsKey("Title"))
            || !first.ContainsKey("Year") || (!first.ContainsKey("Letterboxd URI") && !diary))
            throw new FormatException("Expected a Letterboxd diary, watched or ratings CSV.");
        var items = new List<ParsedMediaItemDto>();
        foreach (var row in rows)
        {
            ct.ThrowIfCancellationRequested();
            var name = Get(row, "Name", "Title");
            if (!string.IsNullOrWhiteSpace(name)) items.Add(Map(row, name));
        }
        return items;
    }

    private static ParsedMediaItemDto Map(Dictionary<string, string> row, string name)
    {
        int? year = int.TryParse(Get(row, "Year"), out var y) ? y : null;
        int? score = double.TryParse(Get(row, "Rating"), NumberStyles.Number, CultureInfo.InvariantCulture, out var rating)
            ? (int?)Math.Clamp((int)Math.Round(rating * 2, MidpointRounding.AwayFromZero), 1, 10) : null;
        DateTime? watched = DateTime.TryParse(Get(row, "Watched Date"), CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var date) ? date : null;
        var uri = Get(row, "Letterboxd URI");
        return new ParsedMediaItemDto(name, "movie", MediaStatus.Completed, score, ReleaseYear: year, WatchedAt: watched, ExternalId: uri, ExternalSource: "letterboxd",
            SourceProvider: "letterboxd", SourceSiteName: "Letterboxd", SourceListName: "Просмотрено", ExternalUrl: string.IsNullOrWhiteSpace(uri) ? null : uri);
    }

    private static string Get(Dictionary<string, string> row, params string[] keys) => keys.Select(key => row.GetValueOrDefault(key, "")).FirstOrDefault(value => !string.IsNullOrWhiteSpace(value)) ?? "";
}
