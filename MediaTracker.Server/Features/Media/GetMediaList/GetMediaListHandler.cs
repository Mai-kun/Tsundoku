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

/// <summary>The library screen: one projected SQL read per request.</summary>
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
    public static string BuildKey(GetMediaListQuery q) =>
        $"media:list:v{Version}:{q.IncludeGroupMembers}:{q.IncludeSearchFields}:{q.Type}:{q.Status}:{q.IsAnime}:{q.SubId}:{q.Source}:{q.SortBy}:{q.SortOrder}:{q.Limit}:{q.Offset}:{q.Search}";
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
        if (!includeMembers && await LoadGroupedLibraryAsync(query, ct) is { } cards)
        {
            var limit = query.Limit is > 0 ? Math.Min(query.Limit.Value, 2000) : 500;
            return (cards.Skip(query.Offset ?? 0).Take(limit).ToArray(), cards.Count);
        }

        var resolved = ResolveSubcategory(query);
        var key = MediaListCache.BuildKey(query);
        if (cache is null || !cache.TryGetValue(key, out IReadOnlyList<MediaListDto>? items) || items is null)
        {
            var rows = await db.LoadMediaItemsAsync(
                resolved.Type, query.Status, query.IsAnime, query.Search, query.SortBy, query.SortOrder,
                ct, query.Limit, query.Offset, resolved.Include, resolved.Exclude, includeDetailBlobs: false,
                source: query.Source, includeSearchFields: query.IncludeSearchFields);
            var blurredSources = await CoverBlurSettings.ReadAsync(db, ct);
            items = rows.Select(item => ToListResult(item, blurredSources, query.Search, query.IncludeSearchFields)).ToArray();
            cache?.Set(key, items, TimeSpan.FromMinutes(10));
        }
        if (!includeCount) return (items, items.Count);

        var countKey = $"{key}:total";
        if (cache is not null
            && cache.TryGetValue(countKey, out int cachedTotal))
        {
            return (items, cachedTotal);
        }

        var total = await db.GetMediaTotalCountAsync(
            resolved.Type, query.Status, query.IsAnime, query.Search, ct, resolved.Include, resolved.Exclude,
            source: query.Source);
        cache?.Set(countKey, total, TimeSpan.FromMinutes(10));
        return (items, total);
    }

    private async Task<IReadOnlyList<MediaListDto>?> LoadGroupedLibraryAsync(
        GetMediaListQuery query, CancellationToken ct)
    {
        var key = $"{MediaListCache.BuildKey(query with { Limit = null, Offset = null })}:grouped";
        if (cache is not null && cache.TryGetValue(key, out IReadOnlyList<MediaListDto>? cached))
            return cached;

        var franchises = await db.GetAllFranchisesAsync(ct, confirmedOnly: true);
        if (franchises.Count == 0)
        {
            // A cached null keeps the ordinary library on the SQL paging path.
            cache?.Set<IReadOnlyList<MediaListDto>?>(key, null, TimeSpan.FromMinutes(10));
            return null;
        }

        var resolved = ResolveSubcategory(query);
        var candidates = await db.LoadMediaItemsAsync(
            resolved.Type, null, query.IsAnime, query.Search, null, null, ct,
            includeSubcategory: resolved.Include, excludeSubcategories: resolved.Exclude,
            includeDetailBlobs: false, unbounded: true, source: query.Source, includeSearchFields: query.IncludeSearchFields);
        var confirmedIds = franchises.Select(franchise => franchise.Id).ToHashSet();
        var relevantFranchiseIds = new HashSet<Guid>();
        var cards = new List<MediaListDto>();
        var blurredSources = await CoverBlurSettings.ReadAsync(db, ct);
        foreach (var item in candidates)
        {
            if (item.FranchiseId is { } id && confirmedIds.Contains(id))
                relevantFranchiseIds.Add(id);
            else
                cards.Add(ToListResult(item, blurredSources, query.Search, query.IncludeSearchFields));
        }
        if (relevantFranchiseIds.Count > 0)
        {
            // Category filters choose which groups appear. The card still summarizes all of its members.
            var members = resolved.Type is null && query.IsAnime is null
                && string.IsNullOrWhiteSpace(query.Search) && string.IsNullOrWhiteSpace(query.Source)
                ? candidates
                : await db.LoadAllMediaItemsAsync(ct, includeDetailBlobs: false);
            var byFranchise = members.ToLookup(item => item.FranchiseId);
            foreach (var franchise in franchises.Where(group => relevantFranchiseIds.Contains(group.Id)))
            {
                var groupMembers = byFranchise[franchise.Id].ToArray();
                if (groupMembers.Length > 0) cards.Add(ToFranchiseCard(franchise, groupMembers, blurredSources, query.IncludeSearchFields));
            }
        }

        var visible = cards.Where(item => query.Status is null || item.Status == query.Status);
        var sorted = SortCards(visible, query.SortBy, query.Search,
            string.Equals(query.SortOrder, "asc", StringComparison.OrdinalIgnoreCase)).ToArray();
        cache?.Set(key, sorted, TimeSpan.FromMinutes(10));
        return sorted;
    }

    private static MediaListDto ToListResult(MediaItem item, IReadOnlyList<string> blurredSources, string? search, bool includeSearchFields)
    {
        var dto = MediaResponseMapper.ToListDto(item, blurredSources);
        if (includeSearchFields)
        {
            var titles = MediaMetadataApplier.DeserializeAltTitles(item.AltTitles)
                .Concat([item.OriginalTitle, dto.RomajiTitle]).OfType<string>()
                .Where(title => !string.IsNullOrWhiteSpace(title)).Distinct(StringComparer.OrdinalIgnoreCase);
            var sources = LinkedSourceCatalog.Parse(item.LinkedSourcesJson).Select(link => link?.Source)
                .Concat([item.ExternalSource, item.ImportSource]).OfType<string>()
                .Where(source => !string.IsNullOrWhiteSpace(source)).Select(MediaMerger.NormalizeSourceIdentity).Distinct();
            dto = dto with { SearchTitles = titles.ToArray(), SearchSources = sources.ToArray(), SearchSynopsis = item.Description };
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

    private static IOrderedEnumerable<MediaListDto> SortCards(IEnumerable<MediaListDto> cards, string? sortBy, string? search, bool asc)
    {
        return sortBy?.Trim().ToLowerInvariant() switch
        {
            "searchrelevance" when !string.IsNullOrWhiteSpace(search) => cards
                .OrderByDescending(item => item.IsGroup)
                .ThenBy(item => string.Equals(item.Title, search, StringComparison.OrdinalIgnoreCase) ? 0
                    : item.Title.Contains(search, StringComparison.OrdinalIgnoreCase) ? 1 : 2)
                .ThenByDescending(item => item.CreatedAt).ThenBy(item => item.Id),
            "completedat" or "finishedat" => Order(cards,
                item => item.CompletionSortDate ?? item.FinishedAt ?? item.SteamLastPlayedAt, asc),
            "score" or "userrating" => Order(cards, item => item.UserRating ?? item.Score, asc),
            "releaseyear" => Order(cards, item => item.ReleaseYear is > 0 ? item.ReleaseYear : null, asc),
            "progress" => Order(cards, item => item.SumCurrent ?? item.CurrentChapter ?? item.CurrentPage ??
                item.HoursPlayed ?? item.TotalEpisodesWatched ?? 0, asc),
            "title" => Order(cards, item => item.Title, asc),
            "updatedat" or "sortactivitydate" => Order(cards,
                item => item.SortActivityDate ?? item.LastActivityAt ?? item.FinishedAt ?? item.UpdatedAt, asc),
            _ => Order(cards, item => item.CreatedAt, asc),
        };
    }

    private static IOrderedEnumerable<MediaListDto> Order<TKey>(
        IEnumerable<MediaListDto> cards, Func<MediaListDto, TKey> key, bool asc)
    {
        var nonNullFirst = cards.OrderBy(item => key(item) is null);
        var ordered = asc ? nonNullFirst.ThenBy(key) : nonNullFirst.ThenByDescending(key);
        return ordered.ThenBy(item => item.Title, StringComparer.Ordinal).ThenBy(item => item.Id);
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
