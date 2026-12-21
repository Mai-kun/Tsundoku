using System.Collections.Frozen;
using System.Net.Http.Json;
using FluentAssertions;
using MediaTracker.Server.Features.External.GetExternalRelations;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.AniList;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Kinopoisk;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.LiveLib;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.MangaDex;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.MangaUpdates;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.OpenLibrary;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Rawg;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Simkl;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Tmdb;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

/// <summary>
/// The aggregator persists each provider's answer under its own {source}:{type}:{query} key, so
/// the "All" cascade reuses whatever a provider already returned, switching between "All" and one
/// source costs zero network calls, and priority/toggle changes take effect immediately without
/// waiting for the cache to expire.
/// </summary>
public sealed class MetadataAggregatorCacheTests : IDisposable
{
    private readonly string _tempDir;
    private readonly SearchCacheService _searchCache;
    private readonly FakePriorityService _priorities = new("provider-a", "provider-b");
    private readonly CountingProvider _providerA = new("provider-a");
    private readonly CountingProvider _providerB = new("provider-b");

    public MetadataAggregatorCacheTests()
    {
        _tempDir = Path.Combine(Path.GetTempPath(), $"aggregator-cache-tests-{Guid.NewGuid():N}");
        _searchCache = new SearchCacheService(new AppPaths(_tempDir, isDevelopment: true));
    }

    public void Dispose()
    {
        _searchCache.Dispose();
        if (Directory.Exists(_tempDir))
        {
            Directory.Delete(_tempDir, recursive: true);
        }
    }

    private MetadataAggregatorService CreateAggregator() => CreateAggregator(_priorities, _providerA, _providerB);

    private MetadataAggregatorService CreateAggregator(FakePriorityService priorities, params IMetadataProvider[] providers) => new(
        new FakeResolver(providers),
        priorities,
        new MemoryCache(new MemoryCacheOptions()),
        NullLogger<MetadataAggregatorService>.Instance,
        searchCache: _searchCache);

    private sealed class CountingProvider(string id, string mediaType = "anime") : IMetadataProvider
    {
        private int _searchCalls;

        public int SearchCalls => _searchCalls;

        /// <summary>When true, SearchAsync answers an empty list (a "dry" provider).</summary>
        public bool ReturnsEmpty { get; init; }
        public Func<CancellationToken, Task>? BeforeFirstSearch { get; init; }

        public string Id => id;
        public string Name => id;
        public string Description => string.Empty;
        public IReadOnlyList<string> MediaTypes => [mediaType];
        public bool RequiresApiKey => false;
        public bool OptionalApiKey => false;
        public bool IsDefault => false;
        public bool IsScraper => false;
        public bool SearchReturnsFullDetails => false;

        public async Task<IReadOnlyList<ExternalMediaDto>> SearchAsync(string query, CancellationToken ct)
        {
            var call = Interlocked.Increment(ref _searchCalls);
            if (call == 1 && BeforeFirstSearch is not null)
            {
                await BeforeFirstSearch(ct);
            }

            if (ReturnsEmpty)
            {
                return [];
            }

            return [
                new ExternalMediaDto
                {
                    ExternalId = $"{id}-1",
                    ExternalSource = id,
                    Title = $"{id} result {call} for {query}",
                    Type = mediaType,
                },
            ];
        }

        public Task<ExternalMediaDto?> GetDetailsAsync(string externalId, string title, CancellationToken ct) =>
            Task.FromResult<ExternalMediaDto?>(null);

        public Task<IReadOnlyList<ExternalMediaDto>> SearchByCreatorAsync(string creator, CancellationToken ct) =>
            SearchAsync(creator, ct);

        public Task<ConnectionTestResult> TestConnectionAsync(CancellationToken ct) =>
            Task.FromResult(new ConnectionTestResult(true, 0, "ok"));
    }

    private sealed class FakeResolver(params IMetadataProvider[] providers) : IMetadataProviderResolver
    {
        public IMetadataProvider? Resolve(string type, string? source = null) =>
            providers.FirstOrDefault(provider => provider.Id == source);
    }

    private sealed class FakePriorityService(params string[] sources) : ISourcePriorityService
    {
        private IReadOnlyList<string> _current = sources;

        public int Version { get; private set; } = 1;

        public ValueTask<IReadOnlyList<string>> GetPrioritiesAsync(string type, CancellationToken ct) =>
            ValueTask.FromResult(_current);

        public Task<IReadOnlySet<string>> GetDisabledSourcesAsync(CancellationToken ct) =>
            Task.FromResult<IReadOnlySet<string>>(FrozenSet<string>.Empty);

        public Task SetSourceEnabledAsync(string sourceId, bool enabled, CancellationToken ct) => Task.CompletedTask;

        public void InvalidateCache() { }

        /// <summary>Simulates a settings change: the new list applies and the version bumps.</summary>
        public void SetSources(params string[] sources)
        {
            _current = sources;
            Version++;
        }
    }

    private sealed class SearchReplies(string failure, string empty, int failedCalls = 1) : HttpMessageHandler, IHttpClientFactory
    {
        public int Calls { get; private set; }

        public HttpClient CreateClient(string name) =>
            new(this, disposeHandler: false) { BaseAddress = new Uri("https://fixture.invalid/") };

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            cancellationToken.ThrowIfCancellationRequested();
            if (++Calls > failedCalls) return Task.FromResult(new HttpResponseMessage { Content = new StringContent(empty) });
            return failure switch
            {
                "network" => throw new HttpRequestException("private upstream error"),
                "timeout" => throw new TaskCanceledException("private upstream timeout"),
                "html" => Task.FromResult(new HttpResponseMessage { Content = new StringContent("<html>challenge</html>") }),
                "challenge" => Task.FromResult(new HttpResponseMessage { Content = new StringContent("Доступ ограничен") }),
                "emptyCreator" => Task.FromResult(new HttpResponseMessage
                {
                    Content = new StringContent("""{"data":{"Studio":{"media":{"nodes":[]}}}}"""),
                }),
                "graphql" => Task.FromResult(new HttpResponseMessage
                {
                    Content = new StringContent("""{"errors":[{"message":"private response"}],"data":{"Page":{"media":[]}}}"""),
                }),
                "graphql429" => Task.FromResult(new HttpResponseMessage
                {
                    Content = new StringContent("""{"errors":[{"status":429}]}"""),
                }),
                "invalid" => Task.FromResult(new HttpResponseMessage { Content = new StringContent("{}") }),
                _ => Task.FromResult(new HttpResponseMessage((System.Net.HttpStatusCode)int.Parse(failure))
                {
                    Content = new StringContent("private upstream response"),
                }),
            };
        }
    }

    [Theory]
    [InlineData("book", "401")]
    [InlineData("book", "503")]
    [InlineData("book", "network")]
    [InlineData("book", "invalid")]
    [InlineData("manga", "429")]
    [InlineData("manga", "timeout")]
    [InlineData("manga", "html")]
    [InlineData("manga", "invalid")]
    public async Task RealProviderFailure_PreservesHealthyRowsAndRetriesUntilConfirmedEmpty(string category, string failure)
    {
        using var replies = new SearchReplies(failure, category == "book" ? """{"docs":[]}""" : """{"data":[]}""");
        IMetadataProvider upstream = category == "book"
            ? new OpenLibraryMetadataProvider(replies)
            : new MangaDexMetadataProvider(replies);
        var healthy = new CountingProvider("healthy", category);
        var aggregator = CreateAggregator(new FakePriorityService(healthy.Id, upstream.Id), healthy, upstream);
        List<string> failures = [];

        async Task Search()
        {
            var rows = await aggregator.SearchAsync(category, "fixture", default,
                reportFailure: (type, id) => failures.Add($"{type}:{id}"));
            Assert.Equal(healthy.Id, Assert.Single(rows).ExternalSource);
        }

        await Search();
        Assert.Equal($"{category}:{upstream.Id}", Assert.Single(failures));
        failures.Clear();
        await Search();
        await Search();
        Assert.Empty(failures);
        Assert.Equal(2, replies.Calls);
        Assert.Equal(1, healthy.SearchCalls);
    }

    [Theory]
    [InlineData("anilist", "graphql", "{\"data\":{\"Page\":{\"media\":[]}}}", 1)]
    [InlineData("anilist", "invalid", "{\"data\":{\"Page\":{\"media\":[]}}}", 1)]
    [InlineData("tmdb", "invalid", "{\"results\":[]}", 1)]
    [InlineData("rawg", "invalid", "{\"results\":[]}", 1)]
    [InlineData("livelib", "challenge", "<html>no matches</html>", 1)]
    [InlineData("livelib", "503", "<html>no matches</html>", 1)]
    [InlineData("simkl", "403", "[]", 1)]
    [InlineData("kinopoisk", "401", "{\"films\":[]}", 1)]
    [InlineData("mangaupdates", "503", "{\"results\":[]}", 1)]
    [InlineData("sociallib", "invalid", "[]", 1)]
    [InlineData("sociallib", "503", "[]", 2)]
    public async Task ExplicitProviderSearch_ReportsOnlyExhaustedSearches(string id, string failure, string empty, int failedCalls)
    {
        using var replies = new SearchReplies(failure, empty, failedCalls);
        var options = Options.Create(new ExternalApiOptions
        {
            KinopoiskApiKey = "fixture",
            SimklApiKey = "fixture",
            TmdbApiKey = "fixture",
            RawgApiKey = "fixture",
        });
        IMetadataProvider upstream = id switch
        {
            "anilist" => new AniListMetadataProvider(replies),
            "tmdb" => new TmdbMetadataProvider(replies, options, NullLogger<TmdbMetadataProvider>.Instance, "movie"),
            "rawg" => new RawgMetadataProvider(replies, options, NullLogger<RawgMetadataProvider>.Instance),
            "livelib" => new LiveLibMetadataProvider(replies),
            "kinopoisk" => new KinopoiskMetadataProvider(replies, options),
            "simkl" => new SimklMetadataProvider(replies, options),
            "sociallib" => new SocialLibMetadataProvider(replies, options),
            "mangaupdates" => new MangaUpdatesMetadataProvider(replies),
            _ => throw new ArgumentOutOfRangeException(nameof(id)),
        };
        var aggregator = CreateAggregator(new FakePriorityService(id), upstream);
        List<string> failures = [];
        Task<IReadOnlyList<ExternalMediaDto>> Search() =>
            aggregator.SearchSourceAsync(upstream.MediaTypes[0], "fixture", id, default, reportFailure: failures.Add);

        Assert.Empty(await Search());
        Assert.Equal(id, Assert.Single(failures));
        failures.Clear();
        Assert.Empty(await Search());
        Assert.Empty(await Search());
        Assert.Empty(failures);
        Assert.Equal(failedCalls + 1, replies.Calls);
    }

    [Theory]
    [InlineData("invalid")]
    [InlineData("404")]
    public async Task AniListRecommendations_RequireConfirmedNodesBeforeCaching(string failure)
    {
        using var replies = new SearchReplies(failure, """{"data":{"Media":{"recommendations":{"nodes":[]}}}}""");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var resolver = new FakeResolver(new AniListMetadataProvider(replies));
        var handler = new GetExternalRelationsHandler(null!, null!, resolver, cache, null!);
        var query = new GetExternalRelationsQuery("anime", "42", null, "anilist", "recommendations", ExternalSource: "anilist");
        Assert.True((await handler.HandleAsync(query, default)).IsFailure);
        Assert.True((await handler.HandleAsync(query, default)).IsSuccess);
        Assert.True((await handler.HandleAsync(query, default)).IsSuccess);
        Assert.Equal(2, replies.Calls);
    }

    [Theory]
    [InlineData("429")]
    [InlineData("graphql429")]
    public async Task AniListCreatorSearch_ReportsRateLimitWithoutAnotherRequest(string failure)
    {
        using var replies = new SearchReplies(failure, """{"data":{"Page":{"media":[]}}}""");
        var provider = new AniListMetadataProvider(replies);
        var aggregator = CreateAggregator(new FakePriorityService(provider.Id), provider);
        List<string> failures = [];
        await Assert.ThrowsAsync<SourceUnavailableException>(() =>
            aggregator.SearchSourceAsync("anime", "fixture", provider.Id, default, byCreator: true, reportFailure: failures.Add));
        Assert.Equal(provider.Id, Assert.Single(failures));
        Assert.Equal(1, replies.Calls);
    }

    [Theory]
    [InlineData("503")]
    [InlineData("graphql")]
    [InlineData("invalid")]
    public async Task AniListCreatorSearch_EmptyTitleFallbackCannotConfirmFailedCreatorSearch(string failure)
    {
        using var replies = new SearchReplies(failure, """{"data":{"Page":{"media":[]}}}""");
        var provider = new AniListMetadataProvider(replies);
        var aggregator = CreateAggregator(new FakePriorityService(provider.Id), provider);
        List<string> failures = [];
        Assert.Empty(await aggregator.SearchSourceAsync("anime", "fixture", provider.Id, default,
            byCreator: true, reportFailure: failures.Add));
        Assert.Equal(provider.Id, Assert.Single(failures));
        Assert.Equal(2, replies.Calls);
    }

    [Fact]
    public async Task AniListCreatorSearch_ConfirmedEmptyStillAllowsAnEmptyTitleFallback()
    {
        using var replies = new SearchReplies("emptyCreator", """{"data":{"Page":{"media":[]}}}""");
        var provider = new AniListMetadataProvider(replies);
        Assert.Empty(await provider.SearchByCreatorAsync("fixture", default));
        Assert.Equal(2, replies.Calls);
    }

    [Fact]
    public async Task AniListDetailFallback_AllowsMissingMediaButPropagatesRateLimits()
    {
        using var invalid = new SearchReplies("invalid", "");
        Assert.Null(await new AniListMetadataProvider(invalid).GetDetailsAsync("", "fixture", default));

        using var limited = new SearchReplies("429", "");
        var provider = new AniListMetadataProvider(limited);
        var error = await Assert.ThrowsAsync<HttpRequestException>(() => provider.GetDetailsAsync("", "fixture", default));
        Assert.True(ExternalApiRetry.IsRateLimited(error));
    }

    [Fact]
    public async Task ExplicitProviderSearch_PreservesRateLimitAndSkipsUnsupportedSources()
    {
        using var replies = new SearchReplies("429", """{"docs":[]}""");
        var provider = new OpenLibraryMetadataProvider(replies);
        var aggregator = CreateAggregator(new FakePriorityService(provider.Id), provider);
        List<string> failures = [];
        Assert.Empty(await aggregator.SearchSourceAsync("book", "fixture", "unknown", default, reportFailure: failures.Add));
        Assert.Empty(failures);
        Assert.Equal(0, replies.Calls);

        var error = await Assert.ThrowsAsync<SourceUnavailableException>(() =>
            aggregator.SearchSourceAsync("book", "fixture", provider.Id, default, reportFailure: failures.Add));
        Assert.True(ExternalApiRetry.IsRateLimited(error));
        Assert.DoesNotContain("private", error.Message);
        Assert.Equal(provider.Id, Assert.Single(failures));
        Assert.Empty(await aggregator.SearchSourceAsync("book", "fixture", provider.Id, default));
        Assert.Equal(2, replies.Calls);
    }

    [Fact]
    public async Task SearchBasedConnectionProbe_DoesNotDiscloseUpstreamContent()
    {
        using var replies = new SearchReplies("network", """{"docs":[]}""");
        var result = await new OpenLibraryMetadataProvider(replies).TestConnectionAsync(default);
        Assert.False(result.Success);
        Assert.DoesNotContain("private", result.Message);
    }

    [Fact]
    public async Task DetailFallback_RemainsOptionalWhileSearchHonorsCallerCancellation()
    {
        using var replies = new SearchReplies("503", """{"docs":[]}""");
        var provider = new OpenLibraryMetadataProvider(replies);
        Assert.Null(await provider.GetDetailsAsync("", "fixture", default));
        Assert.Equal(1, replies.Calls);
        using var cancelled = new CancellationTokenSource();
        cancelled.Cancel();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => provider.SearchAsync("fixture", cancelled.Token));
    }

    [Fact]
    public async Task CascadeSearch_PersistsOneEntryPerProvider()
    {
        var aggregator = CreateAggregator();

        var results = await aggregator.SearchAsync("anime", "noragami", CancellationToken.None);

        results.Should().HaveCount(2);
        results.Select(r => r.ExternalSource).Should().BeEquivalentTo("provider-a", "provider-b");

        var info = await _searchCache.GetInfoAsync();
        info.EntryCount.Should().Be(2);

        (await _searchCache.TryGetAsync(SearchCacheService.BuildKey("provider-a", "anime", "noragami"))).Should().NotBeNull();
        (await _searchCache.TryGetAsync(SearchCacheService.BuildKey("provider-b", "anime", "noragami"))).Should().NotBeNull();
    }

    [Fact]
    public async Task RepeatCascade_AnswersFromPersistentCache_WithoutProviderCalls()
    {
        var first = CreateAggregator();
        await first.SearchAsync("anime", "noragami", CancellationToken.None);

        // A fresh aggregator simulates a process restart: its in-memory cache is empty, so only
        // search_cache.db can answer — and the per-provider entries do.
        var second = CreateAggregator();
        var results = await second.SearchAsync("anime", "noragami", CancellationToken.None);

        results.Should().HaveCount(2);
        _providerA.SearchCalls.Should().Be(1, "provider-a answered only once, the second cascade hit the cache");
        _providerB.SearchCalls.Should().Be(1);
    }

    [Fact]
    public async Task ExplicitSourceSearch_ReusesCascadeEntries()
    {
        var aggregator = CreateAggregator();
        await aggregator.SearchAsync("anime", "noragami", CancellationToken.None);

        var results = await aggregator.SearchSourceAsync("anime", "noragami", "provider-b", CancellationToken.None);

        results.Should().HaveCount(1);
        results[0].ExternalSource.Should().Be("provider-b");
        _providerB.SearchCalls.Should().Be(1, "the explicit-source search served the cascade's cached entry");
    }

    [Fact]
    public async Task PriorityOrToggleChange_TakesEffectImmediately()
    {
        var aggregator = CreateAggregator();
        await aggregator.SearchAsync("anime", "noragami", CancellationToken.None);

        // The user disables provider-b in Settings: the merge now iterates only provider-a, and
        // provider-b is never asked again — the cached entry is simply not consulted.
        _priorities.SetSources("provider-a");

        var results = await aggregator.SearchAsync("anime", "noragami", CancellationToken.None);

        results.Should().HaveCount(1);
        results[0].ExternalSource.Should().Be("provider-a");
        _providerB.SearchCalls.Should().Be(1);
        _providerA.SearchCalls.Should().Be(1, "provider-a's answer is still served from its own cache entry");
    }

    [Fact]
    public async Task BypassCache_RefreshesEntries_AndThenReusesThem()
    {
        var aggregator = CreateAggregator();
        await aggregator.SearchAsync("anime", "noragami", CancellationToken.None);

        var refreshed = await aggregator.SearchAsync("anime", "noragami", CancellationToken.None, bypassCache: true);

        refreshed.Should().HaveCount(2);
        _providerA.SearchCalls.Should().Be(2, "bypass re-fetches and refreshes the entries");
        _providerB.SearchCalls.Should().Be(2);

        var third = CreateAggregator();
        var served = await third.SearchAsync("anime", "noragami", CancellationToken.None);

        served.Should().HaveCount(2);
        _providerA.SearchCalls.Should().Be(2, "the refresh repopulated the entries, the next cascade reuses them");
        _providerB.SearchCalls.Should().Be(2);
    }

    [Fact]
    public async Task BypassCache_DoesNotJoinACacheEnabledSearch()
    {
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        var started = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var finish = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var slowProvider = new CountingProvider("provider-b")
        {
            BeforeFirstSearch = ct =>
            {
                started.SetResult();
                return finish.Task.WaitAsync(ct);
            },
        };
        var aggregator = CreateAggregator(_priorities, _providerA, slowProvider);
        await aggregator.SearchSourceAsync("anime", "noragami", "provider-a", timeout.Token);

        var ordinary = aggregator.SearchAsync("anime", "noragami", timeout.Token).AsTask();
        try
        {
            await started.Task.WaitAsync(timeout.Token);
            var refreshed = await aggregator.SearchAsync("anime", "noragami", timeout.Token, bypassCache: true);

            refreshed.Should().Contain(result => result.Title == "provider-a result 2 for noragami");
            slowProvider.SearchCalls.Should().Be(2);
        }
        finally
        {
            finish.TrySetResult();
            await ordinary;
        }
    }

    [Theory]
    [InlineData("type=book&query=earthsea&source=openlibrary", false)]
    [InlineData("type=all&query=9780547773742", true)]
    public async Task SearchEndpoint_RefreshBypassesCacheAndStoresFreshResults(string query, bool searchesBothSources)
    {
        var openLibrary = new CountingProvider("openlibrary", "book");
        var liveLib = new CountingProvider("livelib", "book");
        using var baseFactory = new CustomWebApplicationFactory();
        using var factory = baseFactory.WithWebHostBuilder(host => host.ConfigureTestServices(services =>
        {
            services.AddSingleton(CreateAggregator(new FakePriorityService("openlibrary", "livelib"), openLibrary, liveLib));
        }));
        using var client = factory.CreateClient();
        var path = $"/api/external/search?{query}";

        var original = await client.GetFromJsonAsync<ExternalMediaDto[]>(path);
        var cached = await client.GetFromJsonAsync<ExternalMediaDto[]>(path);
        var refreshed = await client.GetFromJsonAsync<ExternalMediaDto[]>($"{path}&refresh=true");
        var reused = await client.GetFromJsonAsync<ExternalMediaDto[]>(path);

        original.Should().HaveCount(searchesBothSources ? 2 : 1);
        cached.Should().BeEquivalentTo(original);
        refreshed.Should().OnlyContain(result => result.Title.Contains("result 2"));
        reused.Should().BeEquivalentTo(refreshed);
        openLibrary.SearchCalls.Should().Be(2);
        liveLib.SearchCalls.Should().Be(searchesBothSources ? 2 : 0);
    }

    [Fact]
    public async Task SharedSearch_ReportsFailuresOnlyToActiveWaiters()
    {
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        using var cancelled = new CancellationTokenSource();
        var started = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var finish = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var slow = new CountingProvider("provider-b")
        {
            BeforeFirstSearch = async ct =>
            {
                started.SetResult();
                await finish.Task.WaitAsync(ct);
                throw new HttpRequestException();
            },
        };
        var aggregator = CreateAggregator(_priorities, _providerA, slow);
        List<string> failures = [];
        var first = aggregator.SearchAsync("anime", "noragami", cancelled.Token,
            reportFailure: (_, _) => failures.Add("cancelled")).AsTask();
        await started.Task.WaitAsync(timeout.Token);
        var second = aggregator.SearchAsync("anime", "noragami", timeout.Token,
            reportFailure: (type, id) => failures.Add($"{type}:{id}")).AsTask();
        cancelled.Cancel();
        finish.SetResult();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => first);
        (await second).Should().ContainSingle();
        failures.Should().Equal("anime:provider-b");
        slow.SearchCalls.Should().Be(1);
    }

    [Theory]
    [InlineData("type=book&query=earthsea")]
    [InlineData("type=all&query=9780547773742")]
    [InlineData("type=book&query=earthsea&source=livelib")]
    public async Task SearchEndpoint_PreservesRowsAndRetriesFailedSources(string query)
    {
        var openLibrary = new CountingProvider("openlibrary", "book");
        var liveLib = new CountingProvider("livelib", "book")
        {
            BeforeFirstSearch = _ => throw new HttpRequestException("private upstream details"),
        };
        using var baseFactory = new CustomWebApplicationFactory();
        using var factory = baseFactory.WithWebHostBuilder(host => host.ConfigureTestServices(services =>
        {
            services.AddSingleton(CreateAggregator(new FakePriorityService("openlibrary", "livelib"), openLibrary, liveLib));
        }));
        using var client = factory.CreateClient();
        var path = $"/api/external/search?{query}";
        const string header = "X-Tsundoku-Search-Failures";
        var explicitSource = query.Contains("source=");

        using var partial = await client.GetAsync(path);
        partial.EnsureSuccessStatusCode();
        partial.Headers.GetValues(header).Should().Equal("book:livelib");
        (await partial.Content.ReadFromJsonAsync<ExternalMediaDto[]>()).Should().HaveCount(explicitSource ? 0 : 1);

        using var recovered = await client.GetAsync(path);
        recovered.EnsureSuccessStatusCode();
        recovered.Headers.Contains(header).Should().BeFalse();
        (await recovered.Content.ReadFromJsonAsync<ExternalMediaDto[]>()).Should().HaveCount(explicitSource ? 1 : 2);
        openLibrary.SearchCalls.Should().Be(explicitSource ? 0 : 1);
        liveLib.SearchCalls.Should().Be(2);
    }

    [Fact]
    public async Task EmptyProviderAnswer_IsNotPersisted()
    {
        var provider = new CountingProvider("provider-a") { ReturnsEmpty = true };
        var aggregator = new MetadataAggregatorService(
            new FakeResolver(provider),
            _priorities,
            new MemoryCache(new MemoryCacheOptions()),
            NullLogger<MetadataAggregatorService>.Instance,
            searchCache: _searchCache);

        await aggregator.SearchAsync("anime", "noragami", CancellationToken.None);

        var info = await _searchCache.GetInfoAsync();
        info.EntryCount.Should().Be(0, "a dry search keeps going upstream on the next request");
    }
}
