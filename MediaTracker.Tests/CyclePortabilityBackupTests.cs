using System.IO.Compression;
using System.Net;
using System.Text.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Features.Seasons.UpdateSeasonProgress;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CyclePortabilityBackupTests
{
    [Fact]
    public async Task NativeArchiveRestoresExactRewatchAndLinkedEventsEvenAfterInterruptedInstallAndRetry()
    {
        using var factory = new BackupTestWebApplicationFactory();
        using var client = factory.CreateClient();
        var paths = factory.Services.GetRequiredService<AppPaths>();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var season = new TvSeason { Title = "First", SeasonNumber = 1, TotalEpisodes = 12 };
        season.SetEpisode(12);
        var show = new TvShow { Title = "Series", Seasons = [season], Notes = "Series note", Score = 9 };
        show.SetStatus(MediaStatus.Completed);
        string before;
        await using (var db = Open(paths))
        {
            await db.EnsureSchemaAsync();
            await db.SeedMediaAsync(show);
            await db.InsertMediaEventAsync(new MediaEvent { MediaId = show.Id, Type = MediaEventType.Added });
            var cycles = new CycleService(db, cache);
            var first = Assert.IsType<CyclePage>((await cycles.ReadAsync(show.Id, 0, 20, default)).Value);
            var repeat = await cycles.StartAsync(show.Id, new(show.Id, first.Revision, new DateTime(2024, 3, 5)), default);
            Assert.True(repeat.IsSuccess, repeat.Error?.Message);
            var progress = new UpdateSeasonProgressHandler(db, new UpdateSeasonProgressRequestValidator(), cache);
            Assert.True((await progress.HandleAsync(new(season.Id, 5, Assert.IsType<CyclePage>(repeat.Value).Token), default)).IsSuccess);
            before = await Snapshot(db);
        }

        var bytes = await client.GetByteArrayAsync("/api/settings/backup/export");
        await using (var db = Open(paths))
        {
            Assert.Equal(1, await db.DeleteMediaItemAsync(show.Id));
        }

        // First install is interrupted before the restore journal is committed.
        // A restart must recover the empty library. Two subsequent restores must
        // each produce the original identities, counters, revision and event links.
        for (var attempt = 0; attempt < 3; attempt++)
        {
            await StageAsync(client, bytes);
            var journal = new BackupRestoreTransaction(paths);
            Assert.True(await journal.InstallPendingAsync(NullLogger.Instance));
            await using (var db = Open(paths))
            {
                await db.EnsureSchemaAsync();
                Assert.Equal(before, await Snapshot(db));
            }

            if (attempt == 0)
            {
                var restarted = new BackupRestoreTransaction(paths);
                Assert.False(await restarted.InstallPendingAsync(NullLogger.Instance));
                await using var db = Open(paths);
                Assert.Empty(await db.LoadAllMediaItemsAsync());
            }
            else
            {
                journal.Commit();
            }
        }

        async Task<string> Snapshot(AppDbContext db)
        {
            var stored = Assert.IsType<TvShow>(Assert.Single(await db.LoadAllMediaItemsAsync()));
            Assert.Equal(show.Id, stored.Id);
            Assert.Equal(9, stored.Score);
            Assert.Equal("Series note", stored.Notes);
            var result = await new CycleService(db, cache).ReadAsync(show.Id, 0, 20, default);
            var page = Assert.IsType<CyclePage>(result.Value);
            Assert.Equal(5, Assert.Single(page.Current.Progress.Seasons).CurrentEpisode);
            Assert.Equal(12, Assert.Single(Assert.Single(page.History).Progress.Seasons).CurrentEpisode);
            var events = await db.FixtureScalarAsync("""
                SELECT json_group_array(json_array(Id, MediaId, CycleId, Type, OldValue, NewValue, CreatedAt) ORDER BY Id) FROM Events
                """);
            Assert.Equal(1L, await db.FixtureScalarAsync("SELECT COUNT(*) FROM Events WHERE CycleId IS NULL"));
            Assert.Equal(1L, await db.FixtureScalarAsync("SELECT COUNT(DISTINCT CycleId) FROM Events"));
            Assert.Equal(page.Current.Id.ToString().ToUpperInvariant(),
                await db.FixtureScalarAsync("SELECT DISTINCT CycleId FROM Events WHERE CycleId IS NOT NULL"));
            await CheckIntegrityAsync(db);
            return JsonSerializer.Serialize(new { page, events });
        }
    }

    [Fact]
    public async Task LegacyArchiveIsUpgradedInStagingAndKeepsUnknownDatesAndEventAttribution()
    {
        using var factory = new BackupTestWebApplicationFactory();
        using var client = factory.CreateClient();
        var paths = factory.Services.GetRequiredService<AppPaths>();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var book = new Book { Title = "Legacy", Author = "Author", CurrentPage = 20, TotalPages = 22 };
        book.SetStatus(MediaStatus.Completed);
        var historical = Path.Combine(paths.DataDirectory, "synthetic-v9.db");
        await using (var db = MediaFixtures.CreateDatabase($"Data Source={historical};Pooling=False"))
        {
            await db.SeedMediaAsync(book);
            await db.InsertMediaEventAsync(new MediaEvent { MediaId = book.Id, Type = MediaEventType.Added });
            // Construct a pre-cycle file, including the old Events layout. Changing
            // just user_version on a current database would not exercise the ALTERs.
            await db.ExecuteFixtureSqlAsync("""
                DROP TRIGGER TR_Events_StampCycle;
                DROP TRIGGER TR_Events_CheckCycle_INSERT;
                DROP TRIGGER TR_Events_CheckCycle_UPDATE;
                DROP TRIGGER TR_MediaItems_CycleUpdate;
                DROP TRIGGER TR_TvSeasons_CycleUpdate;
                DROP TRIGGER TR_TvSeasons_CycleInsert;
                DROP TRIGGER TR_TvSeasons_CycleDelete;
                DROP TRIGGER TR_MangaVolumes_CycleUpdate;
                DROP TRIGGER TR_MangaVolumes_CycleInsert;
                DROP TRIGGER TR_MangaVolumes_CycleDelete;
                DROP INDEX IX_Events_MediaId_CycleId;
                DROP INDEX IX_MediaItems_CycleId;
                DROP TABLE ConsumptionCycles;
                ALTER TABLE Events DROP COLUMN CycleId;
                ALTER TABLE MediaItems DROP COLUMN CycleRevision;
                ALTER TABLE MediaItems DROP COLUMN CycleOrdinal;
                ALTER TABLE MediaItems DROP COLUMN CycleToken;
                ALTER TABLE MediaItems DROP COLUMN CycleId;
                PRAGMA user_version = 9;
                """);
        }

        using var bytes = new MemoryStream();
        using (var zip = new ZipArchive(bytes, ZipArchiveMode.Create, leaveOpen: true))
            zip.CreateEntryFromFile(historical, "database.db");
        await StageAsync(client, bytes.ToArray());
        var journal = new BackupRestoreTransaction(paths);
        Assert.True(await journal.InstallPendingAsync(NullLogger.Instance));
        await using (var db = Open(paths))
        {
            await db.Connection.OpenAsync();
            Assert.Equal(10L, await db.FixtureScalarAsync("PRAGMA user_version"));
            var result = await new CycleService(db, cache).ReadAsync(book.Id, 0, 20, default);
            var page = Assert.IsType<CyclePage>(result.Value);
            Assert.Equal(book.Id, page.Current.Id);
            Assert.Equal(20, page.Current.Progress.CurrentPage);
            Assert.Null(page.Current.StartedAt);
            Assert.Null(page.Current.FinishedAt);
            Assert.Null(page.Token);
            Assert.Equal(1, page.CompletedCount);
            Assert.Empty(page.History);
            Assert.Equal(1L, await db.FixtureScalarAsync("SELECT COUNT(*) FROM Events"));
            Assert.Equal(DBNull.Value, await db.FixtureScalarAsync("SELECT CycleId FROM Events"));
            await CheckIntegrityAsync(db);
        }
        journal.Commit();
    }

    private static AppDbContext Open(AppPaths paths) => new(new SqliteConnectionStringBuilder
    {
        DataSource = paths.DatabaseFilePath,
        Pooling = false,
    }.ToString());

    private static async Task StageAsync(HttpClient client, byte[] bytes)
    {
        using var form = new MultipartFormDataContent { { new ByteArrayContent(bytes), "backupFile", "backup.zip" } };
        using var response = await client.PostAsync("/api/settings/backup/restore", form);
        Assert.Equal(HttpStatusCode.Accepted, response.StatusCode);
    }

    private static async Task CheckIntegrityAsync(AppDbContext db)
    {
        Assert.Equal("ok", await db.FixtureScalarAsync("PRAGMA integrity_check"));
        Assert.Null(await db.FixtureScalarAsync("PRAGMA foreign_key_check"));
    }
}
