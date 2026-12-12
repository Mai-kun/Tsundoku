using Dapper;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.GetExternalRelations;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Options;

namespace MediaTracker.Server.Features.Franchises;

public sealed class FranchiseRelationScan(
    AppDbContext db,
    ISourcePriorityService priorities,
    IOptions<ExternalApiOptions> options,
    IGetExternalRelationsHandler relations,
    RateLimitTracker rateLimits,
    FranchiseGroupingService grouping)
{
    public const string JobKind = "franchise-relations";
    public const string JobTitle = "Franchise relation backfill";

    internal sealed record UncheckedItem(string Id, string Category, string? ExternalSource, string? ExternalId,
        string? LinkedSourcesJson);

    public async Task<int> CountUncheckedAsync(CancellationToken ct) =>
        (await LoadUncheckedAsync(ct)).Count;

    public async Task RunAsync(IProgress<JobProgressDto> progress, CancellationToken ct)
    {
        var candidates = await LoadUncheckedAsync(ct);
        var changed = new List<Guid>();
        Report(0);
        try
        {
            for (var index = 0; index < candidates.Count; index++)
            {
                ct.ThrowIfCancellationRequested();
                var (candidate, source) = candidates[index];
                // A card can be refreshed or relinked while this job is waiting its turn.
                if (rateLimits.HasBackgroundQuota(source) &&
                    await db.LoadMediaItemAsync(Guid.Parse(candidate.Id), ct) is { } current &&
                    current.RelationsCheckedAt is null &&
                    FranchiseMatcher.Category(current) == candidate.Category &&
                    current.ExternalId == candidate.ExternalId &&
                    current.ExternalSource == candidate.ExternalSource &&
                    current.LinkedSourcesJson == candidate.LinkedSourcesJson &&
                    await CheckAsync(current, source, ct))
                {
                    changed.Add(current.Id);
                }
                Report(index + 1);
            }
        }
        finally
        {
            // Finish matching results that were committed before a cancellation or provider failure.
            await grouping.SuggestForAsync(changed, CancellationToken.None);
        }

        ct.ThrowIfCancellationRequested();

        void Report(int processed) => progress.Report(new JobProgressDto(
            Guid.Empty, null, JobTitle, candidates.Count == 0 ? 100 : processed * 100 / candidates.Count,
            $"{processed} / {candidates.Count}", JobStatus.Running, DateTime.UtcNow, null)
        {
            CompletedItems = processed,
            TotalItems = candidates.Count,
        });
    }

    private async Task<bool> CheckAsync(MediaItem item, string source, CancellationToken ct)
    {
        var type = FranchiseMatcher.Category(item);
        var checkedAt = DateTime.UtcNow.ToString("O");
        using var requestScope = rateLimits.RestrictBackgroundRequests();
        var result = await relations.HandleAsync(new(
            type, null, item.Title, source, type == "movie" ? "series" : "related")
        {
            LibraryItem = item,
            IsBackgroundScan = true,
        }, ct);
        ct.ThrowIfCancellationRequested();
        if (requestScope.WasDenied || !result.TryGetValue(out var related)) return false;

        var oldRelations = RelatedMediaCache.Deserialize(item.RelatedMediaJson, item.RelatedSource);
        var payload = RelatedMediaCache.Serialize([.. oldRelations.Concat(related)
            .DistinctBy(edge => (edge.RelationType, edge.Media.ExternalSource, edge.Media.ExternalId, edge.Media.Title))]);
        var affected = await db.Connection.ExecuteAsync("""
            UPDATE MediaItems SET RelatedMediaJson = @payload, RelatedSource = @source, RelationsCheckedAt = @checkedAt
            WHERE Id = @id AND RelationsCheckedAt IS NULL AND RelatedMediaJson IS @oldPayload
                AND ExternalSource IS @oldSource AND ExternalId IS @oldId AND LinkedSourcesJson IS @oldLinks
                AND RelatedSource IS @oldRelatedSource
                AND (CASE WHEN Movie_IsAnime = 1 OR TvShow_IsAnime = 1 THEN 'anime' ELSE lower(MediaType) END) = @type
                AND Title = @title AND OriginalTitle IS @originalTitle AND ReleaseYear IS @releaseYear;
            """, new
        {
            id = item.Id.ToString().ToUpperInvariant(),
            payload,
            source,
            checkedAt,
            oldPayload = item.RelatedMediaJson,
            oldSource = item.ExternalSource,
            oldId = item.ExternalId,
            oldLinks = item.LinkedSourcesJson,
            oldRelatedSource = item.RelatedSource,
            type,
            title = item.Title,
            originalTitle = item.OriginalTitle,
            releaseYear = item.ReleaseYear,
        });
        return affected > 0 && related.Count > 0;
    }

    private async Task<List<(UncheckedItem Item, string Source)>> LoadUncheckedAsync(CancellationToken ct)
    {
        var rows = new List<(UncheckedItem, string)>();
        if (string.Equals(await AppSettingStore.ReadAsync(db, AppSettingStore.OfflineModeKey, ct), "true",
                StringComparison.OrdinalIgnoreCase))
            return rows;

        var uncheckedItems = await db.Connection.QueryAsync<UncheckedItem>("""
            SELECT Id, ExternalSource, ExternalId, LinkedSourcesJson,
                CASE WHEN Movie_IsAnime = 1 OR TvShow_IsAnime = 1 THEN 'anime' ELSE lower(MediaType) END AS Category
            FROM MediaItems
            WHERE RelationsCheckedAt IS NULL AND (ExternalSource IS NOT NULL OR LinkedSourcesJson IS NOT NULL)
                AND NOT (SyncStatus = @needsReview AND substr(COALESCE(PendingMatchesJson, ''), 1, 1) = '{');
            """, new { needsReview = (int)SyncStatus.NeedsReview });
        var uncheckedByType = uncheckedItems.GroupBy(item => item.Category);
        foreach (var category in uncheckedByType)
        {
            var enabled = (await priorities.GetPrioritiesAsync(category.Key, ct))
                .Select(MediaMerger.NormalizeSourceKey)
                .Where(source => SupportsRelations(category.Key, source) && IsConfigured(source))
                .ToArray();
            if (enabled.Length == 0) continue;

            foreach (var item in category)
            {
                ct.ThrowIfCancellationRequested();
                var linked = LinkedSourceCatalog.Parse(item.LinkedSourcesJson);
                var selected = enabled.FirstOrDefault(source =>
                    CanQuery(source, item.ExternalSource, item.ExternalId) ||
                    linked.Any(link => CanQuery(source, link.Source, link.ExternalId)));
                if (selected is not null) rows.Add((item, selected));
            }
        }
        return rows;
    }

    private bool IsConfigured(string source) =>
        source is not ("rawg" or "tmdb") || !string.IsNullOrWhiteSpace(options.Value.GetKey(source));

    private static bool CanQuery(string provider, string? source, string? externalId)
    {
        var binding = MediaMerger.NormalizeSourceKey(source ?? "");
        return binding == provider && (provider is "rawg" or "tmdb" || !string.IsNullOrWhiteSpace(externalId)) ||
            provider == "rawg" && binding == "steam";
    }

    private static bool SupportsRelations(string type, string source) => (type, source) switch
    {
        ("anime", "anilist" or "shikimori" or "kitsu") => true,
        ("manga", "anilist" or "shikimori" or "kitsu" or "mangadex" or "mangaupdates") => true,
        ("book", "anilist" or "shikimori" or "kitsu") => true,
        ("game", "rawg") => true,
        ("movie" or "tvshow", "tmdb") => true,
        _ => false,
    };
}
