using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.History.ClearHistory;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class ActivityStatisticsTests
{
    [Fact]
    public void OneBookCanBuildAStreakWithNoMetadataUpdates()
    {
        var today = new DateTime(2026, 8, 24, 0, 0, 0, DateTimeKind.Utc);
        var book = new Book { Title = "Novel", Author = "Author", UpdatedAt = today.AddDays(-8) };
        var events = Enumerable.Range(1, 7).Append(1).Append(-1)
            .Select(day => new MediaEvent
            {
                MediaId = book.Id,
                Type = MediaEventType.ProgressChanged,
                CreatedAt = today.AddDays(-day),
            });
        var completed = new Movie { Title = "Film", Status = MediaStatus.Completed, FinishedAt = today.AddDays(-1) };

        var stats = AdvancedStatsCalculator.Calculate([book, completed], today, events);

        Assert.Equal(7, stats.CurrentStreakDays);
        Assert.Equal(7, stats.DailyActivity.Count);
        Assert.Equal(2, stats.DailyActivity["2026-08-23"]);
    }

    [Fact]
    public async Task StreakContinuesAcrossYearBoundaryAndClearingHistoryEvictsIt()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var today = DateTime.UtcNow.Date;
        var book = new Book { Title = "Novel", Author = "Author", UpdatedAt = today };
        await db.InsertMediaItemAsync(book);
        await db.InsertMediaItemAsync(new Movie
        {
            Title = "Film",
            Status = MediaStatus.Completed,
            FinishedAt = today.AddDays(-365),
        });
        using var transaction = db.Connection.BeginTransaction();
        for (var i = 0; i < 370; i++)
        {
            if (i is 365 or 368) continue;
            await db.InsertMediaEventAsync(new MediaEvent
            {
                MediaId = book.Id,
                Type = MediaEventType.ProgressChanged,
                CreatedAt = today.AddDays(-i),
            }, transaction: transaction);
        }
        transaction.Commit();

        using var cache = new MemoryCache(new MemoryCacheOptions());
        var handler = new GetMediaStatsHandler(db, cache);
        var stats = (await handler.HandleAdvancedAsync()).Value;
        Assert.Equal(368, stats.CurrentStreakDays);
        Assert.Equal(365, stats.DailyActivity.Count);

        await new ClearHistoryHandler(db, cache).HandleAsync(default);
        var cleared = (await handler.HandleAdvancedAsync()).Value;
        Assert.Equal(0, cleared.CurrentStreakDays);
        Assert.Empty(cleared.DailyActivity);
    }
}
