using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Infrastructure.Storage;

internal static class BackupDatabase
{
    private static readonly Lazy<Task<HashSet<(string Table, string Column)>>> RequiredSchema = new(async () =>
    {
        using var reference = new SqliteConnection("Data Source=:memory:;Pooling=False");
        await reference.OpenAsync();
        await SqliteSchemaInitializer.InitializeAsync(reference, applyJournalMode: false);
        using var query = reference.CreateCommand();
        return await ReadColumnsAsync(query, CancellationToken.None);
    });

    internal static async Task SnapshotAsync(SqliteConnection source, string destination, CancellationToken ct)
    {
        if (source.State != System.Data.ConnectionState.Open) await source.OpenAsync(ct);
        using var snapshot = source.CreateCommand();
        snapshot.CommandText = "VACUUM INTO $destination;";
        snapshot.Parameters.AddWithValue("$destination", destination);
        await snapshot.ExecuteNonQueryAsync(ct);
        using var file = new FileStream(destination, FileMode.Open, FileAccess.ReadWrite, FileShare.None);
        file.Flush(flushToDisk: true);
    }

    internal static async Task<int> ValidateAsync(string path, IReadOnlyDictionary<string, long>? files,
        bool migrate, int? expectedVersion, CancellationToken ct)
    {
        BackupArchive.EnsureRegular(path);
        using var db = new SqliteConnection(new SqliteConnectionStringBuilder
        {
            DataSource = path,
            Mode = migrate ? SqliteOpenMode.ReadWrite : SqliteOpenMode.ReadOnly,
            Pooling = false,
        }.ToString());
        await db.OpenAsync(ct);
        int version;
        try
        {
            ct.ThrowIfCancellationRequested();
            version = SqliteSchemaInitializer.ReadSupportedSchemaVersion(db);
        }
        catch (UnsupportedSqliteSchemaVersionException error)
        {
            throw BackupArchive.Invalid(error.Message);
        }
        if (expectedVersion is not null && version != expectedVersion)
        {
            throw BackupArchive.Invalid($"SQLite schema version {version} does not match the archive's version {expectedVersion}.");
        }

        using var command = db.CreateCommand();
        command.CommandText = """
            SELECT COUNT(*) FROM sqlite_schema WHERE type = 'table' AND name IN ('MediaItems', 'Settings');
            """;
        if ((long)(await command.ExecuteScalarAsync(ct) ?? 0L) != 2)
        {
            throw BackupArchive.Invalid("The database does not contain a Tsundoku library.");
        }
        await CheckIntegrityAsync(command, ct);
        if (migrate)
        {
            // Staging is a standalone file. Never carry a WAL or rollback journal
            // from validation/migration into the installation transaction.
            command.CommandText = "PRAGMA journal_mode=DELETE; PRAGMA synchronous=FULL;";
            await command.ExecuteNonQueryAsync(ct);
        }
        if (migrate && version < SqliteSchemaInitializer.CurrentSchemaVersion)
        {
            await SqliteSchemaInitializer.InitializeAsync(db, ct, applyJournalMode: false);
            await CheckIntegrityAsync(command, ct);
            version = SqliteSchemaInitializer.CurrentSchemaVersion;
        }

        // The user_version stamp alone cannot prove that all application tables and
        // columns exist. Use the same initializer for the reference schema.
        if (version == SqliteSchemaInitializer.CurrentSchemaVersion)
        {
            var actual = await ReadColumnsAsync(command, ct);
            foreach (var column in await RequiredSchema.Value)
            {
                if (!actual.Contains(column))
                {
                    throw BackupArchive.Invalid($"Required database column missing: {column.Table}.{column.Column}");
                }
            }
        }
        if (files is not null) await CheckAssetsAsync(command, files, ct);
        return version;
    }

    private static async Task<HashSet<(string Table, string Column)>> ReadColumnsAsync(SqliteCommand query, CancellationToken ct)
    {
        query.CommandText = """
            SELECT s.name, c.name FROM sqlite_schema AS s
            JOIN pragma_table_info(s.name) AS c
            WHERE s.type = 'table' AND substr(s.name, 1, 7) <> 'sqlite_';
            """;
        using var reader = await query.ExecuteReaderAsync(ct);
        var columns = new HashSet<(string, string)>();
        while (await reader.ReadAsync(ct))
        {
            columns.Add((reader.GetString(0).ToUpperInvariant(), reader.GetString(1).ToUpperInvariant()));
        }
        return columns;
    }

    private static async Task CheckIntegrityAsync(SqliteCommand command, CancellationToken ct)
    {
        command.CommandText = "PRAGMA integrity_check;";
        using (var reader = await command.ExecuteReaderAsync(ct))
        {
            if (!await reader.ReadAsync(ct) || reader.GetString(0) != "ok" || await reader.ReadAsync(ct))
            {
                throw BackupArchive.Invalid("SQLite integrity check failed.");
            }
        }
        command.CommandText = "PRAGMA foreign_key_check;";
        using var foreignKeys = await command.ExecuteReaderAsync(ct);
        if (await foreignKeys.ReadAsync(ct)) throw BackupArchive.Invalid("SQLite contains broken foreign keys.");
    }

    private static async Task CheckAssetsAsync(SqliteCommand command, IReadOnlyDictionary<string, long> files, CancellationToken ct)
    {
        command.CommandText = "SELECT Id, CoverUrl, CoversJson, GalleryJson, AttachmentsJson FROM MediaItems;";
        using (var reader = await command.ExecuteReaderAsync(ct))
        {
            while (await reader.ReadAsync(ct))
            {
                CheckCover(Value(reader, 1));
                foreach (var cover in JsonSerializer.Deserialize(Value(reader, 2) ?? "[]",
                    AppJsonSerializerContext.Default.IReadOnlyListMediaCoverItemDto) ?? [])
                {
                    CheckCover(cover.ThumbUrl);
                    CheckCover(cover.OriginalUrl);
                }
                foreach (var image in JsonSerializer.Deserialize(Value(reader, 3) ?? "[]",
                    AppJsonSerializerContext.Default.IReadOnlyListMediaGalleryItemDto) ?? [])
                {
                    CheckCover(image.ThumbUrl);
                    CheckCover(image.OriginalUrl);
                }
                foreach (var attachment in JsonSerializer.Deserialize(Value(reader, 4) ?? "[]",
                    AppJsonSerializerContext.Default.IReadOnlyListMediaAttachmentDto) ?? [])
                {
                    if (!Guid.TryParse(reader.GetString(0), out var id) || string.IsNullOrEmpty(attachment.Id)
                        || attachment.Id.Contains('/'))
                    {
                        throw BackupArchive.Invalid("Invalid attachment reference.");
                    }
                    RequireFile($"media/{id}/files/{attachment.Id}", attachment.FileSizeBytes);
                }
            }
        }
        command.CommandText = """
            SELECT CoverUrl FROM TvSeasons
            UNION ALL SELECT CoverUrl FROM Franchises
            UNION ALL SELECT CustomCoverUrl FROM Franchises;
            """;
        using var covers = await command.ExecuteReaderAsync(ct);
        while (await covers.ReadAsync(ct)) CheckCover(Value(covers, 0));

        void CheckCover(string? url)
        {
            const string mediaPrefix = "/media-assets/";
            const string coversPrefix = "/covers/";
            if (url?.StartsWith(mediaPrefix, StringComparison.Ordinal) == true)
            {
                var name = "media/" + Uri.UnescapeDataString(url[mediaPrefix.Length..]);
                RequireFile(name);
                if (name.EndsWith("/thumb.webp", StringComparison.Ordinal))
                {
                    RequireFile(name[..^"thumb.webp".Length] + "original.webp");
                }
            }
            else if (url?.StartsWith(coversPrefix, StringComparison.Ordinal) == true)
            {
                RequireFile("covers/" + Uri.UnescapeDataString(url[coversPrefix.Length..]));
            }
        }

        void RequireFile(string name, long? expectedBytes = null)
        {
            if (!files.TryGetValue(BackupArchive.ValidateName(name), out var size) || size <= 0 ||
                (expectedBytes is not null && size != expectedBytes))
            {
                throw BackupArchive.Invalid($"Missing or truncated media file: {name}");
            }
        }
    }

    private static string? Value(SqliteDataReader reader, int ordinal) =>
        reader.IsDBNull(ordinal) ? null : reader.GetString(ordinal);
}
