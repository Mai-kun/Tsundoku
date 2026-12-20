using System.Globalization;
using System.Xml;
using System.Xml.Linq;
using MediaTracker.Server.Common.Utilities;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

public static class MalXmlParser
{
    public static IReadOnlyList<ParsedMediaItemDto> Parse(string xml, bool manga, CancellationToken ct = default)
    {
        ct.ThrowIfCancellationRequested();
        using var text = new StringReader(xml);
        using var reader = XmlReader.Create(text, new XmlReaderSettings { DtdProcessing = DtdProcessing.Prohibit });
        var document = XDocument.Load(reader, LoadOptions.None);
        var rows = document.Descendants().Where(element => element.Name.LocalName is "anime" or "manga");
        return rows.Select(element =>
        {
            ct.ThrowIfCancellationRequested();
            // Retain the legacy filename hint in the signature. Each XML entry declares its own type.
            var type = element.Name.LocalName;
            var isManga = type == "manga";
            string? Get(string name) => element.Elements().FirstOrDefault(child => child.Name.LocalName == name)?.Value;
            var rawStatus = (isManga ? Get("my_reading_status") : null) ?? Get("my_status");
            var status = rawStatus?.Trim().ToLowerInvariant() switch
            {
                "1" or "watching" or "reading" => MediaStatus.InProgress,
                "2" or "completed" => MediaStatus.Completed,
                "3" or "on-hold" or "on hold" or "on_hold" => MediaStatus.OnHold,
                "4" or "dropped" => MediaStatus.Dropped,
                _ => MediaStatus.Planned
            };
            var score = ParseInt(Get("my_score"));
            var progress = ParseInt(Get(isManga ? "my_read_chapters" : "my_watched_episodes"));
            var total = isManga
                ? ParseInt(Get("manga_chapters") ?? Get("series_chapters") ?? Get("chapters"))
                : ParseInt(Get("series_episodes") ?? Get("episodes"));
            var title = Get("series_title") ?? (isManga ? Get("manga_title") : null) ?? "";
            var extId = isManga ? Get("series_mangadb_id") ?? Get("manga_mangadb_id") : Get("series_animedb_id");
            var start = Get(isManga ? "manga_start_date" : "series_start") ?? Get("start_date");
            var rawSynonyms = Get("series_synonyms");
            var altTitles = !string.IsNullOrWhiteSpace(rawSynonyms)
                ? MediaTitleHelper.CollectAlternativeTitles(title, rawSynonyms.Split(';', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
                : null;
            return new ParsedMediaItemDto(title, type, status,
                score is > 0 ? score : null, progress, total, ReleaseYear: ParseYear(start),
                ExternalId: extId, ExternalSource: "mal",
                CurrentVolumes: isManga ? ParseInt(Get("my_read_volumes")) : null,
                TotalVolumes: isManga ? ParseInt(Get("manga_volumes") ?? Get("series_volumes") ?? Get("volumes")) : null,
                SourceProvider: "mal",
                SourceSiteName: "MyAnimeList",
                SourceListName: MangalibParser.DefaultListNameForStatus(status, type),
                AlternativeTitles: altTitles,
                MalId: extId);
        }).Where(item => !string.IsNullOrWhiteSpace(item.Title)).ToArray();
    }

    private static int? ParseInt(string? value) => int.TryParse(value, NumberStyles.Integer, CultureInfo.InvariantCulture, out var result) ? result : null;
    private static int? ParseYear(string? value) => DateTime.TryParse(value, CultureInfo.InvariantCulture, out var date) ? date.Year : SpanParserExtensions.ParseYearFromDateString(value.AsSpan().Trim());
}
