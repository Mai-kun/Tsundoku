using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;
using SQLitePCL;
using Xunit;

namespace MediaTracker.Tests;

public sealed class ConsumptionCycleSchemaTests : IDisposable
{
    private readonly DirectoryInfo _fixture = Directory.CreateTempSubdirectory("tsundoku-cycle-schema-");

    private async Task<SqliteConnection> OpenAsync()
    {
        var path = Path.Combine(_fixture.FullName, "tracker.db");
        var db = new SqliteConnection($"Data Source={path};Pooling=False");
        await db.OpenAsync();
        return db;
    }

    private static async Task<object?> ScalarAsync(SqliteConnection db, string sql)
    {
        using var cmd = db.CreateCommand();
        cmd.CommandText = sql;
        return await cmd.ExecuteScalarAsync();
    }

    // Frozen subset of released v0.9.0 (schema 3), including all indexed and tracked
    // columns. Do not construct this fixture by running the current initializer.
    private const string LegacyLibrary = """
        CREATE TABLE MediaItems (
            Id TEXT NOT NULL PRIMARY KEY, Title TEXT NOT NULL, Status INTEGER NOT NULL,
            Score INTEGER, StartedAt TEXT, FinishedAt TEXT, LastActivityAt TEXT, Notes TEXT,
            DropReason TEXT, DropNotes TEXT, CoverUrl TEXT, AttachmentsJson TEXT,
            SyncStatus INTEGER NOT NULL, CreatedAt TEXT NOT NULL, UpdatedAt TEXT NOT NULL,
            FranchiseId TEXT, FranchiseOrder INTEGER, ImportSource TEXT, NextAutoRefreshAt TEXT,
            AutoRefreshIntervalDays INTEGER NOT NULL, WatchedOn TEXT, ReleaseStatus TEXT,
            AltTitles TEXT, Book_Format TEXT, Genres TEXT, Tags TEXT, LinkedSourcesJson TEXT,
            IsCustomEdited INTEGER NOT NULL, MediaType TEXT NOT NULL COLLATE NOCASE,
            CurrentPage INTEGER, TotalPages INTEGER, CurrentChapter INTEGER, TotalChapters INTEGER,
            CurrentVolume INTEGER, Manga_TotalVolumes INTEGER, DurationMinutes INTEGER,
            Movie_IsAnime INTEGER, TvShow_IsAnime INTEGER, TvShow_EpisodeDurationMinutes INTEGER,
            HoursPlayed INTEGER
        );
        CREATE TABLE Events (
            Id TEXT NOT NULL PRIMARY KEY, MediaId TEXT NOT NULL REFERENCES MediaItems(Id) ON DELETE CASCADE,
            Type INTEGER NOT NULL, OldValue TEXT, NewValue TEXT, CreatedAt TEXT NOT NULL
        );
        CREATE TABLE Settings (Key TEXT NOT NULL PRIMARY KEY, Value TEXT NOT NULL, UpdatedAt TEXT NOT NULL);
        INSERT INTO MediaItems (Id, Title, MediaType, Status, Score, Notes, CurrentPage, TotalPages,
            AltTitles, Tags, LinkedSourcesJson, CoverUrl, AttachmentsJson, StartedAt, SyncStatus,
            CreatedAt, UpdatedAt, AutoRefreshIntervalDays, IsCustomEdited)
        VALUES ('work','Book','Book',2,9,'note',98,100,'["also"]','my tag','[{"source":"test"}]',
            'cover','["file"]','2020-03-01',0,'2020-01-01','2020-03-04',7,1);
        INSERT INTO Events VALUES ('e','work',3,'97','98','2020-03-04');
        INSERT INTO Settings VALUES ('fixture','unchanged','2020-01-01');
        """;

    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(2)]
    [InlineData(3)]
    [InlineData(4)]
    [InlineData(5)]
    [InlineData(6)]
    [InlineData(7)]
    [InlineData(8)]
    [InlineData(9)]
    public async Task LegacyStampUpgradesWithoutGuessingPeriodsOrCompletionDates(int version)
    {
        using (var db = await OpenAsync())
        {
            await ScalarAsync(db, LegacyLibrary + $" PRAGMA user_version = {version};");
            await SqliteSchemaInitializer.InitializeAsync(db);
        }

        using var restarted = await OpenAsync();
        await SqliteSchemaInitializer.InitializeAsync(restarted);
        Assert.Equal(10L, await ScalarAsync(restarted, "PRAGMA user_version;"));
        Assert.Equal(0L, await ScalarAsync(restarted, "SELECT COUNT(*) FROM ConsumptionCycles;"));
        Assert.Equal(1L, await ScalarAsync(restarted, """
            SELECT COUNT(*) FROM MediaItems WHERE Id='work' AND Title='Book' AND Status=2 AND Score=9
                AND StartedAt='2020-03-01' AND FinishedAt IS NULL AND CurrentPage=98 AND TotalPages=100
                AND Notes='note' AND AltTitles='["also"]' AND Tags='my tag' AND LinkedSourcesJson='[{"source":"test"}]'
                AND CoverUrl='cover' AND AttachmentsJson='["file"]' AND UpdatedAt='2020-03-04'
                AND CycleId IS NULL AND CycleToken IS NULL AND CycleOrdinal=1 AND CycleRevision=0;
            """));
        Assert.Equal(1L, await ScalarAsync(restarted, "SELECT COUNT(*) FROM Events;"));
        Assert.Equal(1L, await ScalarAsync(restarted, """
            SELECT COUNT(*) FROM Events WHERE CycleId IS NULL AND Id='e' AND MediaId='work'
                AND OldValue='97' AND NewValue='98' AND CreatedAt='2020-03-04';
            """));
        Assert.Equal("unchanged", await ScalarAsync(restarted, "SELECT Value FROM Settings WHERE Key='fixture';"));
        Assert.Equal("ok", await ScalarAsync(restarted, "PRAGMA integrity_check;"));
        Assert.Null(await ScalarAsync(restarted, "PRAGMA foreign_key_check;"));
    }

    [Fact]
    public async Task FailureStampingVersionRollsBackAllCycleDdlAndRestartCanRetry()
    {
        using (var db = await OpenAsync())
        {
            await ScalarAsync(db, LegacyLibrary + " PRAGMA user_version = 9;");
            strdelegate_authorizer stopStamp = (_, action, name, value, _, _) =>
                action == raw.SQLITE_PRAGMA && name == "user_version" && value == "10"
                    ? raw.SQLITE_DENY : raw.SQLITE_OK;
            Assert.Equal(raw.SQLITE_OK, raw.sqlite3_set_authorizer(db.Handle!, stopStamp, null));
            await Assert.ThrowsAsync<SqliteException>(() => SqliteSchemaInitializer.InitializeAsync(db));
        }

        using var retry = await OpenAsync();
        Assert.Equal(9L, await ScalarAsync(retry, "PRAGMA user_version;"));
        Assert.Equal(0L, await ScalarAsync(retry, "SELECT COUNT(*) FROM sqlite_schema WHERE name LIKE '%Cycle%';"));
        Assert.Equal(0L, await ScalarAsync(retry, "SELECT COUNT(*) FROM pragma_table_info('MediaItems') WHERE name LIKE 'Cycle%';"));
        Assert.Equal(0L, await ScalarAsync(retry, "SELECT COUNT(*) FROM pragma_table_info('Events') WHERE name='CycleId';"));
        Assert.Equal(98L, await ScalarAsync(retry, "SELECT CurrentPage FROM MediaItems;"));
        await SqliteSchemaInitializer.InitializeAsync(retry);
        Assert.Equal(10L, await ScalarAsync(retry, "PRAGMA user_version;"));
        Assert.Null(await ScalarAsync(retry, "PRAGMA foreign_key_check;"));
    }

    [Fact]
    public async Task UnconfirmedPackageCannotLeaveAnUpgradedDatabaseForTheOldBinary()
    {
        using var db = await OpenAsync();
        await ScalarAsync(db, LegacyLibrary + " PRAGMA user_version = 9;");
        await Assert.ThrowsAsync<UnsupportedSqliteSchemaVersionException>(() =>
            SqliteSchemaInitializer.InitializeSchemaAsync(db, 9, default, packageTrial: true));
        Assert.Equal("delete", await ScalarAsync(db, "PRAGMA journal_mode;"));
        Assert.Equal(9L, await ScalarAsync(db, "PRAGMA user_version;"));
        Assert.Equal(0L, await ScalarAsync(db, "SELECT COUNT(*) FROM sqlite_schema WHERE name LIKE '%Cycle%';"));
        await SqliteSchemaInitializer.InitializeAsync(db);
        await SqliteSchemaInitializer.InitializeSchemaAsync(db, 10, default, packageTrial: true);
    }

    [Fact]
    public async Task OnlyActualTrackingChangesAdvanceTheConcurrencyFence()
    {
        using var db = await OpenAsync();
        await SqliteSchemaInitializer.InitializeAsync(db);
        await ScalarAsync(db, """
            INSERT INTO MediaItems (Id, Title, MediaType, Status, SyncStatus, CreatedAt, UpdatedAt,
                AutoRefreshIntervalDays, IsCustomEdited)
            VALUES ('s','Show','TvShow',1,0,'2020-01-01','2020-01-01',7,0),
                   ('m','Manga','Manga',1,0,'2020-01-01','2020-01-01',7,0);
            UPDATE MediaItems SET Notes='new note', Score=5, Status=1;
            """);
        Assert.Equal(0L, await ScalarAsync(db, "SELECT SUM(CycleRevision) FROM MediaItems;"));
        await ScalarAsync(db, """
            INSERT INTO TvSeasons (Id, SeasonNumber, Title, CurrentEpisode, TotalEpisodes, Status, TvShowId)
            VALUES ('s1',1,'Season',1,10,1,'s');
            INSERT INTO MangaVolumes (Id, VolumeNumber, Title, CurrentPage, TotalPages, CurrentChapter, TotalChapters, Status, MangaId)
            VALUES ('m1',1,'Volume',0,10,1,2,1,'m');
            UPDATE TvSeasons SET CurrentEpisode=5;
            UPDATE MangaVolumes SET CurrentChapter=2;
            UPDATE MediaItems SET CurrentChapter=2 WHERE Id='m';
            """);
        Assert.Equal(2L, await ScalarAsync(db, "SELECT CycleRevision FROM MediaItems WHERE Id='s';"));
        Assert.Equal(3L, await ScalarAsync(db, "SELECT CycleRevision FROM MediaItems WHERE Id='m';"));
        await ScalarAsync(db, "DELETE FROM TvSeasons; DELETE FROM MangaVolumes;");
        Assert.Equal(7L, await ScalarAsync(db, "SELECT SUM(CycleRevision) FROM MediaItems;"));
    }

    [Fact]
    public async Task OnlyTerminalArchivesAndCorrectlyBoundEventsAreAllowed()
    {
        using var db = await OpenAsync();
        await ScalarAsync(db, LegacyLibrary);
        await SqliteSchemaInitializer.InitializeAsync(db);
        const string archive = "INSERT INTO ConsumptionCycles (Id,MediaId,Ordinal,Status,SnapshotJson) VALUES ";
        await Assert.ThrowsAsync<SqliteException>(() => ScalarAsync(db, archive + "('p','work',1,1,'{}');"));
        await Assert.ThrowsAsync<SqliteException>(() => ScalarAsync(db, archive + "('p','absent',1,2,'{}');"));
        await ScalarAsync(db, archive + "('p','work',1,2,'{}');");
        await Assert.ThrowsAsync<SqliteException>(() => ScalarAsync(db, archive + "('q','work',1,4,'{}');"));
        await ScalarAsync(db, """
            INSERT INTO Events (Id,MediaId,Type,CreatedAt) VALUES ('first','work',3,'2020-05-01');
            UPDATE MediaItems SET CycleId='current', CycleToken='t', CycleOrdinal=2;
            INSERT INTO Events (Id,MediaId,Type,CreatedAt) VALUES ('new','work',3,'2021-01-01');
            INSERT INTO MediaItems (Id, Title, MediaType, Status, SyncStatus, CreatedAt, UpdatedAt,
                AutoRefreshIntervalDays, IsCustomEdited)
            VALUES ('other','Book','Book',0,0,'2020-01-01','2020-01-01',7,0);
            """);
        Assert.Equal("work", await ScalarAsync(db, "SELECT CycleId FROM Events WHERE Id='first';"));
        Assert.Equal("current", await ScalarAsync(db, "SELECT CycleId FROM Events WHERE Id='new';"));
        await Assert.ThrowsAsync<SqliteException>(() =>
            ScalarAsync(db, "UPDATE Events SET MediaId='other' WHERE Id='new';"));
        await Assert.ThrowsAsync<SqliteException>(() =>
            ScalarAsync(db, "INSERT INTO Events (Id,MediaId,Type,CreatedAt,CycleId) VALUES ('x','other',3,'2021-01-01','p');"));
        await ScalarAsync(db, "DELETE FROM MediaItems WHERE Id='work';");
        Assert.Equal(0L, await ScalarAsync(db, "SELECT COUNT(*) FROM ConsumptionCycles;"));
        Assert.Equal(0L, await ScalarAsync(db, "SELECT COUNT(*) FROM Events;"));
        Assert.Null(await ScalarAsync(db, "PRAGMA foreign_key_check;"));
    }

    public void Dispose() => _fixture.Delete(recursive: true);
}
