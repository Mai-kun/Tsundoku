using System.Data.Common;

namespace MediaTracker.Server.Infrastructure.Persistence;

public static partial class SqliteSchemaInitializer
{
    private static async Task MigrateCyclesAndStampAsync(DbConnection connection, CancellationToken ct)
    {
        await using var tx = await connection.BeginTransactionAsync(ct);
        using var cmd = connection.CreateCommand();
        cmd.Transaction = tx;

        // A pre-existing item remains its own current period. Do not copy progress,
        // assign dates, synthesize events or infer which cycle an old event belonged to.
        var media = await ColumnsAsync("MediaItems");
        await AddAsync(media, "MediaItems", "CycleId", "TEXT");
        await AddAsync(media, "MediaItems", "CycleToken", "TEXT");
        await AddAsync(media, "MediaItems", "CycleOrdinal", """
            INTEGER NOT NULL DEFAULT 1 CHECK (
                CycleOrdinal >= 1 AND (
                    (CycleOrdinal = 1 AND CycleId IS NULL AND CycleToken IS NULL)
                    OR (CycleId IS NOT NULL AND CycleToken IS NOT NULL)))
            """);
        await AddAsync(media, "MediaItems", "CycleRevision", "INTEGER NOT NULL DEFAULT 0 CHECK (CycleRevision >= 0)");
        await AddAsync(await ColumnsAsync("Events"), "Events", "CycleId", "TEXT");

        cmd.CommandText = """
            CREATE TABLE IF NOT EXISTS ConsumptionCycles (
                Id TEXT NOT NULL PRIMARY KEY,
                MediaId TEXT NOT NULL REFERENCES MediaItems(Id) ON DELETE CASCADE,
                Ordinal INTEGER NOT NULL CHECK (Ordinal >= 1),
                Status INTEGER NOT NULL CHECK (Status IN (2, 4)),
                StartedAt TEXT,
                FinishedAt TEXT,
                SnapshotJson TEXT NOT NULL CHECK (json_valid(SnapshotJson)),
                UNIQUE (MediaId, Ordinal)
            );
            CREATE INDEX IF NOT EXISTS IX_ConsumptionCycles_Status_FinishedAt_MediaId
                ON ConsumptionCycles(Status, FinishedAt, MediaId);
            CREATE UNIQUE INDEX IF NOT EXISTS IX_MediaItems_CycleId
                ON MediaItems(CycleId) WHERE CycleId IS NOT NULL;
            CREATE INDEX IF NOT EXISTS IX_Events_MediaId_CycleId
                ON Events(MediaId, CycleId) WHERE CycleId IS NOT NULL;

            CREATE TRIGGER IF NOT EXISTS TR_Events_StampCycle
            AFTER INSERT ON Events
            -- Status and progress are attempt-specific. Ratings, achievements
            -- and library membership remain attached to the work.
            WHEN NEW.CycleId IS NULL AND NEW.MediaId IS NOT NULL AND NEW.Type IN (1, 3)
            BEGIN
                UPDATE Events SET CycleId = (SELECT COALESCE(CycleId, Id) FROM MediaItems WHERE Id = NEW.MediaId)
                WHERE Id = NEW.Id;
            END;
            """;
        await cmd.ExecuteNonQueryAsync(ct);

        // A period can move between the current projection and the archive. Enforce
        // the work/period pair on assignment without tying its lifetime to either row.
        foreach (var action in new[] { "INSERT", "UPDATE" })
        {
            var operation = action == "INSERT" ? "INSERT" : "UPDATE OF CycleId, MediaId";
            cmd.CommandText = $"""
                CREATE TRIGGER IF NOT EXISTS TR_Events_CheckCycle_{action}
                BEFORE {operation} ON Events
                WHEN NEW.CycleId IS NOT NULL
                  AND NOT EXISTS (SELECT 1 FROM MediaItems WHERE Id = NEW.MediaId AND COALESCE(CycleId, Id) = NEW.CycleId)
                  AND NOT EXISTS (SELECT 1 FROM ConsumptionCycles WHERE MediaId = NEW.MediaId AND Id = NEW.CycleId)
                BEGIN
                    SELECT RAISE(ABORT, 'Cycle does not belong to this work');
                END;
                """;
            await cmd.ExecuteNonQueryAsync(ct);
        }

        // Old writers also participate. Increment on an actual change to a counter,
        // lifecycle field or snapshot input, never just because the row was saved.
        string[] fields =
        [
            "Status", "StartedAt", "FinishedAt", "WatchedOn", "DropReason", "DropNotes", "MediaType",
            "Book_Format", "CurrentPage", "TotalPages", "CurrentChapter", "TotalChapters", "CurrentVolume",
            "Manga_TotalVolumes", "DurationMinutes", "TvShow_EpisodeDurationMinutes", "HoursPlayed",
            "LastActivityAt", "Manga_Format", "SteamLastPlayedAt", "ImportSource", "ExternalSource", "LinkedSourcesJson",
        ];
        await TrackUpdatesAsync("MediaItems", "Id", fields.Where(media.Contains));
        await TrackChildrenAsync("TvSeasons", "TvShowId",
            ["SeasonNumber", "CurrentEpisode", "TotalEpisodes", "EpisodesData"]);
        await TrackChildrenAsync("MangaVolumes", "MangaId",
            ["VolumeNumber", "CurrentPage", "TotalPages", "CurrentChapter", "TotalChapters"]);

        cmd.CommandText = $"PRAGMA user_version = {CurrentSchemaVersion};";
        await cmd.ExecuteNonQueryAsync(ct);
        ct.ThrowIfCancellationRequested();
        await tx.CommitAsync(ct);

        // All interpolated identifiers and constraints are constants above. Never
        // interpolate data or a column name supplied by the file being upgraded.
        async Task<HashSet<string>> ColumnsAsync(string table)
        {
            cmd.CommandText = $"PRAGMA table_info({table});";
            using var reader = await cmd.ExecuteReaderAsync(ct);
            var columns = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            while (await reader.ReadAsync(ct)) columns.Add(reader.GetString(1));
            return columns;
        }

        async Task AddAsync(HashSet<string> columns, string table, string name, string definition)
        {
            if (columns.Contains(name)) return;
            cmd.CommandText = $"ALTER TABLE {table} ADD COLUMN {name} {definition};";
            await cmd.ExecuteNonQueryAsync(ct);
        }

        async Task TrackUpdatesAsync(string table, string parent, IEnumerable<string> names)
        {
            // Only games derive a snapshot field (cumulative hours) from
            // source identity. Linking a book or show cannot change its units.
            var changed = string.Join(" OR ", names.Select(field =>
                field is "SteamLastPlayedAt" or "ImportSource" or "ExternalSource" or "LinkedSourcesJson"
                    ? $"(NEW.MediaType = 'Game' COLLATE NOCASE AND OLD.{field} IS NOT NEW.{field})"
                    : $"OLD.{field} IS NOT NEW.{field}"));
            cmd.CommandText = $"""
                CREATE TRIGGER IF NOT EXISTS TR_{table}_CycleUpdate
                AFTER UPDATE OF {string.Join(", ", names)} ON {table}
                WHEN {changed}
                BEGIN
                    UPDATE MediaItems SET CycleRevision = CycleRevision + 1
                    WHERE Id IN (OLD.{parent}, NEW.{parent});
                END;
                """;
            await cmd.ExecuteNonQueryAsync(ct);
        }

        async Task TrackChildrenAsync(string table, string parent, string[] fields)
        {
            await TrackUpdatesAsync(table, parent, ["Id", parent, "Status", .. fields]);
            cmd.CommandText = $"""
                CREATE TRIGGER IF NOT EXISTS TR_{table}_CycleInsert
                AFTER INSERT ON {table}
                BEGIN
                    UPDATE MediaItems SET CycleRevision = CycleRevision + 1 WHERE Id = NEW.{parent};
                END;
                CREATE TRIGGER IF NOT EXISTS TR_{table}_CycleDelete
                AFTER DELETE ON {table}
                BEGIN
                    UPDATE MediaItems SET CycleRevision = CycleRevision + 1 WHERE Id = OLD.{parent};
                END;
                """;
            await cmd.ExecuteNonQueryAsync(ct);
        }
    }
}
