using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.External.GetExternalRelations;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Rawg;

namespace MediaTracker.Server.Features.External.GetGameRelated;

public sealed record GetGameRelatedQuery(
    string? RawgId,
    string? Title,
    string? ExternalSource,
    string? ExternalId,
    Guid? MediaId = null,
    bool ForceRefresh = false);

public interface IGetGameRelatedHandler
{
    Task<Result<IReadOnlyList<GameRelatedItem>>> HandleAsync(GetGameRelatedQuery query, CancellationToken ct);
}

public sealed class GetGameRelatedHandler(IGetExternalRelationsHandler relations) : IGetGameRelatedHandler
{
    public async Task<Result<IReadOnlyList<GameRelatedItem>>> HandleAsync(GetGameRelatedQuery query, CancellationToken ct)
    {
        var result = await relations.HandleAsync(new GetExternalRelationsQuery(
            "game", query.RawgId ?? query.ExternalId, query.Title, "rawg", "related", query.MediaId,
            query.RawgId is null ? query.ExternalSource : "rawg")
        { ForceRefresh = query.ForceRefresh }, ct);
        return result.Map<IReadOnlyList<GameRelatedItem>>(related => [.. related.Select(relation =>
            new GameRelatedItem(relation.Media.ExternalId, relation.Media.Title, relation.Media.CoverUrl,
                relation.Media.ReleaseDate, relation.Media.Rating))]);
    }
}
