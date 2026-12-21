using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Features.Media.Cycles;

internal readonly record struct CycleDates(DateTime? StartedAt, DateTime? FinishedAt)
{
    internal static CycleDates Capture(MediaItem item) => new(item.StartedAt, item.FinishedAt);

    internal async Task<Error?> ValidateAsync(MediaItem item, SqliteTransaction transaction,
        CancellationToken ct, bool automatic = false)
    {
        if (item.CycleOrdinal <= 1 || Capture(item) == this ||
            (item.StartedAt is null && item.FinishedAt is null))
            return null;

        var previous = await PreviousAsync(item.Id, item.CycleOrdinal, transaction, ct);

        // A user-entered civil day can be one day ahead of UTC. Only adjust
        // a new status timestamp, never a supplied date or an existing value.
        if (automatic)
        {
            if (StartedAt is null && IsNextDay(item.StartedAt, previous))
                item.StartedAt = previous;
            var earliestFinish = item.StartedAt?.Date ?? previous;
            if (FinishedAt is null && IsNextDay(item.FinishedAt, earliestFinish))
                item.FinishedAt = earliestFinish;
        }

        var first = (item.StartedAt ?? item.FinishedAt)?.Date;
        return first == DateTime.MinValue || first < previous || item.StartedAt?.Date > item.FinishedAt?.Date
            ? Error.Validation("Repeat dates must be ordered and cannot precede an earlier cycle.")
            : null;
    }

    private static bool IsNextDay(DateTime? stamp, DateTime? boundary) =>
        stamp.HasValue && boundary.HasValue && (boundary.Value.Date - stamp.Value.Date).Days == 1;

    internal static async Task<DateTime?> PromotionStartAsync(Guid id, int ordinal, DateTime now,
        SqliteTransaction transaction, CancellationToken ct)
    {
        var previous = await PreviousAsync(id, ordinal, transaction, ct);
        if (IsNextDay(now, previous)) return previous;
        return now.Date < previous ? null : now;
    }

    // An undated predecessor does not erase the last known boundary.
    private static async Task<DateTime?> PreviousAsync(Guid id, int ordinal,
        SqliteTransaction transaction, CancellationToken ct)
    {
        using var cmd = transaction.Connection!.CreateCommand();
        cmd.Transaction = transaction;
        cmd.CommandText = """
            SELECT MAX(date(COALESCE(FinishedAt, StartedAt)))
            FROM ConsumptionCycles WHERE MediaId = @id AND Ordinal < @ordinal
            """;
        cmd.Parameters.AddWithValue("@id", id.ToString().ToUpperInvariant());
        cmd.Parameters.AddWithValue("@ordinal", ordinal);
        using var reader = await cmd.ExecuteReaderAsync(ct);
        await reader.ReadAsync(ct);
        return reader.IsDBNull(0) ? null : reader.GetDateTime(0);
    }
}
