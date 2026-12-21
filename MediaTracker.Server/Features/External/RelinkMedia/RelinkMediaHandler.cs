using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Media.GetMediaDetail;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.External.RelinkMedia;

public sealed record RelinkMediaRequest(string ExternalId, string Source, string Type, string? Title = null);

public sealed record RelinkMediaCommand(Guid MediaId, RelinkMediaRequest Request);

public interface IRelinkMediaHandler
{
    Task<Result<MediaDetailDto>> HandleAsync(RelinkMediaCommand command, CancellationToken ct);
}

public sealed class RelinkMediaHandler(
    AppDbContext db,
    MetadataAggregatorService aggregator,
    IImageStorageService imageStorage,
    IMemoryCache cache) : IRelinkMediaHandler
{
    public async Task<Result<MediaDetailDto>> HandleAsync(RelinkMediaCommand command, CancellationToken ct)
    {
        var request = command.Request;

        if (string.IsNullOrWhiteSpace(request.ExternalId)
            || string.IsNullOrWhiteSpace(request.Source)
            || string.IsNullOrWhiteSpace(request.Type))
        {
            return Result<MediaDetailDto>.Failure(
                Error.Validation("externalId, source and type are all required."));
        }

        var item = await db.LoadMediaItemAsync(command.MediaId, ct);

        if (item is null)
        {
            return Result<MediaDetailDto>.Failure(
                Error.NotFound($"Media item '{command.MediaId}' was not found."));
        }

        // The external id only means something to the named source, so it is a hard request: the
        // aggregator resolves that provider alone and never substitutes another one. The caller's
        // title wins over the stored one: a translated row ("Северная правда") is useless as a
        // lookup key, so the original title the user matched on has to reach the provider.
        var lookupTitle = string.IsNullOrWhiteSpace(request.Title)
            ? item.Title
            : request.Title;

        var external = await aggregator.GetDetailsAsync(
            request.Type,
            request.ExternalId.Trim(),
            lookupTitle,
            ct,
            request.Source);

        if (external is null)
        {
            return Result<MediaDetailDto>.Failure(
                Error.NotFound($"'{request.Source}' has no record for '{request.ExternalId}'."));
        }

        // Snapshot the old bindings before overwrite changes ExternalId. For legacy
        // rows GetFor seeds the catalog from the current source and id.
        var links = LinkedSourceCatalog.GetFor(item);
        await MediaMetadataApplier.ApplyOverwriteAsync(
            item,
            external,
            imageStorage,
            ct,
            trackNewSeason: null,
            fillMissing: false);

        // Relation lookups consult the catalog before the base row. Replace the
        // selected binding there too, without carrying its previous URL forward.
        var requested = request.Source.Trim();
        var key = MediaMerger.NormalizeSourceIdentity(requested);
        var canonical = MediaMerger.GetCanonicalSourceName(requested);
        var source = MediaMerger.NormalizeSourceIdentity(canonical) == key ? canonical : requested;
        var id = LinkedSourceCatalog.NormalizeExternalId(source, request.ExternalId);
        if (string.IsNullOrWhiteSpace(id))
        {
            id = request.ExternalId.Trim();
        }
        var url = string.IsNullOrWhiteSpace(external.ExternalUrl)
            ? LinkedSourceCatalog.BuildSourcePageUrl(source, id, item)
            : external.ExternalUrl;
        var selected = new LinkedSourceDto(source, id, url, true, external.Title, null);
        var index = links.FindIndex(link => MediaMerger.NormalizeSourceIdentity(link.Source) == key);
        for (var i = 0; i < links.Count; i++)
        {
            if (links[i].IsPrimary)
            {
                links[i] = links[i] with { IsPrimary = false };
            }
        }
        if (index < 0)
        {
            links.Add(selected);
        }
        else
        {
            links[index] = selected;
        }
        LinkedSourceCatalog.SaveFor(item, links);

        // Both caches belong to the previous source binding. A successful relink
        // must leave recommendations unrequested, including a cached empty list.
        item.RelatedMediaJson = null;
        item.RelatedSource = null;
        item.RelationsCheckedAt = null;
        item.RecommendationsJson = null;
        item.RecommendationsUpdatedAt = null;

        await db.UpdateMediaItemAsync(item, ct, writeRelationCache: true);
        MediaListCache.Invalidate();
        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);

        return Result<MediaDetailDto>.Success(await MediaDetailProjection.ToDetailDtoAsync(db, item, ct));
    }
}
