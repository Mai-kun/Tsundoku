using Dapper;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Cycles;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CycleChronicleTests
{
    [Fact]
    public async Task RepeatedSameDayCompletionsHaveStablePagesAndOneWork()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var day = new DateTime(2026, 1, 1);
        var film = new Movie { Title = "Film", IsAnime = true, FinishedAt = day, IsCoverBlurred = true };
        film.SetStatus(MediaStatus.Completed);
        await db.SeedMediaAsync(film);
        var service = new CycleService(db, cache);
        var timeline = new CycleChronicleService(db);
        var before = (await service.ReadAsync(film.Id, 0, 1, default)).Value!;
        var after = (await service.StartAsync(film.Id, new(film.Id, before.Revision, day, true), default)).Value!;
        var first = (await timeline.ReadAsync(0, 1, default)).Value!;
        var second = (await timeline.ReadAsync(1, 1, default)).Value!;
        Assert.True(first.HasMore);
        Assert.False(second.HasMore);
        var current = Assert.Single(first.Rows);
        var past = Assert.Single(second.Rows);
        Assert.Equal(film.Id, current.Id);
        Assert.Equal(current.Id, past.Id);
        Assert.Equal(after.Current.Id, current.CycleId);
        Assert.Equal(before.Current.Id, past.CycleId);
        Assert.True(current.IsCurrent);
        Assert.False(past.IsCurrent);
        Assert.True(past.IsAnime);
        Assert.True(past.IsCoverBlurred);
        Assert.Equal(current.FinishedAt, past.FinishedAt);

        var edit = new CorrectCycleRequest(current.CycleId, after.Revision, 2, null, day.AddDays(-1), before.Current.Progress);
        var corrected = (await service.CorrectAsync(film.Id, past.CycleId, edit, default)).Value!;
        Assert.Equal(day.AddDays(-1), Assert.Single((await timeline.ReadAsync(1, 1, default)).Value!.Rows).FinishedAt);
        Assert.True((await service.RemoveAsync(film.Id, current.CycleId, new(current.CycleId, corrected.Revision), default)).IsSuccess);
        var restored = Assert.Single((await timeline.ReadAsync(0, 10, default)).Value!.Rows);
        Assert.True(restored.IsCurrent);
        Assert.Equal(past.CycleId, restored.CycleId);
    }

    [Fact]
    public async Task KeepsUnknownDatesAndExcludesDroppedAndHiddenWorks()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var book = new Book { Title = "Unknown", Author = "Author", StartedAt = new DateTime(2024, 3, 5) };
        book.SetStatus(MediaStatus.Completed);
        var dropped = new Movie { Title = "Dropped", FinishedAt = new DateTime(2025, 1, 1) };
        dropped.SetStatus(MediaStatus.Dropped);
        await db.SeedMediaAsync(book, dropped);
        var service = new CycleChronicleService(db);
        Assert.True((await service.ReadAsync(-1, 1, default)).IsFailure);
        Assert.True((await service.ReadAsync(0, 201, default)).IsFailure);
        var only = Assert.Single((await service.ReadAsync(0, 10, default)).Value!.Rows);
        Assert.Equal(book.Id, only.Id);
        Assert.Null(only.FinishedAt);
        await db.Connection.ExecuteAsync("UPDATE MediaItems SET SyncStatus = 3, PendingMatchesJson = '{}'");
        Assert.Empty((await service.ReadAsync(0, 10, default)).Value!.Rows);
    }
}
