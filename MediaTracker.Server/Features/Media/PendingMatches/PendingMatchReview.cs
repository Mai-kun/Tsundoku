using System.Text.Json;
using Dapper;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.DeleteMedia;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging;

namespace MediaTracker.Server.Features.Media.PendingMatches;

/// <summary>
/// The object shape stored in <c>PendingMatchesJson</c> when a freshly added title hit the
/// duplicate guard: the row awaits the merge-vs-keep verdict, and the marker points at the library
/// title it collided with. (Ambiguous import matches keep the array-of-candidates shape.)
/// </summary>
public sealed record DuplicateConflictDto(
    string ConflictType,
    Guid ExistingMediaId,
    string ExistingTitle,
    string? IncomingSource,
    string? IncomingExternalId,
    string? IncomingTitle,
    int? MatchPercentage = null,
    string? MatchReason = null,
    string? ExistingOriginalTitle = null,
    string? ExistingCoverUrl = null,
    string? ExistingAuthor = null,
    int? ExistingReleaseYear = null,
    int? ExistingTotalCount = null,
    int? ExistingScore = null,
    string? IncomingOriginalTitle = null,
    string? IncomingCoverUrl = null,
    string? IncomingAuthor = null,
    int? IncomingReleaseYear = null,
    int? IncomingTotalCount = null);

/// <summary>
/// One row of the "review ambiguous matches" screen: the library title as the user imported it plus
/// the candidate matches the scorer could not decide between. Frontend renders these side by side.
/// </summary>
public sealed record PendingMatchReviewDto
{
    public required Guid Id { get; init; }
    public required string Title { get; init; }
    public string? RomajiTitle { get; init; }
    public string? OriginalTitle { get; init; }
    public IReadOnlyList<string>? AltTitles { get; init; }
    public required string Type { get; init; }
    public bool? IsAnime { get; init; }
    public int? ReleaseYear { get; init; }
    public string? Author { get; init; }
    public int? CurrentProgress { get; init; }
    public int? TotalCount { get; init; }
    public string? CountryOfOrigin { get; init; }
    public string? MangaFormat { get; init; }
    public IReadOnlyList<ExternalMediaDto> Candidates { get; init; } = [];
    /// <summary>Set when the row is a duplicate-conflict phantom, not an ambiguous import match.</summary>
    public DuplicateConflictDto? Duplicate { get; init; }
}

public interface IGetPendingMatchesHandler
{
    Task<IReadOnlyList<PendingMatchReviewDto>> HandleAsync(CancellationToken ct);
}

public sealed class GetPendingMatchesHandler(AppDbContext db) : IGetPendingMatchesHandler
{
    public async Task<IReadOnlyList<PendingMatchReviewDto>> HandleAsync(CancellationToken ct)
    {
        var conn = db.Connection;
        if (conn.State != global::System.Data.ConnectionState.Open) await conn.OpenAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT * FROM MediaItems
            WHERE SyncStatus = @syncStatus
            ORDER BY CreatedAt;
            """;
        cmd.Parameters.Add(new SqliteParameter("@syncStatus", (int)SyncStatus.NeedsReview));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var items = new List<MediaItem>();
        while (await reader.ReadAsync(ct))
        {
            var row = AppDbContext.ReadMediaItemRow(reader);
            var item = row.ToEntity();
            if (row.MediaType == SqliteSchemaInitializer.MediaTypes.TvShow && item is TvShow show)
            {
                // CurrentProgress/TotalCount are summed from the season list; raw rows carry no seasons.
                show.Seasons = await AppDbContext.LoadTvSeasons(conn, row.Id, ct);
            }
            items.Add(item);
        }

        return [.. items.Select(ToDto)];
    }

    private static PendingMatchReviewDto ToDto(MediaItem item)
    {
        var (candidates, conflict) = ParsePending(item.PendingMatchesJson);
        var altTitles = MediaMetadataApplier.DeserializeAltTitles(item.AltTitles);
        var steamTitle = item is VideoGame && string.Equals(item.ExternalSource, "steam", StringComparison.OrdinalIgnoreCase)
            ? SteamTitleRules.CleanSteamTitle(item.Title)
            : null;
        var cleanedSteamTitle = !string.IsNullOrEmpty(steamTitle) && steamTitle != item.Title ? steamTitle : null;
        if (cleanedSteamTitle is not null && !altTitles.Contains(cleanedSteamTitle, StringComparer.OrdinalIgnoreCase))
        {
            altTitles.Insert(0, cleanedSteamTitle);
        }

        return new()
        {
            Id = item.Id,
            Title = item.Title,
            RomajiTitle = (item switch
            {
                Manga manga => manga.RomajiTitle,
                Movie movie => movie.RomajiTitle,
                TvShow show => show.RomajiTitle,
                _ => null,
            }) ?? cleanedSteamTitle ?? altTitles.FirstOrDefault(MediaTitleHelper.IsLatin)
               ?? (MediaTitleHelper.IsLatin(item.OriginalTitle) ? item.OriginalTitle : null)
               ?? MediaTitleHelper.ExtractLatinFromTitle(item.Title),
            OriginalTitle = item.OriginalTitle,
            AltTitles = altTitles,
            Type = MediaResponseMapper.GetType(item),
            IsAnime = item switch { Movie movie => movie.IsAnime, TvShow show => show.IsAnime, _ => null },
            ReleaseYear = item.ReleaseYear,
            Author = item switch
            {
                Book book => book.Author,
                Manga manga => manga.Author,
                _ => null,
            },
            CurrentProgress = Progress(item),
            TotalCount = Total(item),
            CountryOfOrigin = item.CountryOfOrigin,
            MangaFormat = item switch { Manga manga => manga.Format, _ => null },
            Candidates = [.. candidates.Select(candidate => candidate with
            {
                MatchScore = ImportMatchScorer.ScoreCandidate(item, candidate),
            })],
            Duplicate = conflict,
        };
    }

    /// <summary>
    /// Two payload shapes share the blob: ambiguous imports store a candidate array, duplicate
    /// conflicts store a single marker object. The first character is the discriminator, and an
    /// unreadable payload reads as empty rather than breaking the review list.
    /// </summary>
    private static (IReadOnlyList<ExternalMediaDto> Candidates, DuplicateConflictDto? Conflict) ParsePending(string? json)
    {
        var trimmed = json?.TrimStart();
        if (string.IsNullOrWhiteSpace(trimmed))
        {
            return ([], null);
        }

        if (trimmed.StartsWith('{'))
        {
            try
            {
                var marker = JsonSerializer.Deserialize(trimmed, AppJsonSerializerContext.Default.DuplicateConflictDto);
                if (marker is not null)
                {
                    return ([], marker);
                }
            }
            catch (JsonException)
            {
            }

            return ([], null);
        }

        return (MediaJsonCache.Deserialize<ExternalMediaDto>(json), null);
    }

    private static int? Progress(MediaItem item) => item switch
    {
        Book book => book.CurrentPage,
        Manga manga => manga.CurrentChapter,
        VideoGame game => (int?)game.HoursPlayed,
        TvShow show => show.Seasons?.Sum(season => season.CurrentEpisode) is int watched && watched > 0 ? watched : null,
        _ => null,
    };

    private static int? Total(MediaItem item) => item switch
    {
        Book book => (book.TotalPages is > 0) ? book.TotalPages : null,
        Manga manga => (manga.TotalChapters is > 0) ? manga.TotalChapters : null,
        VideoGame => null,
        TvShow show => show.Seasons?.Sum(season => season.TotalEpisodes) is int total && total > 0 ? total : null,
        _ => null,
    };
}

public sealed record ResolveMatchRequest(string ExternalId, string Source, string? Type = null, string? Title = null);

public sealed record ResolveMatchCommand(Guid MediaId, ResolveMatchRequest Request);

public interface IResolveMatchHandler
{
    Task<Result<MediaDetailDto>> HandleAsync(ResolveMatchCommand command, CancellationToken ct);
}

/// <summary>
/// Applies the candidate the user confirmed without blocking the HTTP request: the pick itself
/// (source id + name) is recorded in one fast transaction and the external download runs in the
/// job queue — no provider call inside the HTTP request, so a burst of quick picks can no longer
/// trip provider 429s.
/// </summary>
public sealed class ResolveMatchHandler(
    AppDbContext db,
    IJobManager? jobs = null,
    ILogger<ResolveMatchHandler>? logger = null) : IResolveMatchHandler
{
    public async Task<Result<MediaDetailDto>> HandleAsync(ResolveMatchCommand command, CancellationToken ct)
    {
        var request = command.Request;
        if (string.IsNullOrWhiteSpace(request.ExternalId) || string.IsNullOrWhiteSpace(request.Source))
        {
            return Result<MediaDetailDto>.Failure(Error.Validation("ExternalId and Source are required."));
        }

        var item = await db.LoadMediaItemAsync(command.MediaId, ct);
        if (item is null)
        {
            return Result<MediaDetailDto>.Failure(
                Error.NotFound($"Media item '{command.MediaId}' was not found."));
        }

        // Record the user's choice immediately; the provider covers and ratings arrive with the job.
        item.ImportSource ??= item.ExternalSource;
        item.ExternalId = request.ExternalId;
        item.ExternalSource = request.Source;
        item.SyncStatus = SyncStatus.Syncing;
        item.PendingMatchesJson = null;
        item.MarkUpdated();
        await db.UpdateMediaItemAsync(item, ct);
        MediaListCache.Invalidate();

        if (jobs?.TryEnqueueEnrichment(db,
            item.Id,
            item.Title,
            PendingMatchEnrichment.CreateWork(
                item.Id,
                request.ExternalId,
                request.Source,
                request.Type,
                request.Title,
                logger),
            highPriority: true) == false)
        {
            item.SyncStatus = SyncStatus.Ready;
        }

        return Result<MediaDetailDto>.Success(await MediaDetailProjection.ToDetailDtoAsync(db, item, ct));
    }
}

/// <summary>
/// Background work shared by the single-title review and the bulk "resolve by source priority":
/// fetches the chosen candidate's full details through the throttled queue (with the batch-import
/// retry on rate-limited providers) and lets <see cref="PendingMatchApplier"/> fill the row.
/// </summary>
internal static class PendingMatchEnrichment
{
    public static Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> CreateWork(
        Guid mediaId,
        string externalId,
        string source,
        string? type,
        string? title,
        ILogger? logger,
        IReadOnlyList<ExternalMediaDto>? providerMatches = null) =>
        async (sp, token, progress) =>
        {
            var scopedDb = sp.GetRequiredService<AppDbContext>();
            var aggregator = sp.GetRequiredService<MetadataAggregatorService>();
            var imageStorage = sp.GetRequiredService<IImageStorageService>();
            var cache = sp.GetRequiredService<IMemoryCache>();

            MediaItem? current = null;

            try
            {
                current = await scopedDb.LoadMediaItemAsync(mediaId, token);
                if (current is null) return;

                progress.Report(new JobProgressDto(
                    Guid.Empty, null, string.Empty, 20, "Загрузка данных выбранного совпадения", JobStatus.Running, DateTime.MinValue, null));

                var resolvedType = type ?? AggregatorTypes.Resolve(current);
                var details = await FetchWithRetryAsync(
                    aggregator,
                    sp,
                    resolvedType,
                    externalId,
                    title ?? current.Title,
                    source,
                    token,
                    progress,
                    providerMatches);
                if (details is null)
                {
                    throw new InvalidOperationException("Не удалось получить данные выбранного кандидата от источника.");
                }

                progress.Report(new JobProgressDto(
                    Guid.Empty, null, string.Empty, 60, "Обновление обложки и связей", JobStatus.Running, DateTime.MinValue, null));

                await PendingMatchApplier.ApplyAsync(
                    scopedDb,
                    current,
                    details,
                    imageStorage,
                    token,
                    _ => { },
                    selectedProvider: providerMatches is not null);

                AdvancedStatsCalculator.InvalidateCache(cache);
                TasteProfileCalculator.InvalidateCache(cache);
                MediaListCache.Invalidate();
            }
            catch (Exception ex)
            {
                try
                {
                    if (providerMatches is not null)
                    {
                        await UpdatePendingStatusAsync(scopedDb, mediaId.ToString().ToUpperInvariant(),
                            SyncStatus.Syncing, SyncStatus.NeedsReview, CancellationToken.None);
                    }
                    else if (current is not null)
                    {
                        current.SyncStatus = SyncStatus.Failed;
                        current.MarkUpdated();
                        await scopedDb.UpdateMediaItemAsync(current, CancellationToken.None);
                    }
                    MediaListCache.Invalidate();
                }
                catch
                {
                }
                logger?.LogWarning(ex, "Enrichment for media {MediaId} failed", mediaId);
                throw;
            }
        };

    internal static async Task<int> UpdatePendingStatusAsync(
        AppDbContext db, string rowId, SyncStatus previous, SyncStatus next, CancellationToken ct,
        string? duplicateMarker = null)
    {
        var conn = db.Connection;
        if (conn.State != global::System.Data.ConnectionState.Open) await conn.OpenAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            UPDATE MediaItems
            SET SyncStatus = @next, UpdatedAt = @updatedAt,
                PendingMatchesJson = COALESCE(@duplicateMarker, PendingMatchesJson)
            WHERE Id = @id AND SyncStatus = @previous AND PendingMatchesJson IS NOT NULL;
            """;
        cmd.Parameters.Add(new SqliteParameter("@id", rowId));
        cmd.Parameters.Add(new SqliteParameter("@previous", (int)previous));
        cmd.Parameters.Add(new SqliteParameter("@next", (int)next));
        cmd.Parameters.Add(new SqliteParameter("@updatedAt", DateTime.UtcNow.ToString("O")));
        cmd.Parameters.Add(new SqliteParameter("@duplicateMarker", (object?)duplicateMarker ?? DBNull.Value));
        return await cmd.ExecuteNonQueryAsync(ct);
    }

    /// <summary>
    /// A rate-limited provider (429 lands here as SourceUnavailableException) gets backoff treatment:
    /// wait for the limit to reset before retrying so manual user choices do not fail.
    /// </summary>
    private static async Task<ExternalMediaDto?> FetchWithRetryAsync(
        MetadataAggregatorService aggregator,
        IServiceProvider sp,
        string type,
        string externalId,
        string title,
        string source,
        CancellationToken ct,
        IProgress<JobProgressDto>? progress = null,
        IReadOnlyList<ExternalMediaDto>? providerMatches = null)
    {
        for (var attempt = 1; attempt <= 5; attempt++)
        {
            try
            {
                var rateLimiter = sp.GetService<RateLimitTracker>();
                if (rateLimiter is not null)
                {
                    await rateLimiter.WaitForReserveAsync(source, ct, RateLimitTracker.DefaultSafetyReserve, (status, waitSec) =>
                    {
                        progress?.Report(new JobProgressDto(
                            Guid.Empty, null, string.Empty, 20,
                            $"Ожидание сброса лимита {status.Provider} ({waitSec} сек)...",
                            JobStatus.Running, DateTime.MinValue, null));
                        return Task.CompletedTask;
                    });
                }

                return await aggregator.GetDetailsAsync(type, externalId, title, ct, source,
                    respectSafetyReserve: providerMatches is not null, providerMatches: providerMatches);
            }
            catch (SourceUnavailableException ex)
            {
                var is429 = ex.Message.Contains("429") ||
                            ex.InnerException is HttpRequestException { StatusCode: global::System.Net.HttpStatusCode.TooManyRequests };

                if (is429 && attempt < 5)
                {
                    var rateLimiter = sp.GetService<RateLimitTracker>();
                    var status = rateLimiter?.GetStatus(source);
                    var waitSec = status?.ResetSecondsRemaining is > 0 ? status.ResetSecondsRemaining : 60;

                    progress?.Report(new JobProgressDto(
                        Guid.Empty, null, string.Empty, 20,
                        $"Ожидание сброса лимита {source} ({waitSec} сек)...",
                        JobStatus.Running, DateTime.MinValue, null));

                    await Task.Delay(TimeSpan.FromSeconds(waitSec + 2), ct);
                    continue;
                }

                if (attempt < 3 && !is429)
                {
                    await Task.Delay(2500, ct);
                    continue;
                }

                throw;
            }
        }

        return null;
    }
}

public sealed record ResolveAllByPriorityResult(int ResolvedCount, int SkippedCount);

public interface IResolveAllByPriorityHandler
{
    Task<ResolveAllByPriorityResult> HandleAsync(CancellationToken ct);
}

/// <summary>
/// Picks a candidate for each review row using the saved source order and current match scores.
/// Weak or contradictory candidates stay in review. The choice queues the same background
/// enrichment as a single pick.
/// </summary>
public sealed class ResolveAllByPriorityHandler(
    AppDbContext db,
    IJobManager? jobs = null,
    ISourcePriorityService? sourcePriority = null) : IResolveAllByPriorityHandler
{
    public async Task<ResolveAllByPriorityResult> HandleAsync(CancellationToken ct)
    {
        var conn = db.Connection;
        if (conn.State != global::System.Data.ConnectionState.Open) await conn.OpenAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT * FROM MediaItems
            WHERE SyncStatus = @syncStatus;
            """;
        cmd.Parameters.Add(new SqliteParameter("@syncStatus", (int)SyncStatus.NeedsReview));
        var pending = new List<(string RowId, MediaItem Item)>();
        using (var reader = await cmd.ExecuteReaderAsync(ct))
        {
            while (await reader.ReadAsync(ct))
            {
                var row = AppDbContext.ReadMediaItemRow(reader);
                pending.Add((row.Id, row.ToEntity()));
            }
        }

        var resolvedCount = 0;
        LibraryDuplicateIndex? libraryIndex = null;
        var prioritiesByType = new Dictionary<string, IReadOnlyList<string>>();

        foreach (var (rowId, item) in pending)
        {
            // A duplicate-conflict row carries a marker object, not a candidate list: its verdict is
            // merge-vs-keep, which the bulk "pick the best candidate" pass must not touch.
            if (item.PendingMatchesJson?.TrimStart().StartsWith('{') is true)
            {
                continue;
            }

            if (item is TvShow show)
            {
                show.Seasons = await AppDbContext.LoadTvSeasons(conn, rowId, ct);
            }

            var candidates = MediaJsonCache
                .Deserialize<ExternalMediaDto>(item.PendingMatchesJson)
                ?? [];
            var type = AggregatorTypes.Resolve(item);
            if (sourcePriority is not null && !prioritiesByType.ContainsKey(type))
            {
                prioritiesByType[type] = await sourcePriority.GetPrioritiesAsync(type, ct);
            }
            var verdict = ImportMatchScorer.EvaluateProviderCandidates(item, candidates, prioritiesByType.GetValueOrDefault(type));
            if (verdict.Winner is not { } top) continue;

            libraryIndex ??= LibraryDuplicateDetector.BuildIndex(await db.LoadAllMediaItemsAsync(ct));
            var collision = LibraryDuplicateDetector.FindProviderMatchCollision(item, libraryIndex, verdict.Candidates);
            if (collision?.MatchedItem is { } existing)
            {
                var marker = JsonSerializer.Serialize(
                    LibraryDuplicateDetector.CreateDuplicateConflict(existing, item, collision.Confidence, collision.MatchReason) with
                    {
                        IncomingSource = top.ExternalSource,
                        IncomingExternalId = top.ExternalId,
                    },
                    AppJsonSerializerContext.Default.DuplicateConflictDto);
                await PendingMatchEnrichment.UpdatePendingStatusAsync(
                    db, rowId, SyncStatus.NeedsReview, SyncStatus.NeedsReview, ct, marker);
                MediaListCache.Invalidate();
                continue;
            }

            if (jobs is null)
            {
                item.ImportSource ??= item.ExternalSource;
                item.ExternalId = top.ExternalId;
                item.ExternalSource = top.ExternalSource;
                item.PendingMatchesJson = null;
                item.SyncStatus = SyncStatus.Syncing;
                item.MarkUpdated();
                await db.UpdateMediaItemAsync(item, ct);
            }
            else
            {
                // Claim the row while leaving its binding and candidates available for recovery.
                var claimed = await PendingMatchEnrichment.UpdatePendingStatusAsync(
                    db, rowId, SyncStatus.NeedsReview, SyncStatus.Syncing, ct);
                if (claimed == 0) continue;
                if (!jobs.TryEnqueueEnrichment(db,
                    item.Id,
                    item.Title,
                    PendingMatchEnrichment.CreateWork(
                        item.Id, top.ExternalId, top.ExternalSource!, type, top.Title, null, verdict.Candidates))) break;
            }

            libraryIndex.RegisterProviderMatches(item, verdict.Candidates);
            MediaListCache.Invalidate();
            resolvedCount++;
        }

        return new ResolveAllByPriorityResult(resolvedCount, pending.Count - resolvedCount);
    }
}

public sealed record DismissMatchCommand(Guid MediaId);

public interface IDismissMatchHandler
{
    Task<bool> HandleAsync(DismissMatchCommand command, CancellationToken ct);
}

public sealed class DismissMatchHandler(AppDbContext db, IJobManager? jobs = null) : IDismissMatchHandler
{
    public async Task<bool> HandleAsync(DismissMatchCommand command, CancellationToken ct)
    {
        var conn = db.Connection;
        if (conn.State != global::System.Data.ConnectionState.Open) await conn.OpenAsync(ct);

        var itemRow = await conn.QueryFirstOrDefaultAsync<MediaItemRow>(
            "SELECT * FROM MediaItems WHERE Id = @id;",
            new { id = command.MediaId.ToString().ToUpperInvariant() });

        if (itemRow is null)
        {
            return false;
        }

        var mediaItem = itemRow.ToEntity();
        var wasDuplicateConflict = mediaItem.PendingMatchesJson?.TrimStart().StartsWith('{') is true;
        if (wasDuplicateConflict && jobs is not null)
        {
            mediaItem.PendingMatchesJson = null;
            mediaItem.SyncStatus = SyncStatus.Syncing;
            mediaItem.MarkUpdated();
            await db.UpdateMediaItemAsync(mediaItem, ct);
            MediaListCache.Invalidate();

            var mediaId = mediaItem.Id;
            jobs.TryEnqueueEnrichment(db,
                mediaId,
                mediaItem.Title,
                (sp, token, progress) => BatchImportEnrichmentJob.RunAsync(
                    sp,
                    [mediaId],
                    token,
                    progress,
                    skipCollisionCheck: true),
                highPriority: true);
            return true;
        }

        PendingMatchApplier.Dismiss(mediaItem);
        await db.UpdateMediaItemAsync(mediaItem, ct);
        MediaListCache.Invalidate();
        return true;
    }
}

public sealed record MergeDuplicateCommand(Guid ExistingMediaId, Guid DuplicateMediaId);

public interface IMergeDuplicateHandler
{
    Task<Result<MediaDetailDto>> HandleAsync(MergeDuplicateCommand command, CancellationToken ct);
}

/// <summary>
/// "Объединить источники" on a duplicate-conflict review card: the duplicate row's external
/// bindings, ratings and any missing counts/synopsis join the kept title, then the duplicate row
/// leaves the library for good and a background pass fills the remaining gaps from the newly
/// bound source (studio, rating, cast...). The library keeps ONE card with both sources.
/// </summary>
public sealed class MergeDuplicateHandler(
    AppDbContext db,
    IDeleteMediaHandler deleteMedia,
    IJobManager? jobs = null) : IMergeDuplicateHandler
{
    public async Task<Result<MediaDetailDto>> HandleAsync(MergeDuplicateCommand command, CancellationToken ct)
    {
        if (command.ExistingMediaId == command.DuplicateMediaId)
        {
            return Result<MediaDetailDto>.Failure(
                Error.Validation("Нельзя объединять тайтл с самим собой."));
        }

        var existing = await db.LoadMediaItemAsync(command.ExistingMediaId, ct);
        if (existing is null)
        {
            return Result<MediaDetailDto>.Failure(
                Error.NotFound($"Media item '{command.ExistingMediaId}' was not found."));
        }

        var duplicate = await db.LoadMediaItemAsync(command.DuplicateMediaId, ct);
        if (duplicate is null)
        {
            return Result<MediaDetailDto>.Failure(
                Error.NotFound($"Media item '{command.DuplicateMediaId}' was not found."));
        }

        MergeSources(existing, duplicate);
        var seasonsAdded = EnrichGaps(existing, duplicate);
        MergeRatings(existing, duplicate);
        if (existing.Score is null or <= 0 && duplicate.Score is >= 1 and <= 10)
        {
            existing.Score = duplicate.Score;
        }
        var altCandidates = new List<string?> { duplicate.Title, duplicate.OriginalTitle };
        if (duplicate is Manga dm) altCandidates.Add(dm.RomajiTitle);
        else if (duplicate is Movie dmv) altCandidates.Add(dmv.RomajiTitle);
        else if (duplicate is TvShow dtv) altCandidates.Add(dtv.RomajiTitle);
        altCandidates.AddRange(MediaMetadataApplier.DeserializeAltTitles(duplicate.AltTitles));
        MediaMetadataApplier.UpdateAltTitles(existing, [.. altCandidates]);

        existing.MarkUpdated();
        await db.UpdateMediaItemAsync(existing, ct);
        if (seasonsAdded && existing is TvShow show)
        {
            foreach (var season in show.Seasons)
            {
                await db.InsertTvSeasonAsync(season, ct);
            }
        }

        MediaListCache.Invalidate();

        // The duplicate row (and its covers) leaves the library entirely.
        await deleteMedia.HandleAsync(new DeleteMediaCommand(command.DuplicateMediaId), ct);

        // Binding the source alone does not move its data over: enqueue BatchImportEnrichmentJob
        // to pull full details for newly linked sources, cross-enrich remaining gaps, and download covers.
        var hasNewExternalSource = !string.IsNullOrWhiteSpace(duplicate.ExternalSource)
            && !string.IsNullOrWhiteSpace(duplicate.ExternalId);
        if (jobs is not null && hasNewExternalSource)
        {
            existing.SyncStatus = SyncStatus.Syncing;
            existing.MarkUpdated();
            await db.UpdateMediaItemAsync(existing, ct);
            MediaListCache.Invalidate();

            var existingId = existing.Id;
            if (!jobs.TryEnqueueEnrichment(db,
                existingId,
                existing.Title,
                (sp, token, progress) => BatchImportEnrichmentJob.RunAsync(
                    sp,
                    [],
                    token,
                    progress,
                    mergedIds: [existingId],
                    skipCollisionCheck: true),
                highPriority: true))
            {
                existing.SyncStatus = SyncStatus.Ready;
            }
        }

        return Result<MediaDetailDto>.Success(await MediaDetailProjection.ToDetailDtoAsync(db, existing, ct));
    }

    /// <summary>
    /// Every external binding the duplicate carried joins the kept row. The primary flag never
    /// moves: the title the user already had keeps its crowned source.
    /// </summary>
    private static void MergeSources(MediaItem existing, MediaItem duplicate)
    {
        var sources = LinkedSourceCatalog.GetFor(existing);
        foreach (var source in LinkedSourceCatalog.GetFor(duplicate))
        {
            if (string.IsNullOrWhiteSpace(source.ExternalId)
                || source.Source.StartsWith("offline", StringComparison.OrdinalIgnoreCase))
            {
                continue;
            }

            if (sources.Any(s => s.Source.Equals(source.Source, StringComparison.OrdinalIgnoreCase)))
            {
                continue;
            }

            // Clear ProvidedFields on newly attached sources so BatchImportEnrichmentJob.EnrichMergedAsync
            // fetches full details from the newly linked provider instead of assuming it already contributed.
            sources.Add(source with { IsPrimary = false, ProvidedFields = null });
        }

        LinkedSourceCatalog.SaveFor(existing, sources);
    }

    /// <summary>
    /// Only true gaps are filled: the kept row's own values always win. Seasons transfer only when
    /// the kept show has none at all.
    /// </summary>
    private static bool EnrichGaps(MediaItem existing, MediaItem duplicate)
    {
        if (string.IsNullOrWhiteSpace(existing.Description)
            && !string.IsNullOrWhiteSpace(duplicate.Description))
        {
            existing.Description = duplicate.Description;
        }

        switch (existing, duplicate)
        {
            case (TvShow show, TvShow dupShow) when show.Seasons.Count == 0 && dupShow.Seasons.Count > 0:
                foreach (var season in dupShow.Seasons)
                {
                    show.Seasons.Add(new TvSeason
                    {
                        Id = season.Id,
                        SeasonNumber = season.SeasonNumber,
                        Title = season.Title,
                        CoverUrl = season.CoverUrl,
                        TotalEpisodes = season.TotalEpisodes,
                        AirDate = season.AirDate,
                        EpisodesData = season.EpisodesData,
                        TvShowId = show.Id,
                        TvShow = show,
                    });
                }
                return true;

            case (Manga manga, Manga dupManga):
                if (manga.TotalChapters is not > 0 && dupManga.TotalChapters is > 0)
                {
                    manga.RecordTotalChapters(dupManga.TotalChapters.Value);
                }
                if (manga.TotalVolumes is not > 0 && dupManga.TotalVolumes is > 0)
                {
                    manga.RecordTotalVolumes(dupManga.TotalVolumes.Value);
                }
                break;

            case (Book book, Book dupBook):
                if (book.TotalPages == 0 && dupBook.TotalPages > 0)
                {
                    book.TotalPages = dupBook.TotalPages;
                }
                if (book.TotalChapters is not > 0 && dupBook.TotalChapters is > 0)
                {
                    book.TotalChapters = dupBook.TotalChapters;
                }
                break;

            case (VideoGame game, VideoGame dupGame) when dupGame.SteamLastPlayedAt is { } lastPlayed &&
                (game.SteamLastPlayedAt is null || lastPlayed > game.SteamLastPlayedAt) &&
                GameAchievementEnrichment.GetSteamAppId(dupGame) is { } appId &&
                GameAchievementEnrichment.GetSteamAppId(game) == appId:
                game.SteamLastPlayedAt = lastPlayed;
                break;
        }

        return false;
    }

    /// <summary>
    /// The new source's rating joins the stored rating list (union by normalized source); the
    /// headline number only moves when the kept row had none.
    /// </summary>
    private static void MergeRatings(MediaItem existing, MediaItem duplicate)
    {
        try
        {
            List<MediaMetadataApplier.StoredRating> stored = [];
            if (!string.IsNullOrWhiteSpace(existing.ExternalRatingsJson))
            {
                stored = JsonSerializer.Deserialize(
                    existing.ExternalRatingsJson, AppJsonSerializerContext.Default.ListStoredRating) ?? [];
            }

            List<MediaMetadataApplier.StoredRating> incoming = [];
            if (!string.IsNullOrWhiteSpace(duplicate.ExternalRatingsJson))
            {
                incoming = JsonSerializer.Deserialize(
                    duplicate.ExternalRatingsJson, AppJsonSerializerContext.Default.ListStoredRating) ?? [];
            }

            if (incoming.Count > 0)
            {
                var merged = new List<RatingSnapshot>(
                    stored.Select(row => new RatingSnapshot(row.Source, row.Score, row.Votes)));
                foreach (var row in incoming)
                {
                    if (string.IsNullOrWhiteSpace(row.Source)
                        || merged.Any(r => MediaMerger.NormalizeSourceKey(r.Source) == MediaMerger.NormalizeSourceKey(row.Source)))
                    {
                        continue;
                    }
                    merged.Add(new RatingSnapshot(row.Source, row.Score, row.Votes));
                }

                existing.ExternalRatingsJson = MediaRatingSerializer.Serialize(merged);
            }
        }
        catch (JsonException)
        {
            // An unreadable payload on either side keeps the kept row's ratings untouched.
        }

        if (existing.ExternalRating is null or 0 && duplicate.ExternalRating is > 0)
        {
            existing.ExternalRating = duplicate.ExternalRating;
            existing.ExternalRatingVotes ??= duplicate.ExternalRatingVotes;
        }
    }
}

public interface IDismissAllMatchesHandler
{
    Task<int> HandleAsync(CancellationToken ct);
}

/// <summary>
/// "Skip all": every NeedsReview row the user does not want to walk through right now goes back to
/// a calm Ready with its candidates wiped. Returns how many rows were reset for the toast.
/// </summary>
public sealed class DismissAllMatchesHandler(AppDbContext db, IJobManager? jobs = null) : IDismissAllMatchesHandler
{
    public async Task<int> HandleAsync(CancellationToken ct)
    {
        var conn = db.Connection;
        if (conn.State != global::System.Data.ConnectionState.Open) await conn.OpenAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT * FROM MediaItems
            WHERE SyncStatus = @syncStatus;
            """;
        cmd.Parameters.Add(new SqliteParameter("@syncStatus", (int)SyncStatus.NeedsReview));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var pending = new List<MediaItem>();
        while (await reader.ReadAsync(ct))
        {
            pending.Add(AppDbContext.ReadMediaItemRow(reader).ToEntity());
        }

        var idsToEnrich = new List<Guid>();
        foreach (var item in pending)
        {
            var wasDuplicateConflict = item.PendingMatchesJson?.TrimStart().StartsWith('{') is true;
            if (wasDuplicateConflict && jobs is not null)
            {
                item.PendingMatchesJson = null;
                item.SyncStatus = SyncStatus.Syncing;
                item.MarkUpdated();
                await db.UpdateMediaItemAsync(item, ct);
                idsToEnrich.Add(item.Id);
            }
            else
            {
                PendingMatchApplier.Dismiss(item);
                await db.UpdateMediaItemAsync(item, ct);
            }
        }

        MediaListCache.Invalidate();

        if (idsToEnrich.Count > 0 && jobs is not null)
        {
            jobs.TryEnqueueEnrichment(db,
                null,
                $"Обогащение уточнённых тайтлов ({idsToEnrich.Count})",
                (sp, token, progress) => BatchImportEnrichmentJob.RunAsync(
                    sp,
                    idsToEnrich,
                    token,
                    progress,
                    skipCollisionCheck: true),
                syncIds: idsToEnrich);
        }

        return pending.Count;
    }
}
