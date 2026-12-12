using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.External.GetExternalRelations;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Media.GetRecommendations;

public sealed record GetRecommendationsCommand(
    Guid MediaId,
    string? Source,
    bool ForceRefresh = false);

public interface IGetRecommendationsHandler
{
    Task<Result<IReadOnlyList<ExternalRecommendationDto>>> HandleAsync(
        GetRecommendationsCommand command,
        CancellationToken ct);
}

/// <summary>
/// Loads recommendations for one item and keeps them on the row.
///
/// The list used to be fetched by the browser and posted back as a blob the detail screen then parsed,
/// so it lived in a localStorage cache and in whatever the provider happened to return at the time. It
/// now lives next to the item it describes: a fresh copy is served straight out of SQLite, so reloading
/// the page costs no request and the tab is already populated when it opens.
/// </summary>
public sealed class GetRecommendationsHandler(
    AppDbContext db,
    IGetExternalRelationsHandler relations) : IGetRecommendationsHandler
{
    public async Task<Result<IReadOnlyList<ExternalRecommendationDto>>> HandleAsync(
        GetRecommendationsCommand command,
        CancellationToken ct)
    {
        var item = await db.LoadMediaItemAsync(command.MediaId, ct);

        if (item is null)
        {
            return Result<IReadOnlyList<ExternalRecommendationDto>>.Failure(
                Error.NotFound($"Media item '{command.MediaId}' was not found."));
        }

        var now = DateTime.UtcNow;

        // The whole point of the cache: a copy younger than the lifetime is authoritative, so the
        // provider is not asked again. ForceRefresh is the "reload" button on the panel.
        if (!command.ForceRefresh && item.HasFreshRecommendations(now))
        {
            return Result<IReadOnlyList<ExternalRecommendationDto>>.Success(
                MediaJsonCache.Deserialize<ExternalRecommendationDto>(item.RecommendationsJson));
        }

        var fetched = await relations.HandleAsync(
            new GetExternalRelationsQuery(AggregatorTypes.Resolve(item), item.ExternalId, item.Title,
                command.Source, "recommendations")
            { LibraryItem = item }, ct);
        if (!fetched.TryGetValue(out var found))
        {
            return Result<IReadOnlyList<ExternalRecommendationDto>>.Failure(fetched.Error!);
        }

        IReadOnlyList<ExternalRecommendationDto> recommendations = [.. found.Select(ToRecommendation)];

        // An empty result is stored too. Without the timestamp it would leave the row looking never
        // fetched, and every later open would re-ask a source that has nothing to give.
        item.CacheRecommendations(MediaJsonCache.Serialize(recommendations), now);
        await db.UpdateMediaItemAsync(item, ct);

        return Result<IReadOnlyList<ExternalRecommendationDto>>.Success(recommendations);
    }

    private static ExternalRecommendationDto ToRecommendation(ExternalRelationDto relation) =>
        new(
            relation.Media.ExternalId,
            relation.Media.Title,
            relation.Media.CoverUrl,
            relation.Media.Rating,
            relation.Media.ExternalSource ?? "");
}
