using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CycleServiceTests : IDisposable
{
    private static readonly DateTime Day = new(2025, 5, 20);
    private readonly AppDbContext _db = MediaFixtures.CreateDatabase("Data Source=:memory:");
    private readonly MemoryCache _cache = new(new MemoryCacheOptions());
    private readonly CycleService _service;

    public CycleServiceTests() => _service = new CycleService(_db, _cache);

    public void Dispose()
    {
        _db.Dispose();
        _cache.Dispose();
    }

    [Fact]
    public async Task Book_ArchivesUnknownDatesAndRestoresCorrectedSnapshotWithoutChangingWork()
    {
        var book = new Book
        {
            Title = "Novel",
            Author = "Author",
            CurrentPage = 110,
            TotalPages = 120,
            CurrentChapter = 8,
            TotalChapters = 9,
            CurrentVolume = 1,
            TotalVolumes = 1,
            Score = 9,
            Notes = "Original note",
            WatchedOn = "Reader",
        };
        book.SetStatus(MediaStatus.Completed);
        await _db.SeedMediaAsync(book);
        var original = await ReadAsync(book.Id);
        Assert.Equal(book.Id, original.Current.Id);
        Assert.Null(original.Token);
        Assert.Empty(original.History);
        Assert.Equal(ErrorType.Conflict, (await RemoveAsync(book.Id, original)).Error?.Type);

        var active = Success(await _service.StartAsync(book.Id, new(book.Id, original.Revision, Day), default));
        Assert.NotNull(active.Token);
        Assert.NotEqual(book.Id, active.Current.Id);
        Assert.Equal((int)MediaStatus.InProgress, active.Current.Status);
        Assert.Equal(0, active.Current.Progress.CurrentPage);
        Assert.Equal(0, active.Current.Progress.CurrentChapter);
        Assert.Equal(0, active.Current.Progress.CurrentVolume);
        Assert.Equal(1, active.CompletedCount);
        var old = Assert.Single(active.History);
        Assert.Null(old.StartedAt);
        Assert.Null(old.FinishedAt);
        Assert.Equal(110, old.Progress.CurrentPage);
        Assert.Equal(8, old.Progress.CurrentChapter);
        Assert.Equal(1, old.Progress.CurrentVolume);
        Assert.Equal("Reader", old.Progress.WatchedOn);
        var edit = new CorrectCycleRequest(active.Current.Id, active.Revision, old.Status,
            Day.AddDays(-30), Day.AddDays(-1), old.Progress with { CurrentPage = 120 });
        Assert.Equal(ErrorType.Validation, (await _service.CorrectAsync(book.Id, old.Id,
            edit with { FinishedAt = Day.AddDays(1) }, default)).Error?.Type);
        Assert.Equal(ErrorType.Validation, (await _service.CorrectAsync(book.Id, old.Id,
            edit with { Progress = old.Progress with { CurrentPage = 121 } }, default)).Error?.Type);
        var updated = Success(await _service.CorrectAsync(book.Id, old.Id, edit, default));
        Assert.Equal(0, updated.Current.Progress.CurrentPage);
        Assert.Equal(120, Assert.Single(updated.History).Progress.CurrentPage);
        Assert.Equal(ErrorType.Conflict, (await RemoveAsync(book.Id, active)).Error?.Type);
        Assert.Equal(1L, await ScalarAsync("SELECT count(*) FROM Events WHERE CycleId IS NOT NULL"));

        var restored = Success(await RemoveAsync(book.Id, updated));
        Assert.Equal(book.Id, restored.Current.Id);
        Assert.NotNull(restored.Token);
        Assert.NotEqual(active.Token, restored.Token);
        Assert.Empty(restored.History);
        var read = Assert.IsType<Book>(await _db.LoadMediaItemAsync(book.Id));
        Assert.Equal(120, read.CurrentPage);
        Assert.Equal(8, read.CurrentChapter);
        Assert.Equal(1, read.CurrentVolume);
        Assert.Equal("Reader", read.WatchedOn);
        Assert.Equal(Day.AddDays(-1), read.FinishedAt);
        Assert.Equal(9, read.Score);
        Assert.Equal("Original note", read.Notes);
        Assert.Equal(1L, await ScalarAsync("SELECT count(*) FROM Events WHERE CycleId IS NULL"));
        Assert.Equal(ErrorType.Conflict, (await _service.StartAsync(book.Id, new(book.Id, original.Revision, Day), default)).Error?.Type);
    }

    [Theory]
    [InlineData(MediaStatus.Planned)]
    [InlineData(MediaStatus.InProgress)]
    [InlineData(MediaStatus.OnHold)]
    [InlineData(MediaStatus.Dropped)]
    public async Task Start_DoesNotReplaceAnUnfinishedFirstPeriod(MediaStatus status)
    {
        var movie = new Movie { Title = "Film" };
        movie.SetStatus(status);
        await _db.SeedMediaAsync(movie);
        var page = await ReadAsync(movie.Id);
        var result = await _service.StartAsync(movie.Id, new(movie.Id, page.Revision, Day, true), default);
        Assert.Equal(ErrorType.Conflict, result.Error?.Type);
        Assert.Empty((await ReadAsync(movie.Id)).History);
    }

    [Fact]
    public async Task Movies_CompleteDatedRepeatPageAndDeleteOnlyTheTargetWork()
    {
        var film = new Movie { Title = "Film", DurationMinutes = 90, FinishedAt = Day };
        var other = new Movie { Title = "Film" };
        film.SetStatus(MediaStatus.Completed);
        other.SetStatus(MediaStatus.Completed);
        await _db.SeedMediaAsync(film, other);
        var page = await ReadAsync(film.Id);
        Assert.Equal(ErrorType.Validation, (await _service.StartAsync(film.Id,
            new(film.Id, page.Revision, Day.AddDays(-1), true), default)).Error?.Type);
        for (var i = 0; i < 24; i++)
            page = Success(await _service.StartAsync(film.Id, new(page.Current.Id, page.Revision, Day.AddDays(i), true), default));
        Assert.Equal(25, page.CompletedCount);
        Assert.Equal(24, page.Total);
        Assert.Equal(20, page.History.Length);
        Assert.Null(page.Current.StartedAt);
        Assert.Equal(Day.AddDays(23), page.Current.FinishedAt);
        var last = Success(await _service.ReadAsync(film.Id, 20, 20, default));
        Assert.Equal(new[] { 4, 3, 2, 1 }, last.History.Select(c => c.Ordinal));
        Assert.Equal(0L, await ScalarAsync("SELECT count(*) FROM Events"));
        Assert.Equal(ErrorType.Validation, (await _service.ReadAsync(film.Id, 0, 101, default)).Error?.Type);
        Assert.Equal(ErrorType.Conflict, (await _service.RemoveAsync(film.Id, last.History[0].Id,
            new(page.Current.Id, page.Revision), default)).Error?.Type);
        var otherPage = await StartAsync(other.Id);
        Assert.Equal(ErrorType.NotFound, (await _service.CorrectAsync(other.Id, film.Id,
            new(otherPage.Current.Id, otherPage.Revision, 4, null, null, page.Current.Progress), default)).Error?.Type);
        Assert.Equal(1, await _db.DeleteMediaItemAsync(film.Id));
        Assert.Equal(1L, await ScalarAsync("SELECT count(*) FROM ConsumptionCycles"));
        Assert.Equal(other.Id, Assert.Single((await ReadAsync(other.Id)).History).Id);
        Assert.Null(await ScalarAsync("PRAGMA foreign_key_check"));
    }

    [Fact]
    public async Task Television_RollsBackParentArchiveAndChildrenWhenSecondResetFails()
    {
        var first = new TvSeason { Title = "First", SeasonNumber = 1, TotalEpisodes = 10, Notes = "Keep" };
        var second = new TvSeason { Title = "Second", SeasonNumber = 2, TotalEpisodes = 6 };
        first.SetEpisode(10);
        second.SetEpisode(6);
        var show = new TvShow { Title = "Series", Seasons = [first, second], IsAnime = true };
        show.SetStatus(MediaStatus.Completed);
        await _db.SeedMediaAsync(show);
        var previous = await ReadAsync(show.Id);
        await _db.ExecuteFixtureSqlAsync("""
            CREATE TRIGGER Fault BEFORE UPDATE OF CurrentEpisode ON TvSeasons WHEN NEW.SeasonNumber = 2
            BEGIN SELECT RAISE(ABORT, 'fixture fault'); END;
            """);
        await Assert.ThrowsAsync<SqliteException>(() => _service.StartAsync(show.Id,
            new(show.Id, previous.Revision, Day), default));
        var after = await ReadAsync(show.Id);
        Assert.Equal(previous.Revision, after.Revision);
        Assert.Equal(10, after.Current.Progress.Seasons[0].CurrentEpisode);
        Assert.Empty(after.History);
        Assert.Equal(0L, await ScalarAsync("SELECT count(*) FROM ConsumptionCycles"));

        await _db.ExecuteFixtureSqlAsync("DROP TRIGGER Fault");
        var page = await StartAsync(show.Id);
        Assert.All(page.Current.Progress.Seasons, s => Assert.Equal(0, s.CurrentEpisode));
        var progress = Assert.Single(page.History).Progress;
        var changed = progress with { Seasons = [progress.Seasons[0] with { CurrentEpisode = 5 }, progress.Seasons[1]] };
        var edit = new CorrectCycleRequest(page.Current.Id, page.Revision, 4, null, null, changed);
        var swapped = changed with { Seasons = [progress.Seasons[1], progress.Seasons[0]] };
        Assert.Equal(ErrorType.Validation, (await _service.CorrectAsync(show.Id, show.Id,
            edit with { Progress = swapped }, default)).Error?.Type);
        page = Success(await _service.CorrectAsync(show.Id, show.Id, edit, default));
        Assert.Equal(0, page.CompletedCount);
        Success(await RemoveAsync(show.Id, page));
        var restored = Assert.IsType<TvShow>(await _db.LoadMediaItemAsync(show.Id));
        Assert.Equal(5, restored.Seasons[0].CurrentEpisode);
        Assert.Equal(MediaStatus.InProgress, restored.Seasons[0].Status);
        Assert.Equal("Keep", restored.Seasons[0].Notes);
        Assert.Equal(6, restored.Seasons[1].CurrentEpisode);
    }

    [Fact]
    public async Task Manga_ResetsIndividualVolumesAndRejectsRemovalAfterShapeChange()
    {
        var volume = new MangaVolume { Title = "One", VolumeNumber = 1 };
        volume.ApplyCounters(80, 80, 8, 8);
        volume.ApplyStatus(MediaStatus.Completed);
        var manga = new Manga { Title = "Collection", CurrentVolume = 1, CurrentChapter = 8, Volumes = [volume] };
        manga.SetStatus(MediaStatus.Completed);
        await _db.SeedMediaAsync(manga);
        var page = await StartAsync(manga.Id);
        var current = Assert.Single(page.Current.Progress.Volumes);
        Assert.Equal(0, current.CurrentPage);
        Assert.Equal(0, current.CurrentChapter);
        var original = Assert.Single(Assert.Single(page.History).Progress.Volumes);
        Assert.Equal(80, original.CurrentPage);
        Assert.Equal(8, original.CurrentChapter);
        await _db.ExecuteFixtureSqlAsync("UPDATE MangaVolumes SET TotalPages = 100");
        var changed = await ReadAsync(manga.Id);
        Assert.True(changed.Revision > page.Revision);
        Assert.Equal(ErrorType.Conflict, (await RemoveAsync(manga.Id, changed)).Error?.Type);
        Assert.Equal(original, Assert.Single(Assert.Single((await ReadAsync(manga.Id)).History).Progress.Volumes));
    }

    [Theory]
    [InlineData(null, 0)]
    [InlineData("Steam", 42)]
    public async Task Games_ResetManualHoursOnlyAndRetainAchievements(string? source, int expected)
    {
        var game = new VideoGame
        {
            Title = "Game",
            Platform = "PC",
            HoursPlayed = 42,
            ExternalSource = source,
            ExternalId = "42",
            UnlockedAchievements = "[\"first\"]",
        };
        game.SetStatus(MediaStatus.Completed);
        await _db.SeedMediaAsync(game);
        var page = await StartAsync(game.Id);
        Assert.Equal(source != null, page.Current.Progress.CumulativeHours);
        Assert.Equal(42, Assert.Single(page.History).Progress.HoursPlayed);
        var repeat = Assert.IsType<VideoGame>(await _db.LoadMediaItemAsync(game.Id));
        Assert.Equal(expected, repeat.HoursPlayed);
        Assert.Equal(game.UnlockedAchievements, repeat.UnlockedAchievements);
    }

    [Fact]
    public async Task StaleRequests_CannotRemoveNewerProgressOrSilentlyReplaceActiveAttempt()
    {
        var book = new Book { Title = "Book", Author = "Author", CurrentPage = 500, TotalPages = 500 };
        book.SetStatus(MediaStatus.Completed);
        await _db.SeedMediaAsync(book);
        var page = await StartAsync(book.Id);
        var release = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var staleRemoval = RemoveAfterProgressAsync();
        Assert.Equal(ErrorType.Conflict, (await _service.StartAsync(book.Id,
            new(page.Current.Id, page.Revision, Day), default)).Error?.Type);
        await _db.ExecuteFixtureSqlAsync("UPDATE MediaItems SET CurrentPage = 72, Status = 4, DropReason = 'other'");
        release.SetResult();
        Assert.Equal(ErrorType.Conflict, (await staleRemoval).Error?.Type);

        var retry = await StartAsync(book.Id);
        Assert.Equal(1, retry.CompletedCount);
        Assert.Equal(72, retry.History[0].Progress.CurrentPage);
        Assert.Equal("other", retry.History[0].Progress.DropReason);
        Assert.Equal((int)MediaStatus.Dropped, retry.History[0].Status);
        Assert.Equal(500, retry.History[1].Progress.CurrentPage);
        Assert.Null(retry.Current.Progress.DropReason);
        Assert.Equal(0, retry.Current.Progress.CurrentPage);

        async Task<Result<CyclePage>> RemoveAfterProgressAsync()
        {
            await release.Task;
            return await RemoveAsync(book.Id, page);
        }
    }

    private async Task<object?> ScalarAsync(string sql)
    {
        using var command = _db.Connection.CreateCommand();
        command.CommandText = sql;
        return await command.ExecuteScalarAsync();
    }

    private async Task<CyclePage> ReadAsync(Guid id) =>
        Success(await _service.ReadAsync(id, 0, 20, default));

    private async Task<CyclePage> StartAsync(Guid id)
    {
        var page = await ReadAsync(id);
        return Success(await _service.StartAsync(id, new(page.Current.Id, page.Revision, Day), default));
    }

    private Task<Result<CyclePage>> RemoveAsync(Guid id, CyclePage page) =>
        _service.RemoveAsync(id, page.Current.Id, new(page.Current.Id, page.Revision), default);

    private static CyclePage Success(Result<CyclePage> result)
    {
        Assert.True(result.IsSuccess, result.Error?.Message);
        return Assert.IsType<CyclePage>(result.Value);
    }
}
