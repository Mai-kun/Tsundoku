using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.External.RefreshMetadata;

/// <summary>
/// <c>UpdateMainCover</c> is only true for an explicit re-point of the primary source: a routine
/// metadata refresh appends the source's cover to the gallery but keeps the poster the user picked.
/// </summary>
public sealed record RefreshMetadataCommand(
    Guid MediaId,
    bool FillMissingOnly = false,
    bool UpdateMainCover = false);

public interface IRefreshMetadataHandler
{
    Task<Result<MediaDetailDto>> HandleAsync(RefreshMetadataCommand command, CancellationToken ct);
}

public sealed class RefreshMetadataHandler(
    AppDbContext db,
    IJobManager jobs) : IRefreshMetadataHandler
{
    public async Task<Result<MediaDetailDto>> HandleAsync(RefreshMetadataCommand command, CancellationToken ct)
    {
        var item = await db.LoadMediaItemAsync(command.MediaId, ct);

        if (item is null)
        {
            return Result<MediaDetailDto>.Failure(
                Error.NotFound($"Media item '{command.MediaId}' was not found."));
        }

        jobs.EnqueueMedia(
            item.Id,
            item.Title,
            async (sp, token, progress) =>
            {
                var scopedDb = sp.GetRequiredService<AppDbContext>();
                var metadataAggregator = sp.GetRequiredService<MetadataAggregatorService>();
                var priorityService = sp.GetRequiredService<ISourcePriorityService>();
                var imageStorage = sp.GetRequiredService<IImageStorageService>();
                var cache = sp.GetRequiredService<IMemoryCache>();

                var current = await scopedDb.LoadMediaItemAsync(command.MediaId, token);

                if (current is null) return;

                try
                {
                    current.SyncStatus = SyncStatus.Syncing;
                    await scopedDb.UpdateMediaItemAsync(current, token);
                    progress.Report(new JobProgressDto(
                        Guid.Empty, null, string.Empty, 20, "Поиск метаданных", JobStatus.Running, DateTime.MinValue, null));

                    var linkedSources = LinkedSourceCatalog.GetFor(current);
                    var primary = linkedSources.FirstOrDefault(source => source.IsPrimary);
                    var source = !string.IsNullOrWhiteSpace(primary?.Source)
                        ? primary.Source
                        : current.ExternalSource;
                    var rawExternalId = primary is not null
                        ? primary.ExternalId
                        : current.ExternalId;
                    var externalId = LinkedSourceCatalog.NormalizeExternalId(source, rawExternalId);
                    var altTitles = MediaMetadataApplier.DeserializeAltTitles(current.AltTitles);
                    var lookupTitle = ResolveLookupTitle(current, altTitles, source);

                    ExternalMediaDto? external;
                    try
                    {
                        external = await ExternalApiRetry.RunAsync(
                            async retryToken => await metadataAggregator.GetDetailsAsync(
                                AggregatorTypes.Resolve(current),
                                externalId,
                                lookupTitle,
                                retryToken,
                                source,
                                linkedSources,
                                altTitles,
                                TimeSpan.FromSeconds(50),
                                sources => progress.Report(new JobProgressDto(
                                    Guid.Empty, null, string.Empty, 30,
                                    $"Обогащение: {string.Join(", ", sources)}...",
                                    JobStatus.Running, DateTime.MinValue, null))),
                            sp.GetService<RateLimitTracker>(),
                            source ?? string.Empty,
                            token,
                            seconds =>
                            {
                                progress.Report(new JobProgressDto(
                                    Guid.Empty, null, string.Empty, 20,
                                    $"Ожидание лимита API (повтор через {seconds} сек)...",
                                    JobStatus.Running, DateTime.MinValue, null));
                                return Task.CompletedTask;
                            });

                        if (external is null && string.IsNullOrWhiteSpace(externalId))
                        {
                            foreach (var alt in BuildCandidateTitles(current, altTitles)
                                .Where(t => !string.Equals(t, lookupTitle, StringComparison.OrdinalIgnoreCase))
                                .Take(3))
                            {
                                external = await metadataAggregator.GetDetailsAsync(
                                    AggregatorTypes.Resolve(current),
                                    string.Empty,
                                    alt,
                                    token,
                                    source,
                                    linkedSources,
                                    altTitles,
                                    TimeSpan.FromSeconds(50));
                                if (external is not null) break;
                            }
                        }
                    }
                    catch (SourceUnavailableException)
                    {
                        // The pinned provider is unreachable: a title-based fan-out across the other
                        // sources still refreshes what it can, instead of failing the whole job and
                        // leaving the card with no data and a dead hotlink cover.
                        external = await MediaEnrichmentJob.FallbackByTitleAsync(sp, current, token);
                        if (external is null)
                        {
                            throw;
                        }
                    }

                    if (external is null)
                    {
                        throw new InvalidOperationException("Metadata could not be found from external source.");
                    }

                    progress.Report(new JobProgressDto(
                        Guid.Empty, null, string.Empty, 60, "Обновление обложки и связей", JobStatus.Running, DateTime.MinValue, null));

                    if (command.FillMissingOnly)
                    {
                        MediaMetadataApplier.ApplyIfMissing(
                            current,
                            external,
                            _ => { });
                    }
                    else
                    {
                        await MediaMetadataApplier.ApplyOverwriteAsync(
                            current,
                            external,
                            imageStorage,
                            token,
                            _ => { },
                            fillMissing: false,
                            updateMainCover: command.UpdateMainCover);

                        current.IsCustomEdited = false;
                    }

                    // Full overwrite refreshes recalculate secondary contributions cleanly; fill-missing keeps existing ones.
                    LinkedSourceCatalog.SyncPrimaryAfterRefresh(
                        current,
                        external.ExternalId,
                        external.ExternalUrl,
                        external.Title,
                        resetSecondaryProvidedFields: !command.FillMissingOnly);

                    // A source that contributed data during this refresh auto-binds as a secondary
                    // source, same as it does on the first-add enrichment job.
                    if (external.SourceContributions is { Count: > 0 } contributions)
                    {
                        foreach (var contribution in contributions)
                        {
                            LinkedSourceCatalog.AppendFromExternal(
                                current,
                                contribution.Source,
                                contribution.ExternalId,
                                contribution.Title,
                                [.. contribution.Fields],
                                contribution.Url);
                        }
                    }

                    if (current is TvShow show)
                    {
                        foreach (var season in show.Seasons)
                        {
                            await scopedDb.InsertTvSeasonAsync(season, token);
                        }
                    }

                    MediaMetadataApplier.RemoveDisabledRatings(
                        current,
                        await priorityService.GetDisabledSourcesAsync(token));

                    progress.Report(new JobProgressDto(
                        Guid.Empty, null, string.Empty, 90, "Сохранение", JobStatus.Running, DateTime.MinValue, null));

                    var finalSources = LinkedSourceCatalog.GetFor(current);
                    LinkedSourceCatalog.SaveFor(current, finalSources);

                    current.SyncStatus = SyncStatus.Ready;
                    current.MarkUpdated();
                    await scopedDb.UpdateMediaItemAsync(current, token);
                    MediaListCache.Invalidate();
                    AdvancedStatsCalculator.InvalidateCache(cache);
                    TasteProfileCalculator.InvalidateCache(cache);
                }
                catch
                {
                    try
                    {
                        current.SyncStatus = SyncStatus.Failed;
                        current.MarkUpdated();
                        await scopedDb.UpdateMediaItemAsync(current, CancellationToken.None);
                        MediaListCache.Invalidate();
                    }
                    catch
                    {
                    }
                    throw;
                }
            },
            syncIds: [item.Id],
            highPriority: true,
            initialStep: "В очереди на обновление...");

        // A rejected request must not leave the database showing a job that never ran.
        item.SyncStatus = SyncStatus.Syncing;
        return Result<MediaDetailDto>.Success(await MediaDetailProjection.ToDetailDtoAsync(db, item, ct));
    }

    private static IReadOnlyList<string> BuildCandidateTitles(MediaItem item, IReadOnlyList<string> altTitles)
    {
        var list = new List<string?> { item.OriginalTitle };
        switch (item)
        {
            case Manga manga:
                list.Add(manga.RomajiTitle);
                break;
            case TvShow show:
                list.Add(show.RomajiTitle);
                break;
            case Movie movie:
                list.Add(movie.RomajiTitle);
                break;
        }
        list.AddRange(altTitles);
        list.Add(item.Title);

        return
        [
            .. list
                .Where(t => !string.IsNullOrWhiteSpace(t))
                .Select(t => t!.Trim())
                .Distinct(StringComparer.OrdinalIgnoreCase)
        ];
    }

    private static string ResolveLookupTitle(MediaItem item, IReadOnlyList<string> altTitles, string? source)
    {
        var key = string.IsNullOrWhiteSpace(source) ? string.Empty : MediaMerger.NormalizeSourceKey(source);
        if (key is "anilist" or "kitsu" or "mangaupdates" or "mal" or "myanimelist" or "jikan" or "mangadex")
        {
            var nonCyrillic = BuildCandidateTitles(item, altTitles)
                .FirstOrDefault(t => !t.Any(c => c is >= '\u0400' and <= '\u04FF'));
            if (!string.IsNullOrWhiteSpace(nonCyrillic))
            {
                return nonCyrillic;
            }
        }

        return item.Title;
    }
}

/// <summary>The media type the aggregator should search for, with anime as its own bucket.</summary>
public static class AggregatorTypes
{
    public static string Resolve(MediaItem item) =>
        item is TvShow { IsAnime: true } or Movie { IsAnime: true }
            ? "anime"
            : MediaResponseMapper.GetType(item);
}
