using System.Net;
using System.Net.Http.Json;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.GetExternalRelations;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class FranchiseRelationScanTests
{
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task EachItemUsesOneProviderAndOnlySuccessMarksTheCache(bool succeeds)
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var item = LinkedManga();
        await db.InsertMediaItemAsync(item);
        var handler = new RelationHandler((_, _) => Task.FromResult(succeeds
            ? Result<IReadOnlyList<ExternalRelationDto>>.Success([])
            : Result<IReadOnlyList<ExternalRelationDto>>.Failure(Error.Unavailable("provider offline"))));
        var scan = new FranchiseRelationScan(db, new PriorityService(), Options.Create(new ExternalApiOptions()),
            handler, new RateLimitTracker(), new FranchiseGroupingService(db));
        var progress = new ProgressLog();

        Assert.Equal(1, await scan.CountUncheckedAsync(default));
        await scan.RunAsync(progress, default);
        var query = Assert.Single(handler.Calls);
        Assert.Equal("anilist", query.Source);
        Assert.True(query.IsBackgroundScan);
        Assert.Equal(new int?[] { 0, 1 }, progress.Updates.Select(update => update.CompletedItems));
        var stored = Assert.IsType<Manga>(await db.LoadMediaItemAsync(item.Id));
        if (succeeds)
        {
            Assert.Equal(DateTimeKind.Utc, stored.RelationsCheckedAt!.Value.Kind);
            Assert.Equal("[]", stored.RelatedMediaJson);
            Assert.Equal("anilist", stored.RelatedSource);
            Assert.Equal(0, await scan.CountUncheckedAsync(default));
            await scan.RunAsync(new ProgressLog(), default);
            Assert.Single(handler.Calls);
        }
        else
        {
            Assert.Null(stored.RelationsCheckedAt);
            Assert.Equal(1, await scan.CountUncheckedAsync(default));
        }
    }

    [Fact]
    public async Task BackfillSkipsAtFiveAndLeavesTheItemUnchecked()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var item = LinkedManga();
        await db.InsertMediaItemAsync(item);
        var tracker = new RateLimitTracker();
        tracker.Update("anilist", "AniList", 5, 90, 60);
        var handler = new RelationHandler((_, _) =>
            Task.FromResult(Result<IReadOnlyList<ExternalRelationDto>>.Success([])));
        var scan = new FranchiseRelationScan(db, new PriorityService(), Options.Create(new ExternalApiOptions()),
            handler, tracker, new FranchiseGroupingService(db));

        await scan.RunAsync(new ProgressLog(), default);

        Assert.Empty(handler.Calls);
        Assert.Null((await db.LoadMediaItemAsync(item.Id))!.RelationsCheckedAt);
    }

    [Fact]
    public async Task ReserveAlsoAppliesBetweenHttpRequestsInOneLookup()
    {
        var tracker = new RateLimitTracker();
        tracker.Update("anilist", "AniList", 6, 90, 60);
        var transport = new RateLimitedTransport();
        using var client = new HttpClient(new ExternalHttpLoggingHandler(
            NullLogger<ExternalHttpLoggingHandler>.Instance, tracker)
        { InnerHandler = transport });

        using (var scope = tracker.RestrictBackgroundRequests())
        {
            using var first = await client.GetAsync("https://graphql.anilist.co");
            Assert.Equal(HttpStatusCode.OK, first.StatusCode);
            await Assert.ThrowsAsync<HttpRequestException>(() => client.GetAsync("https://graphql.anilist.co"));
            Assert.True(scope.WasDenied);
            Assert.Equal(1, transport.Calls);
        }

        using var manual = await client.GetAsync("https://graphql.anilist.co");
        Assert.Equal(HttpStatusCode.OK, manual.StatusCode);
        Assert.Equal(2, transport.Calls);
    }

    [Fact]
    public async Task LocalEndpointFindsACycleWithoutNetworkAndBackfillRunsInTheCancellableQueue()
    {
        var running = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var handler = new RelationHandler(async (_, ct) =>
        {
            running.TrySetResult();
            await Task.Delay(Timeout.InfiniteTimeSpan, ct);
            return Result<IReadOnlyList<ExternalRelationDto>>.Success([]);
        });
        await using var baseFactory = new CustomWebApplicationFactory();
        using var factory = baseFactory.WithWebHostBuilder(host => host.ConfigureTestServices(services =>
        {
            services.AddSingleton<IGetExternalRelationsHandler>(handler);
            services.AddSingleton<ISourcePriorityService>(new PriorityService());
        }));
        using var client = factory.CreateClient();
        await using var scope = factory.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        await db.InsertMediaItemAsync(LinkedManga());
        await db.InsertMediaItemAsync(new Book { Title = "Northern Cycle: Part 1", Author = "Author A" });
        await db.InsertMediaItemAsync(new Book { Title = "Northern Cycle: Part 2", Author = "Author A" });
        await db.InsertMediaItemAsync(new Movie { Title = "Northern Cycle: Part 3" });
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(15));

        using var localResponse = await client.PostAsync("/api/settings/franchises/reindex", null, timeout.Token);
        localResponse.EnsureSuccessStatusCode();
        var local = await localResponse.Content.ReadFromJsonAsync<FranchiseScanResult>(timeout.Token);
        Assert.Equal(new FranchiseScanResult(4, 1, 0), local);
        Assert.Empty(handler.Calls);
        var suggestions = await client.GetFromJsonAsync<FranchiseSuggestionsDto>("/api/franchises/suggestions", timeout.Token);
        Assert.Equal("book", Assert.Single(suggestions!.Suggestions).MediaType);

        const string endpoint = "/api/settings/franchises/relations";
        Assert.Equal(1, (await client.GetFromJsonAsync<FranchiseRelationCount>(endpoint, timeout.Token))!.UncheckedCount);
        using var queuedResponse = await client.PostAsync(endpoint, null, timeout.Token);
        Assert.Equal(HttpStatusCode.Accepted, queuedResponse.StatusCode);
        var queued = (await queuedResponse.Content.ReadFromJsonAsync<FranchiseRelationJob>(timeout.Token))!;
        var id = Assert.IsType<Guid>(queued.JobId);
        await running.Task.WaitAsync(timeout.Token);
        using var duplicate = await client.PostAsync(endpoint, null, timeout.Token);
        Assert.Equal(id, (await duplicate.Content.ReadFromJsonAsync<FranchiseRelationJob>(timeout.Token))!.JobId);
        var jobs = factory.Services.GetRequiredService<IJobManager>();
        var active = Assert.Single(jobs.GetSnapshot(), job => job.JobId == id);
        Assert.Equal(FranchiseRelationScan.JobKind, active.Kind);
        Assert.Equal(0, active.CompletedItems);
        Assert.Equal(1, active.TotalItems);
        using var cancelled = await client.PostAsync($"/api/jobs/{id}/cancel", null, timeout.Token);
        Assert.Equal(HttpStatusCode.NoContent, cancelled.StatusCode);
        while (!jobs.GetSnapshot().Any(job => job.JobId == id && job.Status == JobStatus.Cancelled))
            await Task.Delay(10, timeout.Token);
        Assert.Single(handler.Calls);
    }

    private static Manga LinkedManga() => new()
    {
        Title = "One standalone manga",
        ExternalSource = "shikimori",
        ExternalId = "17",
        LinkedSourcesJson = LinkedSourceCatalog.Serialize(
        [
            new("shikimori", "17", null, true, null, null),
            new("anilist", "23", null, false, null, null),
            new("kitsu", "47", null, false, null, null),
        ]),
    };

    private sealed class PriorityService : ISourcePriorityService
    {
        public int Version => 0;
        public ValueTask<IReadOnlyList<string>> GetPrioritiesAsync(string type, CancellationToken ct) =>
            ValueTask.FromResult<IReadOnlyList<string>>(["anilist", "shikimori", "kitsu"]);
        public Task<IReadOnlySet<string>> GetDisabledSourcesAsync(CancellationToken ct) =>
            Task.FromResult<IReadOnlySet<string>>(new HashSet<string>());
        public Task SetSourceEnabledAsync(string sourceId, bool enabled, CancellationToken ct) => Task.CompletedTask;
        public void InvalidateCache() { }
    }

    private sealed class RelationHandler(
        Func<GetExternalRelationsQuery, CancellationToken, Task<Result<IReadOnlyList<ExternalRelationDto>>>> respond)
        : IGetExternalRelationsHandler
    {
        public List<GetExternalRelationsQuery> Calls { get; } = [];

        public Task<Result<IReadOnlyList<ExternalRelationDto>>> HandleAsync(GetExternalRelationsQuery query, CancellationToken ct)
        {
            Calls.Add(query);
            return respond(query, ct);
        }
    }

    private sealed class ProgressLog : IProgress<JobProgressDto>
    {
        public List<JobProgressDto> Updates { get; } = [];
        public void Report(JobProgressDto value) => Updates.Add(value);
    }

    private sealed class RateLimitedTransport : HttpMessageHandler
    {
        public int Calls { get; private set; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Calls++;
            var response = new HttpResponseMessage(HttpStatusCode.OK);
            response.Headers.Add("X-RateLimit-Limit", "90");
            response.Headers.Add("X-RateLimit-Remaining", "5");
            response.Headers.Add("X-RateLimit-Reset", "60");
            return Task.FromResult(response);
        }
    }
}
