using System.Data.Common;
using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Features.Media.Cycles;

public sealed partial class CycleService
{
    private sealed record State(CycleDto Current, long Revision, string? Token, int ArchivedCompletions);

    public async Task<Result<CyclePage>> ReadAsync(Guid mediaId, int offset, int limit, CancellationToken ct)
    {
        if (offset < 0 || limit is < 1 or > 100)
            return Result<CyclePage>.Failure(Error.Validation("Use a nonnegative offset and a limit between 1 and 100."));

        var connection = await db.OpenConnectionAsync(ct);
        using var tx = connection.BeginTransaction(deferred: true);
        var state = await ReadStateAsync(mediaId, tx, ct);
        if (state is null) return Result<CyclePage>.Failure(Error.NotFound("Media item not found."));
        var page = await ReadPageAsync(mediaId, state, offset, limit, tx, ct);
        await tx.CommitAsync(ct);
        return Result<CyclePage>.Success(page);
    }

    private async Task<CyclePage> ReadPageAsync(Guid mediaId, State state, int offset, int limit,
        SqliteTransaction tx, CancellationToken ct)
    {
        var current = state.Current;
        // Ordinals are contiguous because only the latest repeat can be removed.
        // Seek directly into the (MediaId, Ordinal) index for a deep page.
        using var cmd = db.Connection.CreateCommand();
        cmd.Transaction = tx;
        cmd.CommandText = """
            SELECT Id, Ordinal, Status, StartedAt, FinishedAt, SnapshotJson
            FROM ConsumptionCycles WHERE MediaId = @mediaId AND Ordinal < @before
            ORDER BY Ordinal DESC LIMIT @limit;
            """;
        cmd.Parameters.AddWithValue("@mediaId", Key(mediaId));
        cmd.Parameters.AddWithValue("@before", current.Ordinal - offset);
        cmd.Parameters.AddWithValue("@limit", limit);
        using var rows = await cmd.ExecuteReaderAsync(ct);
        var history = new List<CycleDto>();
        while (await rows.ReadAsync(ct)) history.Add(ReadSnapshot(rows));
        return new(current, [.. history], current.Ordinal - 1,
            state.ArchivedCompletions + (current.Status == (int)MediaStatus.Completed ? 1 : 0),
            state.Revision, state.Token);
    }

    private async Task<CycleDto?> FindArchivedAsync(Guid mediaId, Guid? id, int? ordinal,
        SqliteTransaction tx, CancellationToken ct)
    {
        using var cmd = db.Connection.CreateCommand();
        cmd.Transaction = tx;
        cmd.CommandText = """
            SELECT Id, Ordinal, Status, StartedAt, FinishedAt, SnapshotJson
            FROM ConsumptionCycles WHERE MediaId = @mediaId AND
            """ + (id.HasValue ? " Id = @value" : " Ordinal = @value");
        cmd.Parameters.AddWithValue("@mediaId", Key(mediaId));
        cmd.Parameters.AddWithValue("@value", id.HasValue ? Key(id.Value) : ordinal!.Value);
        using var rows = await cmd.ExecuteReaderAsync(ct);
        return await rows.ReadAsync(ct) ? ReadSnapshot(rows) : null;
    }

    private static CycleDto ReadSnapshot(DbDataReader row)
    {
        var progress = JsonSerializer.Deserialize(row.GetString(5), AppJsonSerializerContext.Default.CycleProgress);
        if (progress?.Seasons is null || progress.Volumes is null ||
            progress.Seasons.Any(s => s is null) || progress.Volumes.Any(v => v is null))
            throw new InvalidDataException("Invalid consumption snapshot.");
        return new(row.GetGuid(0), row.GetInt32(1), row.GetInt32(2),
            Date(row, 3), Date(row, 4), progress);
    }

    private async Task<State?> ReadStateAsync(Guid mediaId, SqliteTransaction tx, CancellationToken ct)
    {
        using var cmd = db.Connection.CreateCommand();
        cmd.Transaction = tx;
        cmd.CommandText = """
            SELECT COALESCE(CycleId, Id), CycleOrdinal, Status, StartedAt, FinishedAt,
                CycleRevision, CycleToken, LOWER(TRIM(MediaType)), CurrentPage, TotalPages, CurrentChapter,
                TotalChapters, CurrentVolume, Manga_TotalVolumes, HoursPlayed, DurationMinutes,
                TvShow_EpisodeDurationMinutes, WatchedOn, DropReason, DropNotes, LastActivityAt,
                Book_Format, Manga_Format,
                (SteamLastPlayedAt IS NOT NULL OR LOWER(TRIM(COALESCE(ImportSource,''))) = 'steam'
                    OR matches_media_source(ExternalSource, LinkedSourcesJson, 'steam')),
                (SELECT COUNT(*) FROM ConsumptionCycles WHERE MediaId = @id AND Status = 2)
            FROM MediaItems WHERE Id = @id;
            """;
        var key = Key(mediaId);
        cmd.Parameters.AddWithValue("@id", key);
        using var r = await cmd.ExecuteReaderAsync(ct);
        if (!await r.ReadAsync(ct)) return null;

        var type = r.GetString(7) switch
        {
            "movie" => nameof(Movie),
            "game" => nameof(VideoGame),
            "tvshow" => nameof(TvShow),
            "book" => nameof(Book),
            "manga" => nameof(Manga),
            _ => throw new InvalidDataException("Unsupported media category."),
        };
        var progress = new CycleProgress
        {
            MediaType = type,
            CurrentPage = Number(8),
            TotalPages = Number(9),
            CurrentChapter = Number(10),
            TotalChapters = Number(11),
            CurrentVolume = Number(12),
            TotalVolumes = Number(13),
            HoursPlayed = Number(14),
            DurationMinutes = Number(15),
            EpisodeDurationMinutes = Number(16),
            WatchedOn = Text(17),
            DropReason = Text(18),
            DropNotes = Text(19),
            LastActivityAt = Date(r, 20),
            Format = type == nameof(Book) ? Text(21) : type == nameof(Manga) ? Text(22) : null,
            CumulativeHours = type == nameof(VideoGame) && r.GetBoolean(23),
        };
        var current = new CycleDto(r.GetGuid(0), r.GetInt32(1), r.GetInt32(2), Date(r, 3), Date(r, 4), progress);
        var revision = r.GetInt64(5);
        var token = Text(6);
        var completed = r.GetInt32(24);
        r.Close();

        if (type == nameof(TvShow))
        {
            var seasons = await AppDbContext.LoadTvSeasons(db.Connection, key, ct, tx);
            progress = progress with
            {
                Seasons = [.. seasons.OrderBy(s => s.SeasonNumber).ThenBy(s => s.Id)
                    .Select(s => new CycleSeason(s.Id, s.SeasonNumber, (int)s.Status, s.CurrentEpisode, s.TotalEpisodes))],
            };
        }
        else if (type == nameof(Manga))
        {
            var volumes = await AppDbContext.LoadMangaVolumes(db.Connection, key, ct, tx);
            progress = progress with
            {
                Volumes = [.. volumes.OrderBy(v => v.VolumeNumber).ThenBy(v => v.Id)
                    .Select(v => new CycleVolume(v.Id, v.VolumeNumber, (int)v.Status,
                        v.CurrentPage, v.TotalPages, v.CurrentChapter, v.TotalChapters))],
            };
        }

        return new(current with { Progress = progress }, revision, token, completed);

        string? Text(int i) => r.IsDBNull(i) ? null : r.GetString(i);
        int? Number(int i) => r.IsDBNull(i) ? null : r.GetInt32(i);
    }

    private static DateTime? Date(DbDataReader row, int i) => row.IsDBNull(i) ? null : row.GetDateTime(i);
    private static string Key(Guid id) => id.ToString().ToUpperInvariant();
}
