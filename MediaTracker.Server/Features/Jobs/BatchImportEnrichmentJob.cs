using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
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
        IProgress<JobProgressDto> progress)
    {
        if (mediaIds.Count == 0)
        {
            return;
        }

        var db = services.GetRequiredService<AppDbContext>();
        var aggregator = services.GetRequiredService<MetadataAggregatorService>();
        var imageStorage = services.GetRequiredService<IImageStorageService>();

        int processed = 0, autoCount = 0, reviewCount = 0;

        try
        {
            foreach (var mediaId in mediaIds)
            {
                ct.ThrowIfCancellationRequested();

                if (processed > 0)
                {
                    await Task.Delay(Throttle, ct);
                }

                var rateLimiter = services.GetService<RateLimitTracker>();
                var anilistStatus = rateLimiter?.GetStatus("anilist");
                if (anilistStatus is not null && anilistStatus.Remaining <= 2 && anilistStatus.ResetSecondsRemaining > 0)
                {
                    var resetSeconds = anilistStatus.ResetSecondsRemaining;
                    progress.Report(new JobProgressDto(
                        Guid.Empty,
                        null,
                        string.Empty,
                        processed * 100 / mediaIds.Count,
                        $"Ожидание сброса лимита AniList ({resetSeconds} сек)...",
                        JobStatus.Running,
                        DateTime.MinValue,
                        null));

                    await Task.Delay(TimeSpan.FromSeconds(resetSeconds + 2), ct);
                }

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
                    processed * 100 / mediaIds.Count,
                    $"[{processed}/{mediaIds.Count}] {item.Title}",
                    JobStatus.Running,
                    DateTime.MinValue,
                    null));

                try
                {
                    MatchVerdictKind verdict;
                    while (true)
                    {
                        try
                        {
                            verdict = await EnrichOneAsync(services, db, aggregator, imageStorage, item, ct);
                            break;
                        }
                        catch (Exception ex) when (Is429Error(ex, services))
                        {
                            var status = services.GetService<RateLimitTracker>()?.GetStatus("anilist");
                            var resetSeconds = status?.ResetSecondsRemaining is > 0 ? status.ResetSecondsRemaining : 60;
                            progress.Report(new JobProgressDto(
                                Guid.Empty,
                                item.Id,
                                item.Title,
                                processed * 100 / mediaIds.Count,
                                $"Ожидание сброса лимита AniList ({resetSeconds} сек)...",
                                JobStatus.Running,
                                DateTime.MinValue,
                                null));

                            await Task.Delay(TimeSpan.FromSeconds(resetSeconds + 2), ct);
                        }
                    }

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
                    item.SyncStatus = SyncStatus.Failed;
                    item.MarkUpdated();
                    await db.UpdateMediaItemAsync(item, CancellationToken.None);
                    services.GetRequiredService<ILoggerFactory>()
                        .CreateLogger("BatchImportEnrichmentJob")
                        .LogWarning(error, "[BatchImportEnrichment] '{Title}' failed: {Message}", item.Title, error.Message);
                }
            }
        }
        catch (OperationCanceledException)
        {
            // The queue cancelled us (user or shutdown). Anything still parked in Syncing would spin
            // forever otherwise, so every not-yet-processed row goes back to a calm Ready.
            try
            {
                using var cleanupScope = services.CreateScope();
                var cleanupDb = cleanupScope.ServiceProvider.GetRequiredService<AppDbContext>();
                foreach (var mediaId in mediaIds)
                {
                    var item = await cleanupDb.LoadMediaItemAsync(mediaId, CancellationToken.None);
                    if (item is not null && item.SyncStatus == SyncStatus.Syncing)
                    {
                        item.SyncStatus = SyncStatus.Ready;
                        item.MarkUpdated();
                        await cleanupDb.UpdateMediaItemAsync(item, CancellationToken.None);
                    }
                }
            }
            catch (Exception cleanupError)
            {
                services.GetRequiredService<ILoggerFactory>()
                    .CreateLogger("BatchImportEnrichmentJob")
                    .LogWarning(cleanupError, "Не удалось сбросить SyncStatus при отмене задачи");
            }
            MediaListCache.Invalidate();
            throw;
        }

        progress.Report(new JobProgressDto(
            Guid.Empty,
            null,
            string.Empty,
            100,
            $"Готово (авто: {autoCount}, спорных: {reviewCount})",
            JobStatus.Running,
            DateTime.MinValue,
            null));

        EvictStatsCaches(services);
        MediaListCache.Invalidate();
    }

    private static async Task<MatchVerdictKind> EnrichOneAsync(
        IServiceProvider services,
        AppDbContext db,
        MetadataAggregatorService aggregator,
        IImageStorageService imageStorage,
        MediaItem item,
        CancellationToken ct)
    {
        var type = AggregatorTypes.Resolve(item);

        // 1. Direct enrichment from the item's own primary source (e.g. HentaiLib, SlashLib, MangaLib, RanobeLib, AnimeLib)
        // using its ExternalId (slug_url) or title. Downloads cover to disk & saves immediately without
        // wasting 15s polling unrelated providers (Kitsu/AniList/MangaUpdates).
        if (!string.IsNullOrWhiteSpace(item.ExternalSource))
        {
            var directProvider = services.GetRequiredService<IMetadataProviderResolver>().Resolve(type, item.ExternalSource);
            if (directProvider is not null)
            {
                try
                {
                    using var directCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                    directCts.CancelAfter(TimeSpan.FromSeconds(10));
                    var directDetails = await directProvider.GetDetailsAsync(
                        item.ExternalId ?? string.Empty,
                        item.Title,
                        directCts.Token);

                    if (directDetails is not null
                        && await PendingMatchApplier.ApplyAsync(db, item, directDetails, imageStorage, ct, _ => { }))
                    {
                        // Phase 2: cross-provider enrichment using the newly populated titles, author, and year.
                        await aggregator.EnrichItemAsync(item, directDetails, ct, timeout: TimeSpan.FromSeconds(15));
                        await db.UpdateMediaItemAsync(item, ct);
                        return MatchVerdictKind.Confident;
                    }
                }
                catch (OperationCanceledException) when (ct.IsCancellationRequested)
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
        var candidates = await FindCandidatesAsync(aggregator, item, type, priorities, ct);
        var verdict = ImportMatchScorer.EvaluateCandidates(item, candidates, priorities);

        switch (verdict.Kind)
        {
            case MatchVerdictKind.Confident when await ApplyWinnerAsync(services, db, aggregator, imageStorage, item, verdict.Winner!, type, ct):
                await CollectStrictCandidateCoversAsync(item, candidates, verdict.Winner!, imageStorage, db, ct);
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
                // Empty candidates list is a verdict too: the user sees "no automatic match found",
                // and the same review screen offers picking a source by hand or leaving the row.
                item.PendingMatchesJson = "[]";
                item.SyncStatus = SyncStatus.NeedsReview;
                break;
        }

        item.MarkUpdated();

        if (MediaMetadataApplier.IsExternalUrl(item.CoverUrl))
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

    private static async Task<bool> ApplyWinnerAsync(
        IServiceProvider services,
        AppDbContext db,
        MetadataAggregatorService aggregator,
        IImageStorageService imageStorage,
        MediaItem item,
        ExternalMediaDto winner,
        string type,
        CancellationToken ct)
    {
        var full = await aggregator.GetDetailsAsync(type, winner.ExternalId, winner.Title, ct, winner.ExternalSource, targetItem: item);
        if (full is null)
        {
            return false;
        }

        var applied = await PendingMatchApplier.ApplyAsync(db, item, full, imageStorage, ct, _ => { });
        if (applied)
        {
            LinkedSourceCatalog.ApplyContributions(item, full.SourceContributions);
            await db.UpdateMediaItemAsync(item, ct);
        }

        return applied;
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
        MediaItem item,
        string type,
        IReadOnlyList<string> sourcePriorities,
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

        void Add(string source, Task<IReadOnlyList<ExternalMediaDto>> task) =>
            searchTasks.Add((source, SafeSearchAsync(task, ct)));

        if (type == "manga")
        {
            var socialSource = !string.IsNullOrWhiteSpace(item.ExternalSource)
                && MediaMerger.NormalizeSourceKey(item.ExternalSource) == "sociallib"
                ? item.ExternalSource
                : "sociallib";
            Add(socialSource, aggregator.SearchSourceAsync("manga", MediaTitleHelper.IsCyrillic(russian) ? russian : (latin ?? item.Title), socialSource, ct));

            if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("anilist", aggregator.SearchSourceAsync("manga", latin, "anilist", ct));
                Add("mangadex", aggregator.SearchSourceAsync("manga", latin, "mangadex", ct));
            }
            else
            {
                Add("anilist", aggregator.SearchSourceAsync("manga", item.Title, "anilist", ct));
                Add("mangadex", aggregator.SearchSourceAsync("manga", item.Title, "mangadex", ct));
            }

            if (MediaTitleHelper.IsCyrillic(russian))
            {
                Add("shikimori", aggregator.SearchSourceAsync("manga", russian, "shikimori", ct));
            }
            else if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("shikimori", aggregator.SearchSourceAsync("manga", latin, "shikimori", ct));
            }
            else
            {
                Add("shikimori", aggregator.SearchSourceAsync("manga", item.Title, "shikimori", ct));
            }
        }
        else if (type == "anime")
        {
            if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("anilist", aggregator.SearchSourceAsync("anime", latin, "anilist", ct));
            }
            else
            {
                Add("anilist", aggregator.SearchSourceAsync("anime", item.Title, "anilist", ct));
            }

            if (MediaTitleHelper.IsCyrillic(russian))
            {
                Add("shikimori", aggregator.SearchSourceAsync("anime", russian, "shikimori", ct));
            }
            else if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("shikimori", aggregator.SearchSourceAsync("anime", latin, "shikimori", ct));
            }
            else
            {
                Add("shikimori", aggregator.SearchSourceAsync("anime", item.Title, "shikimori", ct));
            }
        }
        else if (type is "movie" or "tvshow")
        {
            if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("tmdb", aggregator.SearchSourceAsync(type, latin, "tmdb", ct));
            }
            if (MediaTitleHelper.IsCyrillic(russian))
            {
                Add("kinopoisk", aggregator.SearchSourceAsync(type, russian, "kinopoisk", ct));
            }
            else if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("kinopoisk", aggregator.SearchSourceAsync(type, latin, "kinopoisk", ct));
            }
        }
        else if (type == "book")
        {
            if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("anilist", aggregator.SearchSourceAsync("book", latin, "anilist", ct));
                Add("kitsu", aggregator.SearchSourceAsync("book", latin, "kitsu", ct));
            }
            else
            {
                Add("anilist", aggregator.SearchSourceAsync("book", item.Title, "anilist", ct));
                Add("kitsu", aggregator.SearchSourceAsync("book", item.Title, "kitsu", ct));
            }

            if (MediaTitleHelper.IsCyrillic(russian))
            {
                Add("sociallib", aggregator.SearchSourceAsync("book", russian, "sociallib", ct));
                Add("shikimori", aggregator.SearchSourceAsync("book", russian, "shikimori", ct));
            }
            else if (!string.IsNullOrWhiteSpace(latin))
            {
                Add("sociallib", aggregator.SearchSourceAsync("book", latin, "sociallib", ct));
                Add("shikimori", aggregator.SearchSourceAsync("book", latin, "shikimori", ct));
            }
            else
            {
                Add("sociallib", aggregator.SearchSourceAsync("book", item.Title, "sociallib", ct));
                Add("shikimori", aggregator.SearchSourceAsync("book", item.Title, "shikimori", ct));
            }
        }

        if (searchTasks.Count == 0)
        {
            Add("", aggregator.SearchAsync(type, latin ?? item.Title, ct).AsTask());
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
                var secondary = new List<(string Source, Task<IReadOnlyList<ExternalMediaDto>> Task)>
                {
                    ("anilist", aggregator.SearchSourceAsync(type, romajiFromFallback, "anilist", ct)),
                };
                if (type == "manga")
                {
                    secondary.Add(("mangadex", aggregator.SearchSourceAsync("manga", romajiFromFallback, "mangadex", ct)));
                }
                else if (type == "book")
                {
                    secondary.Add(("kitsu", aggregator.SearchSourceAsync("book", romajiFromFallback, "kitsu", ct)));
                }

                var secondaryResults = await Task.WhenAll(secondary.Select(task => task.Task));
                for (var i = 0; i < secondaryResults.Length; i++)
                {
                    foreach (var dto in secondaryResults[i])
                    {
                        if (!string.IsNullOrWhiteSpace(dto.ExternalId))
                        {
                            collected.Add((secondary[i].Source, dto));
                        }
                    }
                }
            }
        }

        if (collected.Count == 0)
        {
            var fallback = await aggregator.SearchAsync(type, item.Title, ct);
            foreach (var dto in fallback)
            {
                if (!string.IsNullOrWhiteSpace(dto.ExternalId))
                {
                    collected.Add((string.Empty, dto));
                }
            }
        }

        var rank = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        for (var i = 0; i < sourcePriorities.Count; i++)
        {
            rank.TryAdd(sourcePriorities[i], i);
        }

        var scored = collected
            .Select(candidate =>
            {
                var src = !string.IsNullOrWhiteSpace(candidate.Source) ? candidate.Source : candidate.Dto.ExternalSource;
                return (
                    Source: src ?? string.Empty,
                    candidate.Dto,
                    Score: ImportMatchScorer.ScoreCandidate(item, candidate.Dto),
                    SourceRank: rank.TryGetValue(src ?? string.Empty, out var r) ? r : int.MaxValue
                );
            })
            .ToList();

        var capped = scored
            .GroupBy(candidate => candidate.Source, StringComparer.OrdinalIgnoreCase)
            .SelectMany(group => group.OrderByDescending(candidate => candidate.Score).Take(4))
            .ToList();

        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        return capped
            .Where(candidate => seen.Add($"{candidate.Dto.ExternalSource}\u001f{candidate.Dto.ExternalId}"))
            .OrderBy(candidate => candidate.SourceRank)
            .ThenByDescending(candidate => candidate.Score)
            .Select(candidate => candidate.Dto)
            .ToList();
    }

    private static async Task<IReadOnlyList<ExternalMediaDto>> SafeSearchAsync(
        Task<IReadOnlyList<ExternalMediaDto>> task,
        CancellationToken ct)
    {
        try
        {
            return await task.WaitAsync(FallbackProviderTimeout, ct);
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
