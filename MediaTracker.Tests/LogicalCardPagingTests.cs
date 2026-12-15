using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class LogicalCardPagingTests
{
    private static DateTime Day(int n) => DateTime.UnixEpoch.AddDays(n);

    private static async Task SeedAsync(AppDbContext db)
    {
        var group = new Franchise
        {
            Id = Guid.NewGuid(),
            Name = "Saga",
            CustomTitle = "  Beta  ",
            MediaType = "anime",
            Description = new string('b', 500),
            IsUserConfirmed = true,
        };
        var proposed = new Franchise { Id = Guid.NewGuid(), Name = "Proposal" };
        await db.CreateFranchiseAsync(group);
        await db.CreateFranchiseAsync(proposed);
        await db.SeedMediaAsync(
            new Book
            {
                Title = "Novel",
                Author = "Author",
                Format = "comics",
                FranchiseId = group.Id,
                OriginalTitle = "Книга",
                Score = 5,
                ReleaseYear = 2023,
                TotalPages = 12,
                Status = MediaStatus.Completed,
                CreatedAt = Day(1),
                UpdatedAt = Day(20),
                FinishedAt = Day(4),
                CoverUrl = "/covers/b.png",
            },
            new TvShow
            {
                Title = "Volume",
                FranchiseId = group.Id,
                CreatedAt = Day(5),
                UpdatedAt = Day(3),
                IsAnime = true,
                Score = 8,
                ReleaseYear = 2021,
                LastActivityAt = Day(18),
                Status = MediaStatus.Planned,
                LinkedSourcesJson = """[{"source":"MANGALIB","externalId":"42"}]""",
                AltTitles = """["Поиск"]""",
                Seasons = [new TvSeason { Title = "First", SeasonNumber = 1, CurrentEpisode = 1, TotalEpisodes = 8 }],
            },
            new Movie
            {
                Title = "Hidden",
                FranchiseId = group.Id,
                CreatedAt = Day(0),
                Status = MediaStatus.OnHold,
                SyncStatus = SyncStatus.NeedsReview,
                PendingMatchesJson = "{}",
            },
            new Book
            {
                Title = "Alpha",
                Author = "Author",
                FranchiseId = proposed.Id,
                OriginalTitle = "Поиск",
                AltTitles = """["Мир"]""",
                CurrentPage = 30,
                CurrentChapter = 6,
                ReleaseYear = 2022,
                CreatedAt = Day(3),
                UpdatedAt = Day(15),
                LastActivityAt = Day(2),
            },
            new VideoGame
            {
                Title = "Delta",
                Platform = "PC",
                Score = 7,
                HoursPlayed = 27,
                CreatedAt = Day(2),
                UpdatedAt = Day(5),
                SteamLastPlayedAt = Day(3),
                ReleaseYear = 0,
            },
            new TvShow
            {
                Title = "Gamma",
                Score = 6,
                CreatedAt = Day(4),
                UpdatedAt = Day(8),
                FinishedAt = Day(7),
                SyncStatus = SyncStatus.NeedsReview,
                PendingMatchesJson = "[]",
                Seasons = [new TvSeason { Title = "Final", SeasonNumber = 2, CurrentEpisode = 8, TotalEpisodes = 18 }],
            });
    }

    [Theory]
    [InlineData("createdAt", "BDAG", "GADB")]
    [InlineData("updatedAt", "ABDG", "GDBA")]
    [InlineData("sortActivityDate", "ABDG", "GDBA")]
    [InlineData("score", "GBDA", "DBGA")]
    [InlineData("userRating", "GBDA", "DBGA")]
    [InlineData("completedAt", "DBGA", "GBDA")]
    [InlineData("finishedAt", "DBGA", "GBDA")]
    [InlineData("releaseYear", "BADG", "ABDG")]
    [InlineData("progress", "AGBD", "DBGA")]
    [InlineData("title", "ABDG", "GDBA")]
    public async Task PagingOrdersLogicalCardsWithNullsLast(string sort, string ascending, string descending)
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        await SeedAsync(db);
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var handler = new GetMediaListHandler(db, cache);
        foreach (var (direction, expected) in new[] { ("asc", ascending), ("desc", descending) })
        {
            var query = new GetMediaListQuery(SortBy: sort, SortOrder: direction, Limit: 1);
            var ids = new HashSet<Guid>();
            for (var offset = 0; offset < expected.Length; offset++)
            {
                var (items, count) = await handler.HandleWithCountAsync(query with { Offset = offset }, default);
                Assert.Equal(expected.Length, count);
                var card = Assert.Single(items);
                Assert.Equal(expected[offset], card.Title[0]);
                Assert.True(ids.Add(card.Id));
                var (repeat, _) = await handler.HandleWithCountAsync(query with { Offset = offset }, default);
                Assert.Equal(card.Id, Assert.Single(repeat).Id);
            }
            var (past, total) = await handler.HandleWithCountAsync(query with { Offset = int.MaxValue }, default);
            Assert.Empty(past);
            Assert.Equal(4, total);
        }
    }

    [Fact]
    public async Task FilteredMemberSelectsWholeGroupButStatusAppliesToCard()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        await SeedAsync(db);
        var categories = new NavigationCategoriesService();
        categories.Update([new("comics", "Comics", "book", "Book", PromotedMatchKind.Format, "comics")]);
        var handler = new GetMediaListHandler(db, navigationCategories: categories);
        var query = new GetMediaListQuery(Type: "tvshow", IsAnime: true, IncludeGroupMembers: false,
            Source: "MangaLib", Search: "поиск", Status: MediaStatus.InProgress, IncludeSearchFields: true);
        var (items, total) = await handler.HandleWithCountAsync(query, default);
        Assert.Equal(1, total);
        var group = Assert.Single(items);
        Assert.True(group.IsGroup);
        Assert.Equal("Beta", group.Title);
        Assert.Equal("tvshow", group.Type);
        Assert.Equal(420, group.SearchSynopsis!.Length);
        Assert.Equal(13L, group.SumCurrent);
        Assert.Equal(1, group.TotalEpisodesWatched);
        Assert.Equal(2, group.MemberCount);
        Assert.Equal(1, group.MemberStatusCounts![(int)MediaStatus.Completed]);
        Assert.Equal(1, group.MemberStatusCounts[(int)MediaStatus.Planned]);
        Assert.Equal(6.5, group.UserRating);
        Assert.Equal("/covers/b.png", group.CoverUrl);
        Assert.Empty((await handler.HandleWithCountAsync(query with { Status = MediaStatus.Completed }, default)).Items);
        Assert.Equal(group.Id, Assert.Single((await handler.HandleWithCountAsync(new(SubId: "comics"), default)).Items).Id);
        var single = Assert.Single((await handler.HandleWithCountAsync(new(Type: "book"), default)).Items);
        Assert.Null(single.FranchiseId);
        var search = new GetMediaListQuery(Search: "поиск", SortBy: "searchRelevance", IncludeGroupMembers: false);
        var result = await handler.HandleWithCountAsync(search, default);
        Assert.Equal(new[] { group.Id, single.Id }, result.Items.Select(x => x.Id));
        Assert.Equal("Поиск", result.Items[1].MatchedAlternativeTitle);
        var alias = await handler.HandleWithCountAsync(search with { Search = "мир" }, default);
        Assert.Equal("Мир", Assert.Single(alias.Items).MatchedAlternativeTitle);
        Assert.Equal(group.Id, Assert.Single((await handler.HandleWithCountAsync(search with { Search = "Книга" }, default)).Items).Id);
    }

    [Fact]
    public async Task TiesAndMixedDateEncodingsKeepOrdinalTitleThenGuidOrdering()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var group = Guid.Parse("01000000-0000-0000-0000-000000000000");
        await db.CreateFranchiseAsync(new Franchise
        {
            Id = group,
            Name = "Tie",
            IsUserConfirmed = true,
            UserRatingOverride = 4,
        });
        var single = new Movie
        {
            Title = "Tie",
            Id = Guid.Parse("02000000-0000-0000-0000-000000000000"),
            CreatedAt = Day(1),
            Score = 4,
        };
        var first = new Movie { Title = "AAA", CreatedAt = Day(1), Score = 4 };
        await db.SeedMediaAsync(
            new Movie { Title = "Member", CreatedAt = Day(1), FranchiseId = group, Score = 10 },
            single, first,
            new Movie { Title = "Earlier", CreatedAt = Day(1).AddTicks(-1), Score = 1 });
        await db.ExecuteFixtureSqlAsync("UPDATE MediaItems SET CreatedAt = '1970-01-02T00:00:00.0000000' WHERE Title = 'Tie'");
        var handler = new GetMediaListHandler(db);
        foreach (var sort in new[] { "createdAt", "score" })
        {
            var (items, count) = await handler.HandleWithCountAsync(new(SortBy: sort, Limit: 3), default);
            Assert.Equal(4, count);
            Assert.Equal(new[] { first.Id, group, single.Id }, items.Select(card => card.Id));

            var deep = await handler.HandleWithCountAsync(new(SortBy: sort, Offset: 1, Limit: 2), default);
            Assert.Equal(count, deep.TotalCount);
            Assert.Equal(new[] { group, single.Id }, deep.Items.Select(card => card.Id));
        }
    }

    [Fact]
    public async Task LaterPagesDoNotHydrateUnrelatedRows()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        await SeedAsync(db);
        // Deliberately unreadable optional date on a different card. Ordering and counting need
        // only its key. A whole-library projection would try to parse it even on this page.
        await db.ExecuteFixtureSqlAsync("UPDATE MediaItems SET ReleaseDate = 'unreadable' WHERE Title = 'Gamma'");
        var handler = new GetMediaListHandler(db);
        var (items, count) = await handler.HandleWithCountAsync(new(Limit: 1, Offset: 3), default);
        Assert.Equal(4, count);
        Assert.Equal("Beta", Assert.Single(items).Title);
    }

    [Fact]
    public async Task ProgressOrderingUsesTheSameUnitsAsTheFranchiseSummary()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var complete = MediaStatus.Completed;
        var id = Guid.NewGuid();
        await db.CreateFranchiseAsync(new Franchise { Id = id, Name = "Progress", IsUserConfirmed = true });
        await db.SeedMediaAsync(
            new Book { Title = "Chapters", Author = "", FranchiseId = id, TotalChapters = 4, Status = complete },
            new Book { Title = "Volumes", Author = "", FranchiseId = id, TotalVolumes = 2, Status = complete },
            new Manga { Title = "Manga", FranchiseId = id, TotalChapters = 7, Status = complete },
            new VideoGame { Title = "Game", Platform = "PC", FranchiseId = id, HoursPlayed = 3 },
            new Movie { Title = "Movie", FranchiseId = id, Status = complete },
            new TvShow
            {
                Title = "Show",
                FranchiseId = id,
                Status = complete,
                Seasons = [new TvSeason { Title = "Season", SeasonNumber = 1, TotalEpisodes = 5 }],
            },
            new Manga { Title = "Below", CurrentChapter = 21 },
            new Manga { Title = "Above", CurrentChapter = 23 });

        var (items, _) = await new GetMediaListHandler(db).HandleWithCountAsync(new(SortBy: "progress"), default);
        Assert.Equal(new[] { "Above", "Progress", "Below" }, items.Select(card => card.Title));
        Assert.Equal(22L, items[1].SumCurrent);
    }

    [Theory]
    [InlineData(50, false)]
    [InlineData(500, true)]
    public async Task OrderWindowsHydrateOnlyTheRequestedPageAndRespectInvalidation(int limit, bool searchFields)
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var group = Guid.NewGuid();
        await db.CreateFranchiseAsync(new Franchise { Id = group, Name = "First", IsUserConfirmed = true });
        await db.SeedMediaAsync(
            new Book { Title = "A", Author = "", CreatedAt = Day(0), FranchiseId = group },
            new Book { Title = "B", Author = "", CreatedAt = Day(3), FranchiseId = group });
        var movies = Enumerable.Range(1, 2 * limit + 2)
            .Select(i => new Movie { Title = $"Film {i}", CreatedAt = Day(i) }).ToArray();
        await db.SeedMediaAsync(movies);
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var query = new GetMediaListQuery(Limit: limit, SortOrder: "asc", IncludeSearchFields: searchFields);
        var handler = new GetMediaListHandler(db, cache);
        var unreadable = limit + 1;
        await db.ExecuteFixtureSqlAsync($"UPDATE MediaItems SET ReleaseDate = 'unreadable' WHERE Title = 'Film {unreadable}'");
        var (first, count) = await handler.HandleWithCountAsync(query, default);
        Assert.Equal(movies.Length + 1, count);
        Assert.Equal(limit, first.Count);
        Assert.Equal(group, first[0].Id);
        Assert.Equal(movies[limit - 2].Id, first[^1].Id);
        var next = new GetMediaListHandler(db, cache);
        var (last, lastCount) = await next.HandleWithCountAsync(query with { Offset = 2 * limit }, default);
        Assert.Equal(count, lastCount);
        Assert.Equal(movies.Skip(2 * limit - 1).Select(m => m.Id), last.Select(item => item.Id));

        // Simulate a reader arriving after a delete has committed but before cache invalidation.
        await db.DeleteMediaItemAsync(movies[unreadable - 1].Id);
        var middle = await next.HandleWithCountAsync(query with { Offset = limit }, default);
        Assert.Equal(count - 1, middle.TotalCount);
        Assert.Equal(limit, middle.Items.Count);
        Assert.Equal(movies[limit - 1].Id, middle.Items[0].Id);
        Assert.Equal(movies[2 * limit - 1].Id, middle.Items[^1].Id);

        await db.InsertMediaItemAsync(new Movie { Title = "New first", CreatedAt = Day(-1) });
        MediaListCache.Invalidate();
        var refreshed = await handler.HandleWithCountAsync(query with { Offset = limit }, default);
        Assert.Equal(count, refreshed.TotalCount);
        Assert.Equal(movies[limit - 2].Id, refreshed.Items[0].Id);
        var arbitrary = await handler.HandleWithCountAsync(query with { Offset = limit + 1 }, default);
        Assert.Equal(movies[limit - 1].Id, arbitrary.Items[0].Id);
        var beyond = await handler.HandleWithCountAsync(query with { Offset = 16 * limit }, default);
        Assert.Empty(beyond.Items);
        Assert.Equal(count, beyond.TotalCount);
    }

    [Fact]
    public async Task BrowseWindowHandlesUnalignedBoundariesAndReplacesEarlierOrders()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        await db.CreateFranchiseAsync(new Franchise { Id = Guid.NewGuid(), Name = "Saga", IsUserConfirmed = true });
        var movies = Enumerable.Range(1, 860)
            .Select(i => new Movie { Title = $"Film {i}", CreatedAt = Day(i) }).ToArray();
        await db.SeedMediaAsync(movies);
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var handler = new GetMediaListHandler(db, cache);
        var query = new GetMediaListQuery(SortBy: null, Limit: 50);
        foreach (var direction in new[] { "asc", "desc" })
        {
            var ordered = direction == "asc" ? movies : movies.Reverse().ToArray();
            foreach (var offset in new[] { 0, 50, 799, 800, 837, int.MaxValue })
            {
                var page = await handler.HandleWithCountAsync(query with { Offset = offset, SortOrder = direction }, default);
                Assert.Equal(movies.Length, page.TotalCount);
                Assert.Equal(ordered.Skip(offset).Take(50).Select(m => m.Id), page.Items.Select(m => m.Id));
            }
        }

        Assert.Equal(13, cache.Count); // 12 pages plus one browse order, regardless of filter or window count.
        MediaListCache.Invalidate();
        await handler.HandleWithCountAsync(query, default);
        Assert.Equal(14, cache.Count); // New version reuses the same order slot.
    }

    [Fact]
    public async Task InvalidationRefreshesPageAndTotalAfterLibraryChanges()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var handler = new GetMediaListHandler(db, cache);
        var query = new GetMediaListQuery(Limit: 1);
        Assert.Equal(0, (await handler.HandleWithCountAsync(query, default)).TotalCount);
        await SeedAsync(db);
        MediaListCache.Invalidate();
        var (items, count) = await handler.HandleWithCountAsync(query, default);
        Assert.Equal(4, count);
        Assert.Equal("Gamma", Assert.Single(items).Title);
        await db.DeleteMediaItemAsync(items[0].Id);
        MediaListCache.Invalidate();
        var (reloaded, total) = await handler.HandleWithCountAsync(query, default);
        Assert.Equal(3, total);
        Assert.Equal("Alpha", Assert.Single(reloaded).Title);
    }
}
