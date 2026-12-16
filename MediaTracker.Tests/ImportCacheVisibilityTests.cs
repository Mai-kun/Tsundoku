using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

public sealed class ImportCacheVisibilityTests
{
    private static ServiceProvider Services(IMemoryCache cache, IJobManager? jobs = null)
    {
        var services = new ServiceCollection()
            .AddSingleton(cache)
            .AddSingleton<IConfiguration>(new ConfigurationBuilder().Build())
            .AddHttpClient();
        services.AddOptions<ExternalApiOptions>();
        if (jobs is not null) services.AddSingleton(jobs);
        return services.BuildServiceProvider();
    }

    private static ParsedMediaItemDto BookRow() =>
        new("Night crossing", "book", MediaStatus.InProgress,
            Author: "A", CurrentProgress: 10, TotalCount: 80, ExternalSource: "goodreads", ExternalId: "123");

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task CommittedImportRefreshesWarmedCardsWindowsMembersAndSearch(bool multi)
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var group = new Franchise { Id = Guid.NewGuid(), Name = "Saga", IsUserConfirmed = true };
        await db.CreateFranchiseAsync(group);
        await db.SeedMediaAsync(new Movie { Title = "First", FranchiseId = group.Id },
            new Movie { Title = "Second", FranchiseId = group.Id });
        using var cache = new MemoryCache(new MemoryCacheOptions());
        using var services = Services(cache);
        var import = ActivatorUtilities.CreateInstance<ImportMediaHandler>(services, db);
        var lists = new GetMediaListHandler(db, cache);
        var cards = new GetMediaListQuery(Limit: 50, Offset: 0);
        var members = new GetMediaListQuery(Limit: 500, IncludeGroupMembers: true, IncludeSearchFields: true);
        var search = new GetMediaListQuery(Search: "Night crossing");
        Assert.Equal(1, (await lists.HandleWithCountAsync(cards, default)).TotalCount);
        Assert.Equal(2, (await lists.HandleWithCountAsync(members, default)).TotalCount);
        Assert.Empty((await lists.HandleWithCountAsync(search, default)).Items);

        var rows = new List<ParsedMediaItemDto> { BookRow() };
        if (multi) rows.Add(new("Aurora", "movie", MediaStatus.Planned));
        var result = await import.CommitAsync(new(rows, NewListName: "Imported"), default);

        Assert.Equal(rows.Count, result.ImportedCount);
        Assert.Equal(rows.Count, (await db.GetCustomListItemsAsync(result.TargetListId!.Value)).Count);
        var updated = await lists.HandleWithCountAsync(cards, default);
        Assert.Equal(1 + rows.Count, updated.TotalCount);
        Assert.Equal(2, Assert.Single(updated.Items, card => card.IsGroup).MemberCount);
        Assert.Equal(updated.TotalCount, (await lists.HandleWithCountAsync(cards with { Offset = 1 }, default)).TotalCount);
        var all = await lists.HandleWithCountAsync(members, default);
        Assert.Equal(2 + rows.Count, all.TotalCount);
        Assert.Equal(all.TotalCount, all.Items.Count);
        Assert.Equal(all.TotalCount, (await lists.HandleWithCountAsync(members with { Offset = 1 }, default)).TotalCount);
        var found = await lists.HandleWithCountAsync(search, default);
        Assert.Equal(1, found.TotalCount);
        Assert.Equal(BookRow().Title, Assert.Single(found.Items).Title);
    }

    [Theory]
    [InlineData("completed", false)]
    [InlineData("all", false)]
    [InlineData("all", true)]
    public async Task ProjectionsReflectCommitWhenEnrichmentIsQueuedCancelledOrRejected(string scope, bool reject)
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var jobs = new JobManager(releaseSync: (manager, ids) => MediaSyncRecovery.Release(db, manager, ids));
        try
        {
            if (reject)
            {
                for (var i = 0; i < JobManager.QueueCapacity; i++)
                    jobs.Enqueue(null, "unrelated", (_, _, _) => Task.CompletedTask);
            }
            using var services = Services(cache, jobs);
            var import = ActivatorUtilities.CreateInstance<ImportMediaHandler>(services, db);
            var stats = new GetMediaStatsHandler(db, cache);
            var lists = new GetMediaListHandler(db, cache);
            var old = (await stats.HandleTasteProfileAsync(scope)).Value;
            Assert.Equal(0, (await stats.HandleAdvancedAsync(scope)).Value.TotalTitles);
            Assert.Empty((await lists.HandleWithCountAsync(new(), default)).Items);

            await import.CommitAsync(new([BookRow()]), default);

            Assert.Equal(1, (await stats.HandleAsync(default)).Value.TotalItems);
            Assert.Equal(1, (await stats.HandleAdvancedAsync(scope)).Value.TotalTitles);
            Assert.NotSame(old, (await stats.HandleTasteProfileAsync(scope)).Value);
            if (reject)
            {
                Assert.All(jobs.GetSnapshot(), job => Assert.Equal("unrelated", job.Title));
            }
            else
            {
                var job = Assert.Single(jobs.GetSnapshot());
                Assert.Equal(JobStatus.Queued, job.Status);
                Assert.Equal(SyncStatus.Syncing, Assert.Single((await lists.HandleWithCountAsync(new(), default)).Items).SyncStatus);
                Assert.True(jobs.CancelJob(job.JobId));
            }
            Assert.Equal(SyncStatus.Ready, Assert.Single((await lists.HandleWithCountAsync(new(), default)).Items).SyncStatus);
            Assert.Equal(1, (await stats.HandleAdvancedAsync(scope)).Value.TotalTitles);
        }
        finally
        {
            jobs.Stop();
        }
    }

    [Fact]
    public async Task ExplicitMergeRefreshesExistingTitleWithoutIncreasingCount()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var book = new Book { Title = BookRow().Title, Author = "A", TotalPages = 80, Status = MediaStatus.Planned };
        await db.InsertMediaItemAsync(book);
        using var cache = new MemoryCache(new MemoryCacheOptions());
        using var services = Services(cache);
        var import = ActivatorUtilities.CreateInstance<ImportMediaHandler>(services, db);
        var lists = new GetMediaListHandler(db, cache);
        var progress = new GetMediaListQuery(Status: MediaStatus.InProgress);
        Assert.Empty((await lists.HandleWithCountAsync(progress, default)).Items);
        var row = BookRow() with { MatchedLibraryItemId = book.Id, ResolutionAction = DuplicateResolutionActions.Merge };

        Assert.Equal(1, (await import.CommitAsync(new([row]), default)).MergedCount);

        var saved = Assert.Single(await db.LoadAllMediaItemsAsync());
        Assert.Equal(MediaStatus.InProgress, saved.Status);
        Assert.Equal(book.Id, Assert.Single((await lists.HandleWithCountAsync(progress, default)).Items).Id);
    }

    [Fact]
    public async Task RollbackAndNoOpLeaveWarmEntriesIntact()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        using var services = Services(cache);
        var import = ActivatorUtilities.CreateInstance<ImportMediaHandler>(services, db);
        var stats = new GetMediaStatsHandler(db, cache);
        var warm = (await stats.HandleAdvancedAsync()).Value;
        var version = MediaListCache.Version;
        using var command = db.Connection.CreateCommand();
        command.CommandText = "CREATE TRIGGER reject_list BEFORE INSERT ON CustomListItems BEGIN SELECT RAISE(ABORT, 'fixture'); END;";
        await command.ExecuteNonQueryAsync();

        await Assert.ThrowsAsync<SqliteException>(() => import.CommitAsync(new([BookRow()], NewListName: "Rollback"), default));
        await import.CommitAsync(new([], SkippedItems: [BookRow()]), default);

        Assert.Empty(await db.LoadAllMediaItemsAsync());
        Assert.Equal(version, MediaListCache.Version);
        Assert.Same(warm, (await stats.HandleAdvancedAsync()).Value);
    }
}
