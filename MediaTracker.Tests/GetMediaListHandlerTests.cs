using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Infrastructure.Persistence;
using Xunit;

namespace MediaTracker.Tests;

public class GetMediaListHandlerTests
{
    private static AppDbContext CreateContext()
    {
        var dbPath = Path.Combine(Path.GetTempPath(), $"{Guid.NewGuid()}.db");
        return MediaFixtures.CreateDatabase($"Data Source={dbPath}");
    }

    [Theory]
    [InlineData(" bOoK ", "Книга 2")]
    [InlineData(" AnImE ", "Книга 4")]
    public async Task FlatPaging_CountAndRowsUseTheSameNormalizedFilters(string type, string expected)
    {
        using var db = CreateContext();
        await db.SeedMediaAsync(
            new Book { Title = "Книга 0", Author = "Author", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = "{}" },
            new Book { Title = "Книга 1", Author = "Author" },
            new Book { Title = "Книга 2", Author = "Author", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = "[]" },
            new Movie { Title = "Книга 3", IsAnime = true },
            new TvShow { Title = "Книга 4", IsAnime = true },
            new Movie { Title = "Книга 5" });
        var query = new GetMediaListQuery(Type: type, Search: "кни", IncludeGroupMembers: true,
            SortBy: "title", SortOrder: "asc", Limit: 1, Offset: 1);

        var (items, total) = await new GetMediaListHandler(db).HandleWithCountAsync(query, default);

        Assert.Equal(expected, Assert.Single(items).Title);
        Assert.Equal(2, total);
    }

    [Fact]
    public async Task BlankSearch_DoesNotSortOnAnUnboundSearchParameter()
    {
        using var db = CreateContext();
        await db.InsertMediaItemAsync(new Movie { Title = "Test" });
        var query = new GetMediaListQuery(Search: " ", IncludeGroupMembers: true, SortBy: "searchRelevance");
        var (items, total) = await new GetMediaListHandler(db).HandleWithCountAsync(query, default);
        Assert.Equal("Test", Assert.Single(items).Title);
        Assert.Equal(1, total);
    }

    [Fact]
    public async Task LoadMediaItems_ShouldFilterByType()
    {
        using var db = CreateContext();
        await db.InsertMediaItemAsync(new Movie { Title = "Movie" });
        await db.InsertMediaItemAsync(new VideoGame { Title = "Game", Platform = "PC" });

        var results = await db.LoadMediaItemsAsync("Movie", null, null, null, null, null, default);
        results.Should().ContainSingle(i => i is Movie);
    }

    [Fact]
    public async Task LoadMediaItems_ShouldFilterByStatus()
    {
        using var db = CreateContext();
        await db.InsertMediaItemAsync(new Movie { Title = "Done", Status = MediaStatus.Completed });
        await db.InsertMediaItemAsync(new Movie { Title = "New", Status = MediaStatus.Planned });

        var results = await db.LoadMediaItemsAsync(null, MediaStatus.Completed, null, null, null, null, default);
        results.Select(i => i.Title).Should().BeEquivalentTo(["Done"]);
    }

    [Fact]
    public async Task LoadMediaItems_ShouldFilterBySearchTerm()
    {
        using var db = CreateContext();
        await db.InsertMediaItemAsync(new Movie { Title = "Dune" });
        await db.InsertMediaItemAsync(new Movie { Title = "Blade Runner" });
        var franchise = new Franchise { Name = "Dune Universe", IsUserConfirmed = true };
        await db.CreateFranchiseAsync(franchise);
        await db.InsertMediaItemAsync(new Book { Title = "Unrelated", Author = "Someone", FranchiseId = franchise.Id });

        var results = await db.LoadMediaItemsAsync(null, null, null, "Dune", null, null, default);
        results.Select(i => i.Title).Should().BeEquivalentTo(["Dune", "Unrelated"]);
    }

    [Fact]
    public async Task Handler_FiltersByPrimaryOrLinkedSourceBeforePagingAndCounting()
    {
        using var db = CreateContext();
        await db.SeedMediaAsync(
            new Manga { Title = "Hero 1", ExternalSource = "MangaLib" },
            new Manga { Title = "Hero 2", ExternalSource = "AniList", LinkedSourcesJson = """[{"source":"MANGALIB","externalId":"42"}]""" },
            new Manga { Title = "Hero 3", ExternalSource = "HentaiLib" },
            new Manga { Title = "Hero 4", ExternalSource = "AniList", LinkedSourcesJson = """[{"source":"HentaiLib","externalId":"43"}]""" },
            new Manga { Title = "Villain", ExternalSource = "MangaLib" },
            new Book { Title = "Hero Book", Author = "Author", ExternalSource = "MangaLib" });

        var handler = new GetMediaListHandler(db);
        var query = new GetMediaListQuery(Type: "manga", Search: "Hero", Source: "MaNgALib",
            Limit: 1, SortBy: "title", SortOrder: "asc");
        var (first, total) = await handler.HandleWithCountAsync(query, default);
        var (second, secondTotal) = await handler.HandleWithCountAsync(query with { Offset = 1 }, default);
        var (hentai, hentaiTotal) = await handler.HandleWithCountAsync(query with { Source = "hentailib", Limit = 2 }, default);

        first.Select(item => item.Title).Should().Equal("Hero 1");
        second.Select(item => item.Title).Should().Equal("Hero 2");
        total.Should().Be(2);
        secondTotal.Should().Be(2);
        hentai.Select(item => item.Title).Should().Equal("Hero 3", "Hero 4");
        hentaiTotal.Should().Be(2);
    }

    [Fact]
    public async Task Handler_ExposesSearchMetadataOnlyWhenRequested()
    {
        using var db = CreateContext();
        await db.InsertMediaItemAsync(new Manga
        {
            Title = "Hero",
            OriginalTitle = "Original Hero",
            AltTitles = """["Alias Hero"]""",
            Description = new string('A', 500),
            ExternalSource = "AniList",
            ExternalId = "34",
            LinkedSourcesJson = """
                [
                  {"source":"anilist","externalId":"34"},
                  {"source":"MangaLib","externalId":"42","url":"https://example.test/secret"},
                  {"source":"MangaLib","externalId":""}
                ]
                """
        });

        var handler = new GetMediaListHandler(db);
        var (regular, _) = await handler.HandleWithCountAsync(new GetMediaListQuery(), default);
        var (indexed, _) = await handler.HandleWithCountAsync(new GetMediaListQuery(IncludeSearchFields: true), default);
        regular.Single().SearchTitles.Should().BeNull();
        regular.Single().SearchSources.Should().BeNull();
        regular.Single().SearchLinks.Should().BeNull();
        var link = indexed.Single().SearchLinks.Should().ContainSingle().Which;
        link.Source.Should().Be("mangalib");
        link.ExternalId.Should().Be("42");
        regular.Single().SearchSynopsis.Should().BeNull();
        indexed.Single().SearchTitles.Should().BeEquivalentTo(["Original Hero", "Alias Hero"]);
        indexed.Single().SearchSources.Should().BeEquivalentTo(["anilist", "mangalib"]);
        indexed.Single().SearchSynopsis.Should().Be(new string('A', 420));
    }

    [Fact]
    public async Task Handler_ReturnsMatchedAlternateTitleOnlyForAlternateTitleMatches()
    {
        using var db = CreateContext();
        await db.SeedMediaAsync(
            new Movie { Title = "The Long Road", AltTitles = """["\u0414\u043e\u0440\u043e\u0433\u0430"]""" },
            new Movie { Title = "Дорога домой", AltTitles = """["Дорога"]""" },
            new Movie { Title = "Walk", OriginalTitle = "Ночная дорога" });

        var handler = new GetMediaListHandler(db);
        var (items, count) = await handler.HandleWithCountAsync(new GetMediaListQuery(Search: "дорога"), default);

        count.Should().Be(3);
        items.Should().ContainSingle(item => item.Title == "The Long Road").Which.MatchedAlternativeTitle.Should().Be("Дорога");
        items.Should().ContainSingle(item => item.Title == "Walk").Which.MatchedAlternativeTitle.Should().Be("Ночная дорога");
        items.Should().ContainSingle(item => item.Title == "Дорога домой").Which.MatchedAlternativeTitle.Should().BeNull();
    }

    [Fact]
    public async Task LoadMediaItems_ShouldSortByTitleAscendingAndDescending()
    {
        using var db = CreateContext();
        await db.InsertMediaItemAsync(new Movie { Title = "Bravo" });
        await db.InsertMediaItemAsync(new Movie { Title = "Alpha" });

        var asc = await db.LoadMediaItemsAsync(null, null, null, null, "title", "asc", default);
        var desc = await db.LoadMediaItemsAsync(null, null, null, null, "title", "desc", default);

        asc.Select(i => i.Title).Should().BeEquivalentTo(["Alpha", "Bravo"]);
        desc.Select(i => i.Title).Should().BeEquivalentTo(["Bravo", "Alpha"]);
    }

    [Fact]
    public async Task LoadMediaItems_ShouldSortByScore_WithNullsLast()
    {
        using var db = CreateContext();
        await db.InsertMediaItemAsync(new Movie { Title = "NoScore" });
        await db.InsertMediaItemAsync(new Movie { Title = "Low", Score = 3 });
        await db.InsertMediaItemAsync(new Movie { Title = "High", Score = 9 });

        var asc = await db.LoadMediaItemsAsync(null, null, null, null, "score", "asc", default);
        var desc = await db.LoadMediaItemsAsync(null, null, null, null, "score", "desc", default);

        asc.Select(i => i.Title).Should().BeEquivalentTo(["Low", "High", "NoScore"], o => o.WithStrictOrdering());
        desc.Select(i => i.Title).Should().BeEquivalentTo(["High", "Low", "NoScore"], o => o.WithStrictOrdering());
    }

    [Fact]
    public async Task LoadMediaItems_ShouldDefaultToCreatedAtDescending()
    {
        using var db = CreateContext();
        var first = new Movie { Title = "First", CreatedAt = DateTime.UtcNow.AddDays(-1) };
        var second = new Movie { Title = "Second" };
        await db.SeedMediaAsync(first, second);

        var results = await db.LoadMediaItemsAsync(null, null, null, null, null, "desc", default);
        results.First().Title.Should().Be("Second");
    }

    [Fact]
    public async Task LoadMediaItems_ShouldSortByCompletedAt_WithNullsLastAndTitleTieBreak()
    {
        using var db = CreateContext();
        var older = new Manga { Title = "Older Completed", FinishedAt = new DateTime(2024, 1, 10, 0, 0, 0, DateTimeKind.Utc) };
        var newer = new Manga { Title = "Newer Completed", FinishedAt = new DateTime(2025, 3, 5, 0, 0, 0, DateTimeKind.Utc) };
        var active = new Manga { Title = "Active Reading", LastActivityAt = new DateTime(2025, 2, 1, 0, 0, 0, DateTimeKind.Utc) };
        var noDateZ = new Manga { Title = "Zeta No Date" };
        var noDateA = new Manga { Title = "Alpha No Date" };
        await db.SeedMediaAsync(noDateZ, older, active, noDateA, newer);

        var desc = await db.LoadMediaItemsAsync(null, null, null, null, "completedAt", "desc", default);
        desc.Select(i => i.Title).Should().Equal(
            "Newer Completed",
            "Older Completed",
            "Active Reading",
            "Alpha No Date",
            "Zeta No Date");

        var asc = await db.LoadMediaItemsAsync(null, null, null, null, "completedAt", "asc", default);
        asc.Select(i => i.Title).Should().Equal(
            "Older Completed",
            "Newer Completed",
            "Active Reading",
            "Alpha No Date",
            "Zeta No Date");
    }

    [Fact]
    public async Task CreatingAndEditingFranchises_ShouldSortByLatestMemberCompletion()
    {
        using var db = CreateContext();
        var oldDate = new DateTime(2024, 1, 1, 0, 0, 0, DateTimeKind.Utc);
        var middleDate = oldDate.AddYears(1);
        var latestDate = middleDate.AddYears(1);
        var first = new Movie { Title = "First", Status = MediaStatus.Completed, FinishedAt = oldDate };
        var second = new Movie { Title = "Second", Status = MediaStatus.Completed, FinishedAt = latestDate };
        var active = new Movie { Title = "Active", Status = MediaStatus.InProgress, LastActivityAt = latestDate.AddDays(1) };
        var undatedA = new Movie { Title = "Unfinished A" };
        var undatedB = new Movie { Title = "Unfinished B" };
        await db.SeedMediaAsync(first, second, active, undatedA, undatedB,
            new Movie { Title = "Solo", Status = MediaStatus.Completed, FinishedAt = middleDate },
            new Movie { Title = "Bravo Undated" });

        var handler = new GetMediaListHandler(db);
        var query = new GetMediaListQuery(SortBy: "completedAt", SortOrder: "asc");
        var before = (await handler.HandleAsync(query, default)).Value!;
        before.Select(item => item.Title).Should().Equal(
            "First", "Solo", "Second", "Active", "Bravo Undated", "Unfinished A", "Unfinished B");

        var groups = new FranchiseGroupingService(db);
        var dated = await groups.CreateAsync(new CreateFranchiseRequest([first.Id, second.Id, active.Id], "Dated group"), default);
        var undated = await groups.CreateAsync(new CreateFranchiseRequest([undatedA.Id, undatedB.Id], "Alpha Undated group"), default);
        dated.IsSuccess.Should().BeTrue();
        undated.IsSuccess.Should().BeTrue();

        var after = (await handler.HandleAsync(query, default)).Value!;
        after.Select(item => item.Title).Should().Equal("Solo", "Dated group", "Alpha Undated group", "Bravo Undated");
        after.Single(item => item.Id == dated.Value).FinishedAt.Should().BeNull();

        foreach (var id in new[] { dated.Value, undated.Value })
        {
            var edit = await groups.UpdateAsync(id, new UpdateFranchiseRequest { UserRatingOverride = 9 }, default);
            edit.IsSuccess.Should().BeTrue();
        }

        var desc = (await handler.HandleAsync(query with { SortOrder = "desc" }, default)).Value!;
        desc.Select(item => item.Title).Should().Equal("Dated group", "Solo", "Alpha Undated group", "Bravo Undated");
    }
}
