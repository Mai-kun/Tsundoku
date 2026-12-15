using System.Threading.Channels;
using MediaTracker.Server.Common.Middleware;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Infrastructure.Jobs;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class JobLifecycleTests : IDisposable
{
    private readonly CancellationTokenSource _timeout = new(TimeSpan.FromSeconds(15));
    private readonly ServiceProvider _services = new ServiceCollection().BuildServiceProvider();
    private readonly JobManager _jobs = new();

    private JobWorkerService Worker() => new(_jobs, _services.GetRequiredService<IServiceScopeFactory>(),
        NullLogger<JobWorkerService>.Instance);

    private static TaskCompletionSource Signal() => new(TaskCreationOptions.RunContinuationsAsynchronously);
    private static Task Empty(IServiceProvider _, CancellationToken ct, IProgress<JobProgressDto> p) => Task.CompletedTask;
    private static JobProgressDto Update(JobStatus status) =>
        new(Guid.Empty, null, "", 70, "step", status, DateTime.MinValue, null);

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Capacity_RejectsWithoutPublishing_AndCancellationImmediatelyReleasesSlot(bool highPriority)
    {
        var ids = Enumerable.Range(0, JobManager.QueueCapacity)
            .Select(_ => _jobs.Enqueue(null, "queued", Empty, highPriority)).ToArray();
        var full = Assert.Throws<JobQueueFullException>(() => _jobs.Enqueue(null, "rejected", Empty, highPriority));
        var context = new DefaultHttpContext();
        await new GlobalExceptionHandler(NullLogger<GlobalExceptionHandler>.Instance)
            .TryHandleAsync(context, full, default);
        Assert.Equal(429, context.Response.StatusCode);
        Assert.Equal(ids.Length, _jobs.GetSnapshot().Count);
        Assert.All(_jobs.GetSnapshot(), job => Assert.Contains(job.JobId, ids));
        Assert.NotEqual(Guid.Empty, _jobs.Enqueue(null, "other", Empty, !highPriority));
        Assert.True(_jobs.CancelJob(ids[1]));
        Assert.False(_jobs.CancelJob(ids[1]));
        Assert.Equal(JobStatus.Cancelled, State(ids[1]));
        Assert.NotEqual(Guid.Empty, _jobs.Enqueue(null, "replacement", Empty, highPriority));
    }

    [Fact]
    public void UniqueAdmission_FindsExistingWorkEvenWhenFull()
    {
        var id = _jobs.EnqueueUnique("scan", "scan", 3, Empty);
        for (var i = 1; i < JobManager.QueueCapacity; i++) _jobs.Enqueue(null, "queued", Empty);
        Assert.Equal(id, _jobs.EnqueueUnique("scan", "scan", 3, Empty));
        Assert.Throws<JobQueueFullException>(() => _jobs.EnqueueUnique("other", "other", 3, Empty));
    }

    [Fact]
    public async Task EachLaneHasAnIndependentWorker_AndShutdownSettlesActiveAndPending()
    {
        using var worker = Worker();
        var normal = Signal();
        var high = Signal();
        var calls = 0;
        async Task Hold(TaskCompletionSource started, CancellationToken token)
        {
            Interlocked.Increment(ref calls);
            started.SetResult();
            await Task.Delay(Timeout.Infinite, token);
        }

        _jobs.Enqueue(null, "high", (_, t, _) => Hold(high, t), true);
        _jobs.Enqueue(null, "normal", (_, t, _) => Hold(normal, t));
        await worker.StartAsync(_timeout.Token);
        await Task.WhenAll(high.Task, normal.Task).WaitAsync(_timeout.Token);
        Assert.All(_jobs.GetSnapshot(), job => Assert.Equal(JobStatus.Running, job.Status));
        for (var n = 0; n < JobManager.QueueCapacity; n++)
        {
            _jobs.Enqueue(null, "high", (_, t, _) => Hold(high, t), true);
            _jobs.Enqueue(null, "normal", (_, t, _) => Hold(normal, t));
        }
        var importId = Guid.NewGuid();
        _jobs.ReportProgress(importId, "import", 10, "fetch", JobStatus.Running);
        await worker.StopAsync(_timeout.Token);
        _jobs.ReportProgress(importId, "import", 100, "finished", JobStatus.Completed);
        Assert.Equal(JobStatus.Cancelled, State(importId));
        Assert.Equal(2, calls);
        Assert.All(_jobs.GetSnapshot(), job => Assert.Equal(JobStatus.Cancelled, job.Status));
        Assert.Throws<JobQueueFullException>(() => _jobs.Enqueue(null, "rejected", Empty));
    }

    [Fact]
    public async Task CancelledQueuedWorkNeverStarts_AndRunningTokenOutlivesCallbacks()
    {
        using var worker = Worker();
        var started = Signal();
        var callback = Signal();
        var later = Signal();
        var release = Signal();
        var ran = false;
        CancellationToken captured = default;
        var queued = _jobs.Enqueue(null, "skip", (_, _, _) => { ran = true; return Task.CompletedTask; });
        Assert.True(_jobs.CancelJob(queued));
        var id = _jobs.Enqueue(null, "active", async (_, token, _) =>
        {
            captured = token;
            token.Register(() =>
            {
                callback.SetResult();
                throw new InvalidOperationException("callback failure");
            });
            started.SetResult();
            await release.Task;
        });
        _jobs.Enqueue(null, "later", (_, _, _) => { later.SetResult(); return Task.CompletedTask; });
        await worker.StartAsync(_timeout.Token);
        await started.Task.WaitAsync(_timeout.Token);
        Assert.True(_jobs.CancelJob(id));
        await callback.Task.WaitAsync(_timeout.Token);
        Assert.True(_jobs.CancelJob(id));
        Assert.True(captured.WaitHandle.WaitOne(0));
        release.SetResult();
        await later.Task.WaitAsync(_timeout.Token);
        Assert.False(ran);
        Assert.Equal(JobStatus.Cancelled, State(id));
        Assert.False(_jobs.CancelJob(id));
        Assert.Throws<ObjectDisposedException>(() => captured.WaitHandle);
        await worker.StopAsync(_timeout.Token);
    }

    [Fact]
    public async Task FailureAfterReportedSuccessWins_AndLateReportsCannotResurrectOrOverwrite()
    {
        using var worker = Worker();
        var later = Signal();
        IProgress<JobProgressDto>? captured = null;
        var failed = _jobs.Enqueue(null, "failed", (_, _, p) =>
        {
            p.Report(Update(JobStatus.Completed));
            throw new InvalidOperationException("body failed");
        });
        var completed = _jobs.Enqueue(null, "succeeded", (_, _, p) =>
        {
            captured = p;
            return Task.CompletedTask;
        });
        _jobs.Enqueue(null, "later", (_, _, _) => { later.SetResult(); return Task.CompletedTask; });
        await worker.StartAsync(_timeout.Token);
        await later.Task.WaitAsync(_timeout.Token);
        captured!.Report(Update(JobStatus.Running));
        captured.Report(Update(JobStatus.Failed));
        Assert.Equal(JobStatus.Failed, State(failed));
        Assert.Equal(JobStatus.Completed, State(completed));
        await worker.StopAsync(_timeout.Token);
    }

    [Fact]
    public void CompletedRetention_ExpiresOnlyTerminalJobs()
    {
        var clock = new Clock();
        var jobs = new JobManager(clock);
        var active = jobs.Enqueue(null, "keep", Empty);
        var done = jobs.Enqueue(null, "done", Empty);
        Assert.True(jobs.CancelJob(done));
        Assert.Equal(2, jobs.GetSnapshot().Count);
        clock.Seconds = 5;
        Assert.Equal(active, Assert.Single(jobs.GetSnapshot()).JobId);
        Assert.False(jobs.CancelJob(done));
    }

    [Fact]
    public async Task StaggeredExpiry_WaitsForFractionalRemainderAndHandlesANewBurst()
    {
        var clock = new ExpiryClock();
        var jobs = new JobManager(clock);
        void Complete() => jobs.ReportProgress(Guid.NewGuid(), "done", 100, "done", JobStatus.Completed);

        Complete();
        clock.Microseconds = 500;
        Complete();
        clock.Microseconds = 30_000;
        Complete();
        var first = await clock.Timers.Reader.ReadAsync(_timeout.Token);
        Assert.Equal(TimeSpan.FromSeconds(5), first.Delay);

        clock.Microseconds = 5_000_000;
        first.Fire();
        var retry = await clock.Timers.Reader.ReadAsync(_timeout.Token);
        // Inspect the expired head and the next deadline once each. A zero delay
        // would keep taking the registry lock until the clock reached 5,000,500.
        Assert.Equal(5_000_002, clock.Microseconds);
        Assert.Equal(TimeSpan.FromMilliseconds(1), retry.Delay);
        Assert.Equal(2, jobs.GetSnapshot().Count);

        // A snapshot can empty the registry before the pending callback runs.
        clock.Microseconds = 5_030_000;
        Assert.Empty(jobs.GetSnapshot());
        Complete();
        Assert.False(clock.Timers.Reader.TryRead(out _));
        retry.Fire();
        var next = await clock.Timers.Reader.ReadAsync(_timeout.Token);
        Assert.Equal(TimeSpan.FromSeconds(5), next.Delay);
        Assert.Single(jobs.GetSnapshot());
        clock.Microseconds = 10_031_000;
        next.Fire();
        Assert.Empty(jobs.GetSnapshot());
    }

    private sealed class ExpiryClock : TimeProvider
    {
        public long Microseconds { get; set; }
        public override long TimestampFrequency => 1_000_000;
        public override long GetTimestamp() => Microseconds++;
        public Channel<(TimeSpan Delay, Action Fire)> Timers { get; } = Channel.CreateUnbounded<(TimeSpan, Action)>();

        public override ITimer CreateTimer(TimerCallback callback, object? state, TimeSpan dueTime, TimeSpan period)
        {
            Timers.Writer.TryWrite((dueTime, () => callback(state)));
            return base.CreateTimer(callback, state, Timeout.InfiniteTimeSpan, Timeout.InfiniteTimeSpan);
        }
    }

    [Fact]
    public void RepeatedAdmissionAndCancellation_KeepOnlyOneBurstOfTerminalJobs()
    {
        var active = _jobs.Enqueue(null, "active", Empty);
        var ids = new List<Guid>();
        for (var n = 0; n < 128; n++)
        {
            var id = _jobs.Enqueue(null, "queued", Empty);
            ids.Add(id);
            Assert.True(_jobs.CancelJob(id));
        }
        var snapshot = _jobs.GetSnapshot();
        Assert.Equal(65, snapshot.Count);
        Assert.Contains(snapshot, j => j.JobId == active);
        Assert.All(ids.TakeLast(64), id => Assert.Contains(snapshot, j => j.JobId == id));
    }

    private sealed class Clock : TimeProvider
    {
        public long Seconds { get; set; }
        public override long GetTimestamp() => Seconds * TimestampFrequency;
    }

    private JobStatus State(Guid id) => Assert.Single(_jobs.GetSnapshot(), j => j.JobId == id).Status;

    public void Dispose()
    {
        _timeout.Dispose();
        _services.Dispose();
    }
}
