using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Lists;
using MediaTracker.Server.Infrastructure.Persistence;
using Xunit;

namespace MediaTracker.Tests;

public sealed class SmartListPreviewTests
{
    [Fact]
    public async Task PreviewMatchesSavedMembershipWhenOnlyObjectConflictsAreHidden()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var service = new ListsService(db);
        var pending = new Movie { Title = "B", CoverUrl = "pending", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = "[]" };
        var regular = new Movie { Title = "C", CoverUrl = "regular" };
        await db.SeedMediaAsync(
            new Movie { Title = "A", CoverUrl = "conflict", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = "{}" },
            pending, regular);

        const string rules = """{"categories":["movie"],"sortBy":"title","sortOrder":"asc"}""";
        var query = SmartListEvaluator.ParseQuery(rules)!;
        var preview = await service.PreviewAsync(query, default);
        var id = await service.CreateAsync(new("Films", null, null, null, rules), default);
        var summary = Assert.Single(await service.GetListsAsync(default));
        var saved = await service.GetListDetailAsync(id, default);
        Assert.NotNull(saved);
        Assert.Equal(new[] { pending.Id, regular.Id }, saved.Items.Select(item => item.Id));
        Assert.NotNull(preview);
        Assert.Equal(saved.Items.Count, preview.ItemsCount);
        Assert.Equal(summary.PreviewCovers, preview.PreviewCovers);

        var first = await service.PreviewAsync(query with { Limit = 1 }, default);
        Assert.Equal("pending", Assert.Single(first!.PreviewCovers));
    }

    [Fact]
    public async Task PreviewMatchesSavedRulesAcrossBatchesIncludingTiesLimitsAndHiddenCovers()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var service = new ListsService(db);
        var movies = Enumerable.Range(0, 520).Select(i => new Movie
        {
            Title = $"Film {i:D3}",
            CreatedAt = DateTime.UnixEpoch.AddMinutes(i),
            ReleaseStatus = i < 510 ? "Completed" : "Ongoing",
            CoverUrl = $"cover-{i}",
            IsCoverBlurred = i == 509,
            Score = 9,
        }).ToArray();
        await db.SeedMediaAsync(movies);
        const string rules = """{"categories":["movie"],"releaseStatus":"FINISHED","sortBy":"score","limit":505}""";
        var query = SmartListEvaluator.ParseQuery(rules)!;
        var preview = await service.PreviewAsync(query, default);
        Assert.NotNull(preview);
        Assert.Empty(await db.GetCustomListsAsync());
        Assert.Equal(505, preview.ItemsCount);
        Assert.Equal(new string?[] { null, "cover-508", "cover-507", "cover-506" }, preview.PreviewCovers);

        await service.CreateAsync(new("Films", null, null, null, rules), default);
        var saved = Assert.Single(await service.GetListsAsync(default));
        Assert.Equal(saved.ItemsCount, preview.ItemsCount);
        Assert.Equal(saved.PreviewCovers, preview.PreviewCovers);
        var limited = await service.PreviewAsync(query with { Limit = 2, SortBy = "title", SortOrder = "asc" }, default);
        Assert.Equal(2, limited!.ItemsCount);
        Assert.Equal(new[] { "cover-0", "cover-1" }, limited.PreviewCovers);
    }

    [Fact]
    public async Task PreviewUsesEpisodeTotalsAndDistinguishesInvalidRulesFromNoMatches()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var service = new ListsService(db);
        var all = new SmartListQueryDto();
        Assert.Equal(0, (await service.PreviewAsync(all, default))!.ItemsCount);
        await db.SeedMediaAsync(new TvShow
        {
            Title = "Series",
            Seasons = [new() { Title = "A", TotalEpisodes = 5 }, new() { Title = "B", TotalEpisodes = 4 }],
        });
        Assert.Equal(1, (await service.PreviewAsync(all, default))!.ItemsCount);
        Assert.Equal(1, (await service.PreviewAsync(new() { MaxEpisodes = 9 }, default))!.ItemsCount);
        var empty = await service.PreviewAsync(new() { MaxEpisodes = 8 }, default);
        Assert.Equal(0, empty!.ItemsCount);
        Assert.Empty(empty.PreviewCovers);
        Assert.Null(await service.PreviewAsync(new() { Statuses = [(MediaStatus)32] }, default));
        Assert.Null(await service.PreviewAsync(new() { Categories = [null!] }, default));
        Assert.Null(await service.PreviewAsync(new() { ReleaseStatus = "invalid" }, default));
        Assert.Null(await service.PreviewAsync(new() { ReleaseYearFrom = 2026, ReleaseYearTo = 2020 }, default));
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            service.PreviewAsync(all, new CancellationToken(canceled: true)));
    }
}
