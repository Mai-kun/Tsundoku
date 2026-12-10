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

        await MediaMetadataApplier.ApplyOverwriteAsync(
            item,
            external,
            imageStorage,
            ct,
            trackNewSeason: null,
            fillMissing: false);

        // The cached relations were fetched through the old provider for a different entity id.
        item.RelatedMediaJson = null;
        item.RelatedSource = null;
        item.RelationsCheckedAt = null;

        item.MarkUpdated();
        await db.UpdateMediaItemAsync(item, ct, writeRelationCache: true);
        MediaListCache.Invalidate();
        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);

        return Result<MediaDetailDto>.Success(await MediaDetailProjection.ToDetailDtoAsync(db, item, ct));
    }
}
