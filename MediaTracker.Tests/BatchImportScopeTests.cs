using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class BatchImportScopeTests
{
    [Fact]
    public async Task EmptyBatchDoesNotActivateServices()
    {
        await using var services = new ServiceCollection().BuildServiceProvider(validateScopes: true);
        await BatchImportEnrichmentJob.RunAsync(services, [], default, new Progress<JobProgressDto>());
    }

    [Fact]
    public async Task ActivationFailureDisposesWorkerScopeBeforeSettlingAndReleasingClaims()
    {
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(15));
        var disposing = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var resume = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var next = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var item = Guid.NewGuid();
        var released = new List<Guid>();
        var jobs = new JobManager(releaseSync: (_, ids) => released.AddRange(ids));
        await using var services = new ServiceCollection()
            .AddScoped(_ => new AppDbContext("Data Source=:memory:"))
            .AddScoped(_ => new DisposalBarrier(disposing, resume.Task))
            .AddScoped<MetadataAggregatorService>(scope =>
            {
                _ = scope.GetRequiredService<DisposalBarrier>();
                throw new InvalidOperationException("metadata unavailable");
            })
            .BuildServiceProvider(validateScopes: true);
        using var worker = new JobWorkerService(jobs, services.GetRequiredService<IServiceScopeFactory>(),
            NullLogger<JobWorkerService>.Instance);
        var id = jobs.EnqueueMedia(null, "batch", (scope, token, progress) =>
            BatchImportEnrichmentJob.RunAsync(scope, [item], token, progress), [item]);
        jobs.Enqueue(null, "next", (_, _, _) => { next.SetResult(); return Task.CompletedTask; });

        await worker.StartAsync(timeout.Token);
        try
        {
            await disposing.Task.WaitAsync(timeout.Token);
            Assert.Equal(JobStatus.Running, jobs.GetSnapshot().Single(job => job.JobId == id).Status);
            Assert.Empty(released);
            Assert.False(next.Task.IsCompleted);

            resume.SetResult();
            await next.Task.WaitAsync(timeout.Token);
            var result = jobs.GetSnapshot().Single(job => job.JobId == id);
            Assert.Equal(JobStatus.Failed, result.Status);
            Assert.Equal("metadata unavailable", result.ErrorMessage);
            Assert.Equal(item, Assert.Single(released));
        }
        finally
        {
            resume.TrySetResult();
            await worker.StopAsync(timeout.Token);
        }
    }

    private sealed class DisposalBarrier(TaskCompletionSource disposing, Task resume) : IAsyncDisposable
    {
        public ValueTask DisposeAsync()
        {
            disposing.SetResult();
            return new ValueTask(resume);
        }
    }
}
