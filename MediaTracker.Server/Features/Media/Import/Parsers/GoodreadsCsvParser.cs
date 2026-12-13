using System.Globalization;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

public static class GoodreadsCsvParser
{
    public static IReadOnlyList<ParsedMediaItemDto> Parse(string csv, CancellationToken ct = default) => CsvHelperMini.ReadRecords(csv, ct).Select(row =>
    {
        var rawShelf = Get(row, "Exclusive Shelf").Trim();
        var shelf = rawShelf.ToLowerInvariant();
        var status = shelf switch { "read" => MediaStatus.Completed, "currently-reading" => MediaStatus.InProgress, _ => MediaStatus.Planned };
        var listName = shelf switch
        {
            "read" => "Прочитано",
            "currently-reading" => "Читаю",
            "to-read" or "" => "В планах",
            _ => rawShelf
        };
        var rating = int.TryParse(Get(row, "My Rating"), out var stars) && stars is >= 1 and <= 5 ? stars * 2 : (int?)null;
        return new ParsedMediaItemDto(Get(row, "Title"), "book", status, rating,
            TotalCount: Number(row, "Number of Pages"), Author: Get(row, "Author"), ExternalId: Get(row, "Book Id"), ExternalSource: "goodreads",
            SourceProvider: "goodreads", SourceSiteName: "Goodreads", SourceListName: listName);
    }).Where(item => !string.IsNullOrWhiteSpace(item.Title)).ToArray();

    private static string Get(Dictionary<string, string> row, string key) => row.GetValueOrDefault(key, "");
    private static int? Number(Dictionary<string, string> row, string key) => int.TryParse(Get(row, key), NumberStyles.Integer, CultureInfo.InvariantCulture, out var n) ? n : null;
}
