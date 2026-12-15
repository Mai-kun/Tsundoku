using System.Runtime.CompilerServices;
using System.Threading.Channels;
using MediaTracker.Server.Features.Jobs;

namespace MediaTracker.Server.Infrastructure.Jobs;

/// <summary>One lock orders admission, cancellation, terminal state and subscriber publication.
/// Never run a job body, cancellation callback or subscriber continuation under this lock.</summary>
public sealed class JobManager(
    TimeProvider? timeProvider = null,
    Action<JobManager, IReadOnlyList<Guid>>? releaseSync = null) : IJobManager
{
    private static readonly TimeSpan CompletedRetention = TimeSpan.FromSeconds(5);
    private const int SubscriberCapacity = 64;
    // Leave room in one subscriber buffer for both running jobs and two concurrent live
    // import requests (the imports limiter). Split the remaining burst budget evenly.
    public const int QueueCapacity = (SubscriberCapacity - 2 - 2) / 2;

    private readonly TimeProvider _clock = timeProvider ?? TimeProvider.System;
    private readonly object _gate = new();
    private readonly Lane _high = new();
    private readonly Lane _normal = new();
    private readonly Dictionary<Guid, JobProgressDto> _jobs = [];
    private readonly Dictionary<Guid, Run> _running = [];
    private readonly HashSet<IReadOnlyList<Guid>> _preparing = new(ReferenceEqualityComparer.Instance);
    private readonly Queue<(Guid Id, long Timestamp)> _finished = new();
    private readonly HashSet<Subscription> _subscribers = [];
    private bool _stopping;
    private bool _expiryScheduled;

    // Only the wake-up is coalesced. Keeping the work in a removable FIFO releases the
    // closure and its slot immediately when the user cancels a queued job.
    private sealed class Lane
    {
        public LinkedList<QueuedJob> Pending { get; } = new();
        public Channel<bool> Wake { get; } = Channel.CreateBounded<bool>(1);
    }

    private sealed class Run(IReadOnlyList<Guid> syncIds)
    {
        public IReadOnlyList<Guid> SyncIds { get; } = syncIds;
        public CancellationTokenSource Source { get; } = new();
        public Task? Cancellation { get; set; }
        public bool BatchReleased { get; set; }
    }

    public Guid Enqueue(
        Guid? mediaId,
        string title,
        Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> work,
        bool highPriority = false,
        string initialStep = "В очереди") =>
        Enqueue(new QueuedJob(Guid.NewGuid(), mediaId, title, _clock.GetUtcNow().UtcDateTime, work),
            highPriority, initialStep);

    public Guid EnqueueMedia(
        Guid? mediaId,
        string title,
        Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> work,
        IReadOnlyList<Guid> syncIds,
        bool highPriority = false,
        string initialStep = "В очереди") =>
        Enqueue(new QueuedJob(Guid.NewGuid(), mediaId, title, _clock.GetUtcNow().UtcDateTime, work)
        {
            SyncIds = syncIds,
        }, highPriority, initialStep);

    // Optional enrichment persists Syncing before admission. The immutable ID list is
    // also the handoff token. Concurrent requests for the same rows have distinct lists.
    internal sealed class SyncHandoff(IJobManager? jobs) : IDisposable
    {
        public IReadOnlyList<Guid> Ids { get; private set; } = [];

        public SyncHandoff(IJobManager? jobs, IReadOnlyList<Guid> ids) : this(jobs) => Prepare(ids);

        public void Prepare(IReadOnlyList<Guid> ids)
        {
            if (Ids.Count != 0) throw new InvalidOperationException("Synchronization already prepared.");
            if (jobs is JobManager manager && ids.Count > 0)
            {
                lock (manager._gate) manager._preparing.Add(ids);
            }
            Ids = ids;
        }

        public void Dispose() => (jobs as JobManager)?.Abandon(Ids);
    }

    private void Abandon(IReadOnlyList<Guid> ids)
    {
        // A failed request may have prevented an older cancellation from releasing
        // its rows, or persisted only part of a batch.
        lock (_gate)
        {
            if (!_preparing.Remove(ids)) return;
        }
        releaseSync?.Invoke(this, ids);
    }

    // Copy references to the remaining batches under the lock. Never walk potentially large
    // import lists or touch SQLite while blocking admission and progress.
    internal IReadOnlyList<Guid> Unclaimed(IReadOnlyList<Guid> ids, CancellationToken owner, bool finalBatch)
    {
        IReadOnlyList<Guid>[] claims;
        lock (_gate)
        {
            // The worker token identifies a run even when cancelled. Retire a finished batch
            // here so overlapping batches cannot both skip each other in their finally blocks.
            if (finalBatch && _running.Values.FirstOrDefault(run => run.Source.Token == owner) is { } finished)
                finished.BatchReleased = true;

            claims =
            [
                .. _preparing,
                .. _running.Values.Where(run => !run.BatchReleased && run.Source.Token != owner).Select(run => run.SyncIds),
                .. _high.Pending.Select(j => j.SyncIds),
                .. _normal.Pending.Select(j => j.SyncIds),
            ];
        }
        return claims.Length == 0 ? ids : [.. ids.Except(claims.SelectMany(batch => batch))];
    }

    public Guid EnqueueUnique(
        string kind, string title, int totalItems,
        Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> work)
    {
        lock (_gate)
        {
            if (_stopping) throw new JobQueueFullException();
            var active = _jobs.Values.FirstOrDefault(job =>
                job.Kind == kind && job.Status is JobStatus.Queued or JobStatus.Running);
            return active?.JobId ?? Enqueue(new QueuedJob(Guid.NewGuid(), null, title, _clock.GetUtcNow().UtcDateTime, work)
            {
                Kind = kind,
                TotalItems = totalItems,
            }, highPriority: false, initialStep: $"0 / {totalItems}");
        }
    }

    private Guid Enqueue(QueuedJob job, bool highPriority, string initialStep)
    {
        lock (_gate)
        {
            var lane = highPriority ? _high : _normal;
            // Transfer to the queue under the same lock, or withdraw before rejection cleanup.
            if (job.SyncIds.Count > 0) _preparing.Remove(job.SyncIds);
            if (_stopping || lane.Pending.Count >= QueueCapacity) throw new JobQueueFullException();
            lane.Pending.AddLast(job);
            Publish(new JobProgressDto(job.JobId, job.MediaId, job.Title, 0,
                initialStep, JobStatus.Queued, job.StartedAt, null)
            {
                Kind = job.Kind,
                TotalItems = job.TotalItems,
                CompletedItems = job.TotalItems.HasValue ? 0 : null,
            });
            lane.Wake.Writer.TryWrite(true);
            return job.JobId;
        }
    }

    internal async ValueTask<(QueuedJob Job, CancellationToken Token)?> TakeAsync(bool highPriority)
    {
        var lane = highPriority ? _high : _normal;
        while (true)
        {
            lock (_gate)
            {
                if (_stopping) return null;
                if (lane.Pending.First is { Value: var job })
                {
                    lane.Pending.RemoveFirst();
                    var run = new Run(job.SyncIds);
                    _running.Add(job.JobId, run);
                    Publish(_jobs[job.JobId] with { Status = JobStatus.Running, CurrentStep = "Запуск" });
                    return (job, run.Source.Token);
                }
            }

            // Recheck the FIFO even after a stale wake-up from a cancelled job.
            await lane.Wake.Reader.ReadAsync().ConfigureAwait(false);
        }
    }

    public IReadOnlyList<JobProgressDto> GetSnapshot()
    {
        lock (_gate)
        {
            PruneExpired();
            return [.. _jobs.Values.OrderByDescending(job => job.StartedAt)];
        }
    }

    public bool CancelJob(Guid jobId)
    {
        QueuedJob? cancelled;
        lock (_gate)
        {
            if (_running.TryGetValue(jobId, out var run))
            {
                // CancelAsync marks the token synchronously, then runs callbacks outside the lock.
                run.Cancellation ??= run.Source.CancelAsync();
                return true;
            }

            cancelled = CancelPending(_high, jobId) ?? CancelPending(_normal, jobId);
        }

        if (cancelled is null) return false;
        if (cancelled.SyncIds.Count > 0) releaseSync?.Invoke(this, cancelled.SyncIds);
        return true;
    }

    private QueuedJob? CancelPending(Lane lane, Guid id)
    {
        var job = lane.Pending.FirstOrDefault(item => item.JobId == id);
        if (job is null) return null;
        lane.Pending.Remove(job);
        Publish(_jobs[id] with { Status = JobStatus.Cancelled, CurrentStep = "Отменено" });
        return job;
    }

    internal void Stop()
    {
        List<IReadOnlyList<Guid>> cancelled = [];
        lock (_gate)
        {
            if (_stopping) return;
            _stopping = true;
            foreach (var lane in new[] { _high, _normal })
            {
                while (lane.Pending.First is { Value: var job })
                {
                    CancelPending(lane, job.JobId);
                    if (job.SyncIds.Count > 0) cancelled.Add(job.SyncIds);
                }
                lane.Wake.Writer.TryWrite(true);
            }

            foreach (var run in _running.Values)
                run.Cancellation ??= run.Source.CancelAsync();

            // Include request-owned import progress. Its final callback may arrive after shutdown.
            foreach (var active in _jobs.Values.Where(j => j.Status == JobStatus.Running).ToArray())
                Publish(active with { Status = JobStatus.Cancelled, CurrentStep = "Отменено" });
            foreach (var subscriber in _subscribers) subscriber.Changed.Writer.TryComplete();
        }
        foreach (var ids in cancelled) releaseSync?.Invoke(this, ids);
    }

    internal void Checkpoint(Guid id, JobProgressDto progress)
    {
        lock (_gate)
        {
            if (!_running.ContainsKey(id) || _stopping) return;
            Publish(WithProgress(_jobs[id], progress) with { Status = JobStatus.Running });
        }
    }

    private static JobProgressDto WithProgress(JobProgressDto current, JobProgressDto update) =>
        current with
        {
            Status = update.Status,
            CurrentStep = update.CurrentStep,
            ProgressPercent = Math.Clamp(update.ProgressPercent, 0, 100),
            CompletedItems = update.CompletedItems ?? current.CompletedItems,
            TotalItems = update.TotalItems ?? current.TotalItems,
            ErrorMessage = update.ErrorMessage,
        };

    internal async Task FinishAsync(Guid id, JobProgressDto? result, Exception? failure)
    {
        Run run;
        lock (_gate)
        {
            if (!_running.Remove(id, out run!)) return;
            if (!_stopping)
            {
                var current = _jobs[id];
                Publish(run.Cancellation is not null
                    ? current with { Status = JobStatus.Cancelled, CurrentStep = "Отменено" }
                    : failure is not null
                        ? current with { Status = JobStatus.Failed, CurrentStep = "Ошибка", ErrorMessage = failure.Message }
                        : result is not null
                            ? WithProgress(current, result)
                            : current with { Status = JobStatus.Completed, CurrentStep = "Готово", ProgressPercent = 100 });
            }
        }

        using (run.Source)
        {
            if (run.SyncIds.Count > 0 && (failure is not null || run.Cancellation is not null))
                releaseSync?.Invoke(this, run.SyncIds);
            if (run.Cancellation is not null) await run.Cancellation.ConfigureAwait(false);
        }
    }

    // A slow consumer needs one complete state per job, not every intermediate percent.
    // Once distinct jobs outrun this budget, close after a fresh snapshot so the client
    // reconnects instead of silently consuming an incomplete history.
    private sealed class Subscription
    {
        public Channel<Guid> Changed { get; } = Channel.CreateBounded<Guid>(SubscriberCapacity);
        public Dictionary<Guid, JobProgressDto> Pending { get; } = [];
        public bool Overflowed { get; private set; }

        public void Offer(JobProgressDto update)
        {
            if (Overflowed) return;
            if (!Pending.ContainsKey(update.JobId))
            {
                if (Pending.Count == SubscriberCapacity || !Changed.Writer.TryWrite(update.JobId))
                {
                    Overflowed = true;
                    Changed.Writer.TryComplete();
                    return;
                }
            }
            Pending[update.JobId] = update;
        }
    }

    public async IAsyncEnumerable<JobProgressDto> SubscribeAsync(
        [EnumeratorCancellation] CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        var subscriber = new Subscription();
        IReadOnlyList<JobProgressDto> snapshot;
        lock (_gate)
        {
            snapshot = GetSnapshot();
            if (_stopping) subscriber.Changed.Writer.TryComplete();
            else _subscribers.Add(subscriber);
        }
        try
        {
            foreach (var job in snapshot)
            {
                ct.ThrowIfCancellationRequested();
                yield return job;
            }

            await foreach (var id in subscriber.Changed.Reader.ReadAllAsync(ct).ConfigureAwait(false))
            {
                ct.ThrowIfCancellationRequested();
                JobProgressDto? update;
                lock (_gate)
                {
                    if (subscriber.Overflowed) break;
                    subscriber.Pending.Remove(id, out update);
                }
                yield return update!;
            }

            if (subscriber.Overflowed)
            {
                foreach (var current in GetSnapshot())
                {
                    ct.ThrowIfCancellationRequested();
                    yield return current;
                }
            }
        }
        finally
        {
            lock (_gate) _subscribers.Remove(subscriber);
        }
    }

    public void ReportProgress(Guid jobId, string title, int percent, string step, JobStatus status, string? error = null)
    {
        lock (_gate)
        {
            if (_stopping || _running.ContainsKey(jobId)) return;
            if (_jobs.TryGetValue(jobId, out var previous) && previous.Status != JobStatus.Running) return;
            Publish(new JobProgressDto(jobId, null, title, Math.Clamp(percent, 0, 100),
                step, status, previous?.StartedAt ?? _clock.GetUtcNow().UtcDateTime, error));
        }
    }

    // Only called under _gate. One expiry loop per registry, not two timers per completed job.
    private void Publish(JobProgressDto update)
    {
        _jobs[update.JobId] = update;
        if (update.Status is JobStatus.Completed or JobStatus.Failed or JobStatus.Cancelled)
        {
            // Bound churn even if clients repeatedly enqueue and cancel without a worker.
            // One full subscriber budget covers both lanes plus both active import requests.
            if (_finished.Count == SubscriberCapacity) _jobs.Remove(_finished.Dequeue().Id);
            _finished.Enqueue((update.JobId, _clock.GetTimestamp()));
            if (!_expiryScheduled)
            {
                _expiryScheduled = true;
                _ = ExpireAsync();
            }
        }
        foreach (var subscriber in _subscribers) subscriber.Offer(update);
    }

    private TimeSpan PruneExpired()
    {
        while (_finished.TryPeek(out var job))
        {
            var remaining = CompletedRetention - _clock.GetElapsedTime(job.Timestamp);
            if (remaining > TimeSpan.Zero) return remaining;
            _jobs.Remove(_finished.Dequeue().Id);
        }
        return TimeSpan.Zero;
    }

    private async Task ExpireAsync()
    {
        var delay = CompletedRetention;
        while (delay > TimeSpan.Zero)
        {
            // Task.Delay truncates fractional milliseconds. Round up so an early wake
            // cannot spin on the registry lock just before the next record expires.
            var wait = TimeSpan.FromMilliseconds(Math.Ceiling(delay.TotalMilliseconds));
            await Task.Delay(wait, _clock).ConfigureAwait(false);
            lock (_gate)
            {
                delay = PruneExpired();
                _expiryScheduled = delay > TimeSpan.Zero;
            }
        }
    }
}
