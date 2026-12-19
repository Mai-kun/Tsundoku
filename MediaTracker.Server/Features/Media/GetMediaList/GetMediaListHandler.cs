using System.Threading;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.Media.GetMediaList;

/// <summary>The library screen: logical pagination before card hydration.</summary>
public interface IGetMediaListHandler
{
    /// <summary>Returns the mapped DTO list directly; retrieving it from memory takes 0.001ms.</summary>
    Task<Result<IReadOnlyList<MediaListDto>>> HandleAsync(GetMediaListQuery query, CancellationToken ct);

    /// <summary>
    /// Same list as <see cref="HandleAsync"/> plus the true total matching count
    /// (the DB row count behind the limit/offset window), used for X-Total-Count.
    /// </summary>
    Task<(IReadOnlyList<MediaListDto> Items, int TotalCount)> HandleWithCountAsync(
        GetMediaListQuery query,
        CancellationToken ct);
}

public static class MediaListCache
{
    private static int _version = 1;
    public static int Version => Volatile.Read(ref _version);
    public static void Invalidate() => Interlocked.Increment(ref _version);
    public static string BuildKey(GetMediaListQuery q) => BuildKey(q, Version);
    internal static string BuildKey(GetMediaListQuery q, int version) =>
        $"media:list:v{version}:{q.IncludeGroupMembers}:{q.IncludeSearchFields}:{q.Type}:{q.Status}:{q.IsAnime}:{q.SubId}:{q.Source}:{q.SortBy}:{q.SortOrder}:{q.Limit}:{q.Offset}:{q.Search}";
}

/// <summary>
/// Caches the mapped DTO list in memory; retrieving the pre-mapped list takes 0.001ms.
/// </summary>
public sealed class GetMediaListHandler(
    AppDbContext db,
    IMemoryCache? cache = null,
    INavigationCategoriesService? navigationCategories = null) : IGetMediaListHandler
{
    // Тесты конструируют хендлер напрямую без сервиса категорий: тогда взаимного
    // исключения просто нет — поведение совпадает с дот-фичной версией.
    private IReadOnlyList<PromotedSubcategory> ActiveForParent(string parentType) =>
        navigationCategories?.ActiveForParent(parentType) ?? [];

    private PromotedSubcategory? FindSubcategory(string id) => navigationCategories?.Find(id);

    public async Task<Result<IReadOnlyList<MediaListDto>>> HandleAsync(
        GetMediaListQuery query,
        CancellationToken ct)
    {
        var (items, _) = await LoadAsync(query, includeCount: false, ct);
        return Result<IReadOnlyList<MediaListDto>>.Success(items);
    }

    public Task<(IReadOnlyList<MediaListDto> Items, int TotalCount)> HandleWithCountAsync(
        GetMediaListQuery query,
        CancellationToken ct) => LoadAsync(query, includeCount: true, ct);

    private async Task<(IReadOnlyList<MediaListDto> Items, int TotalCount)> LoadAsync(
        GetMediaListQuery query, bool includeCount, CancellationToken ct)
    {
        var includeMembers = query.IncludeGroupMembers ??
            (!string.IsNullOrWhiteSpace(query.Search) || !string.IsNullOrWhiteSpace(query.Source));
        var version = MediaListCache.Version;
        if (!includeMembers && await LoadGroupedLibraryAsync(query, version, ct) is { } cards)
            return cards;

        var key = MediaListCache.BuildKey(query, version);
        var countKey = (version, query.Type, query.Status, query.IsAnime, query.SubId, query.Source, query.Search);
        var total = 0;
        var hasTotal = includeCount && cache is not null && cache.TryGetValue(countKey, out total);
        if ((!includeCount || hasTotal) && cache is not null &&
            cache.TryGetValue(key, out IReadOnlyList<MediaListDto>? cached) && cached is not null)
            return (cached, includeCount ? total : cached.Count);

        // A missing total (including independent expiry) needs the page from the same
        // snapshot. Reuse a filtered total across offsets only within its library version.
        var resolved = ResolveSubcategory(query);
        var connection = await db.OpenConnectionAsync(ct);
        using var transaction = connection.BeginTransaction(deferred: true);
        var rows = await db.LoadMediaItemsAsync(
            resolved.Type, query.Status, query.IsAnime, query.Search, query.SortBy, query.SortOrder,
            ct, query.Limit, query.Offset, resolved.Include, resolved.Exclude, includeDetailBlobs: false,
            source: query.Source, includeSearchFields: query.IncludeSearchFields, transaction: transaction);
        var readTotal = includeCount && (!hasTotal || version != MediaListCache.Version);
        if (readTotal)
            total = await db.GetMediaTotalCountAsync(
                resolved.Type, query.Status, query.IsAnime, query.Search, ct, resolved.Include, resolved.Exclude,
                source: query.Source, transaction: transaction);
        transaction.Commit();

        var blurredSources = await CoverBlurSettings.ReadAsync(db, ct);
        IReadOnlyList<MediaListDto> items = rows.Select(item =>
            ToListResult(item, blurredSources, query.Search, query.IncludeSearchFields)).ToArray();
        if (cache is not null && version == MediaListCache.Version)
        {
            cache.Set(key, items, TimeSpan.FromMinutes(10));
            if (readTotal) cache.Set(countKey, total, TimeSpan.FromMinutes(10));
        }
        return (items, includeCount ? total : items.Count);
    }

    private async Task<(IReadOnlyList<MediaListDto> Items, int TotalCount)?> LoadGroupedLibraryAsync(
        GetMediaListQuery query, int version, CancellationToken ct)
    {
        var key = (version, query);
        if (cache is not null && cache.TryGetValue(key, out (IReadOnlyList<MediaListDto>, int)? cached))
            return cached;

        var page = await ReadCardPageAsync(query, version, ct);
        if (page is null)
        {
            // No confirmed franchises. Keep the ordinary SQL paging and sorting semantics.
            cache?.Set<(IReadOnlyList<MediaListDto>, int)?>(key, null, TimeSpan.FromMinutes(10));
            return null;
        }

        var blurredSources = await CoverBlurSettings.ReadAsync(db, ct);
        var singles = page.Items.Where(item => item.FranchiseId is null).ToDictionary(item => item.Id);
        var members = page.Items.ToLookup(item => item.FranchiseId);
        var items = new MediaListDto[page.Keys.Count];
        for (var index = 0; index < page.Keys.Count; index++)
        {
            var card = page.Keys[index];
            var id = Guid.Parse(card.Id);
            items[index] = card.IsGroup
                ? ToFranchiseCard(page.Franchises[card.Id], members[id].ToArray(), blurredSources, query.IncludeSearchFields)
                : ToListResult(singles[id], blurredSources, query.Search, query.IncludeSearchFields);
        }

        (IReadOnlyList<MediaListDto>, int) result = (items, page.Total);
        cache?.Set(key, result, TimeSpan.FromMinutes(10));
        return result;
    }

    // Keep only the most recent order for each workload. Filters, offsets and
    // invalidated versions compete for the same two slots, never for DTO storage.
    private static readonly object BrowseOrder = new();
    private static readonly object SearchIndexOrder = new();
    private sealed record CachedOrder(int Version, GetMediaListQuery Query, AppDbContext.CardWindow Window);

    private async Task<AppDbContext.CardPage?> ReadCardPageAsync(
        GetMediaListQuery query, int version, CancellationToken ct)
    {
        var connection = await db.OpenConnectionAsync(ct);
        // Keep key selection, count and member/season hydration on the same WAL snapshot.
        using var transaction = connection.BeginTransaction(deferred: true);
        if (!await AppDbContext.HasConfirmedFranchisesAsync(connection, transaction, ct)) return null;

        var limit = query.Limit is > 0 ? Math.Min(query.Limit.Value, 2000) : 500;
        var offset = Math.Max(0, query.Offset ?? 0);
        // Bound lookahead to 16 pages of IDs. A request crossing an aligned
        // boundary starts its own window so the whole page is always available.
        var slot = cache is null ? null : query switch
        {
            { Limit: 50 } => BrowseOrder,
            { Limit: 500, IncludeSearchFields: true } => SearchIndexOrder,
            _ => null,
        };
        var size = slot is null ? limit : 16 * limit;
        var start = offset / size * size;
        if (offset - start + limit > size) start = offset;
        var key = slot is null ? query : query with { Offset = start, Limit = size };
        if (slot is not null && version == MediaListCache.Version &&
            cache!.TryGetValue(slot, out CachedOrder? entry) && entry is not null &&
            entry.Version == version && entry.Query == key)
        {
            var cached = await AppDbContext.HydrateCardsAsync(connection, transaction, query, entry.Window, offset - start, limit, ct);
            // A write can commit just before its cache invalidation. If a key has ceased to
            // exist, rebuild the window on this read snapshot instead of returning a short page.
            var expected = cached.Keys.Select(card => (Guid.Parse(card.Id), card.IsGroup)).ToHashSet();
            if (expected.SetEquals(cached.Items.Select(item => (item.FranchiseId ?? item.Id, item.FranchiseId.HasValue))))
            {
                transaction.Commit();
                return cached;
            }
        }

        var resolved = ResolveSubcategory(query);
        var order = await AppDbContext.SelectCardKeysAsync(
            connection, transaction, query, size, start, resolved.Type, resolved.Include, resolved.Exclude, ct);
        var page = await AppDbContext.HydrateCardsAsync(connection, transaction, query, order, offset - start, limit, ct);
        transaction.Commit();
        if (slot is not null && version == MediaListCache.Version)
            cache!.Set(slot, new CachedOrder(version, key, order), TimeSpan.FromMinutes(10));
        return page;
    }

    private static MediaListDto ToListResult(MediaItem item, IReadOnlyList<string> blurredSources, string? search, bool includeSearchFields)
    {
        var dto = MediaResponseMapper.ToListDto(item, blurredSources);
        if (includeSearchFields)
        {
            var titles = MediaMetadataApplier.DeserializeAltTitles(item.AltTitles)
                .Concat([item.OriginalTitle, dto.RomajiTitle]).OfType<string>()
                .Where(title => !string.IsNullOrWhiteSpace(title)).Distinct(StringComparer.OrdinalIgnoreCase);
            var links = LinkedSourceCatalog.Parse(item.LinkedSourcesJson);
            var sources = links.Select(link => link?.Source)
                .Concat([item.ExternalSource, item.ImportSource]).OfType<string>()
                .Where(source => !string.IsNullOrWhiteSpace(source)).Select(MediaMerger.NormalizeSourceIdentity).Distinct();
            // Source names alone cannot identify linked results. Keep URLs, field lists
            // and the already projected primary pair out of the search index payload.
            List<SearchLinkDto>? searchLinks = null;
            foreach (var link in links)
            {
                if (link is null || string.IsNullOrWhiteSpace(link.Source) || string.IsNullOrWhiteSpace(link.ExternalId))
                    continue;

                var source = MediaMerger.NormalizeSourceIdentity(link.Source);
                var id = LinkedSourceCatalog.NormalizeExternalId(source, link.ExternalId);
                if (id.Length == 0 || (id == item.ExternalId && source.Equals(item.ExternalSource, StringComparison.OrdinalIgnoreCase)))
                    continue;

                (searchLinks ??= []).Add(new SearchLinkDto(source, id));
            }

            dto = dto with
            {
                SearchTitles = titles.ToArray(),
                SearchSources = sources.ToArray(),
                SearchLinks = searchLinks,
                SearchSynopsis = item.Description
            };
        }
        if (string.IsNullOrWhiteSpace(search) || item.Title.Contains(search, StringComparison.OrdinalIgnoreCase))
            return dto;

        bool Matches(string? value) => value?.Contains(search, StringComparison.OrdinalIgnoreCase) == true;
        var matched = Matches(item.OriginalTitle) ? item.OriginalTitle
            : Matches(dto.RomajiTitle) ? dto.RomajiTitle
            : MediaMetadataApplier.DeserializeAltTitles(item.AltTitles).FirstOrDefault(Matches);
        return matched is null ? dto : dto with { MatchedAlternativeTitle = matched };
    }

    private static MediaListDto ToFranchiseCard(
        Franchise franchise, IReadOnlyList<MediaItem> members, IReadOnlyList<string> blurredSources, bool includeSearchFields)
    {
        var summary = FranchiseAggregation.Summarize(franchise, members, blurredSources);
        var first = members[0];
        var anime = summary.MediaType == "anime";
        return new MediaListDto
        {
            Id = summary.FranchiseId,
            FranchiseId = summary.FranchiseId,
            FranchiseName = summary.Title,
            IsGroup = true,
            MemberCount = summary.MemberCount,
            MemberStatusCounts = members.GroupBy(item => (int)item.Status)
                .ToDictionary(status => status.Key, status => status.Count()),
            Type = anime && members.Any(member => member is TvShow) ? "tvshow" : MediaResponseMapper.GetType(first),
            IsAnime = anime,
            Title = summary.Title,
            SearchSynopsis = includeSearchFields && franchise.Description is { } description
                ? description[..Math.Min(description.Length, 420)] : null,
            Status = summary.CompletionStatus,
            SyncStatus = SyncStatus.Ready,
            CoverUrl = summary.CoverUrl,
            IsCoverBlurred = summary.IsCoverBlurred,
            CoverMediaId = summary.CoverMediaId,
            CoverUrls = summary.CoverUrls,
            Genres = summary.Genres,
            Format = first is Book ? summary.Formats.FirstOrDefault() : null,
            MangaFormat = first is Manga ? summary.Formats.FirstOrDefault() : null,
            Author = summary.Authors.Count > 0 ? string.Join(", ", summary.Authors) : null,
            ReleaseYear = members.Min(member => member.ReleaseYear),
            ReleaseDate = members.Min(member => member.ReleaseDate),
            ReleaseStatus = summary.ReleaseStatus,
            StartedAt = summary.StartedAt,
            FinishedAt = summary.CompletedAt,
            CompletedAt = summary.CompletedAt,
            CompletionSortDate = members.Max(member => member.FinishedAt),
            SteamLastPlayedAt = members.Max(member => (member as VideoGame)?.SteamLastPlayedAt),
            LastActivityAt = summary.SortActivityDate,
            SortActivityDate = summary.SortActivityDate,
            CreatedAt = members.Min(member => member.CreatedAt),
            UpdatedAt = members.Max(member => member.UpdatedAt),
            Score = summary.UserRating is { } score ? (int)Math.Round(score, MidpointRounding.AwayFromZero) : null,
            UserRating = summary.UserRating,
            UserRatingOverride = franchise.UserRatingOverride,
            SumCurrent = summary.SumCurrent,
            SumTotal = summary.SumTotal,
            CurrentPage = first is Book ? members.OfType<Book>().Sum(member => member.CurrentPage) : null,
            TotalPages = first is Book ? summary.TotalPages : null,
            CurrentChapter = first switch
            {
                Book when members.OfType<Book>().Any(member => member.CurrentChapter is not null) =>
                    members.OfType<Book>().Sum(member => member.CurrentChapter),
                Manga => members.OfType<Manga>().Sum(member => member.CurrentChapter),
                _ => null,
            },
            TotalChapters = summary.TotalChapters > 0 ? summary.TotalChapters : null,
            HoursPlayed = first is VideoGame ? members.OfType<VideoGame>().Sum(member => member.HoursPlayed) : null,
            TotalEpisodesCount = members.Any(member => member is TvShow) ? summary.TotalEpisodes : null,
            TotalEpisodesWatched = members.Any(member => member is TvShow)
                ? members.OfType<TvShow>().Sum(member => member.TotalEpisodesWatched)
                : null,
        };
    }

    /// <summary>
    /// Разбирает запрошенную категорию в SQL-фильтры: запрошена вынесенная подкатегория —
    /// запрос идёт по её родительскому типу с match-условием; запрошен родитель — из него
    /// исключаются все активные подкатегории этого типа (взаимное исключение с «Аниме»
    /// не пересекается: у Book/Manga флага аниме нет).
    /// </summary>
    private (string? Type, PromotedSubcategory? Include, IReadOnlyList<PromotedSubcategory>? Exclude)
        ResolveSubcategory(GetMediaListQuery query)
    {
        if (string.IsNullOrWhiteSpace(query.SubId))
        {
            if (string.IsNullOrEmpty(query.Type))
            {
                return (query.Type, null, null);
            }

            var exclude = ActiveForParent(query.Type.Trim());
            return (query.Type, null, exclude.Count > 0 ? exclude : null);
        }

        var sub = FindSubcategory(query.SubId)
            ?? throw new InvalidOperationException($"Unknown navigation subcategory '{query.SubId}'.");
        return (sub.ParentType, sub, null);
    }
}
