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
                Release(db, jobs is JobManager manager ? manager.Unclaimed(ids) : ids);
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

    public static void Release(IServiceProvider services, IReadOnlyList<Guid> ids)
    {
        if (ids.Count == 0) return;
        try
        {
            using var scope = services.CreateScope();
            Release(scope.ServiceProvider.GetRequiredService<AppDbContext>(), ids);
        }
        catch (Exception ex)
        {
            Serilog.Log.Warning(ex, "Unable to release media synchronization claims during job cleanup");
        }
    }

    public static void Release(AppDbContext db, IReadOnlyList<Guid> ids)
    {
        if (ids.Count == 0) return;
        var connection = db.Connection;
        if (connection.State != ConnectionState.Open) connection.Open();
        using var cmd = connection.CreateCommand();
        cmd.CommandText = """
            UPDATE MediaItems
            SET SyncStatus = CASE WHEN trim(PendingMatchesJson) <> '' THEN @review ELSE @ready END,
                UpdatedAt = @now
            WHERE SyncStatus = @syncing
              AND Id IN (SELECT value FROM json_each(@ids) UNION ALL SELECT upper(value) FROM json_each(@ids));
            """;
        cmd.Parameters.AddWithValue("@review", (int)SyncStatus.NeedsReview);
        cmd.Parameters.AddWithValue("@ready", (int)SyncStatus.Ready);
        cmd.Parameters.AddWithValue("@now", DateTime.UtcNow.ToString("O"));
        cmd.Parameters.AddWithValue("@syncing", (int)SyncStatus.Syncing);
        cmd.Parameters.AddWithValue("@ids", JsonSerializer.Serialize(ids.ToArray(), AppJsonSerializerContext.Default.GuidArray));
        if (cmd.ExecuteNonQuery() != 0) MediaListCache.Invalidate();
    }
}
