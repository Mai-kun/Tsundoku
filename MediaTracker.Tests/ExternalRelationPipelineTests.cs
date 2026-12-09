using System.Net;
using System.Text;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.GetExternalRelations;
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
            Title = "First Movie", ExternalSource = "Kinopoisk", ExternalId = "99",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([new("TMDb", "7", null, false, null, null)])
        };
        await db.InsertMediaItemAsync(item);
        using var http = new StubClient(request => request.AbsolutePath switch
        {
            "/movie/7" => Json("""{"belongs_to_collection":{"id":21,"name":"Collection"}}"""),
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
            Title = "First Game", Platform = "PC", ExternalSource = "Steam", ExternalId = "99",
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

    private static AppDbContext CreateDb()
    {
        var db = new AppDbContext("Data Source=:memory:");
        db.Database.EnsureCreated();
        return db;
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

        public HttpClient CreateClient(string name) => client;

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(respond(request.RequestUri!));

        protected override void Dispose(bool disposing)
        {
            if (disposing) client.Dispose();
            base.Dispose(disposing);
        }
    }
}
