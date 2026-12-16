using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.DeleteMedia;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Settings.ResetData;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class MediaDeletionIntegrityTests : IDisposable
{
    private readonly DirectoryInfo root = Directory.CreateTempSubdirectory("tsundoku-delete-");
    private string ConnectionString => $"Data Source={Path.Combine(root.FullName, "test.db")};Pooling=False";

    public void Dispose() => root.Delete(true);

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task FailureBeforeParentDeleteRollsBackChildrenAndPreservesAssetsAndCache(bool bulk)
    {
        using var paths = new AppPaths(root.FullName, isDevelopment: true, isDevSandbox: false);
        using var db = MediaFixtures.CreateDatabase(ConnectionString);
        using var cache = new MemoryCache(new MemoryCacheOptions());
        using var search = new SearchCacheService(paths);
        using var http = new HttpClient();
        var storage = new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance);
        var show = new TvShow
        {
            Title = "Series",
            CoverUrl = "/covers/legacy.webp",
            LinkedSourcesJson = "[]",
            SyncStatus = SyncStatus.Syncing,
            Seasons = [new TvSeason { Title = "Season", SeasonNumber = 1, EpisodesData = "[]" }],
        };
        var franchise = new Franchise
        {
            Id = Guid.NewGuid(),
            Name = "Saga",
            IsUserConfirmed = true,
            PrimaryCoverMediaId = show.Id,
        };
        show.FranchiseId = franchise.Id;
        await db.CreateFranchiseAsync(franchise);
        var film = new Movie { Title = "Film" };
        await db.SeedMediaAsync(show, film);
        var list = new CustomList { Name = "Favorites" };
        await db.CreateCustomListAsync(list);
        await db.AddCustomListItemAsync(list.Id, show.Id);
        await db.InsertMediaEventAsync(new MediaEvent { MediaId = show.Id, Type = MediaEventType.StatusChanged });
        var cover = Path.Combine(Directory.CreateDirectory(paths.CoversDirectory).FullName, "legacy.webp");
        var folder = Directory.CreateDirectory(Path.Combine(paths.MediaDirectory, show.Id.ToString()));
        var attachment = Path.Combine(folder.FullName, "icon.webp");
        await File.WriteAllTextAsync(cover, "cover");
        await File.WriteAllTextAsync(attachment, "attachment");

        var media = new GetMediaListHandler(db, cache);
        var query = new GetMediaListQuery(IncludeGroupMembers: true);
        Assert.Equal(2, (await media.HandleWithCountAsync(query, default)).TotalCount);
        var version = MediaListCache.Version;
        var single = new DeleteMediaHandler(db, storage, cache, paths: paths);
        var categories = new ResetDataHandler(db, paths, Options.Create(new ExternalApiOptions()), cache, search, storage);
        Task<Result> Delete(CancellationToken ct) => bulk
            ? categories.ResetCategoriesAsync(new() { ["movie"] = 1, ["tvshow"] = 1 }, ct)
            : single.HandleAsync(new DeleteMediaCommand(show.Id), ct);

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => Delete(new CancellationToken(true)));
        await db.ExecuteFixtureSqlAsync("""
            CREATE TRIGGER stop_delete BEFORE DELETE ON MediaItems WHEN OLD.MediaType = 'TvShow'
            BEGIN SELECT RAISE(ABORT, 'stop after children'); END;
            """);
        var error = await Assert.ThrowsAsync<SqliteException>(() => Delete(default));
        Assert.Contains("stop after children", error.Message);
        Assert.Equal(version, MediaListCache.Version);
        using (var observer = new AppDbContext(ConnectionString))
        {
            var stored = Assert.IsType<TvShow>(await observer.LoadMediaItemAsync(show.Id));
            Assert.Equal((1, 1, 1, true, true),
                (stored.Seasons.Count, (await observer.GetMediaEventsAsync(show.Id)).Count,
                    (await observer.GetCustomListItemsAsync(list.Id, default)).Count, File.Exists(cover), File.Exists(attachment)));
            Assert.NotNull(await observer.LoadMediaItemAsync(film.Id));
            Assert.Equal(SyncStatus.Syncing, stored.SyncStatus);
            Assert.Equal(show.LinkedSourcesJson, stored.LinkedSourcesJson);
            Assert.Equal("[]", stored.Seasons[0].EpisodesData);
            Assert.Equal(franchise.Id, stored.FranchiseId);
            Assert.Equal(show.Id, (await observer.GetFranchiseByNameAsync(franchise.Name))!.PrimaryCoverMediaId);
            await AssertIntegrityAsync(observer);
        }

        await db.ExecuteFixtureSqlAsync("DROP TRIGGER stop_delete;");
        using var sync = new AppDbContext(ConnectionString);
        var stale = Assert.IsType<TvShow>(await sync.LoadMediaItemAsync(show.Id));
        var jobs = new JobManager(releaseSync: (manager, ids) => MediaSyncRecovery.Release(sync, manager, ids));
        var job = jobs.EnqueueMedia(show.Id, show.Title, (_, _, _) => Task.CompletedTask, [show.Id]);
        var (_, token) = (await jobs.TakeAsync(highPriority: false))!.Value;
        Assert.True((await Delete(default)).IsSuccess);
        Assert.Equal(bulk ? 0 : 1, (await media.HandleWithCountAsync(query, default)).TotalCount);
        Assert.False(File.Exists(cover));
        Assert.False(File.Exists(attachment));
        var afterDelete = MediaListCache.Version;
        Assert.False((await single.HandleAsync(new DeleteMediaCommand(show.Id), default)).IsSuccess);
        Assert.Equal(afterDelete, MediaListCache.Version);

        // The metadata worker read before deletion and resumes writing on its own connection.
        stale.SyncStatus = SyncStatus.Ready;
        Assert.Equal(0, await sync.UpdateMediaItemAsync(stale));
        var orphan = await Assert.ThrowsAsync<SqliteException>(() => sync.InsertTvSeasonAsync(stale.Seasons.Single()));
        Assert.Equal(787, orphan.SqliteExtendedErrorCode);
        MediaSyncRecovery.Release(sync, jobs, [show.Id], token, finalBatch: true);
        await jobs.FinishAsync(job, null, null);
        Assert.Equal(afterDelete, MediaListCache.Version);

        using var reopened = new AppDbContext(ConnectionString);
        Assert.Null(await reopened.LoadMediaItemAsync(show.Id));
        Assert.Empty(await reopened.GetMediaEventsAsync(show.Id));
        Assert.Empty(await reopened.GetCustomListItemsAsync(list.Id, default));
        Assert.Null((await reopened.GetFranchiseByNameAsync(franchise.Name))!.PrimaryCoverMediaId);
        await AssertIntegrityAsync(reopened);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task DeletingOneOwnerPreservesSharedLegacyCover(bool bulk)
    {
        using var paths = new AppPaths(root.FullName, isDevelopment: true, isDevSandbox: false);
        using var db = MediaFixtures.CreateDatabase(ConnectionString);
        using var cache = new MemoryCache(new MemoryCacheOptions());
        using var search = new SearchCacheService(paths);
        using var http = new HttpClient();
        var storage = new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance);
        var film = new Movie { Title = "Film", CoverUrl = "/covers/common.webp" };
        var series = new TvShow { Title = "Series", CoverUrl = film.CoverUrl };
        await db.SeedMediaAsync(film, series);
        var cover = Path.Combine(Directory.CreateDirectory(paths.CoversDirectory).FullName, "common.webp");
        await File.WriteAllTextAsync(cover, "shared");
        var result = bulk
            ? await new ResetDataHandler(db, paths, Options.Create(new ExternalApiOptions()), cache, search, storage)
                .ResetCategoriesAsync(new() { ["movie"] = 1 }, default)
            : await new DeleteMediaHandler(db, storage, cache).HandleAsync(new DeleteMediaCommand(film.Id), default);
        Assert.True(result.IsSuccess);
        Assert.True(File.Exists(cover));
    }

    [Fact]
    public async Task CancellationAfterChildDeleteRestoresVolume()
    {
        using var db = MediaFixtures.CreateDatabase(ConnectionString);
        var manga = new Manga { Title = "Volumes", Volumes = [new MangaVolume { Title = "One" }] };
        await db.SeedMediaAsync(manga);
        using var source = new CancellationTokenSource();
        db.Connection.CreateFunction("cancel_delete", () =>
        {
            source.Cancel();
            return 0;
        });
        await db.ExecuteFixtureSqlAsync("""
            CREATE TEMP TRIGGER cancel_volume AFTER DELETE ON MangaVolumes
            BEGIN SELECT cancel_delete(); END;
            """);
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => db.DeleteMediaItemAsync(manga.Id, source.Token));
        using var observer = new AppDbContext(ConnectionString);
        Assert.Single(Assert.IsType<Manga>(await observer.LoadMediaItemAsync(manga.Id)).Volumes);
        await AssertIntegrityAsync(observer);
    }

    [Fact]
    public async Task DeletingMemberRetiresPendingProposal()
    {
        using var db = MediaFixtures.CreateDatabase(ConnectionString);
        var first = new Book { Title = "First Road", Author = "Author A", SeriesTitle = "Northern Cycle, Volume 1" };
        var second = new Book { Title = "Last Road", Author = "Author B", SeriesTitle = "Northern Cycle, Volume 2" };
        await db.SeedMediaAsync(first, second);
        var groups = new FranchiseGroupingService(db);
        await groups.SuggestForAsync([first.Id], default);
        Assert.Single((await groups.GetSuggestionsAsync(default)).Suggestions);
        Assert.Equal(1, await db.DeleteMediaItemAsync(first.Id));
        using var cmd = db.Connection.CreateCommand();
        cmd.CommandText = "SELECT COUNT(*) FROM FranchisePendingSuggestions;";
        Assert.Equal(0L, await cmd.ExecuteScalarAsync());
        Assert.NotNull(await db.LoadMediaItemAsync(second.Id));
    }

    [Fact]
    public async Task DeletingTitlePreservesReferencedFolderAndNeverFollowsForeignCover()
    {
        using var paths = new AppPaths(root.FullName, isDevelopment: true, isDevSandbox: false);
        using var db = MediaFixtures.CreateDatabase(ConnectionString);
        using var cache = new MemoryCache(new MemoryCacheOptions());
        using var http = new HttpClient();
        var storage = new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance);
        var film = new Movie { Title = "Film" };
        var series = new TvShow { Title = "Series" };
        film.CoverUrl = $"/media-assets/{series.Id}/cover.webp";
        series.CoversJson = $$"""[{"thumbUrl":"/MEDIA-ASSETS/{{film.Id}}%2Fcover.webp"}]""";
        await db.SeedMediaAsync(film, series);
        string FileFor(Guid id) =>
            Path.Combine(Directory.CreateDirectory(Path.Combine(paths.MediaDirectory, id.ToString())).FullName, "cover.webp");
        var shared = FileFor(film.Id);
        var foreign = FileFor(series.Id);
        await File.WriteAllTextAsync(shared, "shared");
        await File.WriteAllTextAsync(foreign, "foreign");
        var handler = new DeleteMediaHandler(db, storage, cache, paths: paths);
        Assert.True((await handler.HandleAsync(new DeleteMediaCommand(film.Id), default)).IsSuccess);
        Assert.True(File.Exists(shared));
        Assert.True(File.Exists(foreign));
    }

    private static async Task AssertIntegrityAsync(AppDbContext db)
    {
        using var cmd = db.Connection.CreateCommand();
        cmd.CommandText = "PRAGMA foreign_keys;";
        Assert.Equal(1L, await cmd.ExecuteScalarAsync());
        cmd.CommandText = "PRAGMA integrity_check;";
        Assert.Equal("ok", await cmd.ExecuteScalarAsync());
        cmd.CommandText = "PRAGMA foreign_key_check;";
        Assert.Null(await cmd.ExecuteScalarAsync());
    }
}
