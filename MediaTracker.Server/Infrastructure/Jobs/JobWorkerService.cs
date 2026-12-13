using MediaTracker.Server.Features.Jobs;

namespace MediaTracker.Server.Infrastructure.Jobs;

/// <summary>One dedicated worker in each lane. A long import cannot delay manual
/// tasks and an uninterrupted stream of manual requests cannot starve the FIFO.</summary>
public sealed class JobWorkerService(
    JobManager jobs,
    IServiceScopeFactory scopeFactory,
    ILogger<JobWorkerService> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var registration = stoppingToken.Register(jobs.Stop);
        await Task.WhenAll(ProcessQueueAsync(true), ProcessQueueAsync(false)).ConfigureAwait(false);
    }

    private async Task ProcessQueueAsync(bool highPriority)
    {
        // Start both consumers even when the first body runs synchronously up to its first await.
        await Task.Yield();
        try
        {
            while (await jobs.TakeAsync(highPriority).ConfigureAwait(false) is { } run)
                await RunAsync(run.Job, run.Token).ConfigureAwait(false);
        }
        finally
        {
            // A worker exiting unexpectedly must not leave the other lane accepting work.
            jobs.Stop();
        }
    }

    private async Task RunAsync(QueuedJob job, CancellationToken token)
    {
        JobProgressDto? result = null;
        Exception? failure = null;
        try
        {
            token.ThrowIfCancellationRequested();
            await using var scope = scopeFactory.CreateAsyncScope();
            var progress = new InlineProgress(update =>
            {
                if (update.Status is JobStatus.Completed or JobStatus.Failed or JobStatus.Cancelled)
                    Interlocked.CompareExchange(ref result, update, null);
                else if (Volatile.Read(ref result) is null)
                    jobs.Checkpoint(job.JobId, update);
            });
            await job.Work(scope.ServiceProvider, token, progress).ConfigureAwait(false);
        }
        catch (OperationCanceledException) when (token.IsCancellationRequested)
        {
            // The manager already owns the cancellation request.
        }
        catch (Exception ex)
        {
            failure = ex;
            logger.LogError(ex, "Background job {JobId} for media {MediaId} failed", job.JobId, job.MediaId);
        }
        finally
        {
            // A reported success is provisional until the body and its async scope have unwound.
            try
            {
                await jobs.FinishAsync(job.JobId, result, failure).ConfigureAwait(false);
            }
            catch (Exception ex)
            {
                logger.LogError(ex, "Cancellation callback for background job {JobId} failed", job.JobId);
            }
        }
    }

    private sealed class InlineProgress(Action<JobProgressDto> report) : IProgress<JobProgressDto>
    {
        public void Report(JobProgressDto value) => report(value);
    }
}
