using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.External.GetExternalRelations;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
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
        var type = AggregatorTypes.Resolve(item);

        // The whole point of the cache: a copy younger than the lifetime is authoritative, so the
        // provider is not asked again. ForceRefresh is the "reload" button on the panel.
        if (!command.ForceRefresh && item.HasFreshRecommendations(now))
        {
            var cached = MediaJsonCache.Deserialize<ExternalRecommendationDto>(item.RecommendationsJson);
            if (MatchesSource(cached, type, command.Source))
            {
                return Result<IReadOnlyList<ExternalRecommendationDto>>.Success(cached);
            }
        }

        var offline = await AppSettingStore.ReadAsync(db, AppSettingStore.OfflineModeKey, ct);
        if (string.Equals(offline, "true", StringComparison.OrdinalIgnoreCase))
        {
            return Result<IReadOnlyList<ExternalRecommendationDto>>.Failure(
                Error.Unavailable("Recommendations cannot be fetched in offline mode."));
        }

        var fetched = await relations.HandleAsync(
            new GetExternalRelationsQuery(type, item.ExternalId, item.Title,
                command.Source, "recommendations")
            { LibraryItem = item, ForceRefresh = command.ForceRefresh }, ct);
        if (!fetched.TryGetValue(out var found))
        {
            return Result<IReadOnlyList<ExternalRecommendationDto>>.Failure(fetched.Error!);
        }

        var recommendations = found.Select(ToRecommendation).ToList();

        // An empty result is stored too. Without the timestamp it would leave the row looking never
        // fetched, and every later open would re-ask a source that has nothing to give.
        if (!await db.TryCacheRecommendationsAsync(item, MediaJsonCache.Serialize(recommendations), now, ct))
        {
            return Result<IReadOnlyList<ExternalRecommendationDto>>.Failure(
                Error.Conflict("The media item or recommendations changed during the request."));
        }

        return Result<IReadOnlyList<ExternalRecommendationDto>>.Success(recommendations);
    }

    private static bool MatchesSource(IReadOnlyList<ExternalRecommendationDto> cached, string type, string? source)
    {
        if (string.IsNullOrWhiteSpace(source))
        {
            return true;
        }

        var requested = MediaMerger.NormalizeSourceKey(source);
        if (requested == "steam" && type == "game")
        {
            requested = "rawg";
        }

        // Empty legacy lists have no provider marker. Linked novels also support
        // AniList on explicit request, without a default relation source.
        var supported = type == "book" ? "anilist" : GetExternalRelationsHandler.DefaultSource(type);
        return requested == supported
            && cached.All(row => !string.IsNullOrWhiteSpace(row.Source)
                && MediaMerger.NormalizeSourceKey(row.Source) == requested);
    }

    private static ExternalRecommendationDto ToRecommendation(ExternalRelationDto relation) =>
        new(
            relation.Media.ExternalId,
            relation.Media.Title,
            relation.Media.CoverUrl,
            relation.Media.Rating,
            relation.Media.ExternalSource ?? "");
}
