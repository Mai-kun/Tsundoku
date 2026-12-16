using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using SQLitePCL;
using Xunit;

namespace MediaTracker.Tests;

public sealed class AutoRefreshWorkerTests
{
    private static readonly DateTime Now = new(2026, 12, 16, 10, 0, 0, DateTimeKind.Utc);

    [Fact]
    public async Task EmptySweep_SkipsUnscheduledAndFutureRowsWithoutWalkingTheLibrary()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        const int rows = 256;
        for (var i = 0; i < rows; i++)
            await db.InsertMediaItemAsync(new Manga
            {
                Title = "Later",
                NextAutoRefreshAt = i % 2 == 0 ? null : Now.AddDays(1),
            });

        // Count VM instructions rather than timing the query on a shared test host.
        var steps = 0;
        var handle = db.Connection.Handle!;
        raw.sqlite3_progress_handler(handle, 1, _ =>
        {
            steps++;
            return 0;
        }, null);
        try
        {
            Assert.Empty(await ReadDueAsync(db));
        }
        finally
        {
            raw.sqlite3_progress_handler(handle, 0, null, null);
        }
        Assert.InRange(steps, 1, rows - 1);
    }

    [Fact]
    public async Task DueSweep_KeepsEligibilityCutoffOrderingAndBatchLimit()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var first = new TvShow { Title = "Show", NextAutoRefreshAt = Now.AddDays(-2) };
        var second = new Movie { Title = "Anime", IsAnime = true, NextAutoRefreshAt = Now.AddDays(-1) };
        var third = new Manga { Title = "Manga", NextAutoRefreshAt = Now, AutoRefreshOverrideDays = 1 };
        await db.InsertMediaItemAsync(third);
        Assert.Equal(third.Id, Assert.Single(await ReadDueAsync(db)));

        var stale = Now.AddDays(-3);
        await db.SeedMediaAsync(
            new Movie { Title = "Film", NextAutoRefreshAt = stale },
            new Manga { Title = "Dropped", Status = MediaStatus.Dropped, NextAutoRefreshAt = stale },
            new TvShow { Title = "Finished", ReleaseStatus = ReleaseStatusRules.Finished, NextAutoRefreshAt = stale },
            new Manga { Title = "Disabled", NextAutoRefreshAt = stale },
            new Manga { Title = "Later", NextAutoRefreshAt = Now.AddSeconds(1) },
            second, first);
        await db.ExecuteFixtureSqlAsync("UPDATE MediaItems SET AutoRefreshOverrideDays = 0 WHERE Title = 'Disabled';");
        Assert.Equal(new[] { first.Id, second.Id, third.Id }, await ReadDueAsync(db));

        for (var i = 0; i < 5; i++)
            await db.InsertMediaItemAsync(new Manga { Title = "Tied", NextAutoRefreshAt = Now });
        var batch = await ReadDueAsync(db);
        Assert.Equal(5, batch.Distinct().Count());
        Assert.Equal(5, batch.Count);
        Assert.Equal(first.Id, batch[0]);
        Assert.Equal(second.Id, batch[1]);
    }

    private static async Task<List<Guid>> ReadDueAsync(AppDbContext db)
    {
        using var cmd = db.Connection.CreateCommand();
        cmd.CommandText = AutoRefreshWorker.DueQuery;
        cmd.Parameters.AddWithValue("@now", Now);
        cmd.Parameters.AddWithValue("@finished", ReleaseStatusRules.Finished);
        cmd.Parameters.AddWithValue("@dropped", (int)MediaStatus.Dropped);
        cmd.Parameters.AddWithValue("@batchSize", 5);

        var ids = new List<Guid>();
        using var reader = await cmd.ExecuteReaderAsync();
        while (await reader.ReadAsync())
            ids.Add(reader.GetGuid(0));
        return ids;
    }
}
