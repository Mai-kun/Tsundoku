using MediaTracker.Server.Features.Media.Import;
using Xunit;

namespace MediaTracker.Tests;

public sealed class ImportProviderFormatTests
{
    private static IReadOnlyList<ParsedMediaItemDto> Parse(string provider, string filename, string content) =>
        ImportInput.ParseFileContent(provider, content, filename, null, false, default).Items;

    [Theory]
    [InlineData("watchlist.csv", "Date,Name,Year,Letterboxd URI")]
    [InlineData("WatchList (1).CSV", "Date,Name,Year,Letterboxd URI")]
    [InlineData("books.csv", "Book Id,Title,Author,My Rating,Exclusive Shelf")]
    [InlineData("unknown.csv", "Name,Year,Rating")]
    public void LetterboxdRejectsWatchlistsAndUnrelatedExports(string filename, string headers)
    {
        Assert.Throws<FormatException>(() => Parse("letterboxd", filename, headers + "\n1,Title,2025,5"));
    }

    [Theory]
    [InlineData("watched.csv", "Date,Name,Year,Letterboxd URI\n2025-02-01,Film,2024,https://boxd.it/42", null)]
    [InlineData("ratings.csv", "Name,Year,Letterboxd URI,Rating\nFilm,2024,https://boxd.it/42,4", 8)]
    [InlineData("legacy.csv", "Title,Year,Rating,Watched Date\nFilm,2024,4.5,2025-02-01", 9)]
    public void LetterboxdKeepsSupportedExportsAndLegacyDiaries(string filename, string csv, int? score)
    {
        var item = Assert.Single(Parse("letterboxd", filename, csv));
        Assert.Equal("Film", item.Title);
        Assert.Equal(score, item.Score);
        Assert.Equal(MediaTracker.Server.Domain.Entities.MediaStatus.Completed, item.Status);
    }

    [Theory]
    [InlineData("mal", "manga.xml")]
    [InlineData("shikimori", "anime.xml")]
    public void MixedXmlUsesEachElementTypeEvenWhenFilenameConflicts(string provider, string filename)
    {
        var items = Parse(provider, filename, """
            <myanimelist>
              <anime><series_title>Series</series_title><series_animedb_id>42</series_animedb_id>
                <series_episodes>12</series_episodes><my_watched_episodes>5</my_watched_episodes></anime>
              <manga><manga_title>Comic</manga_title><manga_mangadb_id>7</manga_mangadb_id>
                <manga_chapters>33</manga_chapters><my_read_chapters>11</my_read_chapters></manga>
            </myanimelist>
            """);
        Assert.Equal(2, items.Count);
        Assert.Equal("anime", items[0].Type);
        Assert.Equal("42", items[0].ExternalId);
        Assert.Equal(12, items[0].TotalCount);
        Assert.Equal(5, items[0].CurrentProgress);
        Assert.Equal("manga", items[1].Type);
        Assert.Equal("7", items[1].ExternalId);
        Assert.Equal(33, items[1].TotalCount);
        Assert.Equal(11, items[1].CurrentProgress);
    }

    [Theory]
    [InlineData("manga.json", "manga")]
    [InlineData("anime.json", "anime")]
    public void MalJsonFilenameIsOnlyAFallbackForAmbiguousEntries(string filename, string fallback)
    {
        var items = Parse("mal", filename, """
            {"data":[
              {"anime_title":"Public","anime_id":1,"num_watched_episodes":4,"anime_num_episodes":10},
              {"manga_title":"Comic","manga_id":2,"num_read_chapters":6,"manga_num_chapters":20},
              {"node":{"id":3,"title":"Watching"},"list_status":{"num_episodes_watched":7}},
              {"node":{"id":4,"title":"Reading"},"list_status":{"num_chapters_read":8,"num_volumes_read":2}},
              {"node":{"id":5,"title":"Unknown"}}
            ]}
            """);
        Assert.Equal(5, items.Count);
        Assert.Equal("anime", items[0].Type);
        Assert.Equal("1", items[0].ExternalId);
        Assert.Equal(4, items[0].CurrentProgress);
        Assert.Equal("manga", items[1].Type);
        Assert.Equal(6, items[1].CurrentProgress);
        Assert.Equal("anime", items[2].Type);
        Assert.Equal(7, items[2].CurrentProgress);
        Assert.Equal("manga", items[3].Type);
        Assert.Equal(8, items[3].CurrentProgress);
        Assert.Equal(2, items[3].CurrentVolumes);
        Assert.Equal(fallback, items[4].Type);
    }
}
