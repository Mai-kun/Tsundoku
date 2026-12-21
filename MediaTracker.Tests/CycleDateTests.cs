using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Features.Media.UpdateMedia;
using MediaTracker.Server.Features.Media.UpdateProgress;
using MediaTracker.Server.Features.Media.UpdateStatus;
using MediaTracker.Server.Features.Seasons.UpdateSeasonProgress;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CycleDateTests
{
    [Fact]
    public async Task Edit_ValidatesOnlyChangedRepeatDatesAndAllowsUnknownAndSameDay()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var day = new DateTime(2025, 1, 1);
        var book = new Book { Title = "Reread", Author = "Author", FinishedAt = day };
        book.SetStatus(MediaStatus.Completed);
        await db.SeedMediaAsync(book);
        var cycles = new CycleService(db, cache);
        var repeat = (await cycles.StartAsync(book.Id, new(book.Id, 0, day.AddDays(2)), default)).Value!;
        var edit = new UpdateMediaHandler(db, new UpdateMediaRequestValidator(), cache);

        var before = await edit.HandleAsync(new(book.Id, new()
        {
            CycleToken = repeat.Token,
            StartedAt = day.AddDays(-1),
            Notes = "rollback",
        }), default);
        Assert.Equal(ErrorType.Validation, before.Error?.Type);
        var reversed = await edit.HandleAsync(new(book.Id, new()
        {
            CycleToken = repeat.Token,
            FinishedAt = day,
        }), default);
        Assert.Equal(ErrorType.Validation, reversed.Error?.Type);
        var unchanged = await db.LoadMediaItemAsync(book.Id);
        Assert.Null(unchanged.Notes);
        Assert.Equal(day.AddDays(2), unchanged.StartedAt);
        Assert.Null(unchanged.FinishedAt);

        Assert.True((await edit.HandleAsync(new(book.Id, new()
        {
            CycleToken = repeat.Token,
            StartedAt = day,
            FinishedAt = day,
        }), default)).IsSuccess);
        Assert.True((await edit.HandleAsync(new(book.Id, new()
        {
            CycleToken = repeat.Token,
            ClearStartedAt = true,
            ClearFinishedAt = true,
        }), default)).IsSuccess);
        var cleared = await db.LoadMediaItemAsync(book.Id);
        Assert.Null(cleared.StartedAt);
        Assert.Null(cleared.FinishedAt);
        var earlier = await edit.HandleAsync(new(book.Id, new()
        {
            CycleToken = repeat.Token,
            FinishedAt = day.AddDays(-1),
        }), default);
        Assert.Equal(ErrorType.Validation, earlier.Error?.Type);

        // A pre-existing inconsistency does not block unrelated maintenance.
        await db.ExecuteFixtureSqlAsync("UPDATE MediaItems SET StartedAt = '2024-01-01'");
        Assert.True((await edit.HandleAsync(new(book.Id, new() { Notes = "safe" }), default)).IsSuccess);
        Assert.Equal(new DateTime(2024, 1, 1), (await db.LoadMediaItemAsync(book.Id)).StartedAt);
    }

    [Fact]
    public async Task OnlyAnAutomaticStampCanUseTheAdjacentCivilDay()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var day = new DateTime(2026, 1, 1);
        var book = new Book { Title = "Novel", Author = "Author", FinishedAt = day };
        book.SetStatus(MediaStatus.Completed);
        await db.SeedMediaAsync(book);
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var cycles = new CycleService(db, cache);
        Assert.True((await cycles.StartAsync(book.Id, new(book.Id, 0, day), default)).IsSuccess);
        using var tx = await db.BeginWriteTransactionAsync(default);
        var active = (await db.LoadMediaItemAsync(book.Id, transaction: tx))!;
        var dates = CycleDates.Capture(active);
        var utc = day.AddHours(-2);
        active.ChangeStatus(MediaStatus.Completed, utc);
        Assert.Equal(ErrorType.Validation, (await dates.ValidateAsync(active, tx, default))?.Type);
        Assert.Null(await dates.ValidateAsync(active, tx, default, automatic: true));
        Assert.Equal(day, active.FinishedAt);
        Assert.Equal(day, await CycleDates.PromotionStartAsync(active.Id, 2, utc, tx, default));
    }

    [Fact]
    public async Task StatusAndProgress_DoNotBackdateAcrossFuturePeriodsOrPartiallyUpdateChildren()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var day = new DateTime(9700, 1, 1);
        var season = new TvSeason { Title = "First", SeasonNumber = 1, TotalEpisodes = 12 };
        var show = new TvShow { Title = "Show", Seasons = [season], FinishedAt = day };
        var book = new Book { Title = "Book", Author = "Author", TotalPages = 200, FinishedAt = day };
        show.SetStatus(MediaStatus.Completed);
        book.SetStatus(MediaStatus.Completed);
        await db.SeedMediaAsync(show, book);
        var cycles = new CycleService(db, cache);
        var status = new UpdateStatusHandler(db, new UpdateStatusRequestValidator(), cache);
        foreach (var id in new[] { book.Id, show.Id })
        {
            var original = (await cycles.ReadAsync(id, 0, 1, default)).Value!;
            var repeat = (await cycles.StartAsync(id, new(id, original.Revision, day), default)).Value!;
            var completed = await status.HandleAsync(new(id, MediaStatus.Completed, CycleToken: repeat.Token), default);
            Assert.Equal(ErrorType.Validation, completed.Error?.Type);
            Assert.True((await status.HandleAsync(new(id, MediaStatus.Planned, CycleToken: repeat.Token), default)).IsSuccess);
        }

        var pages = new UpdateProgressHandler(db, new UpdateProgressRequestValidator(), cache);
        var episodes = new UpdateSeasonProgressHandler(db, new UpdateSeasonProgressRequestValidator(), cache);
        var read = await pages.HandleAsync(new(book.Id, 1, CycleToken: (await db.LoadMediaItemAsync(book.Id)).CycleToken), default);
        var watched = await episodes.HandleAsync(new(season.Id, 1, (await db.LoadMediaItemAsync(show.Id)).CycleToken), default);
        Assert.Equal(ErrorType.Validation, read.Error?.Type);
        Assert.Equal(ErrorType.Validation, watched.Error?.Type);
        Assert.Equal(0, Assert.IsType<Book>(await db.LoadMediaItemAsync(book.Id)).CurrentPage);
        Assert.Equal(0, Assert.Single(Assert.IsType<TvShow>(await db.LoadMediaItemAsync(show.Id)).Seasons).CurrentEpisode);
    }
}
