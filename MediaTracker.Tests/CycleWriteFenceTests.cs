using Dapper;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Features.Media.UpdateMedia;
using MediaTracker.Server.Features.Media.UpdateProgress;
using MediaTracker.Server.Features.Media.UpdateStatus;
using MediaTracker.Server.Features.Seasons.UpdateSeasonProgress;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CycleWriteFenceTests
{
    [Fact]
    public async Task DelayedProgressFromAnotherSessionCannotCrossStartOrUndo()
    {
        var connection = $"Data Source={Guid.NewGuid():N};Mode=Memory;Cache=Shared;Pooling=False";
        await using var db = MediaFixtures.CreateDatabase(connection);
        await using var peer = MediaFixtures.CreateDatabase(connection);
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var book = new Book { Title = "A", Author = "B", TotalPages = 90, Status = MediaStatus.Completed };
        await db.InsertMediaItemAsync(book);
        var cycles = new CycleService(db, cache);
        var progress = new UpdateProgressHandler(peer, new UpdateProgressRequestValidator(), cache);
        var initial = (await cycles.ReadAsync(book.Id, 0, 10, default)).Value;
        var release = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        async Task<bool> SendAsync(string? token)
        {
            await release.Task;
            return (await progress.HandleAsync(new(book.Id, 32, CycleToken: token), default)).IsSuccess;
        }

        var delayed = SendAsync(initial.Token);
        var started = (await cycles.StartAsync(book.Id, new(initial.Current.Id, initial.Revision, new DateTime(2025, 1, 1)), default)).Value;
        release.SetResult();
        Assert.False(await delayed);
        release = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var repeatWrite = SendAsync(started.Token);
        var restored = (await cycles.RemoveAsync(book.Id, started.Current.Id, new(started.Current.Id, started.Revision), default)).Value;
        release.SetResult();
        Assert.False(await repeatWrite);
        Assert.False(await SendAsync(initial.Token));
        Assert.Equal(initial.Current.Id, restored.Current.Id);
        Assert.True(await SendAsync(restored.Token));
    }

    [Theory]
    [InlineData("Steam", 86)]
    [InlineData("manual", 0)]
    public async Task ReopeningCompletedPlaythroughPreservesLifetimeHoursOnly(string source, int expected)
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var game = new VideoGame { Title = "Game", Platform = "PC", ImportSource = source, HoursPlayed = 86 };
        game.ChangeStatus(MediaStatus.Completed);
        await db.InsertMediaItemAsync(game);
        await db.Connection.ExecuteAsync("UPDATE MediaItems SET CycleId = 'c', CycleToken = 'play'");
        var status = new UpdateStatusHandler(db, new UpdateStatusRequestValidator(), cache);
        Assert.True((await status.HandleAsync(new(game.Id, MediaStatus.InProgress, CycleToken: "play"), default)).IsSuccess);
        Assert.Equal(expected, Assert.IsType<VideoGame>(await db.LoadMediaItemAsync(game.Id)).HoursPlayed);
    }

    [Fact]
    public async Task LegacyAndQueuedWritesCannotCrossAnAttemptBoundary()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var book = new Book { Title = "Reread", Author = "Author", TotalPages = 300 };
        await db.InsertMediaItemAsync(book);
        var progress = new UpdateProgressHandler(db, new UpdateProgressRequestValidator(), cache);
        var status = new UpdateStatusHandler(db, new UpdateStatusRequestValidator(), cache);
        var edit = new UpdateMediaHandler(db, new UpdateMediaRequestValidator(), cache);
        Assert.True((await progress.HandleAsync(new(book.Id, 10), default)).IsSuccess);
        var delayed = (await db.LoadMediaItemAsync(book.Id))!;
        await db.Connection.ExecuteAsync(
            "UPDATE MediaItems SET CycleId = 'c', CycleToken = 'first', CurrentPage = 0");
        Assert.True((await progress.HandleAsync(new(book.Id, 11), default)).IsFailure);
        Assert.True((await progress.HandleAsync(new(book.Id, 12, CycleToken: "first"), default)).IsSuccess);
        await db.Connection.ExecuteAsync("UPDATE MediaItems SET CycleToken = 'second'");
        Assert.True((await status.HandleAsync(new(book.Id, MediaStatus.Completed, CycleToken: "first"), default)).IsFailure);
        Assert.True((await progress.HandleAsync(new(book.Id, 0, CycleToken: "first"), default)).IsFailure);
        Assert.True((await edit.HandleAsync(new(book.Id, new() { CurrentPage = 99 }), default)).IsFailure);
        delayed.Title = "Updated";
        await db.UpdateMediaItemAsync(delayed);
        var actual = Assert.IsType<Book>(await db.LoadMediaItemAsync(book.Id));
        Assert.Equal("Updated", actual.Title);
        Assert.Equal(12, actual.CurrentPage);
        Assert.NotEqual(MediaStatus.Completed, actual.Status);
        Assert.True((await edit.HandleAsync(new(book.Id, new() { Notes = "kept" }), default)).IsSuccess);
        Assert.True((await edit.HandleAsync(new(book.Id, new() { CycleToken = "second", CurrentPage = 24 }), default)).IsSuccess);
        Assert.Equal(24, Assert.IsType<Book>(await db.LoadMediaItemAsync(book.Id)).CurrentPage);
    }

    [Fact]
    public async Task SeasonsUseTheirOwnParentsTokenAndKeepProgressOnMetadataRefresh()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var show = new TvShow { Title = "Rewatch" };
        await db.InsertMediaItemAsync(show);
        var season = new TvSeason { Title = "Season", TvShowId = show.Id, SeasonNumber = 1, TotalEpisodes = 15 };
        await db.InsertTvSeasonAsync(season);
        await db.Connection.ExecuteAsync("UPDATE MediaItems SET CycleId = 'c', CycleToken = 'first'");
        var handler = new UpdateSeasonProgressHandler(db, new UpdateSeasonProgressRequestValidator(), cache);
        Assert.True((await handler.HandleAsync(new(season.Id, 10, "first"), default)).IsSuccess);
        Assert.True((await handler.HandleAsync(new(season.Id, 5, "first"), default)).IsSuccess);
        Assert.True((await handler.HandleAsync(new(season.Id, 0, "other"), default)).IsFailure);
        Assert.True((await handler.HandleAsync(new(season.Id, 0), default)).IsFailure);
        await db.InsertTvSeasonAsync(season);
        var current = Assert.IsType<TvShow>(await db.LoadMediaItemAsync(show.Id));
        Assert.Equal(5, Assert.Single(current.Seasons).CurrentEpisode);
    }
}
