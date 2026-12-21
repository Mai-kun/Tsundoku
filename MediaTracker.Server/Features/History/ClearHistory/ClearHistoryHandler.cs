using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.History.ClearHistory;

public interface IClearHistoryHandler
{
    Task<Result> HandleAsync(CancellationToken ct);
}

/// <summary>
/// Clears recorded events and current tracking dates. Archived attempts are explicitly
/// managed from their work and cannot be overwritten by this legacy operation.
/// </summary>
public sealed class ClearHistoryHandler(AppDbContext db, IMemoryCache cache) : IClearHistoryHandler
{
    public async Task<Result> HandleAsync(CancellationToken ct)
    {
        await using var tx = await db.BeginWriteTransactionAsync(ct);
        using var clear = db.Connection.CreateCommand();
        clear.Transaction = tx;
        clear.CommandText = """
            DELETE FROM Events;
            UPDATE MediaItems SET StartedAt = NULL, FinishedAt = NULL
            WHERE StartedAt IS NOT NULL OR FinishedAt IS NOT NULL;
            """;
        await clear.ExecuteNonQueryAsync(ct);
        ct.ThrowIfCancellationRequested();
        await tx.CommitAsync(ct);

        MediaListCache.Invalidate();
        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);

        return Result.Success();
    }
}
