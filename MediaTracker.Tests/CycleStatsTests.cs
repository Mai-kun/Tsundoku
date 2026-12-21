using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CycleStatsTests : IDisposable
{
    private static readonly DateTime Day = new(2025, 1, 1);
    private readonly AppDbContext _db = MediaFixtures.CreateDatabase("Data Source=:memory:");
    private readonly MemoryCache _cache = new(new MemoryCacheOptions());
    private CycleService Cycles => new(_db, _cache);
    private CycleStatsService Stats => new(_db);

    public void Dispose()
    {
        _db.Dispose();
        _cache.Dispose();
    }

    [Fact]
    public async Task PeriodCountsLookBackBeforeTheBoundaryAndRespondToCorrectionsAndRemoval()
    {
        var film = new Movie { Title = "Film", FinishedAt = Day.AddDays(-1), DurationMinutes = 90 };
        film.SetStatus(MediaStatus.Completed);
        await _db.SeedMediaAsync(film);
        var once = await ReadAsync();
        Assert.Equal(1, once.CompletedWorks);
        Assert.Equal(1, once.CompletedCycles);
        Assert.Equal(0, once.RepeatedCompletions);

        var repeat = await RepeatAsync(film.Id, true);
        var year = await ReadAsync(2025, 1);
        Assert.Equal(1, year.CompletedWorks);
        Assert.Equal(1, year.CompletedCycles);
        Assert.Equal(1, year.RepeatedCompletions);
        Assert.Equal(0, (await ReadAsync(2024)).RepeatedCompletions);
        Assert.Equal(0, (await ReadAsync(2025, 2)).CompletedCycles);
        Assert.Equal(180L, year.EstimatedViewingMinutes);

        var past = Assert.Single(repeat.History);
        var revised = Success(await Cycles.CorrectAsync(film.Id, past.Id,
            new(repeat.Current.Id, repeat.Revision, 2, null, Day, past.Progress), default));
        var sameDay = await ReadAsync(2025);
        Assert.Equal(1, sameDay.CompletedWorks);
        Assert.Equal(2, sameDay.CompletedCycles);
        Assert.Equal(1, sameDay.RepeatedCompletions);
        Assert.Equal(0, (await ReadAsync(2024)).CompletedCycles);
        Success(await Cycles.RemoveAsync(film.Id, repeat.Current.Id, new(repeat.Current.Id, revised.Revision), default));
        Assert.Equal(once, await ReadAsync());
    }

    [Fact]
    public async Task PreserveUndatedCompletionsPartialAndDroppedProgressWithoutInventingActivity()
    {
        var book = new Book { Title = "Book", Author = "Author", CurrentPage = 80, TotalPages = 100 };
        book.SetStatus(MediaStatus.Completed);
        await _db.SeedMediaAsync(book);
        await RepeatAsync(book.Id);
        await _db.ExecuteFixtureSqlAsync("UPDATE MediaItems SET CurrentPage = 3");
        var reading = await ReadAsync();
        Assert.Equal(83L, reading.LifetimePages);
        Assert.Equal(1, reading.CompletedWorks);
        Assert.Equal(1, reading.UndatedCompletions);
        Assert.Equal(0, (await ReadAsync(2025)).CompletedWorks);
        Assert.Null(reading.EstimatedViewingMinutes);

        await _db.ExecuteFixtureSqlAsync("UPDATE MediaItems SET Status = 4, FinishedAt = '2025-01-01'");
        var repeat = await RepeatAsync(book.Id);
        var dropped = await ReadAsync(2025);
        Assert.Equal(1, dropped.DroppedCycles);
        Assert.Equal(83L, dropped.LifetimePages);
        var past = repeat.History[1];
        Success(await Cycles.CorrectAsync(book.Id, past.Id,
            new(repeat.Current.Id, repeat.Revision, 4, null, null, past.Progress with { CurrentPage = 90 }), default));
        await _db.ExecuteFixtureSqlAsync("UPDATE MediaItems SET Status = 2, FinishedAt = '2025-03-01'");
        var corrected = await ReadAsync();
        Assert.Equal(1, corrected.CompletedCycles);
        Assert.Equal(0, corrected.RepeatedCompletions);
        Assert.Equal(93L, corrected.LifetimePages);
        Assert.Equal(0, corrected.UndatedCompletions);
    }

    [Fact]
    public async Task AggregateSnapshotUnitsOnceAndKeepSourceLifetimeTotalsSeparate()
    {
        var season = new TvSeason { Title = "Season", SeasonNumber = 1, TotalEpisodes = 5 };
        season.SetEpisode(5);
        var volume = new MangaVolume { Title = "Volume", VolumeNumber = 1 };
        volume.ApplyCounters(80, 80, 8, 8);
        MediaItem[] works =
        [
            new TvShow { Title = "Series", IsAnime = true, Seasons = [season], EpisodeDurationMinutes = 23 },
            new Manga { Title = "Collection", CurrentVolume = 1, CurrentChapter = 8, Volumes = [volume] },
            new VideoGame { Title = "Manual", Platform = "PC", HoursPlayed = 8 },
            new VideoGame { Title = "Steam", Platform = "PC", HoursPlayed = 12, ExternalSource = "Steam", ExternalId = "42" },
        ];
        foreach (var work in works)
        {
            work.SetStatus(MediaStatus.Completed);
            await _db.SeedMediaAsync(work);
            await RepeatAsync(work.Id);
        }
        await _db.ExecuteFixtureSqlAsync("""
            UPDATE TvSeasons SET CurrentEpisode = 1;
            UPDATE MediaItems SET TvShow_EpisodeDurationMinutes = 30 WHERE MediaType = 'TvShow';
            UPDATE MediaItems SET HoursPlayed = HoursPlayed + 2 WHERE MediaType = 'Game';
            """);
        var totals = await ReadAsync();
        Assert.Equal(4, totals.CompletedWorks);
        Assert.Equal(6L, totals.LifetimeEpisodes);
        Assert.Equal(145L, totals.EstimatedViewingMinutes);
        Assert.Equal(8L, totals.LifetimeChapters);
        Assert.Equal(1L, totals.LifetimeVolumes);
        Assert.Equal(80L, totals.LifetimePages);
        Assert.Equal(10L, totals.ManualGameHours);
        Assert.Equal(14L, totals.SteamHours);
    }

    [Fact]
    public async Task MissingYearOrInvalidMonthIsRejected()
    {
        Assert.Equal(ErrorType.Validation, (await Stats.ReadAsync(null, 1, default)).Error?.Type);
        Assert.Equal(ErrorType.Validation, (await Stats.ReadAsync(2025, 13, default)).Error?.Type);
    }

    private async Task<CycleStats> ReadAsync(int? year = null, int? month = null) =>
        Success(await Stats.ReadAsync(year, month, default));

    private async Task<CyclePage> RepeatAsync(Guid id, bool complete = false)
    {
        var page = Success(await Cycles.ReadAsync(id, 0, 20, default));
        return Success(await Cycles.StartAsync(id, new(page.Current.Id, page.Revision, Day, complete), default));
    }

    private static T Success<T>(Result<T> result)
    {
        Assert.True(result.IsSuccess, result.Error?.Message);
        return Assert.IsType<T>(result.Value);
    }
}
