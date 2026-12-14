using System.Data;
using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Features.Jobs;

/// <summary>Release only the synchronization claim. Other changes may have committed since
/// the job was queued. Use the same fallback states as startup recovery.</summary>
public static class MediaSyncRecovery
{
    public static bool TryEnqueueEnrichment(
        this IJobManager jobs,
        AppDbContext db,
        Guid? mediaId,
        string title,
        Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> work,
        bool highPriority = false,
        IReadOnlyList<Guid>? syncIds = null)
    {
        var ids = syncIds ?? [mediaId ?? throw new ArgumentNullException(nameof(mediaId))];
        try
        {
            jobs.EnqueueMedia(mediaId, title, work, ids, highPriority);
            return true;
        }
        catch (JobQueueFullException)
        {
            // The user's actual change has committed. Returning a failed create/merge
            // would prompt a duplicate retry. Make the optional missed work explicit.
            Serilog.Log.Warning("Deferred enrichment rejected for {Count} media rows", ids.Count);
            try
            {
                Release(db, jobs as JobManager, ids);
            }
            catch (SqliteException ex)
            {
                // A second fault cannot undo the committed media operation. Startup also
                // reconciles any remaining Syncing rows.
                Serilog.Log.Warning(ex, "Unable to release media synchronization claims after rejection");
            }
            return false;
        }
    }

    public static void Release(
        IServiceProvider services, IReadOnlyList<Guid> ids, CancellationToken owner = default,
        SyncStatus? status = null, bool finalBatch = false, JobManager? manager = null)
    {
        if (ids.Count == 0) return;
        try
        {
            using var scope = services.CreateScope();
            manager ??= scope.ServiceProvider.GetService<JobManager>();
            Release(scope.ServiceProvider.GetRequiredService<AppDbContext>(), manager, ids, owner, status, finalBatch);
        }
        catch (Exception ex)
        {
            Serilog.Log.Warning(ex, "Unable to release media synchronization claims during job cleanup");
        }
    }

    public static void Release(
        AppDbContext db, JobManager? manager, IReadOnlyList<Guid> ids, CancellationToken owner = default,
        SyncStatus? status = null, bool finalBatch = false)
    {
        if (ids.Count == 0) return;
        var connection = db.Connection;
        if (connection.State != ConnectionState.Open) connection.Open();

        // Reserve the writer before the final ownership check. A newer owner is either
        // visible now or its Syncing write will follow this commit. No SQL runs under
        // the manager lock, including the wait for another writer.
        using var transaction = connection.BeginTransaction(deferred: false);
        if (manager is not null) ids = manager.Unclaimed(ids, owner, finalBatch);
        if (ids.Count == 0) return;

        using var cmd = connection.CreateCommand();
        cmd.Transaction = transaction;
        cmd.CommandText = """
            UPDATE MediaItems
            SET SyncStatus = COALESCE(@target, CASE WHEN trim(PendingMatchesJson) <> '' THEN @review ELSE @ready END),
                UpdatedAt = @now
            WHERE SyncStatus = @syncing
              AND Id IN (SELECT value FROM json_each(@ids) UNION ALL SELECT upper(value) FROM json_each(@ids));
            """;
        cmd.Parameters.AddWithValue("@target", status.HasValue ? (int)status.Value : DBNull.Value);
        cmd.Parameters.AddWithValue("@review", (int)SyncStatus.NeedsReview);
        cmd.Parameters.AddWithValue("@ready", (int)SyncStatus.Ready);
        cmd.Parameters.AddWithValue("@now", DateTime.UtcNow.ToString("O"));
        cmd.Parameters.AddWithValue("@syncing", (int)SyncStatus.Syncing);
        cmd.Parameters.AddWithValue("@ids", JsonSerializer.Serialize(ids.ToArray(), AppJsonSerializerContext.Default.GuidArray));
        var changed = cmd.ExecuteNonQuery();
        transaction.Commit();
        if (changed != 0) MediaListCache.Invalidate();
    }
}
