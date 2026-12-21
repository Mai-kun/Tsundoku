using Dapper;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.History.ClearHistory;
using MediaTracker.Server.Features.Media.Cycles;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CycleHistoryClearTests
{
    [Fact]
    public async Task ClearIsAtomicAndDoesNotRewriteHistoricalAttempts()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var date = new DateTime(2024, 1, 5);
        var movie = new Movie { Title = "Film", Status = MediaStatus.Completed, FinishedAt = date };
        await db.InsertMediaItemAsync(movie);
        var cycles = new CycleService(db, cache);
        var initial = (await cycles.ReadAsync(movie.Id, 0, 10, default)).Value;
        var next = (await cycles.StartAsync(movie.Id, new(initial.Current.Id, initial.Revision, date.AddDays(1), false), default)).Value;
        var clear = new ClearHistoryHandler(db, cache);
        await db.Connection.ExecuteAsync("""
            CREATE TRIGGER reject_clear BEFORE UPDATE OF StartedAt ON MediaItems
            BEGIN SELECT RAISE(ABORT, 'fixture'); END;
            """);
        await Assert.ThrowsAsync<SqliteException>(() => clear.HandleAsync(default));
        Assert.Equal(1, await db.Connection.ExecuteScalarAsync<int>("SELECT COUNT(*) FROM Events"));
        await db.Connection.ExecuteAsync("DROP TRIGGER reject_clear");
        Assert.True((await clear.HandleAsync(default)).IsSuccess);
        Assert.Equal(0, await db.Connection.ExecuteScalarAsync<int>("SELECT COUNT(*) FROM Events"));
        var after = (await cycles.ReadAsync(movie.Id, 0, 10, default)).Value;
        Assert.Null(after.Current.StartedAt);
        Assert.True(after.Revision > next.Revision);
        Assert.Equal(date, Assert.Single(after.History).FinishedAt);
    }
}
