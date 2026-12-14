using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Media.PendingMatches;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Offline;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Logging;

namespace MediaTracker.Server.Features.Jobs;

/// <summary>
/// Enriches a whole import batch sequentially. One job per import instead of one per title keeps the
/// job list readable and makes a single rate-limit-friendly throttle possible: every provider call
/// below is separated from the next title by a fixed pause, so a 500-entry MangaLib export cannot
/// fire 1500 bursts into AniList within a minute and get the key banned.
/// </summary>
public static class BatchImportEnrichmentJob
{
    /// <summary>Gentle pause between titles in a batch to avoid API rate limits (HTTP 429).</summary>
    private static readonly TimeSpan Throttle = TimeSpan.FromMilliseconds(200);

    /// <summary>Per-provider timeout during batch fallback search so one slow/blocked source never stalls 200+ titles.</summary>
    private static readonly TimeSpan FallbackProviderTimeout = TimeSpan.FromSeconds(4);

    public static async Task RunAsync(
        IServiceProvider services,
        IReadOnlyList<Guid> mediaIds,
        CancellationToken ct,
        IProgress<JobProgressDto> progress,
        IReadOnlyList<Guid>? mergedIds = null,
        bool skipCollisionCheck = false,
        SteamImportAchievements? steamAchievements = null)
    {
        var mergedSet = mergedIds is { Count: > 0 } ? new HashSet<Guid>(mergedIds) : [];
        var allIds = new List<Guid>(mediaIds.Count + mergedSet.Count);
        var seenIds = new HashSet<Guid>();
        foreach (var id in mediaIds)
        {
            if (seenIds.Add(id)) allIds.Add(id);
        }
        foreach (var id in mergedIds ?? [])
        {
            if (seenIds.Add(id)) allIds.Add(id);
        }

        if (allIds.Count == 0)
        {
            return;
        }

        var db = services.GetRequiredService<AppDbContext>();
        var aggregator = services.GetRequiredService<MetadataAggregatorService>();
        var imageStorage = services.GetRequiredService<IImageStorageService>();
        var rateLimiter = services.GetService<RateLimitTracker>();

        int processed = 0, autoCount = 0, reviewCount = 0;

        try
        {
            var candidates = skipCollisionCheck || mergedSet.Count == allIds.Count
                ? new List<MediaItem>()
                : await db.LoadMatchingMediaAsync(ct);
            var libraryIndex = LibraryDuplicateIndex.ForSourceCollisions(candidates, ct);

            foreach (var mediaId in allIds)
            {
                ct.ThrowIfCancellationRequested();

                if (processed > 0)
                {
                    await Task.Delay(Throttle, ct);
                }

                // Recheck at each title so queued batches follow settings at execution time.
                var mode = await AppSettingStore.ReadAsync(db, AppSettingStore.OfflineModeKey, ct);
                var offline = string.Equals(mode, "true", StringComparison.OrdinalIgnoreCase)
                    ? services.GetRequiredService<OfflineDatabaseManager>()
                    : null;
                var completedPercent = (int)(processed * 100L / allIds.Count);
                await WaitForConstrainedProvidersAsync(
                    offline is null ? rateLimiter : null,
                    progress,
                    completedPercent,
                    ct);

                var item = await LoadAsync(db, mediaId, ct);
                processed++;

                if (item is null)
                {
                    continue;
                }

                progress.Report(new JobProgressDto(
                    Guid.Empty,
                    item.Id,
                    item.Title,
                    completedPercent,
                    $"[{processed}/{allIds.Count}] {item.Title}",
                    JobStatus.Running,
                    DateTime.MinValue,
                    null));

                try
                {
                    MatchVerdictKind verdict;
                    var isMerged = mergedSet.Contains(mediaId);
                    // A merge already has confirmed links. Only remote backfill remains.
                    // The batch finally releases its Syncing claim without rematching it.
                    if (isMerged && offline is not null) continue;
                    while (true)
                    {
                        try
                        {
                            verdict = isMerged
                                ? await EnrichMergedAsync(services, db, aggregator, imageStorage, rateLimiter, item, ct)
                                : await EnrichOneAsync(services, db, aggregator, imageStorage, rateLimiter, libraryIndex, item, skipCollisionCheck, offline, ct);
                            break;
                        }
                        catch (Exception ex) when (Is429Error(ex, services))
                        {
                            var constrained = rateLimiter?.GetConstrainedProviders(RateLimitTracker.DefaultSafetyReserve);
                            if (constrained is { Count: > 0 })
                            {
                                await WaitForConstrainedProvidersAsync(
                                    rateLimiter,
                                    progress,
                                    completedPercent,
                                    ct);
                            }
                            else
                            {
                                var status = rateLimiter?.GetStatus("anilist");
                                var resetSeconds = status?.ResetSecondsRemaining is > 0 ? status.ResetSecondsRemaining : 60;
                                progress.Report(new JobProgressDto(
                                    Guid.Empty,
                                    item.Id,
                                    item.Title,
                                    completedPercent,
                                    $"Ожидание сброса лимита API ({resetSeconds} сек)...",
                                    JobStatus.Running,
                                    DateTime.MinValue,
                                    null));

                                await Task.Delay(TimeSpan.FromSeconds(resetSeconds + 2), ct);
                                rateLimiter?.MarkWindowReset("anilist");
                            }
                        }
                    }

                    if (offline is null)
                        await GameAchievementEnrichment.SyncAsync(services, db, item, ct, import: steamAchievements);
                    if (verdict == MatchVerdictKind.Confident) autoCount++;
                    else if (verdict == MatchVerdictKind.Ambiguous) reviewCount++;
                }
                catch (OperationCanceledException)
                {
                    throw;
                }
                catch (Exception error)
                {
                    // One broken title must not sink the batch: mark it and keep draining.
                    MediaSyncRecovery.Release(services, [item.Id], ct, SyncStatus.Failed);
                    services.GetRequiredService<ILoggerFactory>()
                        .CreateLogger("BatchImportEnrichmentJob")
                        .LogWarning(error, "[BatchImportEnrichment] '{Title}' failed: {Message}", item.Title, error.Message);
                }
            }

            progress.Report(new JobProgressDto(
                Guid.Empty,
                null,
                string.Empty,
                99,
                $"[{processed}/{allIds.Count}] …",
                JobStatus.Running,
                DateTime.MinValue,
                null));
        }
        finally
        {
            // Unprocessed and offline merged items may still be Syncing.
            MediaSyncRecovery.Release(services, allIds, ct, finalBatch: true);
            try
            {
                if (!ct.IsCancellationRequested)
                {
                    using var reviewScope = services.CreateScope();
                    if (reviewScope.ServiceProvider.GetService<MediaTracker.Server.Features.Franchises.FranchiseGroupingService>() is { } grouping)
                        await grouping.SuggestForAsync(allIds, ct);
                }
            }
            finally
            {
                // A cancellation during suggestion matching cannot undo committed writes.
                EvictStatsCaches(services);
                MediaListCache.Invalidate();
            }
        }

        ct.ThrowIfCancellationRequested();
        progress.Report(new JobProgressDto(
            Guid.Empty,
            null,
            string.Empty,
            100,
            $"Готово (авто: {autoCount}, спорных: {reviewCount})",
            JobStatus.Running,
            DateTime.MinValue,
            null));
    }

    private static async Task WaitForConstrainedProvidersAsync(
        RateLimitTracker? rateLimiter,
        IProgress<JobProgressDto> progress,
        int percent,
        CancellationToken ct)
    {
        if (rateLimiter is null) return;

        foreach (var (key, _, _) in rateLimiter.GetConstrainedProviders())
        {
            await rateLimiter.WaitForReserveAsync(key, ct, onWait: (status, waitSec) =>
            {
                var quota = status.Limit > 0 ? $"{status.Remaining}/{status.Limit}, " : string.Empty;
                progress.Report(new JobProgressDto(
                    Guid.Empty,
                    null,
                    string.Empty,
                    percent,
                    $"Ожидание сброса лимита {status.Provider} ({quota}{waitSec} сек)...",
                    JobStatus.Running,
                    DateTime.MinValue,
                    null));
                return Task.CompletedTask;
            });
        }
    }

    /// <summary>
    /// For existing cards merged during import: fetches full details for every bound source in
    /// LinkedSourcesJson that has not yet contributed fields (and optionally enriches remaining
    /// missing Staff/Cast/Genres/Ratings) without overwriting user fields or custom metadata.
    /// </summary>
    private static async Task<MatchVerdictKind> EnrichMergedAsync(
        IServiceProvider services,
        AppDbContext db,
        MetadataAggregatorService aggregator,
        IImageStorageService imageStorage,
        RateLimitTracker? rateLimiter,
        MediaItem item,
        CancellationToken ct)
    {
        var type = AggregatorTypes.Resolve(item);
        var resolver = services.GetRequiredService<IMetadataProviderResolver>();
        var linkedSources = LinkedSourceCatalog.GetFor(item);
        var missingPeopleOrMeta = string.IsNullOrWhiteSpace(item.StaffJson)
            || string.IsNullOrWhiteSpace(item.CastJson)
            || string.IsNullOrWhiteSpace(item.Genres)
            || string.IsNullOrWhiteSpace(item.Description);

        // Fetch full details directly by ExternalId for bound sources with no recorded contributions
        // yet (plus primary when the item still lacks Staff/Cast/Genres/Description).
        foreach (var linked in linkedSources)
        {
            if (string.IsNullOrWhiteSpace(linked.ExternalId) || string.IsNullOrWhiteSpace(linked.Source))
            {
                continue;
            }

            var hasContributed = linked.ProvidedFields is { Count: > 0 };
            if (hasContributed && !(linked.IsPrimary && missingPeopleOrMeta))
            {
                continue;
            }

            var provider = resolver.Resolve(type, linked.Source);
            if (provider is null)
            {
                continue;
            }

            try
            {
                var normKey = MediaMerger.NormalizeSourceKey(linked.Source);
                if (rateLimiter is not null)
                {
                    await rateLimiter.WaitForReserveAsync(normKey, ct);
                }

                using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                cts.CancelAfter(TimeSpan.FromSeconds(15));
                var details = await ExternalApiRetry.RunAsync(
                    token => provider.GetDetailsAsync(linked.ExternalId, item.Title, token),
                    rateLimiter,
                    linked.Source,
                    cts.Token);

                if (details is not null)
                {
                    MediaMetadataApplier.ApplyIfMissing(item, details, _ => { });
                    var fields = BuildDtoFieldLabels(details, type);
                    LinkedSourceCatalog.AppendFromExternal(
                        item,
                        details.ExternalSource ?? linked.Source,
                        details.ExternalId ?? linked.ExternalId,
                        details.Title ?? linked.Title,
                        fields,
                        linked.Url);
                }
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch (Exception ex) when (Is429Error(ex, services))
            {
                throw;
            }
            catch (Exception ex)
            {
                services.GetRequiredService<ILoggerFactory>()
                    .CreateLogger("BatchImportEnrichmentJob")
                    .LogDebug(ex, "[BatchImportEnrichment] Merged source '{Source}' fetch failed for '{Title}': {Message}",
                        linked.Source, item.Title, ex.Message);
            }
        }

        // Fill any remaining gaps (ratings, staff, cast, genres) across unlinked priority sources.
        var enriched = await aggregator.EnrichItemAsync(
            item,
            null,
            ct,
            timeout: TimeSpan.FromSeconds(15),
            respectSafetyReserve: true,
            skipAlreadyLinkedSources: true);

        await EnsureLocalCoverAsync(item, enriched?.CoverUrl, imageStorage, ct);

        if (item is TvShow show)
        {
            foreach (var season in show.Seasons)
            {
                await db.InsertTvSeasonAsync(season, ct);
            }
        }

        item.SyncStatus = SyncStatus.Ready;
        item.MarkUpdated();
        await db.UpdateMediaItemAsync(item, ct);
        return MatchVerdictKind.Confident;
    }

    private static List<string> BuildDtoFieldLabels(ExternalMediaDto dto, string type)
    {
        var fields = new List<string>();
        if (!string.IsNullOrWhiteSpace(dto.Description)) fields.Add("Синопсис");
        if (dto.Genres is { Count: > 0 }) fields.Add("Жанры");
        if (dto.Rating is > 0 || dto.Ratings is { Count: > 0 }) fields.Add("Рейтинг");
        if (dto.Staff is { Count: > 0 }) fields.Add(type is "manga" or "book" ? "Авторы/Художники" : "Съёмочная группа");
        if (dto.Cast is { Count: > 0 }) fields.Add(type == "anime" ? "Сэйю (каст)" : type is "manga" or "book" ? "Персонажи" : "Актёры");
        if (dto.Synonyms is { Count: > 0 } || !string.IsNullOrWhiteSpace(dto.RomajiTitle) || !string.IsNullOrWhiteSpace(dto.OriginalTitle))
        {
            fields.Add("Альт. названия");
        }
        return fields;
    }

    private static async Task<MatchVerdictKind> EnrichOneAsync(
        IServiceProvider services,
        AppDbContext db,
        MetadataAggregatorService aggregator,
        IImageStorageService imageStorage,
        RateLimitTracker? rateLimiter,
        LibraryDuplicateIndex libraryIndex,
        MediaItem item,
        bool skipCollisionCheck,
        OfflineDatabaseManager? offline,
        CancellationToken ct)
    {
        var type = AggregatorTypes.Resolve(item);
        var primary = LinkedSourceCatalog.GetFor(item).FirstOrDefault(source => source.IsPrimary);
        var hasPrimaryId = primary is not null && !string.IsNullOrWhiteSpace(primary.ExternalId);
        var isSteamGame = type == "game" && MediaMerger.NormalizeSourceKey(primary?.Source ?? string.Empty) == "steam";
        var steamTitle = isSteamGame ? SteamTitleRules.CleanSteamTitle(item.Title) : null;
        if (steamTitle is not null)
        {
            MediaMetadataApplier.UpdateAltTitles(item, steamTitle);
        }

        // 1. Direct enrichment from the item's own primary source (e.g. HentaiLib, SlashLib, MangaLib, RanobeLib, AnimeLib)
        // using its ExternalId (slug_url) or title. Downloads cover to disk & saves immediately without
        // wasting 15s polling unrelated providers (Kitsu/AniList/MangaUpdates).
        var directSource = primary?.Source ?? item.ExternalSource;
        if (offline is null && !string.IsNullOrWhiteSpace(directSource))
        {
            var directProvider = services.GetRequiredService<IMetadataProviderResolver>().Resolve(type, directSource);
            if (directProvider is not null)
            {
                try
                {
                    if (rateLimiter is not null)
                    {
                        await rateLimiter.WaitForReserveAsync(directSource, ct);
                    }

                    using var directCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                    directCts.CancelAfter(TimeSpan.FromSeconds(10));
                    var directDetails = await directProvider.GetDetailsAsync(
                        primary?.ExternalId ?? item.ExternalId ?? string.Empty,
                        item.Title,
                        directCts.Token);

                    if (directDetails is not null
                        && await PendingMatchApplier.ApplyAsync(db, item, directDetails, imageStorage, ct, _ => { }))
                    {
                        // Phase 2: cross-provider enrichment using the newly populated titles, author, and year.
                        var enriched = await aggregator.EnrichItemAsync(
                            item,
                            directDetails,
                            ct,
                            timeout: TimeSpan.FromSeconds(15),
                            respectSafetyReserve: true,
                            skipAlreadyLinkedSources: true);

                        await EnsureLocalCoverAsync(item, enriched?.CoverUrl, imageStorage, ct);

                        if (!skipCollisionCheck && await MarkCollisionIfDetectedAsync(db, item, libraryIndex, ct))
                        {
                            return MatchVerdictKind.Ambiguous;
                        }

                        item.SyncStatus = SyncStatus.Ready;
                        await db.UpdateMediaItemAsync(item, ct);
                        libraryIndex.Add(item);
                        return MatchVerdictKind.Confident;
                    }
                }
                catch (OperationCanceledException) when (ct.IsCancellationRequested)
                {
                    throw;
                }
                catch (Exception ex) when (ExternalApiRetry.IsRateLimited(ex))
                {
                    throw;
                }
                catch (Exception ex)
                {
                    services.GetRequiredService<ILoggerFactory>()
                        .CreateLogger("BatchImportEnrichmentJob")
                        .LogDebug(ex, "[BatchImportEnrichment] Direct lookup failed for '{Title}' ({Source}), falling back to search",
                            item.Title, item.ExternalSource);
                }
            }
        }

        // 2. Fallback fan-out across configured providers.
        var priorities = await services.GetRequiredService<ISourcePriorityService>().GetPrioritiesAsync(type, ct);
        var candidates = await FindCandidatesAsync(aggregator, rateLimiter, item, steamTitle, type, priorities, offline, ct);
        var verdict = ImportMatchScorer.EvaluateProviderCandidates(item, candidates, priorities);

        switch (verdict.Kind)
        {
            case MatchVerdictKind.Confident when await ApplyWinnerAsync(
                services, db, aggregator, imageStorage, item, verdict.Winner!, verdict.Candidates,
                type, isSteamGame && hasPrimaryId ? primary : null, offline is not null, ct):
                if (offline is null)
                    await CollectStrictCandidateCoversAsync(item, verdict.Candidates, verdict.Winner!, imageStorage, db, ct);
                if (!skipCollisionCheck && await MarkCollisionIfDetectedAsync(db, item, libraryIndex, ct))
                {
                    return MatchVerdictKind.Ambiguous;
                }
                libraryIndex.Add(item);
                return MatchVerdictKind.Confident;

            case MatchVerdictKind.Confident:
                // The winner vanished between search and details: better to show the candidates than
                // to leave an unfilled row that looks matched.
                item.PendingMatchesJson = MediaJsonCache.Serialize(candidates);
                item.SyncStatus = SyncStatus.NeedsReview;
                break;

            case MatchVerdictKind.Ambiguous:
                item.PendingMatchesJson = MediaJsonCache.Serialize(verdict.Candidates);
                item.SyncStatus = SyncStatus.NeedsReview;
                break;

            case MatchVerdictKind.NoMatch:
            default:
                // Only unlinked titles need a manual source lookup when no candidates qualify.
                item.PendingMatchesJson = hasPrimaryId ? null : "[]";
                item.SyncStatus = hasPrimaryId ? SyncStatus.Ready : SyncStatus.NeedsReview;
                break;
        }

        item.MarkUpdated();

        if (offline is null && MediaMetadataApplier.IsExternalUrl(item.CoverUrl))
        {
            // Imported rows get a gallery from the start, so the resolved match adds a variant
            // instead of overwriting whatever the import had already staged.
            var covers = MediaCoverCollection.EnsureLegacyCoverRegistered(item);
            if (MediaCoverCollection.FindExisting(covers, item.ExternalSource, item.CoverUrl) is null)
            {
                var variant = await imageStorage.SaveCoverVariantAsync(item.CoverUrl!, item.Id, item.ExternalSource, ct);
                if (variant is not null)
                {
                    covers.Add(variant);
                    item.CoversJson = MediaCoverCollection.Serialize(covers);
                    if (item.CoverUrl is null || !item.IsCustomEdited)
                    {
                        item.CoverUrl = variant.ThumbUrl;
                    }
                }
            }
        }

        await db.UpdateMediaItemAsync(item, ct);
        return verdict is { Kind: MatchVerdictKind.Ambiguous } ? MatchVerdictKind.Ambiguous : MatchVerdictKind.NoMatch;
    }

    private static async Task EnsureLocalCoverAsync(
        MediaItem item,
        string? fallbackExternalCoverUrl,
        IImageStorageService imageStorage,
        CancellationToken ct)
    {
        var remoteUrl = MediaMetadataApplier.IsExternalUrl(item.CoverUrl)
            ? item.CoverUrl
            : (string.IsNullOrWhiteSpace(item.CoverUrl) && MediaMetadataApplier.IsExternalUrl(fallbackExternalCoverUrl)
                ? fallbackExternalCoverUrl
                : null);
        if (remoteUrl is null) return;

        var localCover = await imageStorage.SaveCoverAsync(remoteUrl, item.Id, ct);
        if (!string.IsNullOrWhiteSpace(localCover))
        {
            item.CoverUrl = localCover;
        }
    }

    private static async Task<bool> MarkCollisionIfDetectedAsync(
        AppDbContext db,
        MediaItem item,
        LibraryDuplicateIndex libraryIndex,
        CancellationToken ct)
    {
        var collision = LibraryDuplicateDetector.FindLinkedSourceCollision(item, libraryIndex);
        if (collision?.MatchedItem is not { } collided)
        {
            return false;
        }

        item.SyncStatus = SyncStatus.NeedsReview;
        item.PendingMatchesJson = JsonSerializer.Serialize(
            LibraryDuplicateDetector.CreateDuplicateConflict(collided, item, collision.Confidence, collision.MatchReason),
            AppJsonSerializerContext.Default.DuplicateConflictDto);
        item.MarkUpdated();
        await db.UpdateMediaItemAsync(item, ct);
        return true;
    }

    private static async Task<bool> ApplyWinnerAsync(
        IServiceProvider services,
        AppDbContext db,
        MetadataAggregatorService aggregator,
        IImageStorageService imageStorage,
        MediaItem item,
        ExternalMediaDto winner,
        IReadOnlyList<ExternalMediaDto> providerMatches,
        string type,
        LinkedSourceDto? ownedSteamSource,
        bool offline,
        CancellationToken ct)
    {
        // Offline search maps the same full row as details. Do not fetch a remote
        // provider by its preserved identity or download artwork referenced by the row.
        ExternalMediaDto? full = offline
            ? winner with { CoverUrl = null, Covers = null, CreatorImageUrl = null }
            : null;
        if (full is null && !string.IsNullOrWhiteSpace(winner.ExternalSource))
        {
            var winnerProvider = services.GetRequiredService<IMetadataProviderResolver>().Resolve(type, winner.ExternalSource);
            if (winnerProvider is { SearchReturnsFullDetails: true })
            {
                // GraphQL search already returned all fields: enrich cross-providers directly without a duplicate GetDetailsAsync call.
                full = await aggregator.EnrichAsync(
                    winner,
                    type,
                    ct,
                    LinkedSourceCatalog.GetFor(item),
                    MediaMetadataApplier.DeserializeAltTitles(item.AltTitles),
                    TimeSpan.FromSeconds(15),
                    targetItem: item,
                    skipSource: winner.ExternalSource,
                    respectSafetyReserve: true,
                    skipAlreadyLinkedSources: true,
                    providerMatches: providerMatches);
            }
        }

        full ??= await aggregator.GetDetailsAsync(
            type,
            winner.ExternalId,
            winner.Title,
            ct,
            winner.ExternalSource,
            knownSources: ownedSteamSource is null ? null : LinkedSourceCatalog.GetFor(item),
            targetItem: item,
            respectSafetyReserve: true,
            skipAlreadyLinkedSources: true,
            providerMatches: providerMatches);
        if (full is null)
        {
            return false;
        }

        if (ownedSteamSource is not null)
        {
            if (MediaMerger.NormalizeSourceKey(full.ExternalSource ?? string.Empty) != "steam")
            {
                LinkedSourceCatalog.ApplyContributions(item, null);
                LinkedSourceCatalog.AppendFromExternal(item, full.ExternalSource, full.ExternalId, full.Title, BuildDtoFieldLabels(full, type));
            }

            full = full with
            {
                ExternalId = ownedSteamSource.ExternalId,
                ExternalSource = ownedSteamSource.Source,
                ExternalUrl = ownedSteamSource.Url,
                SteamAppId = ownedSteamSource.ExternalId,
                Title = item.Title,
                Synonyms = [.. (full.Synonyms ?? []), winner.Title],
            };
        }

        return await PendingMatchApplier.ApplyAsync(db, item, full, imageStorage, ct, _ => { }, selectedProvider: true);
    }

    private static async Task CollectStrictCandidateCoversAsync(
        MediaItem item,
        IReadOnlyList<ExternalMediaDto> candidates,
        ExternalMediaDto winner,
        IImageStorageService imageStorage,
        AppDbContext db,
        CancellationToken ct)
    {
        var otherCandidates = candidates
            .Where(c => c != winner && !string.IsNullOrWhiteSpace(c.CoverUrl) && MediaMetadataApplier.IsExternalUrl(c.CoverUrl))
            .ToList();

        if (otherCandidates.Count == 0) return;

        MediaCoverCollection.EnsureLegacyCoverRegistered(item);
        var covers = MediaCoverCollection.Parse(item.CoversJson);
        var addedAny = false;

        foreach (var candidate in otherCandidates)
        {
            if (!StrictCoverMatcher.IsStrictMatch(item, candidate))
            {
                continue;
            }

            if (MediaCoverCollection.FindExisting(covers, candidate.ExternalSource, candidate.CoverUrl) is not null)
            {
                continue;
            }

            var variant = await imageStorage.SaveCoverVariantAsync(candidate.CoverUrl!, item.Id, candidate.ExternalSource, ct);
            if (variant is not null)
            {
                covers.Add(variant);
                addedAny = true;
            }
        }

        if (addedAny)
        {
            item.CoversJson = MediaCoverCollection.Serialize(covers);
            item.MarkUpdated();
            await db.UpdateMediaItemAsync(item, ct);
        }
    }

    /// <summary>
    /// Search for one title: parallel fan-out across key providers.
    /// </summary>
    private static async Task<IReadOnlyList<ExternalMediaDto>> FindCandidatesAsync(
        MetadataAggregatorService aggregator,
        RateLimitTracker? rateLimiter,
        MediaItem item,
        string? steamTitle,
        string type,
        IReadOnlyList<string> sourcePriorities,
        OfflineDatabaseManager? offline,
        CancellationToken ct)
    {
        var rawRomaji = (item switch
        {
            Manga manga => manga.RomajiTitle,
            Movie movie => movie.RomajiTitle,
            TvShow show => show.RomajiTitle,
            _ => null,
        })?.Trim();

        var latin = (!string.IsNullOrWhiteSpace(rawRomaji) ? rawRomaji : null)
            ?? item.OriginalTitle?.Trim()
            ?? MediaTitleHelper.ExtractLatinFromTitle(item.Title)?.Trim();

        if (!string.IsNullOrWhiteSpace(latin) && latin.Contains('-') && !latin.Contains(' '))
        {
            latin = latin.Replace('-', ' ');
        }

        var russian = MediaTitleHelper.CleanRussianTitle(item.Title);
        var searchTasks = new List<(string Source, Task<IReadOnlyList<ExternalMediaDto>> Task)>();
        var ranks = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        for (var i = 0; i < sourcePriorities.Count; i++)
        {
            ranks.TryAdd(ImportMatchScorer.ProviderKey(sourcePriorities[i]), i);
        }
        if (offline is not null)
        {
            var local = await offline.ExecuteSearchAsync(type, steamTitle ?? item.Title, 10, ct);
            return RankCandidates(item, local.Where(dto => !string.IsNullOrWhiteSpace(dto.ExternalId))
                .Select(dto => (string.Empty, dto)), ranks);
        }

        var scheduled = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        void Add(string source, Func<Task<IReadOnlyList<ExternalMediaDto>>> call)
        {
            var key = ImportMatchScorer.ProviderKey(source);
            if (ranks.ContainsKey(key) && scheduled.Add(key))
            {
                searchTasks.Add((source, SafeSearchWithReserveAsync(rateLimiter, source, call, ct)));
            }
        }

        if (type == "manga")
        {
            var socialSource = !string.IsNullOrWhiteSpace(item.ExternalSource)
                && MediaMerger.NormalizeSourceKey(item.ExternalSource) == "sociallib"
                ? item.ExternalSource
                : "sociallib";
            Add(socialSource, () => aggregator.SearchSourceAsync("manga", MediaTitleHelper.IsCyrillic(russian) ? russian : (latin ?? item.Title), socialSource, ct));

            if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("anilist", () => aggregator.SearchSourceAsync("manga", latin, "anilist", ct));
                Add("mangadex", () => aggregator.SearchSourceAsync("manga", latin, "mangadex", ct));
            }
            else
            {
                Add("anilist", () => aggregator.SearchSourceAsync("manga", item.Title, "anilist", ct));
                Add("mangadex", () => aggregator.SearchSourceAsync("manga", item.Title, "mangadex", ct));
            }

            if (MediaTitleHelper.IsCyrillic(russian))
            {
                Add("shikimori", () => aggregator.SearchSourceAsync("manga", russian, "shikimori", ct));
            }
            else if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("shikimori", () => aggregator.SearchSourceAsync("manga", latin, "shikimori", ct));
            }
            else
            {
                Add("shikimori", () => aggregator.SearchSourceAsync("manga", item.Title, "shikimori", ct));
            }
        }
        else if (type == "anime")
        {
            if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("anilist", () => aggregator.SearchSourceAsync("anime", latin, "anilist", ct));
            }
            else
            {
                Add("anilist", () => aggregator.SearchSourceAsync("anime", item.Title, "anilist", ct));
            }

            if (MediaTitleHelper.IsCyrillic(russian))
            {
                Add("shikimori", () => aggregator.SearchSourceAsync("anime", russian, "shikimori", ct));
            }
            else if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("shikimori", () => aggregator.SearchSourceAsync("anime", latin, "shikimori", ct));
            }
            else
            {
                Add("shikimori", () => aggregator.SearchSourceAsync("anime", item.Title, "shikimori", ct));
            }
        }
        else if (type is "movie" or "tvshow")
        {
            if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("tmdb", () => aggregator.SearchSourceAsync(type, latin, "tmdb", ct));
            }
            if (MediaTitleHelper.IsCyrillic(russian))
            {
                Add("kinopoisk", () => aggregator.SearchSourceAsync(type, russian, "kinopoisk", ct));
            }
            else if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("kinopoisk", () => aggregator.SearchSourceAsync(type, latin, "kinopoisk", ct));
            }
        }
        else if (type == "book")
        {
            if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("anilist", () => aggregator.SearchSourceAsync("book", latin, "anilist", ct));
                Add("kitsu", () => aggregator.SearchSourceAsync("book", latin, "kitsu", ct));
            }
            else
            {
                Add("anilist", () => aggregator.SearchSourceAsync("book", item.Title, "anilist", ct));
                Add("kitsu", () => aggregator.SearchSourceAsync("book", item.Title, "kitsu", ct));
            }

            if (MediaTitleHelper.IsCyrillic(russian))
            {
                Add("sociallib", () => aggregator.SearchSourceAsync("book", russian, "sociallib", ct));
                Add("shikimori", () => aggregator.SearchSourceAsync("book", russian, "shikimori", ct));
            }
            else if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("sociallib", () => aggregator.SearchSourceAsync("book", latin, "sociallib", ct));
                Add("shikimori", () => aggregator.SearchSourceAsync("book", latin, "shikimori", ct));
            }
            else
            {
                Add("sociallib", () => aggregator.SearchSourceAsync("book", item.Title, "sociallib", ct));
                Add("shikimori", () => aggregator.SearchSourceAsync("book", item.Title, "shikimori", ct));
            }
        }

        foreach (var source in sourcePriorities)
        {
            var useRussian = ImportMatchScorer.ProviderKey(source) is "shikimori" or "sociallib" or "kinopoisk";
            var query = useRussian && MediaTitleHelper.IsCyrillic(russian)
                ? russian
                : steamTitle ?? latin ?? item.Title;
            Add(source, () => aggregator.SearchSourceAsync(type, query, source, ct));
        }

        var primary = await Task.WhenAll(searchTasks.Select(task => task.Task));

        var collected = new List<(string Source, ExternalMediaDto Dto)>();
        for (var i = 0; i < primary.Length; i++)
        {
            foreach (var dto in primary[i])
            {
                if (!string.IsNullOrWhiteSpace(dto.ExternalId))
                {
                    collected.Add((searchTasks[i].Source, dto));
                }
            }
        }

        // Cyrillic-only roundtrip
        if (collected.Count > 0 && string.IsNullOrWhiteSpace(latin) && type is "anime" or "manga" or "book")
        {
            var romajiFromFallback = collected
                .Select(candidate => candidate.Dto.RomajiTitle ?? candidate.Dto.OriginalTitle)
                .FirstOrDefault(s => !string.IsNullOrWhiteSpace(s) && MediaTitleHelper.IsLatin(s));

            if (!string.IsNullOrWhiteSpace(romajiFromFallback))
            {
                var secondary = new List<string> { "anilist" };
                if (type == "manga")
                {
                    secondary.Add("mangadex");
                }
                else if (type == "book")
                {
                    secondary.Add("kitsu");
                }

                var enabledSecondary = secondary.Where(ranks.ContainsKey).ToArray();
                var secondaryResults = await Task.WhenAll(enabledSecondary.Select(source =>
                    SafeSearchWithReserveAsync(rateLimiter, source, () => aggregator.SearchSourceAsync(type, romajiFromFallback, source, ct), ct)));
                for (var i = 0; i < secondaryResults.Length; i++)
                {
                    foreach (var dto in secondaryResults[i])
                    {
                        if (!string.IsNullOrWhiteSpace(dto.ExternalId))
                        {
                            collected.Add((enabledSecondary[i], dto));
                        }
                    }
                }
            }
        }

        if (collected.Count == 0)
        {
            var fallback = await aggregator.SearchAsync(type, steamTitle ?? item.Title, ct);
            foreach (var dto in fallback)
            {
                if (!string.IsNullOrWhiteSpace(dto.ExternalId))
                {
                    collected.Add((string.Empty, dto));
                }
            }
        }

        return RankCandidates(item, collected, ranks);
    }

    private static IReadOnlyList<ExternalMediaDto> RankCandidates(
        MediaItem item,
        IEnumerable<(string Source, ExternalMediaDto Dto)> collected,
        Dictionary<string, int> ranks)
    {
        var scored = collected
            .Select(candidate =>
            {
                var dto = string.IsNullOrWhiteSpace(candidate.Dto.ExternalSource)
                    ? candidate.Dto with { ExternalSource = candidate.Source }
                    : candidate.Dto;
                var source = ImportMatchScorer.ProviderKey(dto.ExternalSource!);
                return (
                    Source: source,
                    Dto: dto,
                    Score: ImportMatchScorer.ScoreCandidate(item, dto),
                    SourceRank: ranks.GetValueOrDefault(source, int.MaxValue)
                );
            })
            .ToList();

        var capped = scored
            .GroupBy(candidate => candidate.Source, StringComparer.OrdinalIgnoreCase)
            .SelectMany(group => group.OrderByDescending(candidate => candidate.Score)
                .DistinctBy(candidate => candidate.Dto.ExternalId.Trim(), StringComparer.OrdinalIgnoreCase).Take(4))
            .ToList();

        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        return capped
            .Where(candidate => seen.Add($"{candidate.Dto.ExternalSource}\u001f{candidate.Dto.ExternalId}"))
            .OrderBy(candidate => candidate.SourceRank)
            .ThenByDescending(candidate => candidate.Score)
            .Select(candidate => candidate.Dto)
            .ToList();
    }

    private static async Task<IReadOnlyList<ExternalMediaDto>> SafeSearchWithReserveAsync(
        RateLimitTracker? rateLimiter,
        string source,
        Func<Task<IReadOnlyList<ExternalMediaDto>>> call,
        CancellationToken ct)
    {
        try
        {
            if (rateLimiter is not null && !string.IsNullOrWhiteSpace(source))
            {
                await rateLimiter.WaitForReserveAsync(source, ct);
            }
            return await call().WaitAsync(FallbackProviderTimeout, ct);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch
        {
            return [];
        }
    }

    private static bool Is429Error(Exception ex, IServiceProvider services)
    {
        if (ex is SourceUnavailableException sue &&
            (sue.SourceId.Equals("anilist", StringComparison.OrdinalIgnoreCase) || sue.Message.Contains("429")))
        {
            return true;
        }

        if (ex is HttpRequestException { StatusCode: global::System.Net.HttpStatusCode.TooManyRequests } || ex.Message.Contains("429"))
        {
            return true;
        }

        var rateLimiter = services.GetService<RateLimitTracker>();
        var status = rateLimiter?.GetStatus("anilist");
        if (status is not null && status.Remaining <= 0 && status.ResetSecondsRemaining > 0)
        {
            return true;
        }

        return false;
    }

    private static Task<MediaItem?> LoadAsync(AppDbContext db, Guid mediaId, CancellationToken ct) =>
        db.LoadMediaItemAsync(mediaId, ct);

    private static void EvictStatsCaches(IServiceProvider services)
    {
        var cache = services.GetService<Microsoft.Extensions.Caching.Memory.IMemoryCache>();
        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);
    }
}
