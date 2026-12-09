using System.Data.Common;
using System.Threading;

using MediaTracker.Server.Features.Media.GetMediaStats;

namespace MediaTracker.Server.Infrastructure.Persistence;

/// <summary>
/// Initialises the SQLite schema using Dapper.AOT-compatible raw SQL. Mirrors the
/// <see cref="MediaTracker.Server.Migrations.InitialCreate"/> migration exactly so the Dapper
/// path can run without EF Core migrations. Idempotent: safe to run on every connection open.
/// </summary>
public static class SqliteSchemaInitializer
{
    private static int _journalModeApplied;

    /// <summary>
    /// Schema revision stored in <c>PRAGMA user_version</c>. MUST be bumped whenever
    /// <see cref="SchemaSql"/> or <see cref="MigrateAsync"/> changes, otherwise databases that are
    /// already stamped skip the new DDL/migration. A matching stamp skips all of it per connection.
    /// v2: таблица карантина жанров UnknownGenreTags + перевод MediaItems.Genres
    /// с локализованных названий на канонические слаги (через GenreResolver).
    /// v3: гранулярные права ApiTokens (CanRead, CanWrite, CanDelete, EndpointRuleMode, EndpointScopesJson).
    /// </summary>
    private const int CurrentSchemaVersion = 3;

    /// <summary>
    /// Applies PRAGMA settings and creates all tables/indexes if they don't exist.
    /// <paramref name="connection"/> must already be open.
    /// </summary>
    public static async Task InitializeAsync(DbConnection connection, CancellationToken ct = default, bool foreignKeys = true)
    {
        // PRAGMA journal_mode = WAL is persistent, so only run once per process.
        // Other pragmas are per-connection and must be reapplied.
        // 4 MB page cache + 4 MB mmap: личная база медиатеки весит считанные мегабайты, так что
        // даже серверный минимум (16 MB cache + 8 MB mmap на каждое соединение пула) — это
        // 15-20 МБ виртуальной проекции, которые в простое работают впустую.
        var pragmaScript = Interlocked.Exchange(ref _journalModeApplied, 1) == 0
            ? "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL; PRAGMA busy_timeout = 5000; PRAGMA cache_size = -4000; PRAGMA mmap_size = 4194304;"
            : "PRAGMA synchronous = NORMAL; PRAGMA busy_timeout = 5000; PRAGMA cache_size = -4000; PRAGMA mmap_size = 4194304;";

        // Foreign keys are per-connection. The EF-compatibility shim (SaveChangesAsync) suspends
        // them so test seeds may insert children before parents, matching Microsoft.Data.Sqlite's
        // default of FK enforcement off.
        pragmaScript += foreignKeys ? " PRAGMA foreign_keys = ON;" : " PRAGMA foreign_keys = OFF;";

        using var pragmaCmd = connection.CreateCommand();
        pragmaCmd.CommandText = pragmaScript;
        await pragmaCmd.ExecuteNonQueryAsync(ct);

        // Fast path: the schema revision is stamped into the database file itself, so a matching
        // value proves the tables, columns and indexes are in place. Skips the ~40 DDL statements
        // and the table_info scan this connection would otherwise redo on every schema check.
        // New/legacy databases report 0 and take the full path below.
        if (await ReadSchemaVersionAsync(connection, ct) == CurrentSchemaVersion)
        {
            return;
        }

        using var cmd = connection.CreateCommand();
        cmd.CommandText = SchemaSql;
        await cmd.ExecuteNonQueryAsync(ct);

        await MigrateAsync(connection, ct);

        // Stamped only after the DDL and migrations succeeded: a failure leaves version 0, so the
        // next start simply retries the full path instead of trusting a half-applied schema.
        using var versionCmd = connection.CreateCommand();
        versionCmd.CommandText = $"PRAGMA user_version = {CurrentSchemaVersion};";
        await versionCmd.ExecuteNonQueryAsync(ct);
    }

    private static async Task<int> ReadSchemaVersionAsync(DbConnection connection, CancellationToken ct)
    {
        using var cmd = connection.CreateCommand();
        cmd.CommandText = "PRAGMA user_version;";
        return Convert.ToInt32(await cmd.ExecuteScalarAsync(ct));
    }

    /// <summary>
    /// Column additions for databases created before the matching CREATE TABLE existed. CREATE TABLE
    /// IF NOT EXISTS cannot touch an already-materialised table, so each added column is checked for
    /// with PRAGMA table_info and appended with ALTER TABLE when missing.
    /// </summary>
    private static async Task MigrateAsync(DbConnection connection, CancellationToken ct)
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

        await MigrateApiTokensColumnsAsync(connection, ct);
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
