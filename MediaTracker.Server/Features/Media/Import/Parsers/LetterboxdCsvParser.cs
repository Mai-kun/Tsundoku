using System.Globalization;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

public static class LetterboxdCsvParser
{
    public static IReadOnlyList<ParsedMediaItemDto> Parse(string csv, CancellationToken ct = default) => CsvHelperMini.ReadRecords(csv, ct).Select(row =>
    {
        var name = Get(row, "Name", "Title");
        int? year = int.TryParse(Get(row, "Year"), out var y) ? y : null;
        int? score = double.TryParse(Get(row, "Rating"), NumberStyles.Number, CultureInfo.InvariantCulture, out var rating)
            ? (int?)Math.Clamp((int)Math.Round(rating * 2, MidpointRounding.AwayFromZero), 1, 10) : null;
        DateTime? watched = DateTime.TryParse(Get(row, "Watched Date"), CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var date) ? date : null;
        var uri = Get(row, "Letterboxd URI");
        return new ParsedMediaItemDto(name, "movie", MediaStatus.Completed, score, ReleaseYear: year, WatchedAt: watched, ExternalId: uri, ExternalSource: "letterboxd",
            SourceProvider: "letterboxd", SourceSiteName: "Letterboxd", SourceListName: "Просмотрено", ExternalUrl: string.IsNullOrWhiteSpace(uri) ? null : uri);
    }).Where(item => !string.IsNullOrWhiteSpace(item.Title)).ToArray();

    private static string Get(Dictionary<string, string> row, params string[] keys) => keys.Select(key => row.GetValueOrDefault(key, "")).FirstOrDefault(value => !string.IsNullOrWhiteSpace(value)) ?? "";
}
