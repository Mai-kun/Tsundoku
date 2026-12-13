using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using SQLitePCL;
using Xunit;

namespace MediaTracker.Tests;

public sealed class SqliteSchemaCompatibilityTests : IDisposable
{
    private readonly DirectoryInfo _fixture = Directory.CreateTempSubdirectory("tsundoku-schema-test-");
    private string DatabasePath => Path.Combine(_fixture.FullName, "tracker.db");

    [Fact]
    public async Task EachLibrarySelectsWalAtStartup()
    {
        foreach (var name in new[] { "one.db", "two.db" })
        {
            using var db = new AppDbContext($"Data Source={Path.Combine(_fixture.FullName, name)};Pooling=False");
            await db.EnsureSchemaAsync();
            Assert.Equal("wal", await ScalarAsync(db.Connection, "PRAGMA journal_mode;"));
        }
    }

    [Fact]
    public async Task DirectAndRepositoryAccessConfigureEachOpenOnlyOnce()
    {
        var connectionString = $"Data Source={DatabasePath};Pooling=False";
        using (var startup = new AppDbContext(connectionString))
            await startup.EnsureSchemaAsync();

        using var db = new AppDbContext(connectionString);
        var connection = db.Connection;
        await connection.OpenAsync();
        await AssertProfile();
        var pragmas = new List<string>();
        strdelegate_authorizer authorize = (_, action, name, _, _, _) =>
        {
            if (action == raw.SQLITE_PRAGMA) pragmas.Add(name);
            return raw.SQLITE_OK;
        };
        Assert.Equal(raw.SQLITE_OK, raw.sqlite3_set_authorizer(connection.Handle!, authorize, null));
        await db.SetSettingAsync("key", "value");
        Assert.Equal("value", await db.GetSettingAsync("key"));
        Assert.Empty(await db.GetMediaEventsAsync());
        Assert.Empty(pragmas);

        connection.Close();
        await connection.OpenAsync();
        await AssertProfile();
        connection.Close();
        Assert.Equal("value", await db.GetSettingAsync("key"));
        await AssertProfile();

        async Task AssertProfile()
        {
            Assert.Equal(1L, await ScalarAsync(connection, "PRAGMA foreign_keys;"));
            Assert.Equal(1L, await ScalarAsync(connection, "PRAGMA synchronous;"));
            Assert.Equal(5000L, await ScalarAsync(connection, "PRAGMA busy_timeout;"));
            Assert.Equal(-4000L, await ScalarAsync(connection, "PRAGMA cache_size;"));
            Assert.Equal(4194304L, await ScalarAsync(connection, "PRAGMA mmap_size;"));
            Assert.Equal(1L, await ScalarAsync(connection, "SELECT contains_ci('Книга', 'кни');"));
        }
    }

    [Fact]
    public async Task DirectOpenAndRepositoryRejectFutureSchemaWithoutChangingTheFile()
    {
        using (var connection = await OpenAsync())
            await ScalarAsync(connection, $"PRAGMA user_version = {SqliteSchemaInitializer.CurrentSchemaVersion + 1};");

        var original = File.ReadAllBytes(DatabasePath);
        using var db = new AppDbContext($"Data Source={DatabasePath};Pooling=False");
        await Assert.ThrowsAsync<UnsupportedSqliteSchemaVersionException>(async () => await db.Connection.OpenAsync());
        await Assert.ThrowsAsync<UnsupportedSqliteSchemaVersionException>(() => db.GetSettingAsync("key"));
        Assert.Equal(original, File.ReadAllBytes(DatabasePath));
        Assert.Single(_fixture.GetFiles());
    }

    [Theory]
    [InlineData(-1)]
    [InlineData(SqliteSchemaInitializer.CurrentSchemaVersion + 1)]
    [InlineData(int.MaxValue)]
    public async Task UnsupportedVersionLeavesLiveAndStagedDatabaseUntouched(int version)
    {
        using (var db = await OpenAsync())
        {
            await SqliteSchemaInitializer.InitializeAsync(db, applyJournalMode: false);
            await ScalarAsync(db, $"CREATE TABLE FixtureMarker (Value TEXT); PRAGMA user_version = {version};");
        }
        var original = File.ReadAllBytes(DatabasePath);

        using (var db = await OpenAsync())
        {
            var failure = await Assert.ThrowsAsync<UnsupportedSqliteSchemaVersionException>(
                () => SqliteSchemaInitializer.InitializeAsync(db));
            Assert.Contains($"SQLite schema version {version}", failure.Message);
            Assert.Equal((long)version, await ScalarAsync(db, "PRAGMA user_version;"));
            Assert.Equal("delete", await ScalarAsync(db, "PRAGMA journal_mode;"));
        }
        Assert.Equal(original, File.ReadAllBytes(DatabasePath));

        var archiveFailure = await Assert.ThrowsAsync<InvalidDataException>(() => BackupDatabase.ValidateAsync(
            DatabasePath, files: null, migrate: true, expectedVersion: version, default));
        Assert.Contains($"SQLite schema version {version}", archiveFailure.Message);
        Assert.Equal(original, File.ReadAllBytes(DatabasePath));
        Assert.Single(_fixture.GetFiles());
    }

    [Fact]
    public async Task MissingVersionResultFailsBeforeAnyOtherStatement()
    {
        using var db = await OpenAsync();
        var statements = new List<string>();
        strdelegate_authorizer authorize = (_, action, name, _, _, _) =>
        {
            statements.Add(name);
            return action == raw.SQLITE_PRAGMA && name == "user_version"
                ? raw.SQLITE_IGNORE
                : raw.SQLITE_OK;
        };
        Assert.Equal(raw.SQLITE_OK, raw.sqlite3_set_authorizer(db.Handle!, authorize, null));

        var failure = await Assert.ThrowsAsync<UnsupportedSqliteSchemaVersionException>(
            () => SqliteSchemaInitializer.InitializeAsync(db));

        Assert.Contains("missing or invalid", failure.Message);
        Assert.Equal(["user_version"], statements);
    }

    [Fact]
    public async Task RejectedVersionInWalSurvivesClosingTheLastConnection()
    {
        var future = SqliteSchemaInitializer.CurrentSchemaVersion + 1;
        using (var db = await OpenAsync())
        {
            await SqliteSchemaInitializer.InitializeAsync(db, applyJournalMode: false);
            Assert.Equal("wal", await ScalarAsync(db, "PRAGMA journal_mode = WAL;"));
            // Leave a committed but uncheckpointed WAL, as after a process is killed.
            Assert.Equal(raw.SQLITE_OK, raw.sqlite3_db_config(db.Handle!, raw.SQLITE_DBCONFIG_NO_CKPT_ON_CLOSE, 1, out _));
            await ScalarAsync(db, $"CREATE TABLE FutureMarker (Value TEXT); PRAGMA user_version = {future};");
        }
        var original = File.ReadAllBytes(DatabasePath);
        var walPath = DatabasePath + "-wal";
        var wal = File.ReadAllBytes(walPath);

        using (var db = await OpenAsync())
        {
            var failure = await Assert.ThrowsAsync<UnsupportedSqliteSchemaVersionException>(
                () => SqliteSchemaInitializer.InitializeAsync(db));
            Assert.Contains($"SQLite schema version {future}", failure.Message);
        }
        Assert.Equal(original, File.ReadAllBytes(DatabasePath));
        Assert.Equal(wal, File.ReadAllBytes(walPath));
    }

    [Fact]
    public async Task UnstampedLibraryMigratesAndRepeatedInitializationPreservesItsBytes()
    {
        using (var db = await OpenAsync())
        {
            await SqliteSchemaInitializer.InitializeAsync(db, applyJournalMode: false);
            await ScalarAsync(db, """
                PRAGMA user_version = 0;
                ALTER TABLE MediaItems DROP COLUMN AutoRefreshOverrideDays;
                INSERT INTO MediaItems (Id, Title, MediaType, Status, SyncStatus, CreatedAt, UpdatedAt,
                    AutoRefreshIntervalDays, IsCustomEdited, ReleaseStatus)
                VALUES ('id', 'Legacy library', 'Manga', 0, 0, '2026-01-01', '2026-01-01', 0, 0, 'RELEASED');
                """);
            await SqliteSchemaInitializer.InitializeAsync(db, applyJournalMode: false);
            Assert.Equal("FINISHED", await ScalarAsync(db, "SELECT ReleaseStatus FROM MediaItems WHERE Id = 'id';"));
            Assert.Equal((long)SqliteSchemaInitializer.CurrentSchemaVersion, await ScalarAsync(db, "PRAGMA user_version;"));
        }
        var migrated = File.ReadAllBytes(DatabasePath);

        using (var db = await OpenAsync())
            await SqliteSchemaInitializer.InitializeAsync(db, applyJournalMode: false);

        Assert.Equal(migrated, File.ReadAllBytes(DatabasePath));
    }

    [Fact]
    public async Task InterruptedHistoricalMigrationKeepsItsStampAndRetriesPartialDdl()
    {
        using var db = await OpenAsync();
        await SqliteSchemaInitializer.InitializeAsync(db, applyJournalMode: false);
        await ScalarAsync(db, """
            PRAGMA user_version = 7;
            ALTER TABLE MediaItems DROP COLUMN AutoRefreshOverrideDays;
            INSERT INTO MediaItems (Id, Title, MediaType, Status, SyncStatus, CreatedAt, UpdatedAt,
                AutoRefreshIntervalDays, IsCustomEdited, NextAutoRefreshAt)
            VALUES ('id', 'Legacy game', 'Game', 0, 0, '2026-01-01', '2026-01-01', 0, 0, '2026-02-01');
            CREATE TRIGGER InterruptedMigration BEFORE UPDATE OF NextAutoRefreshAt ON MediaItems
            BEGIN SELECT RAISE(ABORT, 'fixture interrupted'); END;
            """);

        var failure = await Assert.ThrowsAsync<SqliteException>(
            () => SqliteSchemaInitializer.InitializeAsync(db, applyJournalMode: false));
        Assert.Contains("fixture interrupted", failure.Message);
        Assert.Equal(7L, await ScalarAsync(db, "PRAGMA user_version;"));
        Assert.Equal(1L, await ScalarAsync(db,
            "SELECT COUNT(*) FROM pragma_table_info('MediaItems') WHERE name = 'AutoRefreshOverrideDays';"));

        await ScalarAsync(db, "DROP TRIGGER InterruptedMigration;");
        await SqliteSchemaInitializer.InitializeAsync(db, applyJournalMode: false);
        Assert.Equal((long)SqliteSchemaInitializer.CurrentSchemaVersion, await ScalarAsync(db, "PRAGMA user_version;"));
        Assert.Equal(1L, await ScalarAsync(db,
            "SELECT COUNT(*) FROM MediaItems WHERE Id = 'id' AND NextAutoRefreshAt IS NULL;"));
    }

    private async Task<SqliteConnection> OpenAsync()
    {
        var db = new SqliteConnection($"Data Source={DatabasePath};Pooling=False");
        await db.OpenAsync();
        return db;
    }

    private static async Task<object?> ScalarAsync(SqliteConnection db, string sql)
    {
        using var command = db.CreateCommand();
        command.CommandText = sql;
        return await command.ExecuteScalarAsync();
    }

    public void Dispose() => _fixture.Delete(recursive: true);
}
