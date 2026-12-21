using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.External.GetExternalRelations;
using MediaTracker.Server.Features.Media.GetRecommendations;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.Persistence;
using Xunit;

namespace MediaTracker.Tests;

public sealed class RecommendationsTests
{
    [Fact]
    public async Task RefreshBypassesBothCachesAndPreservesConcurrentEdits()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var movie = new Movie { Title = "Original", ExternalSource = "tmdb", ExternalId = "42" };
        movie.CacheRecommendations("[]", DateTime.UtcNow);
        await db.SeedMediaAsync(movie);
        var provider = new StubRelations(async () =>
        {
            var current = (await db.LoadMediaItemAsync(movie.Id, default))!;
            current.Notes = "Edited while loading";
            await db.UpdateMediaItemAsync(current, default);
        });
        var handler = new GetRecommendationsHandler(db, provider);
        var request = new GetRecommendationsCommand(movie.Id, "tmdb");
        Assert.True((await handler.HandleAsync(request, default)).TryGetValue(out var cached));
        Assert.Empty(cached);
        Assert.Null(provider.Last);

        var result = await handler.HandleAsync(request with { ForceRefresh = true }, default);
        Assert.True(result.TryGetValue(out var recommendations));
        Assert.Equal("14", Assert.Single(recommendations).Id);
        var updated = (await db.LoadMediaItemAsync(movie.Id, default))!;
        Assert.Equal("Edited while loading", updated.Notes);
        Assert.True(provider.Last!.ForceRefresh);
        Assert.Equal("tmdb", provider.Last.Source);
        var cachedResult = await handler.HandleAsync(request, default);
        Assert.True(cachedResult.TryGetValue(out var replay));
        Assert.Equal("14", Assert.Single(replay).Id);
        Assert.Equal(1, provider.Calls);
    }

    [Fact]
    public async Task RelinkingDuringRefreshRejectsRecommendationsForTheOldSource()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var movie = new Movie { Title = "Original", ExternalSource = "tmdb", ExternalId = "42" };
        await db.SeedMediaAsync(movie);
        var handler = new GetRecommendationsHandler(db, new StubRelations(async () =>
        {
            movie.ExternalId = "43";
            await db.UpdateMediaItemAsync(movie, default);
        }));
        var result = await handler.HandleAsync(new(movie.Id, "tmdb"), default);
        Assert.Equal(ErrorType.Conflict, result.Error?.Type);
        var current = (await db.LoadMediaItemAsync(movie.Id, default))!;
        Assert.Equal("43", current.ExternalId);
        Assert.Null(current.RecommendationsUpdatedAt);
    }

    [Fact]
    public async Task OfflineModeAllowsMatchingCacheOnlyAndNeverQueriesTheProvider()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var movie = new Movie { Title = "Original", ExternalSource = "tmdb", ExternalId = "42" };
        movie.CacheRecommendations("[]", DateTime.UtcNow);
        await db.SeedMediaAsync(movie);
        await AppSettingStore.SetAsync(db, AppSettingStore.OfflineModeKey, "true");
        var provider = new StubRelations(() => Task.CompletedTask);
        var handler = new GetRecommendationsHandler(db, provider);
        Assert.True((await handler.HandleAsync(new(movie.Id, "TMDb"), default)).IsSuccess);
        Assert.True((await handler.HandleAsync(new(movie.Id, "rawg"), default)).IsFailure);
        var result = await handler.HandleAsync(new(movie.Id, "tmdb", true), default);
        Assert.Equal(ErrorType.Unavailable, result.Error?.Type);
        Assert.Equal(0, provider.Calls);
        Assert.Equal("[]", (await db.LoadMediaItemAsync(movie.Id, default))!.RecommendationsJson);
    }

    [Fact]
    public async Task ExplicitProviderCannotReplayAnotherProvidersResults()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var movie = new Movie { Title = "Original", ExternalSource = "tmdb", ExternalId = "42" };
        movie.CacheRecommendations("""[{"id":"7","source":"AniList","title":"Other"}]""", DateTime.UtcNow);
        await db.SeedMediaAsync(movie);
        var provider = new StubRelations(() => Task.CompletedTask);
        var handler = new GetRecommendationsHandler(db, provider);
        var result = await handler.HandleAsync(new(movie.Id, "tmdb"), default);
        Assert.Equal(1, provider.Calls);
        Assert.Equal("14", Assert.Single(result.Value!).Id);
    }

    private sealed class StubRelations(Func<Task> onRequest) : IGetExternalRelationsHandler
    {
        public GetExternalRelationsQuery? Last { get; private set; }
        public int Calls { get; private set; }

        public async Task<Result<IReadOnlyList<ExternalRelationDto>>> HandleAsync(
            GetExternalRelationsQuery query, CancellationToken ct)
        {
            Last = query;
            Calls++;
            await onRequest();
            return Result<IReadOnlyList<ExternalRelationDto>>.Success([
                new("OTHER", new() { Type = "movie", Title = "Another", ExternalSource = "tmdb", ExternalId = "14" })
            ]);
        }
    }
}
