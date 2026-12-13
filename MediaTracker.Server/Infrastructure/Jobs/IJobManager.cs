using MediaTracker.Server.Features.Jobs;

namespace MediaTracker.Server.Infrastructure.Jobs;

/// <summary>One unit of queued work plus the identity every progress report is stamped with.</summary>
public sealed record QueuedJob(
    Guid JobId,
    Guid? MediaId,
    string Title,
    DateTime StartedAt,
    Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> Work)
{
    public string? Kind { get; init; }
    public int? TotalItems { get; init; }
    internal IReadOnlyList<Guid> SyncIds { get; init; } = [];
}

/// <summary>
/// Runs work off the request thread and broadcasts its progress. Everything lives in memory on
/// purpose: a job is a short-lived side effect of adding a title, so persisting it would buy
/// nothing that a restart could not simply re-run.
/// </summary>
public interface IJobManager
{
    /// <summary>Returns an accepted ID or throws JobQueueFullException when full or stopping.</summary>
    Guid Enqueue(
        Guid? mediaId,
        string title,
        Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> work,
        bool highPriority = false,
        string initialStep = "В очереди");

    /// <summary>Associate the rows claimed for enrichment with the lifetime of the queued work.</summary>
    Guid EnqueueMedia(
        Guid? mediaId,
        string title,
        Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> work,
        IReadOnlyList<Guid> syncIds,
        bool highPriority = false,
        string initialStep = "В очереди") =>
        Enqueue(mediaId, title, work, highPriority, initialStep);

    /// <summary>Snapshot of the jobs the UI has to draw right now.</summary>
    IReadOnlyList<JobProgressDto> GetSnapshot();

    /// <summary>Requests cancellation. False when the job is already gone.</summary>
    bool CancelJob(Guid jobId);

    /// <summary>Atomic snapshot followed by live updates. Reconnect after overflow.</summary>
    IAsyncEnumerable<JobProgressDto> SubscribeAsync(CancellationToken ct);

    /// <summary>Publishes an ad-hoc or live progress update directly to the SSE stream.</summary>
    void ReportProgress(Guid jobId, string title, int percent, string step, JobStatus status, string? error = null) { }
}

public sealed class JobQueueFullException() : InvalidOperationException("Background queue is full or stopping.");
