using System.Text.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.GetMediaStats;

using MediaTracker.Server.Common.Json;

namespace MediaTracker.Server.Features.Lists;

public sealed record SmartListQueryDto
{
    public List<string>? Categories { get; init; }
    public List<MediaStatus>? Statuses { get; init; }
    public int? MinScore { get; init; }
    public int? MaxScore { get; init; }
    public bool? OnlyUnrated { get; init; }
    public double? MinExternalRating { get; init; }
    public List<string>? Genres { get; init; }
    public int? ReleaseYearFrom { get; init; }
    public int? ReleaseYearTo { get; init; }
    public int? MaxDurationMinutes { get; init; }
    public int? MaxEpisodes { get; init; }
    public int? MaxPages { get; init; }
    public int? MaxChapters { get; init; }
    public string? CreatorContains { get; init; }
    /// <summary>"FINISHED" / "RELEASING" / "NOT_YET_RELEASED" (aliases: "ANNOUNCED"); null = any.</summary>
    public string? ReleaseStatus { get; init; }
    public string? SortBy { get; init; }
    public string? SortOrder { get; init; }
    public int? Limit { get; init; }
}

public static class SmartListEvaluator
{
    private static readonly JsonSerializerOptions JsonOpts = new(JsonSerializerDefaults.Web);

    public static SmartListQueryDto? ParseQuery(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return null;
        try { return JsonSerializer.Deserialize(json, AppJsonSerializerContext.Default.SmartListQueryDto); }
        catch { return null; }
    }

    public static IReadOnlyList<MediaItem> Evaluate(
        IEnumerable<MediaItem> allItems,
        SmartListQueryDto query)
    {
        // Single allocation: one list built in one pass, then sorted in place.
        var filtered = new List<MediaItem>(allItems is ICollection<MediaItem> col ? col.Count : 128);

        // Bitmasks turn O(k) category/status list scans per item into single integer bitwise tests.
        bool hasCategoryFilter = query.Categories is { Count: > 0 };
        int categoryMask = hasCategoryFilter ? BuildCategoryMask(query.Categories!) : 0;
        if (hasCategoryFilter && categoryMask == 0)
        {
            return [];
        }

        bool hasStatusFilter = query.Statuses is { Count: > 0 };
        int statusMask = 0;
        if (hasStatusFilter)
        {
            foreach (var s in query.Statuses!) statusMask |= 1 << (int)s;
        }

        // Pre-compute target genres once: each query value goes through the resolver, so the
        // filter matches titles by canonical slug ("comics", "fantasy") and by the typed name
        // ("Комиксы", "Фэнтези") alike — the raw needle stays in the set for legacy rows.
        HashSet<string>? targetGenres = null;
        HashSet<string>.AlternateLookup<ReadOnlySpan<char>> targetGenresSpan = default;
        if (query.Genres is { Count: > 0 } genres)
        {
            targetGenres = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var g in genres)
            {
                var trimmed = g.Trim();
                if (trimmed.Length == 0) continue;
                targetGenres.Add(trimmed);
                foreach (var slug in GenreResolver.ResolveForFilter(trimmed))
                {
                    targetGenres.Add(slug);
                }
            }
            targetGenresSpan = targetGenres.GetAlternateLookup<ReadOnlySpan<char>>();
        }

        // Caches the match verdict per raw item-genre string within this call so repeated
        // genres are resolved once instead of once-per-item; span lookup avoids allocations on hits.
        Dictionary<string, bool>? genreNormCache = null;
        Dictionary<string, bool>.AlternateLookup<ReadOnlySpan<char>> genreCacheSpan = default;

        bool onlyUnrated = query.OnlyUnrated == true;
        int? minScore = query.MinScore;
        int? maxScore = query.MaxScore;
        double? minExt = query.MinExternalRating;
        int? yearFrom = query.ReleaseYearFrom;
        int? yearTo = query.ReleaseYearTo;
        int? maxDur = query.MaxDurationMinutes;
        int? maxEp = query.MaxEpisodes;
        int? maxPg = query.MaxPages;
        int? maxCh = query.MaxChapters;
        string? creatorNeedle = string.IsNullOrWhiteSpace(query.CreatorContains) ? null : query.CreatorContains.Trim();
        string? releaseStatus = NormalizeReleaseStatus(query.ReleaseStatus);

        foreach (var item in allItems)
        {
            // Categories
            if (hasCategoryFilter && (categoryMask & ItemCategoryBit(item)) == 0) continue;

            // Statuses
            if (hasStatusFilter && (statusMask & (1 << (int)item.Status)) == 0) continue;

            // Release status of the work itself (finished / ongoing / announced). Stored values vary
            // by provider — AniList writes FINISHED, offline imports write "Completed" — so both
            // sides go through the alias map without heap allocations per item.
            if (releaseStatus is { } wanted && !ReleaseStatusEquals(item.ReleaseStatus, wanted))
            {
                continue;
            }

            // Score
            if (onlyUnrated)
            {
                if (item.Score is not null and > 0) continue;
            }
            else
            {
                if (minScore is { } min && (item.Score is null || item.Score < min)) continue;
                if (maxScore is { } max && (item.Score is null || item.Score > max)) continue;
            }

            // External rating
            if (minExt is { } minExtVal && (item.ExternalRating is null || item.ExternalRating < minExtVal)) continue;

            // Genres — intersection against the pre-resolved target set using zero-alloc span lookup.
            if (targetGenres is not null)
            {
                var itemGenres = item.Genres;
                if (string.IsNullOrWhiteSpace(itemGenres)) continue;
                bool genreMatch = false;
                var span = itemGenres.AsSpan();
                int start = 0;
                for (int i = 0; i <= span.Length; i++)
                {
                    if (i == span.Length || span[i] is ',' or ';')
                    {
                        var segment = span[start..i].Trim();
                        if (!segment.IsEmpty)
                        {
                            if (genreNormCache is null)
                            {
                                genreNormCache = new(StringComparer.Ordinal);
                                genreCacheSpan = genreNormCache.GetAlternateLookup<ReadOnlySpan<char>>();
                            }

                            if (!genreCacheSpan.TryGetValue(segment, out bool matches))
                            {
                                matches = targetGenresSpan.Contains(segment);
                                if (!matches)
                                {
                                    foreach (var slug in GenreResolver.ResolveForFilter(segment))
                                    {
                                        if (targetGenres.Contains(slug))
                                        {
                                            matches = true;
                                            break;
                                        }
                                    }
                                }
                                genreCacheSpan[segment] = matches;
                            }
                            if (matches)
                            {
                                genreMatch = true;
                                break;
                            }
                        }
                        start = i + 1;
                    }
                }
                if (!genreMatch) continue;
            }

            // Release year
            var itemYear = item.ReleaseYear ?? item.ReleaseDate?.Year;
            if (yearFrom is { } yf && itemYear < yf) continue;
            if (yearTo is { } yt && itemYear > yt) continue;

            // Volume limits
            if (maxDur is { } md)
            {
                bool durOk = item switch
                {
                    Movie m => m.DurationMinutes > 0 && m.DurationMinutes <= md,
                    TvShow t => (t.EpisodeDurationMinutes ?? 24) <= md,
                    _ => true,
                };
                if (!durOk) continue;
            }
            if (maxEp is { } me)
            {
                bool epOk = item switch
                {
                    TvShow t => t.TotalEpisodesCount > 0 && t.TotalEpisodesCount <= me,
                    _ => true,
                };
                if (!epOk) continue;
            }
            if (maxPg is { } mp)
            {
                bool pgOk = item switch
                {
                    Book b => b.TotalPages > 0 && b.TotalPages <= mp,
                    _ => true,
                };
                if (!pgOk) continue;
            }
            if (maxCh is { } mc)
            {
                bool chOk = item switch
                {
                    Manga mg => mg.TotalChapters is > 0 && mg.TotalChapters <= mc,
                    _ => true,
                };
                if (!chOk) continue;
            }

            // Creator
            if (creatorNeedle is not null && !ContainsCreator(item, creatorNeedle)) continue;

            filtered.Add(item);
        }

        // Sort the filtered items in place.
        Sort(filtered, query);

        // Limit
        if (query.Limit is > 0 and var limit && limit < filtered.Count)
        {
            filtered.RemoveRange(limit, filtered.Count - limit);
        }

        return filtered;
    }

    private static string? NormalizeReleaseStatus(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return null;
        var span = raw.AsSpan().Trim();
        if (span.Equals("FINISHED", StringComparison.OrdinalIgnoreCase)
            || span.Equals("COMPLETED", StringComparison.OrdinalIgnoreCase)
            || span.Equals("COMPLETE", StringComparison.OrdinalIgnoreCase))
            return "FINISHED";
        if (span.Equals("RELEASING", StringComparison.OrdinalIgnoreCase)
            || span.Equals("ONGOING", StringComparison.OrdinalIgnoreCase))
            return "RELEASING";
        if (span.Equals("NOT_YET_RELEASED", StringComparison.OrdinalIgnoreCase)
            || span.Equals("ANNOUNCED", StringComparison.OrdinalIgnoreCase)
            || span.Equals("UPCOMING", StringComparison.OrdinalIgnoreCase))
            return "NOT_YET_RELEASED";
        return span.ToString().ToUpperInvariant();
    }

    private static bool ReleaseStatusEquals(string? raw, string wanted)
    {
        if (string.IsNullOrWhiteSpace(raw)) return false;
        var span = raw.AsSpan().Trim();
        return wanted switch
        {
            "FINISHED" => span.Equals("FINISHED", StringComparison.OrdinalIgnoreCase)
                || span.Equals("COMPLETED", StringComparison.OrdinalIgnoreCase)
                || span.Equals("COMPLETE", StringComparison.OrdinalIgnoreCase),
            "RELEASING" => span.Equals("RELEASING", StringComparison.OrdinalIgnoreCase)
                || span.Equals("ONGOING", StringComparison.OrdinalIgnoreCase),
            "NOT_YET_RELEASED" => span.Equals("NOT_YET_RELEASED", StringComparison.OrdinalIgnoreCase)
                || span.Equals("ANNOUNCED", StringComparison.OrdinalIgnoreCase)
                || span.Equals("UPCOMING", StringComparison.OrdinalIgnoreCase),
            _ => span.Equals(wanted, StringComparison.OrdinalIgnoreCase),
        };
    }

    internal static void Sort(List<MediaItem> filtered, SmartListQueryDto query)
    {
        // Null-safe comparison: nulls sort as 0, matching the original OrderBy(... ?? 0) semantics.
        int dir = string.Equals(query.SortOrder, "asc", StringComparison.OrdinalIgnoreCase) ? 1 : -1;
        int cmp(MediaItem x, MediaItem y) => query.SortBy switch
        {
            "score" => dir * (x.Score ?? 0).CompareTo(y.Score ?? 0),
            "externalRating" => dir * (x.ExternalRating ?? 0).CompareTo(y.ExternalRating ?? 0),
            "releaseYear" => dir * (x.ReleaseYear ?? x.ReleaseDate?.Year ?? 0).CompareTo(y.ReleaseYear ?? y.ReleaseDate?.Year ?? 0),
            "createdAt" => dir * x.CreatedAt.CompareTo(y.CreatedAt),
            "title" => dir * string.Compare(x.Title ?? string.Empty, y.Title ?? string.Empty, StringComparison.OrdinalIgnoreCase),
            _ => dir * x.CreatedAt.CompareTo(y.CreatedAt),
        };
        // Keep equal-key results stable across preview batches and saved lists.
        filtered.Sort((x, y) =>
        {
            var primary = cmp(x, y);
            if (primary != 0) return primary;
            var created = y.CreatedAt.CompareTo(x.CreatedAt);
            return created != 0 ? created : x.Id.CompareTo(y.Id);
        });
    }

    internal static bool IsValidPreview(SmartListQueryDto query) =>
        query.Categories?.TrueForAll(category => CategoryBit(category) != 0) != false
        && query.Statuses?.TrueForAll(status => Enum.IsDefined(status)) != false
        && query.Genres?.Exists(string.IsNullOrWhiteSpace) != true
        && query.Limit is not <= 0
        && query.MinScore is not (< 0 or > 10)
        && query.MaxScore is not (< 0 or > 10)
        && !(query.MinScore > query.MaxScore)
        && query.MinExternalRating is not (< 0 or > 10)
        && query.MaxDurationMinutes is not <= 0
        && query.MaxEpisodes is not <= 0
        && query.MaxPages is not <= 0
        && query.MaxChapters is not <= 0
        && query.ReleaseYearFrom is not <= 0 && query.ReleaseYearTo is not <= 0
        && NormalizeReleaseStatus(query.ReleaseStatus) is null or "FINISHED" or "RELEASING" or "NOT_YET_RELEASED"
        && query.SortBy is null or "createdAt" or "score" or "releaseYear" or "title" or "externalRating"
        && query.SortOrder?.ToLowerInvariant() is null or "asc" or "desc"
        && !(query.ReleaseYearFrom > query.ReleaseYearTo);

    private const int CatAnime = 1 << 0;
    private const int CatTvShow = 1 << 1;
    private const int CatMovie = 1 << 2;
    private const int CatGame = 1 << 3;
    private const int CatManga = 1 << 4;
    private const int CatBook = 1 << 5;

    private static int BuildCategoryMask(List<string> cats)
    {
        var mask = 0;
        foreach (var cat in cats) mask |= CategoryBit(cat);
        return mask;
    }

    private static int CategoryBit(string? cat)
    {
        if (cat is null) return 0;
        if (cat.Equals("anime", StringComparison.OrdinalIgnoreCase)) return CatAnime;
        if (cat.Equals("tvshow", StringComparison.OrdinalIgnoreCase)) return CatTvShow;
        if (cat.Equals("movie", StringComparison.OrdinalIgnoreCase)) return CatMovie;
        if (cat.Equals("game", StringComparison.OrdinalIgnoreCase)) return CatGame;
        if (cat.Equals("manga", StringComparison.OrdinalIgnoreCase)) return CatManga;
        if (cat.Equals("book", StringComparison.OrdinalIgnoreCase)) return CatBook;
        return 0;
    }

    private static int ItemCategoryBit(MediaItem item) => item switch
    {
        TvShow show => show.IsAnime ? CatAnime : CatTvShow,
        Movie movie => movie.IsAnime ? CatAnime : CatMovie,
        VideoGame => CatGame,
        Manga => CatManga,
        Book => CatBook,
        _ => 0,
    };

    private static bool ContainsCreator(MediaItem item, string needle)
    {
        return item switch
        {
            Movie m => Contains(m.Studio, needle) || Contains(m.Director, needle),
            TvShow t => Contains(t.Studio, needle),
            VideoGame g => Contains(g.Studio, needle),
            Book b => Contains(b.Author, needle),
            Manga mg => Contains(mg.Author, needle),
            _ => false,
        };

        static bool Contains(string? field, string needle) =>
            field is not null && field.Contains(needle, StringComparison.OrdinalIgnoreCase);
    }

}
