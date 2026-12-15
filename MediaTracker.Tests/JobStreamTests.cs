using System.Data;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class JobStreamTests : IDisposable
{
    private readonly JobManager _jobs = new();
    private readonly CancellationTokenSource _timeout = new(TimeSpan.FromSeconds(15));

    private Guid Queue() => _jobs.Enqueue(null, "queued", (_, _, _) => Task.CompletedTask);

    private IAsyncEnumerator<JobProgressDto> Subscribe() => _jobs.SubscribeAsync(_timeout.Token).GetAsyncEnumerator();

    [Theory]
    [InlineData("/api/jobs/stream", "jobs", StatusCodes.Status200OK, ConnectionState.Closed)]
    [InlineData("/API/JOBS/STREAM/", "jobs", StatusCodes.Status200OK, ConnectionState.Closed)]
    [InlineData("/api/jobs/stream", "media", StatusCodes.Status403Forbidden, ConnectionState.Closed)]
    [InlineData("/api/jobs", "jobs", StatusCodes.Status200OK, ConnectionState.Open)]
    public async Task AuthenticatedStream_ReleasesOnlyItsLookupConnection(
        string path, string scope, int expected, ConnectionState connectionState)
    {
        var connectionString = $"Data Source={Guid.NewGuid():N};Mode=Memory;Cache=Shared;Pooling=False";
        await using var fixture = new AppDbContext(connectionString);
        await fixture.EnsureSchemaAsync();
        var token = Guid.NewGuid().ToString("N");
        await fixture.CreateApiTokenAsync(new ApiToken
        {
            Name = "subscriber",
            TokenHash = ApiTokenHelper.ComputeHash(token),
            TokenPrefix = token[..8],
            EndpointRuleMode = EndpointRuleModes.AllowList,
            EndpointScopesJson = ApiEndpointScopes.SerializeScopes([scope]),
            LastUsedAt = DateTime.UtcNow,
        });

        var lookups = new List<AppDbContext>();
        using var services = new ServiceCollection().AddScoped(_ =>
        {
            var db = new AppDbContext(connectionString);
            lookups.Add(db);
            return db;
        }).BuildServiceProvider();
        using var request = services.CreateScope();
        var context = new DefaultHttpContext { RequestServices = request.ServiceProvider };
        context.Request.Path = path;
        context.Request.Method = HttpMethods.Get;
        context.Request.Headers.Authorization = $"Bearer {token}";
        var entered = false;
        var auth = new ApiKeyAuthMiddleware(_ =>
        {
            entered = true;
            Assert.Equal(connectionState, Assert.Single(lookups).Connection.State);
            return Task.CompletedTask;
        });
        await auth.InvokeAsync(context);
        Assert.Equal(expected, context.Response.StatusCode);
        Assert.Equal(expected == StatusCodes.Status200OK, entered);
        Assert.Equal(connectionState, Assert.Single(lookups).Connection.State);
    }

    [Fact]
    public async Task InitialSnapshotAlreadyListensForUpdates_AndSlowSubscriberKeepsTerminalState()
    {
        var queued = Queue();
        await using var subscriber = Subscribe();
        Assert.True(await subscriber.MoveNextAsync());
        Assert.Equal(JobStatus.Queued, subscriber.Current.Status);

        Assert.True(_jobs.CancelJob(queued));
        var incoming = Guid.NewGuid();
        for (var n = 0; n < 1000; n++) _jobs.ReportProgress(incoming, "import", n, "step", JobStatus.Running);
        Assert.True(await subscriber.MoveNextAsync());
        Assert.Equal(queued, subscriber.Current.JobId);
        Assert.Equal(JobStatus.Cancelled, subscriber.Current.Status);
        Assert.True(await subscriber.MoveNextAsync());
        Assert.Equal(100, subscriber.Current.ProgressPercent);
        Assert.Equal(_jobs.GetSnapshot().Single(j => j.JobId == incoming), subscriber.Current);
    }

    [Fact]
    public async Task Overflow_FinishesWithCurrentSnapshotAndReconnectDoesNotMissTerminal()
    {
        Queue();
        await using var subscriber = Subscribe();
        Assert.True(await subscriber.MoveNextAsync());
        for (var n = 0; n < 65; n++) Assert.True(_jobs.CancelJob(Queue()));
        var expected = _jobs.GetSnapshot();
        var last = new List<JobProgressDto>();
        while (await subscriber.MoveNextAsync()) last.Add(subscriber.Current);
        Assert.Equal(expected, last);
        await using var reconnected = Subscribe();
        foreach (var job in expected)
        {
            Assert.True(await reconnected.MoveNextAsync());
            Assert.Equal(job, reconnected.Current);
        }
    }

    [Fact]
    public async Task DisconnectWhileWaiting_DoesNotAffectOtherSubscribers()
    {
        using var drop = CancellationTokenSource.CreateLinkedTokenSource(_timeout.Token);
        await using var disconnected = _jobs.SubscribeAsync(drop.Token).GetAsyncEnumerator();
        await using var healthy = Subscribe();
        var waiting = disconnected.MoveNextAsync().AsTask();
        var next = healthy.MoveNextAsync().AsTask();
        drop.Cancel();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => waiting);
        var id = Queue();
        Assert.True(await next);
        Assert.Equal(id, healthy.Current.JobId);
        Assert.True(_jobs.CancelJob(id));
        Assert.True(await healthy.MoveNextAsync());
        Assert.Equal(JobStatus.Cancelled, healthy.Current.Status);
    }

    [Fact]
    public async Task WorkerFailure_PublishesTheSameTerminalRecordAsTheRegistry()
    {
        var id = _jobs.Enqueue(null, "failure", (_, _, _) => throw new InvalidOperationException("fixture"));
        await using var subscriber = Subscribe();
        Assert.True(await subscriber.MoveNextAsync());
        using var provider = new ServiceCollection().BuildServiceProvider();
        using var worker = new JobWorkerService(_jobs, provider.GetRequiredService<IServiceScopeFactory>(),
            NullLogger<JobWorkerService>.Instance);
        await worker.StartAsync(_timeout.Token);
        while (await subscriber.MoveNextAsync() && subscriber.Current.Status == JobStatus.Running) { }
        Assert.Equal(id, subscriber.Current.JobId);
        Assert.Equal(JobStatus.Failed, subscriber.Current.Status);
        Assert.Equal(Assert.Single(_jobs.GetSnapshot()), subscriber.Current);
        await worker.StopAsync(_timeout.Token);
        Assert.False(await subscriber.MoveNextAsync());
    }

    public void Dispose() => _timeout.Dispose();
}
