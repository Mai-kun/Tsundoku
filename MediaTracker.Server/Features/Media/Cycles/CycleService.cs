using System.Text.Json;
using Dapper;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.Media.Cycles;

/// <summary>
/// The media row and its children are the only writable current attempt. Earlier
/// terminal attempts are independent snapshots. Never replace a work to restore a cycle.
/// </summary>
public sealed partial class CycleService(AppDbContext db, IMemoryCache cache)
{
    public Task<Result<CyclePage>> StartAsync(Guid mediaId, StartCycleRequest request, CancellationToken ct) =>
        WriteAsync(mediaId, request.CurrentId, request.Revision, async (state, tx) =>
        {
            var current = state.Current;
            if (current.Status != (int)MediaStatus.Completed &&
                !(current.Status == (int)MediaStatus.Dropped && state.ArchivedCompletions > 0))
            {
                return Error.Conflict("Complete the work or resolve the current repeat first.");
            }

            var date = request.StartedAt.Date;
            if (date == default || date < (current.FinishedAt ?? current.StartedAt)?.Date ||
                !await DatesFitAsync(mediaId, current.Ordinal, date, date, tx, ct))
                return Error.Validation("The repeat must follow the previous attempt.");
            if (request.Complete && current.Progress.MediaType != nameof(Movie))
                return Error.Validation("The single-date viewing shortcut is available for movies only.");

            var status = request.Complete ? MediaStatus.Completed : MediaStatus.InProgress;
            var next = new CycleDto(Guid.NewGuid(), checked(current.Ordinal + 1), (int)status,
                request.Complete ? null : date, request.Complete ? date : null,
                CycleProgressRules.Reset(current.Progress));

            await db.Connection.ExecuteAsync(
                """
                INSERT INTO ConsumptionCycles (Id, MediaId, Ordinal, Status, StartedAt, FinishedAt, SnapshotJson)
                VALUES (@id, @mediaId, @Ordinal, @Status, @StartedAt, @FinishedAt, @json)
                """,
                new
                {
                    id = Key(current.Id),
                    mediaId = Key(mediaId),
                    current.Ordinal,
                    current.Status,
                    current.StartedAt,
                    current.FinishedAt,
                    json = Encode(current.Progress),
                }, tx);
            await SwitchAsync(mediaId, next, tx, ct);

            // The archive itself records the dated viewing. Do not generate a
            // synthetic Completed -> Completed change for a same-status shortcut.
            if (current.Status != next.Status)
            {
                await db.InsertMediaEventAsync(new MediaEvent
                {
                    MediaId = mediaId,
                    Type = MediaEventType.StatusChanged,
                    OldValue = ((MediaStatus)current.Status).ToString(),
                    NewValue = status.ToString(),
                }, ct, tx);
            }
            return null;
        }, ct);

    public Task<Result<CyclePage>> CorrectAsync(
        Guid mediaId, Guid cycleId, CorrectCycleRequest request, CancellationToken ct) =>
        WriteAsync(mediaId, request.CurrentId, request.Revision, async (state, tx) =>
        {
            var archived = await FindArchivedAsync(mediaId, cycleId, null, tx, ct);
            if (archived is null) return Error.NotFound("Historical cycle not found.");
            if (request.Status is not (2 or 4))
                return Error.Validation("A historical attempt must be completed or dropped.");

            var progress = CycleProgressRules.Correct(archived.Progress, request.Progress);
            if (progress is null)
                return Error.Validation("Progress must match the recorded units, children and limits.");

            var start = CorrectDate(archived.StartedAt, request.StartedAt);
            var end = CorrectDate(archived.FinishedAt, request.FinishedAt);
            if (start != archived.StartedAt || end != archived.FinishedAt)
            {
                if (start == DateTime.MinValue || end == DateTime.MinValue || start?.Date > end?.Date ||
                    (end ?? start)?.Date > (state.Current.StartedAt ?? state.Current.FinishedAt)?.Date ||
                    !await DatesFitAsync(mediaId, archived.Ordinal, start, end, tx, ct))
                {
                    return Error.Validation("Historical dates must be ordered without overlapping another cycle.");
                }
            }

            if (archived.Status != request.Status && request.Status == (int)MediaStatus.Completed)
                progress = progress with { DropReason = null, DropNotes = null };

            // Corrections change statistics and goal credit, never current
            // progress, recency, or the dates of real activity log entries.
            await db.Connection.ExecuteAsync(
                """
                UPDATE ConsumptionCycles SET Status = @Status, StartedAt = @start, FinishedAt = @end,
                    SnapshotJson = @json WHERE MediaId = @mediaId AND Id = @id;
                UPDATE MediaItems SET CycleRevision = CycleRevision + 1 WHERE Id = @mediaId;
                """,
                new
                {
                    id = Key(cycleId),
                    mediaId = Key(mediaId),
                    request.Status,
                    start,
                    end,
                    json = Encode(progress),
                }, tx);
            return null;
        }, ct);

    public Task<Result<CyclePage>> RemoveAsync(
        Guid mediaId, Guid cycleId, RemoveCycleRequest request, CancellationToken ct) =>
        WriteAsync(mediaId, request.CurrentId, request.Revision, async (state, tx) =>
        {
            var current = state.Current;
            if (cycleId != current.Id || current.Ordinal <= 1)
                return Error.Conflict("Only the latest repeat can be removed.");

            var previous = await FindArchivedAsync(mediaId, null, current.Ordinal - 1, tx, ct);
            if (previous is null || !CycleProgressRules.Compatible(previous.Progress, current.Progress))
                return Error.Conflict("The previous progress no longer matches this work's structure.");

            // Keep observed activity. Never reassign it to the restored attempt.
            await db.Connection.ExecuteAsync(
                """
                UPDATE Events SET CycleId = NULL WHERE MediaId = @mediaId AND CycleId = @id;
                DELETE FROM ConsumptionCycles WHERE MediaId = @mediaId AND Id = @previousId;
                """,
                new { mediaId = Key(mediaId), id = Key(cycleId), previousId = Key(previous.Id) }, tx);
            await SwitchAsync(mediaId, previous, tx, ct);
            return null;
        }, ct);

    private async Task<Result<CyclePage>> WriteAsync(
        Guid mediaId, Guid currentId, long revision, Func<State, SqliteTransaction, Task<Error?>> change, CancellationToken ct)
    {
        // BEGIN IMMEDIATE before reading the expected identity serializes this
        // comparison with progress, child mutations and other lifecycle writes.
        await using var tx = await db.BeginWriteTransactionAsync(ct);
        var state = await ReadStateAsync(mediaId, tx, ct);
        if (state is null) return Result<CyclePage>.Failure(Error.NotFound("Media item not found."));
        if (state.Revision != revision || state.Current.Id != currentId)
            return Result<CyclePage>.Failure(Error.Conflict("Consumption history changed. Reload before trying again."));

        var error = await change(state, tx);
        if (error is not null) return Result<CyclePage>.Failure(error);
        var updated = await ReadStateAsync(mediaId, tx, ct);
        if (updated is null || updated.Revision <= state.Revision)
            return Result<CyclePage>.Failure(Error.Conflict("The cycle could not be updated."));
        var page = await ReadPageAsync(mediaId, updated, 0, 20, tx, ct);
        ct.ThrowIfCancellationRequested();
        await tx.CommitAsync(ct);

        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);
        MediaListCache.Invalidate();
        return Result<CyclePage>.Success(page);
    }

    private async Task SwitchAsync(Guid mediaId, CycleDto next, SqliteTransaction tx, CancellationToken ct)
    {
        var key = Key(mediaId);
        var progress = next.Progress;
        var switched = await db.Connection.ExecuteAsync(
            """
            UPDATE MediaItems SET CycleId = @cycleId, CycleOrdinal = @Ordinal, CycleToken = @token,
                CycleRevision = CycleRevision + 1, Status = @Status, StartedAt = @StartedAt, FinishedAt = @FinishedAt,
                LastActivityAt = @LastActivityAt, UpdatedAt = @now, DropReason = @DropReason, DropNotes = @DropNotes,
                WatchedOn = @WatchedOn, CurrentPage = @CurrentPage, CurrentChapter = @CurrentChapter,
                CurrentVolume = @CurrentVolume, HoursPlayed = CASE WHEN @cumulative THEN HoursPlayed ELSE @HoursPlayed END
            WHERE Id = @key
            """,
            new
            {
                key,
                cycleId = Key(next.Id),
                next.Ordinal,
                token = Key(Guid.NewGuid()),
                next.Status,
                next.StartedAt,
                next.FinishedAt,
                progress.LastActivityAt,
                now = DateTime.UtcNow,
                progress.DropReason,
                progress.DropNotes,
                progress.WatchedOn,
                progress.CurrentPage,
                progress.CurrentChapter,
                progress.CurrentVolume,
                cumulative = progress.CumulativeHours,
                progress.HoursPlayed,
            }, tx);
        if (switched != 1) throw new InvalidDataException("A cycle switch was not applied.");

        foreach (var s in progress.Seasons)
        {
            ct.ThrowIfCancellationRequested();
            var changed = await db.Connection.ExecuteAsync(
                """
                UPDATE TvSeasons SET CurrentEpisode = @CurrentEpisode, Status = @Status
                WHERE TvShowId = @key AND Id = @id
                """, new { key, id = Key(s.Id), s.CurrentEpisode, s.Status }, tx);
            if (changed != 1) throw new InvalidDataException("A cycle season could not be restored.");
        }
        foreach (var v in progress.Volumes)
        {
            ct.ThrowIfCancellationRequested();
            var changed = await db.Connection.ExecuteAsync(
                """
                UPDATE MangaVolumes SET CurrentPage = @CurrentPage, CurrentChapter = @CurrentChapter, Status = @Status
                WHERE MangaId = @key AND Id = @id
                """, new { key, id = Key(v.Id), v.CurrentPage, v.CurrentChapter, v.Status }, tx);
            if (changed != 1) throw new InvalidDataException("A cycle volume could not be restored.");
        }
    }

    private async Task<bool> DatesFitAsync(Guid mediaId, int ordinal, DateTime? start, DateTime? end,
        SqliteTransaction tx, CancellationToken ct)
    {
        var first = (start ?? end)?.Date;
        var last = (end ?? start)?.Date;
        using var cmd = db.Connection.CreateCommand();
        cmd.Transaction = tx;
        cmd.CommandText = """
            SELECT 1 FROM ConsumptionCycles WHERE MediaId = @mediaId
                AND ((Ordinal < @ordinal AND date(COALESCE(FinishedAt, StartedAt)) > date(@first))
                  OR (Ordinal > @ordinal AND date(COALESCE(StartedAt, FinishedAt)) < date(@last)))
            LIMIT 1
            """;
        cmd.Parameters.AddWithValue("@mediaId", Key(mediaId));
        cmd.Parameters.AddWithValue("@ordinal", ordinal);
        cmd.Parameters.AddWithValue("@first", (object?)first ?? DBNull.Value);
        cmd.Parameters.AddWithValue("@last", (object?)last ?? DBNull.Value);
        return await cmd.ExecuteScalarAsync(ct) is null;
    }

    private static DateTime? CorrectDate(DateTime? old, DateTime? value) =>
        old?.Date == value?.Date ? old : value?.Date;

    private static string Encode(CycleProgress progress) =>
        JsonSerializer.Serialize(progress, AppJsonSerializerContext.Default.CycleProgress);
}
