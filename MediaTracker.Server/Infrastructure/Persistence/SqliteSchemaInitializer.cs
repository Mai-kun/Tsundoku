using System.Data.Common;

using MediaTracker.Server.Features.Media.GetMediaStats;
using Microsoft.Data.Sqlite;
using SQLitePCL;

namespace MediaTracker.Server.Infrastructure.Persistence;

internal sealed class UnsupportedSqliteSchemaVersionException(string message) : InvalidOperationException(message);

/// <summary>Configures SQLite connections and upgrades the library at startup.</summary>
public static partial class SqliteSchemaInitializer
{
    /// <summary>
    /// Schema revision stored in <c>PRAGMA user_version</c>. MUST be bumped whenever
    /// <see cref="SchemaSql"/> or <see cref="MigrateAsync"/> changes, otherwise databases that are
    /// already stamped skip the new DDL/migration. A matching stamp skips all of it per connection.
    /// v2: таблица карантина жанров UnknownGenreTags + перевод MediaItems.Genres
    /// с локализованных названий на канонические слаги (через GenreResolver).
    /// v3: гранулярные права ApiTokens (CanRead, CanWrite, CanDelete, EndpointRuleMode, EndpointScopesJson).
    /// v4: same-category franchise metadata and review tables.
    /// v5: explicit franchise confirmation and review of intact legacy memberships.
    /// v6: durable timestamps for completed external relation checks.
    /// v7: per-item cover blur overrides and Steam last-played timestamps.
    /// v8: remove scheduled update checks left on game rows.
    /// v9: per-item scheduled update check override.
    /// v10: consumption-cycle history and concurrency guards.
    /// </summary>
    internal const int CurrentSchemaVersion = 10;

    /// <summary>Initialize an already-open standalone database, including staged backups.</summary>
    public static Task InitializeAsync(DbConnection connection, CancellationToken ct = default,
        bool applyJournalMode = true)
    {
        ct.ThrowIfCancellationRequested();
        var version = ConfigureOpenConnection(connection);
        return InitializeSchemaAsync(connection, version, ct, applyJournalMode);
    }

    // Runs synchronously on the SQLite Open transition, including pooled reopens.
    // These are connection settings only. WAL is persistent and belongs to startup.
    internal static int ConfigureOpenConnection(DbConnection connection)
    {
        var version = ReadSupportedSchemaVersion(connection);
        using var command = connection.CreateCommand();
        command.CommandText = """
            PRAGMA foreign_keys = ON;
            PRAGMA synchronous = NORMAL;
            PRAGMA busy_timeout = 5000;
            PRAGMA cache_size = -4000;
            PRAGMA mmap_size = 4194304;
            """;
        command.ExecuteNonQuery();
        return version;
    }

    internal static async Task InitializeSchemaAsync(DbConnection connection, int previousVersion,
        CancellationToken ct, bool applyJournalMode = true, bool packageTrial = false)
    {
        // Trial rollback restores the old executable only. Even initializing a new file
        // would leave a database the previous executable might refuse to open.
        if (packageTrial && previousVersion != CurrentSchemaVersion)
        {
            throw new UnsupportedSqliteSchemaVersionException(
                "A package trial cannot upgrade the library. Perform a manual upgrade with a verified backup.");
        }

        if (applyJournalMode)
        {
            using var journal = connection.CreateCommand();
            journal.CommandText = "PRAGMA journal_mode = WAL;";
            await journal.ExecuteNonQueryAsync(ct);
        }

        // Fast path: the schema revision is stamped into the database file itself, so a matching
        // value proves the tables, columns and indexes are in place. Skips the ~40 DDL statements
        // and the table_info scan this connection would otherwise redo on every schema check.
        // New/legacy databases report 0 and take the full path below.
        if (previousVersion == CurrentSchemaVersion)
        {
            return;
        }

        using var cmd = connection.CreateCommand();
        cmd.CommandText = SchemaSql;
        await cmd.ExecuteNonQueryAsync(ct);

        await MigrateAsync(connection, previousVersion, ct);

        // Earlier migrations retain their own retry and VACUUM boundaries. The new
        // cycle schema and final stamp commit as one unit after those steps succeed.
        await MigrateCyclesAndStampAsync(connection, ct);
    }

    internal static int ReadSupportedSchemaVersion(DbConnection connection)
    {
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "PRAGMA user_version;";
        try
        {
            return RequireSupportedSchemaVersion(cmd.ExecuteScalar() is long version ? version : null);
        }
        catch (UnsupportedSqliteSchemaVersionException)
        {
            if (connection is SqliteConnection { Handle: { } handle })
            {
                // Closing the last writable handle can checkpoint a WAL left by the newer release.
                _ = raw.sqlite3_db_config(handle, raw.SQLITE_DBCONFIG_NO_CKPT_ON_CLOSE, 1, out _);
            }
            throw;
        }
    }

    internal static int RequireSupportedSchemaVersion(long? version) => version switch
    {
        null => throw new UnsupportedSqliteSchemaVersionException("SQLite schema version is missing or invalid."),
        < 0 => throw new UnsupportedSqliteSchemaVersionException($"Invalid SQLite schema version {version}."),
        > CurrentSchemaVersion => throw new UnsupportedSqliteSchemaVersionException(
            $"Unsupported SQLite schema version {version}. This release supports up to version {CurrentSchemaVersion}. Use a newer release of Tsundoku to open this database."),
        _ => (int)version.Value,
    };

    /// <summary>
    /// Column additions for databases created before the matching CREATE TABLE existed. CREATE TABLE
    /// IF NOT EXISTS cannot touch an already-materialised table, so each added column is checked for
    /// with PRAGMA table_info and appended with ALTER TABLE when missing.
    /// </summary>
    private static async Task MigrateAsync(DbConnection connection, int previousVersion, CancellationToken ct)
    {
        var existingColumns = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        using (var infoCmd = connection.CreateCommand())
        {
            infoCmd.CommandText = "PRAGMA table_info(MediaItems);";
            using var reader = await infoCmd.ExecuteReaderAsync(ct);
            while (await reader.ReadAsync(ct))
            {
                existingColumns.Add(reader.GetString(1));
            }
        }

        if (!existingColumns.Contains("IsCoverBlurred"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN IsCoverBlurred INTEGER NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("CoversJson"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN CoversJson TEXT NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("AltTitles"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN AltTitles TEXT NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("Book_Format"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN Book_Format TEXT NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("Book_SeriesTitle"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN Book_SeriesTitle TEXT NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("LinkedSourcesJson"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN LinkedSourcesJson TEXT NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("AttachmentsJson"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN AttachmentsJson TEXT NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("GalleryJson"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN GalleryJson TEXT NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("Isbn"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN Isbn TEXT NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("FranchiseOrder"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN FranchiseOrder INTEGER NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("RelationsCheckedAt"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN RelationsCheckedAt TEXT NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("SteamLastPlayedAt"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = "ALTER TABLE MediaItems ADD COLUMN SteamLastPlayedAt TEXT NULL;";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("AutoRefreshOverrideDays"))
        {
            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = """
                ALTER TABLE MediaItems ADD COLUMN AutoRefreshOverrideDays INTEGER
                CHECK (AutoRefreshOverrideDays IN (0, 1, 3, 7, 10));
                """;
            await alterCmd.ExecuteNonQueryAsync(ct);
        }

        if (previousVersion < 3)
            await MigrateLegacyMediaAsync(connection, ct);

        if (previousVersion < 8)
        {
            using var cleanup = connection.CreateCommand();
            cleanup.CommandText = """
                UPDATE MediaItems SET NextAutoRefreshAt = NULL
                WHERE MediaType = @game AND NextAutoRefreshAt IS NOT NULL;
                """;
            var game = cleanup.CreateParameter();
            game.ParameterName = "@game";
            game.Value = MediaTypes.Game;
            cleanup.Parameters.Add(game);
            await cleanup.ExecuteNonQueryAsync(ct);
        }

        await MigrateApiTokensColumnsAsync(connection, ct);
        await MigrateFranchisesAsync(connection, ct);
    }

    private static async Task MigrateLegacyMediaAsync(DbConnection connection, CancellationToken ct)
    {
        using (var cleanupCmd = connection.CreateCommand())
        {
            cleanupCmd.CommandText = @"
                DELETE FROM MediaItems
                WHERE (ImportSource = 'MangaLib' OR ImportSource COLLATE NOCASE IN ('MangaLib', 'AnimeLib', 'RanobeLib', 'SlashLib', 'HentaiLib'))
                  AND Title IN ('Читаю', 'В планах', 'Брошено', 'Прочитано', 'Любимые', 'Жду', 'Удалено', 'Смотрю', 'Запланировано', 'Пересматриваю', 'Отложено');";
            await cleanupCmd.ExecuteNonQueryAsync(ct);
        }

        // Canonicalize legacy release statuses once, as part of the schema migration. Shikimori rows
        // stored "RELEASED" while the auto-refresh rule only recognized "FINISHED", so completed
        // titles kept being rescheduled forever. UPPER() is ASCII-only in SQLite, so the Cyrillic
        // spellings are matched explicitly. FINISHED stays in the list too: legacy rows with odd
        // casing are canonicalized and any stray check date on a finished row is cleared. New writes
        // go through ReleaseStatusRules.NormalizeStatus, so the fast path can skip this.
        using (var statusCmd = connection.CreateCommand())
        {
            statusCmd.CommandText = @"
                UPDATE MediaItems
                SET ReleaseStatus = 'FINISHED', NextAutoRefreshAt = NULL
                WHERE UPPER(ReleaseStatus) IN ('FINISHED', 'RELEASED', 'COMPLETED', 'ENDED')
                   OR ReleaseStatus IN ('Завершён', 'завершён', 'ЗАВЕРШЁН', 'Завершено', 'завершено', 'ЗАВЕРШЕНО');";
            await statusCmd.ExecuteNonQueryAsync(ct);
        }

        // Жанры legacy-баз ("Боевик, Приключения", JSON-массивы названий) переводятся на
        // канонические латинские слаги ("action, adventure"). Пользовательские теги сохраняются.
        await MigrateGenresToCanonicalSlugsAsync(connection, ct);

    }

    // Staged restores run on standalone connections without the matching UDF. Only the active
    // subtype's flag contributes to the category, just as in AppDbContext.Matching.
    internal const string FranchiseCategorySql = """
        CASE WHEN (lower(trim(m.MediaType)) = 'movie' AND m.Movie_IsAnime <> 0)
               OR (lower(trim(m.MediaType)) = 'tvshow' AND m.TvShow_IsAnime <> 0)
             THEN 'anime' ELSE lower(trim(m.MediaType)) END
        """;

    private static async Task MigrateFranchisesAsync(DbConnection connection, CancellationToken ct)
    {
        await using var tx = await connection.BeginTransactionAsync(ct);
        var existingColumns = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        using (var info = connection.CreateCommand())
        {
            info.Transaction = tx;
            info.CommandText = "PRAGMA table_info(Franchises);";
            using var reader = await info.ExecuteReaderAsync(ct);
            while (await reader.ReadAsync(ct)) existingColumns.Add(reader.GetString(1));
        }

        (string Name, string Definition)[] columns =
        [
            ("MediaType", "TEXT NOT NULL DEFAULT ''"),
            ("CustomTitle", "TEXT"),
            ("PrimaryCoverMediaId", "TEXT"),
            ("CustomCoverUrl", "TEXT"),
            ("UserRatingOverride", "REAL"),
            ("UpdatedAt", "TEXT"),
            ("IsUserConfirmed", "INTEGER NOT NULL DEFAULT 0 CHECK (IsUserConfirmed IN (0, 1))"),
        ];
        foreach (var (name, definition) in columns)
        {
            if (existingColumns.Contains(name)) continue;
            using var alter = connection.CreateCommand();
            alter.Transaction = tx;
            alter.CommandText = $"ALTER TABLE Franchises ADD COLUMN {name} {definition};";
            await alter.ExecuteNonQueryAsync(ct);
        }

        if (!existingColumns.Contains("IsUserConfirmed"))
        {
            // Neither automatic nor manual legacy groups recorded consent. Keep their links and
            // ranks. While library reads project them as singles, also enforce rejections per item.
            using var review = connection.CreateCommand();
            review.Transaction = tx;
            review.CommandText = $"""
                INSERT OR IGNORE INTO FranchiseSuggestionBlacklist (Id, MediaType, SourceKey, RejectedItemId, CreatedAt)
                SELECT lower(hex(randomblob(16))), b.MediaType, 'item:' || lower(m.Id), b.RejectedItemId, b.CreatedAt
                FROM FranchiseSuggestionBlacklist b
                JOIN Franchises f ON b.SourceKey = 'franchise:' || lower(f.Id)
                JOIN MediaItems m ON m.FranchiseId = f.Id
                WHERE f.IsUserConfirmed = 0 AND m.Id <> b.RejectedItemId;

                -- Use the original group ID for its review. No target is visible until confirmation.
                -- Match the scanner's sorted GUID JSON so a dismissed or pending set stays unique.
                WITH members AS (
                    SELECT m.FranchiseId, m.Id, {FranchiseCategorySql} AS category
                    FROM MediaItems m WHERE m.FranchiseId IS NOT NULL
                )
                INSERT OR IGNORE INTO FranchisePendingSuggestions
                    (Id, MediaType, MemberItemIdsJson, MatchConfidence, EvidenceSummary, Status, CreatedAt)
                SELECT f.Id, min(m.category), json_group_array(lower(m.Id) ORDER BY m.Id), 0,
                    'Legacy group · ' || coalesce(nullif(f.CustomTitle, ''), f.Name), 'Pending', datetime('now')
                FROM Franchises f JOIN members m ON m.FranchiseId = f.Id
                GROUP BY f.Id
                HAVING count(*) >= 2 AND min(m.category) = max(m.category);
                """;
            await review.ExecuteNonQueryAsync(ct);
        }
        await tx.CommitAsync(ct);
    }

    private static async Task MigrateApiTokensColumnsAsync(DbConnection connection, CancellationToken ct)
    {
        var existingColumns = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        using (var infoCmd = connection.CreateCommand())
        {
            infoCmd.CommandText = "PRAGMA table_info(ApiTokens);";
            using var reader = await infoCmd.ExecuteReaderAsync(ct);
            while (await reader.ReadAsync(ct))
            {
                existingColumns.Add(reader.GetString(1));
            }
        }

        (string Name, string Definition)[] columns =
        [
            ("CanRead", "INTEGER NOT NULL DEFAULT 1"),
            ("CanWrite", "INTEGER NOT NULL DEFAULT 1"),
            ("CanDelete", "INTEGER NOT NULL DEFAULT 1"),
            ("EndpointRuleMode", "TEXT NOT NULL DEFAULT 'all'"),
            ("EndpointScopesJson", "TEXT NOT NULL DEFAULT '[]'"),
        ];

        foreach (var (name, definition) in columns)
        {
            if (existingColumns.Contains(name))
            {
                continue;
            }

            using var alterCmd = connection.CreateCommand();
            alterCmd.CommandText = $"ALTER TABLE ApiTokens ADD COLUMN {name} {definition};";
            await alterCmd.ExecuteNonQueryAsync(ct);
        }
    }

    /// <summary>
    /// Переписывает MediaItems.Genres в канонические слаги. Один проход на старте (версия схемы
    /// штампуется только после успеха), без фоновых таймеров: строки с уже каноническими слагами
    /// не трогаются — резолвинг идемпотентен. Строки, где ни один тег не распознан
    /// (игнор-мусор, офлайн-тропы), очищаются, а не оставляют нерелевантный мусор.
    /// </summary>
    private static async Task MigrateGenresToCanonicalSlugsAsync(DbConnection connection, CancellationToken ct)
    {
        var updates = new List<(string Id, string? Genres)>();
        using (var selectCmd = connection.CreateCommand())
        {
            selectCmd.CommandText = "SELECT Id, Genres FROM MediaItems WHERE Genres IS NOT NULL AND TRIM(Genres) != '';";
            using var reader = await selectCmd.ExecuteReaderAsync(ct);
            while (await reader.ReadAsync(ct))
            {
                var id = reader.GetString(0);
                var genres = reader.IsDBNull(1) ? null : reader.GetString(1);
                if (string.IsNullOrWhiteSpace(genres))
                {
                    continue;
                }

                var migrated = GenreNormalizer.StoreLibraryGenres(genres);
                if (migrated is not null && !string.Equals(migrated, genres, StringComparison.Ordinal))
                {
                    updates.Add((id, migrated));
                }
                else if (migrated is null)
                {
                    updates.Add((id, null));
                }
            }
        }

        if (updates.Count == 0)
        {
            return;
        }

        var source = connection.DataSource;
        if (File.Exists(source))
        {
            var backup = source + ".before-genre-migration";
            if (!File.Exists(backup))
            {
                var temporary = backup + $".{Guid.NewGuid():N}.tmp";
                try
                {
                    using var backupCmd = connection.CreateCommand();
                    backupCmd.CommandText = $"VACUUM INTO '{temporary.Replace("'", "''")}';";
                    await backupCmd.ExecuteNonQueryAsync(ct);
                    File.Move(temporary, backup, overwrite: true);
                }
                finally
                {
                    File.Delete(temporary);
                }
            }
        }

        await using var transaction = await connection.BeginTransactionAsync(ct);
        foreach (var (id, genres) in updates)
        {
            using var updateCmd = connection.CreateCommand();
            updateCmd.Transaction = transaction;
            updateCmd.CommandText = genres is null
                ? "UPDATE MediaItems SET Genres = NULL WHERE Id = @id;"
                : "UPDATE MediaItems SET Genres = @genres WHERE Id = @id;";
            if (genres is not null)
            {
                var genresParam = updateCmd.CreateParameter();
                genresParam.ParameterName = "@genres";
                genresParam.Value = genres;
                updateCmd.Parameters.Add(genresParam);
            }

            var idParam = updateCmd.CreateParameter();
            idParam.ParameterName = "@id";
            idParam.Value = id;
            updateCmd.Parameters.Add(idParam);
            await updateCmd.ExecuteNonQueryAsync(ct);
        }
        await transaction.CommitAsync(ct);
    }

    private const string SchemaSql = @"
CREATE TABLE IF NOT EXISTS ApiTokens (
    Id TEXT NOT NULL PRIMARY KEY,
    Name TEXT NOT NULL,
    TokenHash TEXT NOT NULL,
    TokenPrefix TEXT NOT NULL,
    CreatedAt TEXT NOT NULL,
    LastUsedAt TEXT,
    ExpiresAt TEXT,
    CanRead INTEGER NOT NULL DEFAULT 1,
    CanWrite INTEGER NOT NULL DEFAULT 1,
    CanDelete INTEGER NOT NULL DEFAULT 1,
    EndpointRuleMode TEXT NOT NULL DEFAULT 'all',
    EndpointScopesJson TEXT NOT NULL DEFAULT '[]'
);

CREATE TABLE IF NOT EXISTS CustomLists (
    Id TEXT NOT NULL PRIMARY KEY,
    Name TEXT NOT NULL,
    Description TEXT,
    Icon TEXT DEFAULT 'list',
    Color TEXT,
    CreatedAt TEXT NOT NULL,
    UpdatedAt TEXT NOT NULL,
    SmartQueryJson TEXT
);

CREATE TABLE IF NOT EXISTS Franchises (
    Id TEXT NOT NULL PRIMARY KEY,
    Name TEXT NOT NULL,
    Description TEXT,
    CoverUrl TEXT
);

CREATE TABLE IF NOT EXISTS FranchisePendingSuggestions (
    Id TEXT PRIMARY KEY NOT NULL,
    TargetFranchiseId TEXT REFERENCES Franchises (Id) ON DELETE CASCADE,
    MediaType TEXT NOT NULL,
    MemberItemIdsJson TEXT NOT NULL,
    MatchConfidence INTEGER NOT NULL CHECK (MatchConfidence BETWEEN 0 AND 100),
    EvidenceSummary TEXT NOT NULL,
    Status TEXT NOT NULL CHECK (Status IN ('Pending', 'Dismissed')),
    CreatedAt TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS IX_FranchisePendingSuggestions_Members
    ON FranchisePendingSuggestions (MediaType, ifnull(TargetFranchiseId, ''), MemberItemIdsJson);

CREATE TABLE IF NOT EXISTS FranchiseSuggestionBlacklist (
    Id TEXT PRIMARY KEY NOT NULL,
    MediaType TEXT NOT NULL,
    SourceKey TEXT NOT NULL,
    RejectedItemId TEXT NOT NULL REFERENCES MediaItems (Id) ON DELETE CASCADE,
    CreatedAt TEXT NOT NULL,
    UNIQUE (MediaType, SourceKey, RejectedItemId)
);

CREATE TABLE IF NOT EXISTS Settings (
    Key TEXT NOT NULL PRIMARY KEY,
    Value TEXT NOT NULL,
    UpdatedAt TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS MediaItems (
    Id TEXT NOT NULL PRIMARY KEY,
    Title TEXT NOT NULL,
    Status INTEGER NOT NULL,
    Score INTEGER,
    DetailedScoreJson TEXT,
    StartedAt TEXT,
    FinishedAt TEXT,
    LastActivityAt TEXT,
    Notes TEXT,
    DropReason TEXT,
    DropNotes TEXT,
    QuotesJson TEXT,
    Description TEXT,
    TrailerVideoId TEXT,
    CoverUrl TEXT,
    IsCoverBlurred INTEGER NULL,
    CoversJson TEXT NULL,
    AttachmentsJson TEXT NULL,
    GalleryJson TEXT NULL,
    CreatorImageUrl TEXT,
    SyncStatus INTEGER NOT NULL,
    CreatedAt TEXT NOT NULL,
    UpdatedAt TEXT NOT NULL,
    FranchiseId TEXT,
    FranchiseOrder INTEGER,
    ExternalId TEXT,
    ExternalSource TEXT,
    ImportSource TEXT,
    ExternalRating REAL,
    ExternalRatingVotes INTEGER,
    ExternalRatingsJson TEXT,
    NextAutoRefreshAt TEXT,
    AutoRefreshIntervalDays INTEGER NOT NULL,
    AutoRefreshOverrideDays INTEGER CHECK (AutoRefreshOverrideDays IN (0, 1, 3, 7, 10)),
    LastAutoRefreshedAt TEXT,
    ReleaseDate TEXT,
    ReleaseYear INTEGER,
    EndDate TEXT,
    WatchedOn TEXT,
    ReleaseStatus TEXT,
    OriginalLanguage TEXT,
    CountryOfOrigin TEXT,
    OriginalTitle TEXT,
    AltTitles TEXT,
    Book_Format TEXT,
    Book_SeriesTitle TEXT,
    Isbn TEXT NULL,
    CastJson TEXT,
    StaffJson TEXT,
    TranslatedSynopsis TEXT,
    TranslationLanguage TEXT,
    Genres TEXT,
    Tags TEXT,
    UnlockedAchievements TEXT,
    UserPlatform TEXT,
    RelatedMediaJson TEXT,
    LinkedSourcesJson TEXT,
    PendingMatchesJson TEXT,
    RelatedSource TEXT,
    RelationsCheckedAt TEXT,
    AchievementsJson TEXT,
    RecommendationsJson TEXT,
    RecommendationsUpdatedAt TEXT,
    IsCustomEdited INTEGER NOT NULL,
    MediaType TEXT NOT NULL COLLATE NOCASE,
    Author TEXT,
    CurrentPage INTEGER,
    TotalPages INTEGER,
    CurrentChapter INTEGER,
    TotalChapters INTEGER,
    Manga_Author TEXT,
    Manga_RomajiTitle TEXT,
    Manga_Format TEXT,
    CurrentVolume INTEGER,
    Manga_TotalVolumes INTEGER,
    DurationMinutes INTEGER,
    Director TEXT,
    Movie_IsAnime INTEGER,
    Movie_Studio TEXT,
    Movie_RomajiTitle TEXT,
    Network TEXT,
    TvShow_IsAnime INTEGER,
    TvShow_Studio TEXT,
    TvShow_RomajiTitle TEXT,
    TvShow_EpisodeDurationMinutes INTEGER,
    Platform TEXT,
    HoursPlayed INTEGER,
    SteamLastPlayedAt TEXT,
    Studio TEXT,
    CONSTRAINT FK_MediaItems_Franchises_FranchiseId FOREIGN KEY (FranchiseId) REFERENCES Franchises (Id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS CustomListItems (
    Id TEXT NOT NULL PRIMARY KEY,
    ListId TEXT NOT NULL,
    MediaItemId TEXT NOT NULL,
    [Order] INTEGER NOT NULL,
    AddedAt TEXT NOT NULL,
    CONSTRAINT FK_CustomListItems_CustomLists_ListId FOREIGN KEY (ListId) REFERENCES CustomLists (Id) ON DELETE CASCADE,
    CONSTRAINT FK_CustomListItems_MediaItems_MediaItemId FOREIGN KEY (MediaItemId) REFERENCES MediaItems (Id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS Events (
    Id TEXT NOT NULL PRIMARY KEY,
    MediaId TEXT NOT NULL,
    Type INTEGER NOT NULL,
    OldValue TEXT,
    NewValue TEXT,
    CreatedAt TEXT NOT NULL,
    CONSTRAINT FK_Events_MediaItems_MediaId FOREIGN KEY (MediaId) REFERENCES MediaItems (Id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS MangaVolumes (
    Id TEXT NOT NULL PRIMARY KEY,
    VolumeNumber INTEGER NOT NULL,
    Title TEXT NOT NULL,
    CoverUrl TEXT,
    CurrentPage INTEGER NOT NULL,
    TotalPages INTEGER NOT NULL,
    CurrentChapter INTEGER NOT NULL,
    TotalChapters INTEGER NOT NULL,
    Status INTEGER NOT NULL,
    Score INTEGER,
    Notes TEXT,
    ReleaseDate TEXT,
    MangaId TEXT NOT NULL,
    CONSTRAINT FK_MangaVolumes_MediaItems_MangaId FOREIGN KEY (MangaId) REFERENCES MediaItems (Id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS TvSeasons (
    Id TEXT NOT NULL PRIMARY KEY,
    SeasonNumber INTEGER NOT NULL,
    Title TEXT NOT NULL,
    CoverUrl TEXT,
    CurrentEpisode INTEGER NOT NULL,
    TotalEpisodes INTEGER NOT NULL,
    Status INTEGER NOT NULL,
    Score INTEGER,
    Notes TEXT,
    AirDate TEXT,
    EpisodesData TEXT,
    TvShowId TEXT NOT NULL,
    CONSTRAINT FK_TvSeasons_MediaItems_TvShowId FOREIGN KEY (TvShowId) REFERENCES MediaItems (Id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS Goals (
    Id TEXT NOT NULL PRIMARY KEY,
    Title TEXT NOT NULL,
    Description TEXT,
    Icon TEXT DEFAULT '🎯',
    Year INTEGER NOT NULL,
    TargetCount INTEGER NOT NULL,
    Category TEXT,
    SmartQueryJson TEXT,
    CreatedAt TEXT NOT NULL
);

-- Карантин жанров: нераспознанные теги, отфильтрованные GenreResolver'ом при парсинге.
-- Обновляется лениво, только в момент парсинга, без фоновых таймеров.
CREATE TABLE IF NOT EXISTS UnknownGenreTags (
    Provider TEXT NOT NULL DEFAULT '',
    NormalizedTag TEXT NOT NULL,
    RawSample TEXT NOT NULL,
    HitCount INTEGER NOT NULL,
    LastSeenUtc TEXT NOT NULL,
    CONSTRAINT PK_UnknownGenreTags PRIMARY KEY (NormalizedTag, Provider)
);

CREATE INDEX IF NOT EXISTS IX_Goals_Year ON Goals (Year);

CREATE INDEX IF NOT EXISTS IX_ApiTokens_TokenHash ON ApiTokens (TokenHash);
CREATE INDEX IF NOT EXISTS IX_CustomListItems_ListId_MediaItemId ON CustomListItems (ListId, MediaItemId);
CREATE INDEX IF NOT EXISTS IX_CustomListItems_MediaItemId ON CustomListItems (MediaItemId);
CREATE INDEX IF NOT EXISTS IX_Events_CreatedAt ON Events (CreatedAt);
CREATE INDEX IF NOT EXISTS IX_Events_MediaId ON Events (MediaId);
CREATE INDEX IF NOT EXISTS IX_MangaVolumes_MangaId ON MangaVolumes (MangaId);
CREATE INDEX IF NOT EXISTS IX_MangaVolumes_MangaId_VolumeNumber ON MangaVolumes (MangaId, VolumeNumber);
CREATE INDEX IF NOT EXISTS IX_MediaItems_CreatedAt ON MediaItems (CreatedAt);
CREATE INDEX IF NOT EXISTS IX_MediaItems_FranchiseId ON MediaItems (FranchiseId);
CREATE INDEX IF NOT EXISTS IX_MediaItems_MediaType ON MediaItems (MediaType);
CREATE INDEX IF NOT EXISTS IX_MediaItems_MediaType_Status_CreatedAt ON MediaItems (MediaType, Status, CreatedAt);
CREATE INDEX IF NOT EXISTS IX_MediaItems_Movie_IsAnime ON MediaItems (Movie_IsAnime);
CREATE INDEX IF NOT EXISTS IX_MediaItems_NextAutoRefreshAt ON MediaItems (NextAutoRefreshAt);
CREATE INDEX IF NOT EXISTS IX_MediaItems_Status ON MediaItems (Status);
CREATE INDEX IF NOT EXISTS IX_MediaItems_Status_CreatedAt ON MediaItems (Status, CreatedAt);
CREATE INDEX IF NOT EXISTS IX_MediaItems_TvShow_IsAnime ON MediaItems (TvShow_IsAnime);
CREATE INDEX IF NOT EXISTS IX_TvSeasons_TvShowId ON TvSeasons (TvShowId);
CREATE INDEX IF NOT EXISTS IX_TvSeasons_TvShowId_SeasonNumber ON TvSeasons (TvShowId, SeasonNumber);
";

    /// <summary>Name of the type-discriminator column used for TPH.</summary>
    public const string DiscriminatorColumn = "MediaType";

    /// <summary>Discriminator values written into MediaType for each TPH subtype.</summary>
    public static class MediaTypes
    {
        public const string Game = "Game";
        public const string Book = "Book";
        public const string Manga = "Manga";
        public const string Movie = "Movie";
        public const string TvShow = "TvShow";
    }
}
