using System.Net;
using System.Text;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.GetExternalRelations;
using MediaTracker.Server.Features.Media.GetRecommendations;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Rawg;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Tmdb;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class ExternalRelationPipelineTests
{
    [Fact]
    public void NormalizesMixedCachePreservingCanonicalKindAndProvider()
    {
        const string input = """
            [
              {"id":"19","title":"Next Game","type":"game","rawRelationType":"OTHER","relationType":"Игры","score":8.4},
              {"relationType":"SEQUEL","media":{"externalId":"42","title":"Next Book","type":"book"}},
              {"id":"bad"}
            ]
            """;

        var rows = RelatedMediaCache.Deserialize(input, "rawg");
        Assert.Equal(2, rows.Count);
        Assert.Equal("OTHER", rows[0].RelationType);
        Assert.Equal("rawg", rows[0].Media.ExternalSource);
        Assert.Equal(8.4, rows[0].Media.Rating);
        Assert.Equal("SEQUEL", rows[1].RelationType);
        var serialized = RelatedMediaCache.Serialize(rows);
        Assert.Contains("\"media\":", serialized);
        Assert.Contains("\"externalId\":\"19\"", serialized);
        Assert.DoesNotContain("\"rawRelationType\"", serialized);
    }

    [Fact]
    public async Task TmdbUsesLinkedIdAndReturnsMovieCollectionMembers()
    {
        await using var db = CreateDb();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var item = new Movie
        {
            Title = "First Movie",
            ExternalSource = "Kinopoisk",
            ExternalId = "99",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([new("TMDb", "7", null, false, null, null)])
        };
        await db.InsertMediaItemAsync(item);
        using var http = new StubClient(request => request.AbsolutePath switch
        {
            "/movie/7" => Json("""{"id":7,"belongs_to_collection":{"id":21,"name":"Collection"}}"""),
            "/collection/21" => Json("""{"parts":[{"id":7,"title":"First Movie"},{"id":8,"title":"Second Movie","release_date":"2025-03-01"}]}"""),
            "/movie/7/recommendations" or "/movie/7/similar" => Json("""{"results":[]}"""),
            _ => throw new InvalidOperationException($"Unexpected request {request.AbsolutePath}")
        });
        var handler = CreateHandler(db, cache, http);

        var result = await handler.HandleAsync(new("movie", "99", item.Title, "tmdb", "related", item.Id), default);
        Assert.True(result.IsSuccess);
        var related = Assert.Single(result.Value);
        Assert.Equal("COLLECTION", related.RelationType);
        Assert.Equal("8", related.Media.ExternalId);
        Assert.Equal("movie", related.Media.Type);
    }

    [Fact]
    public async Task LegacyGameRequestResolvesLinkedRawgIdAndReturnsOnePeer()
    {
        await using var db = CreateDb();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var item = new VideoGame
        {
            Title = "First Game",
            Platform = "PC",
            ExternalSource = "Steam",
            ExternalId = "99",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([new("RAWG", "7", null, false, null, null)])
        };
        await db.InsertMediaItemAsync(item);
        using var http = new StubClient(request => request.AbsolutePath switch
        {
            "/api/games/7/game-series" => Json("""{"results":[{"id":7,"name":"First Game"},{"id":8,"name":"Second Game"}]}"""),
            _ => throw new InvalidOperationException($"Unexpected request {request.AbsolutePath}")
        });
        var handler = CreateHandler(db, cache, http);

        var result = await handler.HandleAsync(new("game", "99", item.Title, "rawg", "related"), default);
        Assert.True(result.IsSuccess);
        var related = Assert.Single(result.Value);
        Assert.Equal("GAME_SERIES", related.RelationType);
        Assert.Equal("8", related.Media.ExternalId);
        Assert.Equal("rawg", related.Media.ExternalSource);
    }

    [Fact]
    public async Task TmdbFallbackSearchDiscardsUnattributedPrimaryIdAndSurfacesFailure()
    {
        await using var db = CreateDb();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var status = HttpStatusCode.TooManyRequests;
        using var http = new StubClient(request =>
        {
            Assert.Equal("/search/movie", request.AbsolutePath);
            Assert.Contains("query=Known%20Movie", request.Query);
            return new HttpResponseMessage(status) { Content = new StringContent("""{"results":[]}""") };
        });
        var handler = CreateHandler(db, cache, http);
        var request = new GetExternalRelationsQuery("movie", "123", " Known Movie ", "tmdb", "related",
            ExternalSource: "Kinopoisk");

        var failed = await handler.HandleAsync(request, default);
        Assert.Equal(ErrorType.Unavailable, failed.Error?.Type);
        status = HttpStatusCode.OK;
        var empty = await handler.HandleAsync(request, default);
        Assert.True(empty.IsSuccess);
        Assert.Empty(empty.Value);
    }

    [Fact]
    public async Task CardRefreshPersistsCheckedEmptyAndThenBypassesStoredAndMemoryCaches()
    {
        await using var db = CreateDb();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var item = new VideoGame { Title = "First Game", Platform = "PC", ExternalSource = "rawg", ExternalId = "7" };
        await db.InsertMediaItemAsync(item);
        var replies = new Queue<HttpResponseMessage>(
        [
            Json("""{"results":[]}"""),
            Json("""{"results":[{"id":8,"name":"Second Game"}]}"""),
            new(HttpStatusCode.TooManyRequests),
        ]);
        using var http = new StubClient(_ => replies.Dequeue());
        var handler = CreateHandler(db, cache, http);
        var query = new GetExternalRelationsQuery("game", null, null, "rawg", "related", item.Id);

        Assert.Empty((await handler.HandleAsync(query, default)).Value!);
        var stored = (await db.LoadMediaItemAsync(item.Id))!;
        Assert.NotNull(stored.RelationsCheckedAt);
        Assert.Equal("[]", stored.RelatedMediaJson);
        Assert.Equal("rawg", stored.RelatedSource);
        Assert.Equal("rawg", http.LastClientName);
        Assert.Empty((await handler.HandleAsync(query, default)).Value!);
        Assert.Equal(2, replies.Count);

        var forced = query with { ForceRefresh = true };
        var peer = Assert.Single((await handler.HandleAsync(forced, default)).Value!);
        stored = (await db.LoadMediaItemAsync(item.Id))!;
        Assert.Equal(peer.Media.ExternalId, Assert.Single(RelatedMediaCache.Deserialize(stored.RelatedMediaJson)).Media.ExternalId);
        var lastSuccessfulCheck = stored.RelationsCheckedAt;
        var lastSuccessfulPayload = stored.RelatedMediaJson;

        Assert.Equal(ErrorType.Unavailable, (await handler.HandleAsync(forced, default)).Error?.Type);
        stored = (await db.LoadMediaItemAsync(item.Id))!;
        Assert.Equal(lastSuccessfulCheck, stored.RelationsCheckedAt);
        Assert.Equal(lastSuccessfulPayload, stored.RelatedMediaJson);
        Assert.Empty(replies);
    }

    [Fact]
    public async Task BackgroundReturnsValidEmptiesWithoutSavingAndRejectsNotFoundOrUnresolvedTargets()
    {
        await using var db = CreateDb();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var item = new Movie { Title = "Movie", ExternalSource = "tmdb", ExternalId = "7" };
        var unmatched = new Movie { Title = "Unmatched", ExternalSource = "kinopoisk", ExternalId = "8" };
        await db.InsertMediaItemAsync(item);
        await db.InsertMediaItemAsync(unmatched);
        var found = true;
        using var http = new StubClient(request => request.AbsolutePath switch
        {
            "/movie/7" => found ? Json("""{"id":7,"belongs_to_collection":null}""") : new(HttpStatusCode.NotFound),
            "/search/movie" => Json("""{"results":[]}"""),
            _ => throw new InvalidOperationException($"Unexpected request {request.AbsolutePath}"),
        });
        var handler = CreateHandler(db, cache, http);
        var query = new GetExternalRelationsQuery("movie", null, null, "tmdb", "series", item.Id)
        {
            IsBackgroundScan = true,
        };
        Assert.Empty((await handler.HandleAsync(query, default)).Value!);
        Assert.Null((await db.LoadMediaItemAsync(item.Id))!.RelationsCheckedAt);

        found = false;
        Assert.Equal(ErrorType.NotFound, (await handler.HandleAsync(query with { ForceRefresh = true }, default)).Error?.Type);
        Assert.True((await handler.HandleAsync(query with { MediaId = unmatched.Id }, default)).IsFailure);
        Assert.Null((await db.LoadMediaItemAsync(item.Id))!.RelatedMediaJson);
        Assert.Null((await db.LoadMediaItemAsync(unmatched.Id))!.RelationsCheckedAt);
    }

    [Fact]
    public async Task RecommendationsAndUnsuccessfulCardRequestsDoNotWriteRelationMarker()
    {
        await using var db = CreateDb();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var item = new Movie { Title = "Movie", ExternalSource = "tmdb", ExternalId = "7" };
        await db.InsertMediaItemAsync(item);
        using var http = new StubClient(request => request.AbsolutePath switch
        {
            "/movie/7/recommendations" => Json("""{"results":[]}"""),
            "/movie/7" => new(HttpStatusCode.NotFound),
            _ => throw new InvalidOperationException($"Unexpected request {request.AbsolutePath}"),
        });
        var handler = CreateHandler(db, cache, http);
        var query = new GetExternalRelationsQuery("movie", null, null, "tmdb", "recommendations", item.Id);
        Assert.Empty((await handler.HandleAsync(query, default)).Value!);
        Assert.True((await handler.HandleAsync(query with { Kind = "related", ForceRefresh = true }, default)).IsFailure);
        Assert.Empty((await handler.HandleAsync(query with { Kind = "related" }, default)).Value!);
        var stored = (await db.LoadMediaItemAsync(item.Id))!;
        Assert.Null(stored.RelationsCheckedAt);
        Assert.Null(stored.RelatedMediaJson);
    }

    [Fact]
    public async Task RecommendationsUseLinkedSourceAndRefreshBothCaches()
    {
        await using var db = CreateDb();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var movie = new Movie
        {
            Title = "Original",
            ExternalSource = "Kinopoisk",
            ExternalId = "99",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([new("TMDb", "7", null, false, null, null)])
        };
        await db.SeedMediaAsync(movie);
        var requests = 0;
        using var http = new StubClient(request =>
        {
            Assert.Equal("/movie/7/recommendations", request.AbsolutePath);
            return ++requests == 1
                ? Json("""{"results":[]}""")
                : Json("""{"results":[{"id":18,"title":"Other"}]}""");
        });
        var handler = new GetRecommendationsHandler(db, CreateHandler(db, cache, http));
        var command = new GetRecommendationsCommand(movie.Id, "tmdb");
        Assert.Empty((await handler.HandleAsync(command, default)).Value!);
        Assert.NotNull((await db.LoadMediaItemAsync(movie.Id))!.RecommendationsUpdatedAt);
        Assert.Empty((await handler.HandleAsync(command, default)).Value!);
        Assert.Equal(1, requests);
        var result = await handler.HandleAsync(command with { ForceRefresh = true }, default);
        Assert.Equal("18", Assert.Single(result.Value!).Id);
        Assert.Equal(2, requests);
    }

    [Theory]
    [InlineData(HttpStatusCode.TooManyRequests)]
    [InlineData(HttpStatusCode.NotFound)]
    public async Task UnconfirmedRecommendationsDoNotCacheAnEmptyResponse(HttpStatusCode status)
    {
        await using var db = CreateDb();
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var game = new VideoGame { Title = "Game", Platform = "PC", ExternalSource = "rawg", ExternalId = "7" };
        await db.SeedMediaAsync(game);
        using var http = new StubClient(_ => new(status));
        var handler = new GetRecommendationsHandler(db, CreateHandler(db, cache, http));
        var result = await handler.HandleAsync(new(game.Id, "rawg"), default);
        Assert.True(result.IsFailure);
        Assert.Null((await db.LoadMediaItemAsync(game.Id))!.RecommendationsUpdatedAt);
    }

    private static AppDbContext CreateDb()
    {
        return MediaFixtures.CreateDatabase("Data Source=:memory:");
    }

    private static GetExternalRelationsHandler CreateHandler(AppDbContext db, IMemoryCache cache, StubClient http)
    {
        var options = Options.Create(new ExternalApiOptions { TmdbApiKey = "test", RawgApiKey = "test" });
        return new GetExternalRelationsHandler(
            new RawgGameService(http, options, NullLogger<RawgGameService>.Instance),
            new TmdbRelationService(http, options),
            null!, cache, db);
    }

    private static HttpResponseMessage Json(string body) =>
        new(HttpStatusCode.OK) { Content = new StringContent(body, Encoding.UTF8, "application/json") };

    private sealed class StubClient : HttpMessageHandler, IHttpClientFactory
    {
        private readonly Func<Uri, HttpResponseMessage> respond;
        private readonly HttpClient client;

        internal StubClient(Func<Uri, HttpResponseMessage> respond)
        {
            this.respond = respond;
            client = new HttpClient(this, disposeHandler: false) { BaseAddress = new Uri("https://example.test/") };
        }

        public string? LastClientName { get; private set; }

        public HttpClient CreateClient(string name)
        {
            LastClientName = name;
            return client;
        }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(respond(request.RequestUri!));

        protected override void Dispose(bool disposing)
        {
            if (disposing) client.Dispose();
            base.Dispose(disposing);
        }
    }
}
