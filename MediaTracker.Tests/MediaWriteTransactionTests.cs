using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.CreateMedia;
using MediaTracker.Server.Features.Media.UpdateMedia;
using MediaTracker.Server.Features.Media.UpdateProgress;
using MediaTracker.Server.Features.Media.UpdateStatus;
using MediaTracker.Server.Features.Seasons.UpdateSeasonProgress;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Persistence.Franchises;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class MediaWriteTransactionTests : IDisposable
{
    private static readonly DateTime OriginalTime = new(2025, 1, 2, 0, 0, 0, DateTimeKind.Utc);
    private const string Failure = "deliberately rejected media write";
    private readonly DirectoryInfo _root = Directory.CreateTempSubdirectory("tsundoku-media-writes-");
    private readonly MemoryCache _cache = new(new MemoryCacheOptions());

    [Fact]
    public async Task StatusChange_RollsBackShowAndSeasonResetWhenHistoryFails()
    {
        Guid showId;
        await using (var db = await OpenAsync())
        {
            var show = await SeedShowAsync(db, MediaStatus.Completed);
            showId = show.Id;
            await RejectWriteAsync(db, "INSERT", "Events", $"NEW.Type = {(int)MediaEventType.StatusChanged}");
            var handler = new UpdateStatusHandler(db, new UpdateStatusRequestValidator(), _cache);

            await AssertRejectedAsync(() => handler.HandleAsync(new(showId, MediaStatus.Planned), default));
        }

        await using var reopened = await OpenAsync();
        var persisted = Assert.IsType<TvShow>(await reopened.LoadMediaItemAsync(showId));
        Assert.Equal(MediaStatus.Completed, persisted.Status);
        Assert.Equal(OriginalTime, persisted.StartedAt);
        Assert.Equal(OriginalTime, persisted.FinishedAt);
        Assert.Equal(OriginalTime, persisted.LastActivityAt);
        Assert.Equal(6, persisted.TotalEpisodesWatched);
        Assert.All(persisted.Seasons, season => Assert.Equal(MediaStatus.Completed, season.Status));
        Assert.Empty(await reopened.GetMediaEventsAsync(showId));
    }

    [Theory]
    [InlineData(MediaStatus.Planned)]
    [InlineData(MediaStatus.Dropped)]
    public async Task StatusChange_PersistsSeasonResetsAndARepeatedRequestDoesNotDuplicateHistory(MediaStatus next)
    {
        Guid showId;
        await using (var db = await OpenAsync())
        {
            showId = (await SeedShowAsync(db, MediaStatus.Completed)).Id;
            var handler = new UpdateStatusHandler(db, new UpdateStatusRequestValidator(), _cache);
            Assert.True((await handler.HandleAsync(new(showId, next, "Paused watching", "Kept on record"), default)).IsSuccess);
            Assert.True((await handler.HandleAsync(new(showId, next), default)).IsSuccess);
        }

        await using var reopened = await OpenAsync();
        var persisted = Assert.IsType<TvShow>(await reopened.LoadMediaItemAsync(showId));
        Assert.Equal(next, persisted.Status);
        Assert.Equal(0, persisted.TotalEpisodesWatched);
        Assert.All(persisted.Seasons, season => Assert.Equal(MediaStatus.Planned, season.Status));
        Assert.Equal(next == MediaStatus.Dropped ? OriginalTime : null, persisted.StartedAt);
        Assert.Equal(next == MediaStatus.Dropped ? OriginalTime : null, persisted.FinishedAt);
        Assert.Equal(next == MediaStatus.Dropped ? "Paused watching" : null, persisted.DropReason);
        Assert.Equal(next == MediaStatus.Dropped ? "Kept on record" : null, persisted.DropNotes);
        var evt = Assert.Single(await reopened.GetMediaEventsAsync(showId));
        Assert.Equal(MediaEventType.StatusChanged, evt.Type);
        Assert.Equal("Completed", evt.OldValue);
        Assert.Equal(next.ToString(), evt.NewValue);
    }

    [Fact]
    public async Task Create_RollsBackParentFirstSeasonAndAddedHistoryWhenSecondSeasonFails()
    {
        using var paths = new AppPaths(_root.FullName, hasExplicitDataDir: true, isDevSandbox: false);
        using var http = new HttpClient();
        var storage = new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance);
        var jobs = new JobManager();
        var request = new CreateMediaRequest
        {
            Type = "tvshow",
            Title = "Atomic create",
            ExternalId = "test-id",
            ExternalSource = "tmdb",
            Seasons =
            [
                new CreateSeasonRequest { SeasonNumber = 1, Title = "First", TotalEpisodes = 3 },
                new CreateSeasonRequest { SeasonNumber = 2, Title = "Second", TotalEpisodes = 3 },
            ],
        };

        await using (var db = await OpenAsync())
        {
            await RejectWriteAsync(db, "INSERT", "TvSeasons", "NEW.SeasonNumber = 2");
            var handler = new CreateMediaHandler(db, new CreateMediaRequestValidator(), storage,
                new FranchiseService(), jobs, _cache);
            await AssertRejectedAsync(() => handler.HandleAsync(new(request), default));
        }

        await using (var reopened = await OpenAsync())
        {
            Assert.Equal(0, await ReadIntAsync(reopened, "SELECT COUNT(*) FROM MediaItems"));
            Assert.Equal(0, await ReadIntAsync(reopened, "SELECT COUNT(*) FROM TvSeasons"));
            Assert.Empty(await reopened.GetMediaEventsAsync());
            Assert.Empty(jobs.GetSnapshot());

            await reopened.Database.ExecuteSqlRawAsync("DROP TRIGGER RejectMediaWrite");
            var handler = new CreateMediaHandler(reopened, new CreateMediaRequestValidator(), storage,
                new FranchiseService(), jobs, _cache);
            Assert.True((await handler.HandleAsync(new(request), default)).IsSuccess);
        }

        await using var afterRetry = await OpenAsync();
        Assert.Equal(1, await ReadIntAsync(afterRetry, "SELECT COUNT(*) FROM MediaItems"));
        Assert.Equal(2, await ReadIntAsync(afterRetry, "SELECT COUNT(*) FROM TvSeasons"));
        Assert.Equal(MediaEventType.Added, Assert.Single(await afterRetry.GetMediaEventsAsync()).Type);
        Assert.Single(jobs.GetSnapshot());
    }

    [Theory]
    [InlineData("TvSeasons", "SeasonNumber")]
    [InlineData("MangaVolumes", "VolumeNumber")]
    public async Task Edit_RollsBackParentAndHistoryWhenSecondChildFails(string table, string childNumber)
    {
        Guid id;
        var request = new UpdateMediaRequest { Title = "Changed", Status = MediaStatus.Planned, Score = 9 };
        await using (var db = await OpenAsync())
        {
            id = table == "TvSeasons"
                ? (await SeedShowAsync(db, MediaStatus.Completed)).Id
                : (await SeedMangaAsync(db)).Id;

            await RejectWriteAsync(db, "UPDATE", table, $"NEW.{childNumber} = 2");
            var handler = new UpdateMediaHandler(db, new UpdateMediaRequestValidator(), _cache);
            await AssertRejectedAsync(() => handler.HandleAsync(new(id, request), default));
        }

        await using (var reopened = await OpenAsync())
        {
            var item = Assert.IsAssignableFrom<MediaItem>(await reopened.LoadMediaItemAsync(id));
            Assert.Equal("Original", item.Title);
            Assert.Equal(5, item.Score);
            Assert.Equal(MediaStatus.Completed, item.Status);
            Assert.Equal(OriginalTime, item.LastActivityAt);
            if (item is TvShow show)
            {
                Assert.Equal(6, show.TotalEpisodesWatched);
            }
            else
            {
                var manga = Assert.IsType<Manga>(item);
                Assert.Equal(4, manga.CurrentChapter);
                Assert.Equal(2, manga.CurrentVolume);
                Assert.Equal(2, manga.Volumes.Count);
            }
            Assert.Empty(await reopened.GetMediaEventsAsync(id));

            await reopened.Database.ExecuteSqlRawAsync("DROP TRIGGER RejectMediaWrite");
            var handler = new UpdateMediaHandler(reopened, new UpdateMediaRequestValidator(), _cache);
            Assert.True((await handler.HandleAsync(new(id, request), default)).IsSuccess);
            Assert.True((await handler.HandleAsync(new(id, request), default)).IsSuccess);
        }

        await using var afterRetry = await OpenAsync();
        var updated = Assert.IsAssignableFrom<MediaItem>(await afterRetry.LoadMediaItemAsync(id));
        Assert.Equal("Changed", updated.Title);
        Assert.Equal(MediaStatus.Planned, updated.Status);
        Assert.Equal(9, updated.Score);
        Assert.Equal(OriginalTime, updated.StartedAt);
        Assert.Equal(OriginalTime, updated.FinishedAt);
        var events = await afterRetry.GetMediaEventsAsync(id);
        Assert.Single(events, e => e.Type == MediaEventType.StatusChanged);
        Assert.Single(events, e => e.Type == MediaEventType.ScoreChanged);
        Assert.Single(events, e => e.Type == MediaEventType.ProgressChanged);
        Assert.Equal(3, events.Count);
    }

    [Theory]
    [InlineData("book", null, "CurrentPage", "стр.")]
    [InlineData("novel", null, "CurrentChapter", "гл.")]
    [InlineData("book", "volumes", "CurrentVolume", "т.")]
    [InlineData("manga", null, "CurrentChapter", "гл.")]
    [InlineData("game", null, "HoursPlayed", "ч.")]
    public async Task Progress_RollsBackCounterAndPromotionWhenProgressHistoryFails(
        string type, string? bookUnit, string counter, string suffix)
    {
        MediaItem item = type switch
        {
            "book" => new Book { Title = "Book", Author = "Author", CurrentVolume = 0, TotalPages = 4, TotalVolumes = 4 },
            "novel" => new Book { Title = "Novel", Author = "Author", Format = "web_novel", CurrentChapter = 0, TotalChapters = 4 },
            "manga" => new Manga { Title = "Manga", CurrentChapter = 0, TotalChapters = 4 },
            "game" => new VideoGame { Title = "Game", Platform = "PC", HoursPlayed = 0 },
            _ => throw new ArgumentOutOfRangeException(nameof(type)),
        };
        item.Status = MediaStatus.OnHold;
        item.LastActivityAt = OriginalTime;

        await using (var db = await OpenAsync())
        {
            await db.InsertMediaItemAsync(item);
            await RejectWriteAsync(db, "INSERT", "Events", $"NEW.Type = {(int)MediaEventType.ProgressChanged}");
            var handler = new UpdateProgressHandler(db, new UpdateProgressRequestValidator(), _cache);
            await AssertRejectedAsync(() => handler.HandleAsync(new(item.Id, 1, bookUnit), default));
        }

        await using (var reopened = await OpenAsync())
        {
            var persisted = Assert.IsAssignableFrom<MediaItem>(await reopened.LoadMediaItemAsync(item.Id));
            Assert.Equal(MediaStatus.OnHold, persisted.Status);
            Assert.Equal(OriginalTime, persisted.LastActivityAt);
            Assert.Null(persisted.StartedAt);
            Assert.Equal(0, await ReadIntAsync(reopened, $"SELECT {counter} FROM MediaItems"));
            Assert.Empty(await reopened.GetMediaEventsAsync(item.Id));

            await reopened.Database.ExecuteSqlRawAsync("DROP TRIGGER RejectMediaWrite");
            var handler = new UpdateProgressHandler(reopened, new UpdateProgressRequestValidator(), _cache);
            Assert.True((await handler.HandleAsync(new(item.Id, 1, bookUnit), default)).IsSuccess);
            Assert.True((await handler.HandleAsync(new(item.Id, 1, bookUnit), default)).IsSuccess);
        }

        await using var afterRetry = await OpenAsync();
        var promoted = Assert.IsAssignableFrom<MediaItem>(await afterRetry.LoadMediaItemAsync(item.Id));
        Assert.Equal(MediaStatus.InProgress, promoted.Status);
        Assert.NotNull(promoted.StartedAt);
        Assert.Equal(1, await ReadIntAsync(afterRetry, $"SELECT {counter} FROM MediaItems"));
        var events = await afterRetry.GetMediaEventsAsync(item.Id);
        Assert.Equal(2, events.Count);
        Assert.Equal("OnHold", Assert.Single(events, e => e.Type == MediaEventType.StatusChanged).OldValue);
        var progress = Assert.Single(events, e => e.Type == MediaEventType.ProgressChanged);
        Assert.Equal($"0 {suffix}", progress.OldValue);
        Assert.Equal($"1 {suffix}", progress.NewValue);
    }

    [Fact]
    public async Task SeasonProgress_RollsBackSeasonParentAndProgressHistoryWhenStatusHistoryFails()
    {
        Guid showId;
        Guid seasonId;
        await using (var db = await OpenAsync())
        {
            var show = await SeedShowAsync(db, MediaStatus.Planned);
            showId = show.Id;
            seasonId = show.Seasons[0].Id;
            await RejectWriteAsync(db, "INSERT", "Events", $"NEW.Type = {(int)MediaEventType.StatusChanged}");
            var handler = new UpdateSeasonProgressHandler(db, new UpdateSeasonProgressRequestValidator(), _cache);
            await AssertRejectedAsync(() => handler.HandleAsync(new(seasonId, 1), default));
        }

        await using (var reopened = await OpenAsync())
        {
            var persisted = Assert.IsType<TvShow>(await reopened.LoadMediaItemAsync(showId));
            Assert.Equal(MediaStatus.Planned, persisted.Status);
            Assert.Equal(MediaStatus.Planned, persisted.Seasons[0].Status);
            Assert.Equal(0, persisted.TotalEpisodesWatched);
            Assert.Equal(OriginalTime, persisted.LastActivityAt);
            Assert.Null(persisted.StartedAt);
            Assert.Empty(await reopened.GetMediaEventsAsync(showId));

            await reopened.Database.ExecuteSqlRawAsync("DROP TRIGGER RejectMediaWrite");
            var handler = new UpdateSeasonProgressHandler(reopened, new UpdateSeasonProgressRequestValidator(), _cache);
            Assert.True((await handler.HandleAsync(new(seasonId, 1), default)).IsSuccess);
            Assert.True((await handler.HandleAsync(new(seasonId, 1), default)).IsSuccess);
        }

        await using var afterRetry = await OpenAsync();
        var promoted = Assert.IsType<TvShow>(await afterRetry.LoadMediaItemAsync(showId));
        Assert.Equal(MediaStatus.InProgress, promoted.Status);
        Assert.Equal(MediaStatus.InProgress, promoted.Seasons[0].Status);
        Assert.Equal(1, promoted.TotalEpisodesWatched);
        var events = await afterRetry.GetMediaEventsAsync(showId);
        Assert.Equal(2, events.Count);
        Assert.Equal("InProgress", Assert.Single(events, e => e.Type == MediaEventType.StatusChanged).NewValue);
        Assert.Equal("S1 E1", Assert.Single(events, e => e.Type == MediaEventType.ProgressChanged).NewValue);
    }

    private async Task<AppDbContext> OpenAsync()
    {
        var db = new AppDbContext($"Data Source={Path.Combine(_root.FullName, "tracker.db")};Pooling=False");
        await db.Database.EnsureCreatedAsync();
        return db;
    }

    private static async Task<TvShow> SeedShowAsync(AppDbContext db, MediaStatus status)
    {
        var show = new TvShow { Title = "Original", Status = status, Score = 5, LastActivityAt = OriginalTime };
        if (status == MediaStatus.Completed)
        {
            show.StartedAt = OriginalTime;
            show.FinishedAt = OriginalTime;
        }
        await db.InsertMediaItemAsync(show);
        for (var number = 1; number <= 2; number++)
        {
            var season = new TvSeason
            {
                Title = $"Season {number}",
                SeasonNumber = number,
                TotalEpisodes = 3,
                TvShowId = show.Id
            };
            if (status == MediaStatus.Completed)
                season.MarkCompleted();
            await db.InsertTvSeasonAsync(season);
            show.Seasons.Add(season);
        }
        return show;
    }

    private static async Task<Manga> SeedMangaAsync(AppDbContext db)
    {
        var manga = new Manga
        {
            Title = "Original",
            Status = MediaStatus.Completed,
            Score = 5,
            CurrentChapter = 4,
            CurrentVolume = 2,
            StartedAt = OriginalTime,
            FinishedAt = OriginalTime,
            LastActivityAt = OriginalTime
        };
        await db.InsertMediaItemAsync(manga);
        for (var number = 1; number <= 2; number++)
        {
            await db.InsertMangaVolumeAsync(new MangaVolume { VolumeNumber = number, Title = $"Volume {number}", MangaId = manga.Id });
        }
        return manga;
    }

    private static async Task<int> ReadIntAsync(AppDbContext db, string sql)
    {
        await using var command = db.Connection.CreateCommand();
        command.CommandText = sql;
        return Convert.ToInt32(await command.ExecuteScalarAsync());
    }

    private static Task RejectWriteAsync(AppDbContext db, string operation, string table, string condition) =>
        db.Database.ExecuteSqlRawAsync($"""
            CREATE TRIGGER RejectMediaWrite BEFORE {operation} ON {table}
            WHEN {condition}
            BEGIN
                SELECT RAISE(ABORT, '{Failure}');
            END;
            """);

    private static async Task AssertRejectedAsync(Func<Task> write)
    {
        var error = await Assert.ThrowsAsync<SqliteException>(write);
        Assert.Contains(Failure, error.Message);
    }

    public void Dispose()
    {
        _cache.Dispose();
        _root.Delete(recursive: true);
    }
}
