using System.Text;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Media.PendingMatches;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Media.Import;

public static class DuplicateStatusNames
{
    public const string NoMatch = "NoMatch";
    public const string ExactMatch = "ExactMatch";
    public const string ProbableDuplicate = "ProbableDuplicate";
}

public static class DuplicateResolutionActions
{
    public const string Merge = "Merge";
    public const string CreateNew = "CreateNew";
    public const string Skip = "Skip";
    public const string Clarify = "Clarify";
}

public sealed record DuplicateDetectionResult(
    string Status,
    MediaItem? MatchedItem,
    int Confidence,
    string? MatchReason)
{
    public static DuplicateDetectionResult None() =>
        new(DuplicateStatusNames.NoMatch, null, 0, null);
}

/// <summary>
/// Pre-indexed library snapshot for fast multi-level duplicate detection across preview, commit, and enrichment.
/// </summary>
public sealed class LibraryDuplicateIndex
{
    internal sealed record NormalizedTitleEntry(
        string Compact,
        string Words,
        HashSet<string> WordTokens,
        IReadOnlyList<string> SignificantTokens,
        HashSet<string> ProperNounTokens,
        string? LatinTranslit,
        bool IsCjk = false,
        bool IsSubtitle = false,
        string? PhoneticKorean = null);

    internal sealed class IndexedItem
    {
        public required MediaItem Item { get; init; }
        public required string Type { get; init; }
        public required List<NormalizedTitleEntry> Titles { get; init; }
        public required StrictCoverMatcher.TitleStructure TitleStructure { get; init; }
        public bool FromAnixart { get; set; }
        public required HashSet<string> AuthorTokens { get; init; }
        public Dictionary<string, HashSet<string>> SourceIds { get; } = new(StringComparer.OrdinalIgnoreCase);
        public int? PrimaryCount { get; init; }
        public int? SecondaryVolumes { get; init; }
        public int? ReleaseYear { get; init; }
    }

    internal Dictionary<(string Source, string Id), List<IndexedItem>> BySourceId { get; } = new();
    internal Dictionary<string, List<IndexedItem>> ByNormalizedUrl { get; } = new(StringComparer.OrdinalIgnoreCase);
    internal Dictionary<string, List<IndexedItem>> ByType { get; } = new(StringComparer.OrdinalIgnoreCase);
    internal Dictionary<Guid, IndexedItem> ByItemId { get; } = new();

    public void Add(MediaItem item)
    {
        if (ByItemId.ContainsKey(item.Id)) return;

        var type = GetMediaType(item);
        var titles = LibraryDuplicateDetector.CollectItemTitles(item);
        var indexed = new IndexedItem
        {
            Item = item,
            Type = type,
            Titles = LibraryDuplicateDetector.BuildNormalizedTitles(titles),
            TitleStructure = StrictCoverMatcher.GetTitleStructure(titles),
            FromAnixart = LibraryDuplicateDetector.NormalizeSource(item.ImportSource) == "anixart",
            AuthorTokens = LibraryDuplicateDetector.TokenizeAuthor(LibraryDuplicateDetector.GetItemAuthor(item)),
            PrimaryCount = LibraryDuplicateDetector.GetItemPrimaryCount(item),
            SecondaryVolumes = LibraryDuplicateDetector.GetItemSecondaryVolumes(item),
            ReleaseYear = item switch
            {
                Manga m => m.ReleaseYear,
                Book b => b.ReleaseYear,
                Movie mv => mv.ReleaseYear,
                TvShow tv => tv.ReleaseYear,
                VideoGame vg => vg.ReleaseYear,
                _ => item.ReleaseYear,
            },
        };

        ByItemId[item.Id] = indexed;

        if (!ByType.TryGetValue(type, out var typeList))
        {
            typeList = [];
            ByType[type] = typeList;
        }
        typeList.Add(indexed);

        RegisterSources(indexed);
    }

    internal void RefreshSources(MediaItem item)
    {
        if (ByItemId.TryGetValue(item.Id, out var indexed)) RegisterSources(indexed);
    }

    // The enrichment worker checks exact provider ownership only. Keep the
    // original snapshot order and complete conflict metadata, without building
    // phonetic, author and title indexes the worker never queries.
    internal static LibraryDuplicateIndex ForSourceCollisions(IEnumerable<MediaItem> items, CancellationToken ct)
    {
        var index = new LibraryDuplicateIndex();
        foreach (var item in items)
        {
            ct.ThrowIfCancellationRequested();
            var indexed = new IndexedItem
            {
                Item = item,
                Type = GetMediaType(item),
                Titles = [],
                AuthorTokens = [],
                TitleStructure = default,
            };
            if (index.ByItemId.TryAdd(item.Id, indexed)) index.RegisterSources(indexed);
        }
        return index;
    }

    private void RegisterSources(IndexedItem indexed)
    {
        RegisterSourceAndId(indexed, indexed.Item.ExternalSource, indexed.Item.ExternalId, null);
        foreach (var linked in LinkedSourceCatalog.GetFor(indexed.Item))
        {
            RegisterSourceAndId(indexed, linked.Source, linked.ExternalId, linked.Url);
        }
    }

    internal void RegisterProviderMatches(MediaItem item, IReadOnlyList<ExternalMediaDto> matches)
    {
        Add(item);
        foreach (var match in matches)
        {
            RegisterSourceAndId(ByItemId[item.Id], match.ExternalSource, match.ExternalId, match.ExternalUrl);
        }
    }

    private void RegisterSourceAndId(IndexedItem indexed, string? rawSource, string? rawId, string? rawUrl)
    {
        var normSource = LibraryDuplicateDetector.NormalizeSource(rawSource);
        if (normSource == "anixart") indexed.FromAnixart = true;
        if (!string.IsNullOrWhiteSpace(normSource) &&
            !LibraryDuplicateDetector.IsNonCanonicalSource(normSource) &&
            !string.IsNullOrWhiteSpace(rawId))
        {
            if (!indexed.SourceIds.TryGetValue(normSource, out var idSet))
            {
                idSet = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                indexed.SourceIds[normSource] = idSet;
            }

            foreach (var variant in LibraryDuplicateDetector.ExtractIdVariants(normSource, rawId))
            {
                idSet.Add(variant);
                var key = (normSource, variant);
                if (!BySourceId.TryGetValue(key, out var list))
                {
                    list = [];
                    BySourceId[key] = list;
                }
                if (!list.Contains(indexed))
                {
                    list.Add(indexed);
                }
            }
        }

        foreach (var candidateUrl in new[] { rawUrl, LibraryDuplicateDetector.LooksLikeUrl(rawId) ? rawId : null })
        {
            var normUrl = LibraryDuplicateDetector.NormalizeExternalUrl(candidateUrl);
            if (normUrl is null) continue;
            if (!ByNormalizedUrl.TryGetValue(normUrl, out var urlList))
            {
                urlList = [];
                ByNormalizedUrl[normUrl] = urlList;
            }
            if (!urlList.Contains(indexed))
            {
                urlList.Add(indexed);
            }
        }
    }

    public static string GetMediaType(MediaItem item) => item switch
    {
        Book => "book",
        Manga => "manga",
        VideoGame => "game",
        Movie movie when movie.IsAnime => "anime",
        TvShow show when show.IsAnime => "anime",
        Movie => "movie",
        TvShow => "tvshow",
        _ => string.Empty,
    };
}

/// <summary>
/// Multi-level duplicate detector for media imports and post-enrichment collision checks:
/// Level 1: Exact match by primary source, <c>LinkedSourcesJson</c>, SocialLib slug/id, normalized URL, or AniList <c>idMal</c>.
/// Level 2: Multi-factor metadata scoring across all titles, CJK native titles, subtitles, Korean romanization,
/// author tokens, chapter/episode counts, and release year.
/// </summary>
public static class LibraryDuplicateDetector
{
    private const int ProbableDuplicateThreshold = 60;

    private static readonly HashSet<string> AuthorStopWords = new(StringComparer.OrdinalIgnoreCase)
    {
        "de", "van", "von", "der", "del", "la", "le", "де", "и", "and", "story", "art", "by", "original"
    };

    private static readonly HashSet<string> TitleStopWords = new(StringComparer.Ordinal)
    {
        // Russian stop words (ё normalized to е)
        "я", "не", "в", "во", "на", "и", "с", "со", "по", "из", "у", "о", "об", "к", "ко",
        "до", "за", "для", "как", "мой", "моя", "мое", "мои", "мою", "моего", "моей",
        "это", "этот", "эта", "эти", "этого", "этой", "этих", "этим", "этом", "этому", "эту",
        "ох", "ах", "же", "ли", "бы", "то", "что", "кто", "где", "когда",
        "стать", "стала", "стал", "стало", "стали", "быть", "была", "был", "было", "были",
        "от", "при", "про", "под", "над", "без", "через", "после", "перед", "между", "около",
        "он", "она", "оно", "они", "ты", "вы", "мы", "меня", "мне", "его", "ее", "их",
        "наш", "наша", "наше", "наши", "ваш", "ваша", "ваше", "ваши", "себя", "себе",
        "или", "но", "да", "нет", "вот", "уже", "еще", "все", "тут", "там", "только", "лишь",
        "даже", "если", "чтобы", "чтоб", "ведь", "хотя", "ну", "увы",
        // English stop words
        "the", "a", "an", "of", "in", "on", "at", "to", "for", "with", "by", "from",
        "my", "mine", "isnt", "isn", "is", "are", "was", "were", "be", "been", "being",
        "i", "me", "you", "your", "he", "she", "it", "its", "this", "that", "these", "those",
        "and", "or", "but", "not", "no", "nor", "so", "as", "into", "onto", "upon",
        "t", "s", "m", "re", "ve", "ll", "d", "oh", "ah", "am", "im", "do", "does", "did",
        "have", "has", "had", "can", "will", "just", "dont", "don", "didnt", "didn", "doesnt", "doesn",
    };

    private static readonly string[] RussianSuffixes =
    [
        "ого", "его", "ому", "ему", "ыми", "ими", "ами", "ями",
        "ов", "ев", "ей", "ой", "ую", "юю", "ий", "ый", "ая", "яя", "ое", "ее", "ие", "ые",
        "ам", "ям", "ах", "ях", "ом", "ем",
        "а", "я", "о", "е", "у", "ю", "и", "ы", "ь", "й"
    ];

    private static readonly char[] SubtitleSeparators = [':', '—', '–', '/'];

    public static DuplicateConflictDto CreateDuplicateConflict(
        MediaItem existing,
        ParsedMediaItemDto incoming,
        int confidence,
        string? reason) =>
        new(
            ConflictType: "ProbableImportDuplicate",
            ExistingMediaId: existing.Id,
            ExistingTitle: existing.Title,
            IncomingSource: incoming.ExternalSource ?? incoming.SourceProvider,
            IncomingExternalId: incoming.ExternalId,
            IncomingTitle: incoming.Title,
            MatchPercentage: confidence,
            MatchReason: reason,
            ExistingOriginalTitle: existing.OriginalTitle,
            ExistingCoverUrl: existing.CoverUrl,
            ExistingAuthor: GetItemAuthor(existing),
            ExistingReleaseYear: existing.ReleaseYear,
            ExistingTotalCount: GetItemPrimaryCount(existing),
            ExistingScore: existing.Score,
            IncomingOriginalTitle: incoming.OriginalTitle ?? incoming.RomajiTitle,
            IncomingCoverUrl: incoming.CoverUrl,
            IncomingAuthor: incoming.Author ?? incoming.Director ?? incoming.Studio,
            IncomingReleaseYear: incoming.ReleaseYear,
            IncomingTotalCount: incoming.TotalCount);

    public static DuplicateConflictDto CreateDuplicateConflict(
        MediaItem existing,
        MediaItem incoming,
        int confidence,
        string? reason) =>
        new(
            ConflictType: "EnrichmentSourceCollision",
            ExistingMediaId: existing.Id,
            ExistingTitle: existing.Title,
            IncomingSource: incoming.ExternalSource ?? incoming.ImportSource,
            IncomingExternalId: incoming.ExternalId,
            IncomingTitle: incoming.Title,
            MatchPercentage: confidence,
            MatchReason: reason,
            ExistingOriginalTitle: existing.OriginalTitle,
            ExistingCoverUrl: existing.CoverUrl,
            ExistingAuthor: GetItemAuthor(existing),
            ExistingReleaseYear: existing.ReleaseYear,
            ExistingTotalCount: GetItemPrimaryCount(existing),
            ExistingScore: existing.Score,
            IncomingOriginalTitle: incoming.OriginalTitle,
            IncomingCoverUrl: incoming.CoverUrl,
            IncomingAuthor: GetItemAuthor(incoming),
            IncomingReleaseYear: incoming.ReleaseYear,
            IncomingTotalCount: GetItemPrimaryCount(incoming));

    // Lifetime is one preview or one reconciliation attempt. A version retry
    // must read a new snapshot, including explicit targets and pre-skipped rows.
    internal static Task<List<MediaItem>> LoadCandidatesAsync(
        AppDbContext db, IEnumerable<ParsedMediaItemDto> incoming, bool forUpdate, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        var categories = new HashSet<string>(StringComparer.Ordinal);
        var targets = new HashSet<Guid>();
        foreach (var candidate in incoming)
        {
            ct.ThrowIfCancellationRequested();
            if (forUpdate && candidate.MatchedLibraryItemId is { } id) targets.Add(id);
            if (candidate.Type?.ToLowerInvariant() is not { } type) continue;
            categories.Add(type);
            if (type is not ("book" or "manga")) continue;
            // AniList/MAL/Shikimori share the book and manga identity space.
            // A MAL cross-reference can also occur on another provider's row.
            var other = type == "book" ? "manga" : "book";
            if (!string.IsNullOrWhiteSpace(candidate.MalId) || IsTypeCompatibleForSource(type, other, GetCandidateSource(candidate)))
                categories.Add(other);
        }
        if (categories.Count == 0 && targets.Count == 0) return Task.FromResult<List<MediaItem>>([]);
        return db.LoadMatchingMediaAsync(ct, [.. categories], [.. targets], forUpdate);
    }

    public static LibraryDuplicateIndex BuildIndex(IEnumerable<MediaItem> items, CancellationToken ct = default)
    {
        var index = new LibraryDuplicateIndex();
        foreach (var item in items)
        {
            ct.ThrowIfCancellationRequested();
            index.Add(item);
        }
        return index;
    }

    public static DuplicateDetectionResult FindMatch(ParsedMediaItemDto candidate, LibraryDuplicateIndex index)
    {
        // Level 1: 100% Guaranteed External Source / LinkedSource / Cross-ID / URL match
        var level1 = FindLevel1Match(candidate, index);
        if (level1 is not null)
        {
            return level1;
        }

        // Level 2: Multi-Factor Metadata Match
        return FindLevel2Match(candidate, index);
    }

    internal static DuplicateDetectionResult? FindExactBatchMatch(ParsedMediaItemDto candidate, LibraryDuplicateIndex batch)
    {
        var sourceMatch = FindLevel1Match(candidate, batch);
        if (sourceMatch is not null) return sourceMatch;
        if (!batch.ByType.TryGetValue(candidate.Type, out var sameTypeItems)) return null;

        var candidateSource = GetCandidateSource(candidate);
        var candidateIds = GetCandidateIds(candidate, candidateSource);
        var structure = StrictCoverMatcher.GetTitleStructure(CollectCandidateTitles(candidate));
        foreach (var existing in sameTypeItems)
        {
            if (MatchesExactTitle(candidate, structure, existing) &&
                !HasSameSourceIdConflict(candidateSource, candidateIds, existing))
            {
                return ExactTitleMatch(existing);
            }
        }
        return null;
    }

    /// <summary>
    /// Post-enrichment collision check: verifies whether any source attached to <paramref name="enrichedItem"/>
    /// (primary or in <c>LinkedSourcesJson</c>) already belongs to a different library card.
    /// </summary>
    public static DuplicateDetectionResult? FindLinkedSourceCollision(MediaItem enrichedItem, LibraryDuplicateIndex index)
    {
        var sources = new List<(string? Source, string? ExternalId, string? Url)>
        {
            (enrichedItem.ExternalSource, enrichedItem.ExternalId, null)
        };
        foreach (var linked in LinkedSourceCatalog.GetFor(enrichedItem))
        {
            sources.Add((linked.Source, linked.ExternalId, linked.Url));
        }

        return FindLinkedSourceCollision(enrichedItem, index, sources);
    }

    internal static DuplicateDetectionResult? FindProviderMatchCollision(
        MediaItem item, LibraryDuplicateIndex index, IReadOnlyList<ExternalMediaDto> matches) =>
        FindLinkedSourceCollision(item, index,
            matches.Select(match => (match.ExternalSource, (string?)match.ExternalId, match.ExternalUrl)));

    private static DuplicateDetectionResult? FindLinkedSourceCollision(
        MediaItem enrichedItem, LibraryDuplicateIndex index,
        IEnumerable<(string? Source, string? ExternalId, string? Url)> sources)
    {
        var itemType = LibraryDuplicateIndex.GetMediaType(enrichedItem);
        foreach (var (rawSource, rawId, rawUrl) in sources)
        {
            var normSource = NormalizeSource(rawSource);
            if (!string.IsNullOrWhiteSpace(normSource) &&
                !normSource.StartsWith("offline", StringComparison.OrdinalIgnoreCase) &&
                !string.IsNullOrWhiteSpace(rawId))
            {
                foreach (var idVariant in ExtractIdVariants(normSource, rawId))
                {
                    if (TryFindCompatibleByKey(index, normSource, idVariant, itemType, enrichedItem.Id, out var hit))
                    {
                        return new DuplicateDetectionResult(
                            DuplicateStatusNames.ExactMatch,
                            hit.Item,
                            100,
                            $"linked_source:{normSource}:{idVariant}");
                    }

                    if (normSource == "mal" &&
                        TryFindCompatibleByKey(index, "shikimori", idVariant, itemType, enrichedItem.Id, out var shikiHit))
                    {
                        return new DuplicateDetectionResult(
                            DuplicateStatusNames.ExactMatch,
                            shikiHit.Item,
                            100,
                            $"linked_cross:mal->shikimori:{idVariant}");
                    }

                    if (normSource == "shikimori" &&
                        TryFindCompatibleByKey(index, "mal", idVariant, itemType, enrichedItem.Id, out var malHit))
                    {
                        return new DuplicateDetectionResult(
                            DuplicateStatusNames.ExactMatch,
                            malHit.Item,
                            100,
                            $"linked_cross:shikimori->mal:{idVariant}");
                    }
                }
            }

            var normUrl = NormalizeExternalUrl(rawUrl ?? (LooksLikeUrl(rawId) ? rawId : null));
            if (normUrl is not null && index.ByNormalizedUrl.TryGetValue(normUrl, out var urlHits))
            {
                var hit = urlHits.FirstOrDefault(h =>
                    h.Item.Id != enrichedItem.Id &&
                    IsTypeCompatibleForSource(itemType, h.Type, normSource));
                if (hit is not null)
                {
                    return new DuplicateDetectionResult(
                        DuplicateStatusNames.ExactMatch,
                        hit.Item,
                        100,
                        $"linked_url:{normUrl}");
                }
            }
        }

        return null;
    }

    private static DuplicateDetectionResult? FindLevel1Match(ParsedMediaItemDto candidate, LibraryDuplicateIndex index)
    {
        var candidateSource = GetCandidateSource(candidate);

        // 1 & 2. Primary source / LinkedSourcesJson match
        if (!string.IsNullOrWhiteSpace(candidateSource) && !string.IsNullOrWhiteSpace(candidate.ExternalId))
        {
            foreach (var idVariant in ExtractIdVariants(candidateSource, candidate.ExternalId))
            {
                if (TryFindCompatibleByKey(index, candidateSource, idVariant, candidate.Type, null, out var hit))
                {
                    return new DuplicateDetectionResult(
                        DuplicateStatusNames.ExactMatch,
                        hit.Item,
                        100,
                        $"source:{candidateSource}:{idVariant}");
                }

                // Shikimori and MAL share anime/manga ID space
                if (candidateSource == "mal" &&
                    TryFindCompatibleByKey(index, "shikimori", idVariant, candidate.Type, null, out var shikiHit))
                {
                    return new DuplicateDetectionResult(
                        DuplicateStatusNames.ExactMatch,
                        shikiHit.Item,
                        100,
                        $"cross_id:mal->shikimori:{idVariant}");
                }

                if (candidateSource == "shikimori" &&
                    TryFindCompatibleByKey(index, "mal", idVariant, candidate.Type, null, out var malHit))
                {
                    return new DuplicateDetectionResult(
                        DuplicateStatusNames.ExactMatch,
                        malHit.Item,
                        100,
                        $"cross_id:shikimori->mal:{idVariant}");
                }
            }
        }

        // 3. AniList idMal cross-ID check against shikimori or mal
        if (!string.IsNullOrWhiteSpace(candidate.MalId))
        {
            var malVariants = ExtractIdVariants("mal", candidate.MalId);
            foreach (var malVariant in malVariants)
            {
                if (TryFindCompatibleByKey(index, "mal", malVariant, candidate.Type, null, out var malHit))
                {
                    return new DuplicateDetectionResult(
                        DuplicateStatusNames.ExactMatch,
                        malHit.Item,
                        100,
                        $"idMal:mal:{malVariant}");
                }

                if (TryFindCompatibleByKey(index, "shikimori", malVariant, candidate.Type, null, out var shikiHit))
                {
                    return new DuplicateDetectionResult(
                        DuplicateStatusNames.ExactMatch,
                        shikiHit.Item,
                        100,
                        $"idMal:shikimori:{malVariant}");
                }
            }
        }

        // 4. Normalized ExternalUrl match
        foreach (var rawUrl in new[] { candidate.ExternalUrl, LooksLikeUrl(candidate.ExternalId) ? candidate.ExternalId : null })
        {
            var normUrl = NormalizeExternalUrl(rawUrl);
            if (normUrl is null) continue;
            if (index.ByNormalizedUrl.TryGetValue(normUrl, out var urlHits))
            {
                var compatible = urlHits.FirstOrDefault(h =>
                    IsTypeCompatibleForSource(candidate.Type, h.Type, candidateSource));
                if (compatible is not null)
                {
                    return new DuplicateDetectionResult(
                        DuplicateStatusNames.ExactMatch,
                        compatible.Item,
                        100,
                        $"url:{normUrl}");
                }
            }
        }

        return null;
    }

    private static bool TryFindCompatibleByKey(
        LibraryDuplicateIndex index,
        string source,
        string idVariant,
        string candidateType,
        Guid? excludeItemId,
        out LibraryDuplicateIndex.IndexedItem hit)
    {
        if (index.BySourceId.TryGetValue((source, idVariant), out var list))
        {
            var match = list.FirstOrDefault(item =>
                (excludeItemId is null || item.Item.Id != excludeItemId.Value) &&
                IsTypeCompatibleForSource(candidateType, item.Type, source));
            if (match is not null)
            {
                hit = match;
                return true;
            }
        }

        hit = null!;
        return false;
    }

    private static bool IsTypeCompatibleForSource(string candidateType, string existingType, string? normalizedSource)
    {
        if (string.Equals(candidateType, existingType, StringComparison.OrdinalIgnoreCase))
            return true;

        // AniList / MAL / Shikimori share ID namespace between manga and light novels (book).
        if (normalizedSource is "anilist" or "mal" or "shikimori")
        {
            return (candidateType.Equals("manga", StringComparison.OrdinalIgnoreCase) && existingType.Equals("book", StringComparison.OrdinalIgnoreCase))
                || (candidateType.Equals("book", StringComparison.OrdinalIgnoreCase) && existingType.Equals("manga", StringComparison.OrdinalIgnoreCase));
        }

        return false;
    }

    private static DuplicateDetectionResult FindLevel2Match(ParsedMediaItemDto candidate, LibraryDuplicateIndex index)
    {
        if (!index.ByType.TryGetValue(candidate.Type, out var sameTypeItems) || sameTypeItems.Count == 0)
        {
            return DuplicateDetectionResult.None();
        }

        var rawTitles = CollectCandidateTitles(candidate);
        var candTitles = BuildNormalizedTitles(rawTitles);
        if (candTitles.Count == 0)
        {
            return DuplicateDetectionResult.None();
        }

        var candidateSource = GetCandidateSource(candidate);
        var candidateIdVariants = GetCandidateIds(candidate, candidateSource);
        var fromAnixart = candidateSource == "anixart" || NormalizeSource(candidate.SourceProvider) == "anixart";
        var structure = StrictCoverMatcher.GetTitleStructure(rawTitles);

        var candAuthorTokens = TokenizeAuthor(candidate.Author ?? candidate.Director ?? candidate.Studio);

        DuplicateDetectionResult? bestProbable = null;
        DuplicateDetectionResult? bestExact = null;

        foreach (var existing in sameTypeItems)
        {
            if (!structure.IsCompatibleWith(existing.TitleStructure) ||
                HasSameSourceIdConflict(candidateSource, candidateIdVariants, existing))
            {
                continue;
            }

            if (fromAnixart && existing.FromAnixart)
            {
                // Without a shared ID, Anixart entries can only match by their exact release title.
                if (MatchesExactTitle(candidate, structure, existing)) return ExactTitleMatch(existing);
                continue;
            }

            var evaluated = ScorePair(candidate, candTitles, candAuthorTokens, existing);
            if (evaluated.Status == DuplicateStatusNames.ExactMatch)
            {
                if (bestExact is null || evaluated.Confidence > bestExact.Confidence)
                {
                    bestExact = evaluated;
                }
            }
            else if (evaluated.Status == DuplicateStatusNames.ProbableDuplicate)
            {
                if (bestProbable is null || evaluated.Confidence > bestProbable.Confidence)
                {
                    bestProbable = evaluated;
                }
            }
        }

        return bestExact ?? bestProbable ?? DuplicateDetectionResult.None();
    }

    private static string GetCandidateSource(ParsedMediaItemDto candidate) =>
        NormalizeSource(string.IsNullOrWhiteSpace(candidate.ExternalSource) ? candidate.SourceProvider : candidate.ExternalSource);

    private static IReadOnlyList<string> GetCandidateIds(ParsedMediaItemDto candidate, string source) =>
        source.Length > 0 && !IsNonCanonicalSource(source) && !string.IsNullOrWhiteSpace(candidate.ExternalId)
            ? ExtractIdVariants(source, candidate.ExternalId)
            : [];

    private static bool MatchesExactTitle(ParsedMediaItemDto candidate, StrictCoverMatcher.TitleStructure structure,
        LibraryDuplicateIndex.IndexedItem existing) =>
        string.Equals(candidate.Title.Trim(), existing.Item.Title.Trim(), StringComparison.OrdinalIgnoreCase) &&
        structure.IsCompatibleWith(existing.TitleStructure) &&
        (candidate.ReleaseYear is not > 0 || existing.ReleaseYear is not > 0 || candidate.ReleaseYear == existing.ReleaseYear);

    private static DuplicateDetectionResult ExactTitleMatch(LibraryDuplicateIndex.IndexedItem existing) =>
        new(DuplicateStatusNames.ExactMatch, existing.Item, 100, "exact_title");

    internal static bool IsNonCanonicalSource(string normalizedSource) =>
        normalizedSource.StartsWith("offline", StringComparison.OrdinalIgnoreCase)
        || normalizedSource is "custom" or "customcsv";

    private static bool HasSameSourceIdConflict(
        string candidateSource,
        IReadOnlyList<string> candidateIdVariants,
        LibraryDuplicateIndex.IndexedItem existing)
    {
        if (string.IsNullOrWhiteSpace(candidateSource) ||
            IsNonCanonicalSource(candidateSource) ||
            candidateIdVariants.Count == 0)
        {
            return false;
        }

        if (!existing.SourceIds.TryGetValue(candidateSource, out var existingVariants) || existingVariants.Count == 0)
        {
            return false;
        }

        foreach (var variant in candidateIdVariants)
        {
            if (existingVariants.Contains(variant))
            {
                return false;
            }
        }

        return true;
    }

    private static DuplicateDetectionResult ScorePair(
        ParsedMediaItemDto candidate,
        List<LibraryDuplicateIndex.NormalizedTitleEntry> candTitles,
        HashSet<string> candAuthorTokens,
        LibraryDuplicateIndex.IndexedItem existing)
    {
        bool hasExactTitle = false;
        bool hasExactCjk = false;
        bool hasSubtitleMatch = false;
        bool hasSubtitleCjk = false;
        double bestTitleSim = 0.0;

        foreach (var ct in candTitles)
        {
            foreach (var it in existing.Titles)
            {
                var bothFull = !ct.IsSubtitle && !it.IsSubtitle;
                var exactCompact = ct.Compact == it.Compact && ct.Compact.Length >= 2;
                var exactWords = ct.Words == it.Words && ct.Words.Length >= 2;

                if (exactCompact || exactWords)
                {
                    if (bothFull)
                    {
                        hasExactTitle = true;
                        if (ct.IsCjk && it.IsCjk) hasExactCjk = true;
                        bestTitleSim = 1.0;
                    }
                    else if ((ct.Compact.Length >= 5 && ct.SignificantTokens.Count >= 1)
                             || (ct.IsCjk && it.IsCjk && ct.Compact.Length >= 3))
                    {
                        hasSubtitleMatch = true;
                        if (ct.IsCjk && it.IsCjk) hasSubtitleCjk = true;
                        if (bestTitleSim < 0.92) bestTitleSim = 0.92;
                    }
                    continue;
                }

                if (bothFull)
                {
                    if (IsWordBoundaryPhraseContained(ct, it))
                    {
                        hasSubtitleMatch = true;
                        if (ct.IsCjk && it.IsCjk) hasSubtitleCjk = true;
                        if (bestTitleSim < 0.90) bestTitleSim = 0.90;
                        continue;
                    }

                    var sim = ComputeTitlePairSimilarity(ct, it);
                    if (sim > bestTitleSim) bestTitleSim = sim;
                }
            }
        }

        int score;
        var reasons = new List<string>();
        if (hasExactTitle)
        {
            score = 65;
            reasons.Add("title:exact");
            if (hasExactCjk)
            {
                score += 8;
                reasons.Add("cjk");
            }
        }
        else if (hasSubtitleMatch)
        {
            score = 62;
            reasons.Add("title:subtitle");
            if (hasSubtitleCjk)
            {
                score += 6;
                reasons.Add("cjk");
            }
        }
        else if (bestTitleSim >= 0.85)
        {
            score = Math.Clamp(60 + (int)Math.Round((bestTitleSim - 0.85) * 80.0), 60, 72);
            reasons.Add($"title:fuzzy({bestTitleSim:F2})");
        }
        else if (bestTitleSim >= 0.72)
        {
            score = Math.Clamp(48 + (int)Math.Round((bestTitleSim - 0.72) * 85.0), 48, 59);
            reasons.Add($"title:fuzzy({bestTitleSim:F2})");
        }
        else
        {
            return DuplicateDetectionResult.None();
        }

        var confirmations = 0;
        var hasAuthorContradiction = false;
        var hasYearContradiction = false;
        var hasCountContradiction = false;

        // Author factor
        if (candAuthorTokens.Count > 0 && existing.AuthorTokens.Count > 0)
        {
            if (AuthorsOverlap(candAuthorTokens, existing.AuthorTokens))
            {
                score += 20;
                confirmations++;
                reasons.Add("author");
            }
            else
            {
                score -= 20;
                hasAuthorContradiction = true;
                reasons.Add("author_diff");
            }
        }

        // Release year factor
        if (candidate.ReleaseYear is > 0 && existing.ReleaseYear is > 0)
        {
            var yearDiff = Math.Abs(candidate.ReleaseYear.Value - existing.ReleaseYear.Value);
            if (yearDiff == 0)
            {
                score += 15;
                confirmations++;
                reasons.Add("year");
            }
            else if (yearDiff == 1)
            {
                score += 12;
                confirmations++;
                reasons.Add("year(~1)");
            }
            else if (yearDiff > 3)
            {
                score -= 25;
                hasYearContradiction = true;
                reasons.Add("year_diff");
            }
        }

        // Chapter / Episode / Volume count factor
        var candCount = candidate.TotalCount;
        var itemCount = existing.PrimaryCount;
        if (candCount is > 0 && itemCount is > 0)
        {
            var diff = Math.Abs(candCount.Value - itemCount.Value);
            var ratio = Math.Min(candCount.Value, itemCount.Value) / (double)Math.Max(candCount.Value, itemCount.Value);
            if (diff <= 2 || ratio >= 0.95)
            {
                score += 15;
                confirmations++;
                reasons.Add("count");
            }
            else if (ratio >= 0.80)
            {
                score += 5;
                reasons.Add("count(~)");
            }
            else if (ratio < 0.6 && diff > 5)
            {
                score -= 15;
                hasCountContradiction = true;
                reasons.Add("count_diff");
            }
        }
        else if (candidate.TotalVolumes is > 0 && existing.SecondaryVolumes is > 0)
        {
            var volDiff = Math.Abs(candidate.TotalVolumes.Value - existing.SecondaryVolumes.Value);
            if (volDiff <= 1)
            {
                score += 12;
                confirmations++;
                reasons.Add("volumes");
            }
        }

        var clamped = Math.Clamp(score, 0, 100);

        if (hasExactTitle && confirmations >= 2 && !hasAuthorContradiction && !hasYearContradiction && !hasCountContradiction)
        {
            return new DuplicateDetectionResult(
                DuplicateStatusNames.ExactMatch,
                existing.Item,
                Math.Max(clamped, 90),
                string.Join("+", reasons));
        }

        // Avoid noisy false positives on weak fuzzy-only titles that also contradict author/year.
        if (!hasExactTitle && !hasSubtitleMatch && bestTitleSim < 0.78 && (hasAuthorContradiction || hasYearContradiction))
        {
            return DuplicateDetectionResult.None();
        }

        // Exact native CJK title + at least one corroborating metadata factor (without year contradiction)
        // stays in ProbableDuplicate even if Cyrillic/English author names or partial chapter scrapes differ.
        if (hasExactCjk && confirmations >= 1 && !hasYearContradiction && clamped < ProbableDuplicateThreshold)
        {
            clamped = ProbableDuplicateThreshold;
        }

        if (clamped >= ProbableDuplicateThreshold)
        {
            return new DuplicateDetectionResult(
                DuplicateStatusNames.ProbableDuplicate,
                existing.Item,
                Math.Min(clamped, 95),
                string.Join("+", reasons));
        }

        return DuplicateDetectionResult.None();
    }

    private static bool AuthorsOverlap(HashSet<string> a, HashSet<string> b)
    {
        var intersection = 0;
        foreach (var token in a)
        {
            if (b.Contains(token))
            {
                if (token.Length >= 4) return true;
                intersection++;
            }
        }

        if (intersection > 0 && (double)intersection / Math.Min(a.Count, b.Count) >= 0.5)
        {
            return true;
        }

        // Handle concatenated / reordered CJK romanized names like "Beili Liu" vs "liubeili"
        foreach (var ta in a)
        {
            if (ta.Length < 4) continue;
            foreach (var tb in b)
            {
                if (tb.Length < 4) continue;
                if (ta.Contains(tb, StringComparison.Ordinal) || tb.Contains(ta, StringComparison.Ordinal))
                {
                    return true;
                }
            }
        }

        return false;
    }

    internal static string NormalizeSource(string? source)
    {
        if (string.IsNullOrWhiteSpace(source)) return string.Empty;
        var trimmed = source.Trim().ToLowerInvariant();
        if (trimmed is "mangalib" or "sociallib" or "animelib" or "ranobelib" or "slashlib" or "hentailib")
            return "sociallib";
        if (trimmed is "mal" or "myanimelist")
            return "mal";
        if (trimmed is "anilist")
            return "anilist";
        if (trimmed is "shikimori")
            return "shikimori";
        if (trimmed is "steam")
            return "steam";
        if (trimmed is "anixart")
            return "anixart";
        if (trimmed is "letterboxd")
            return "letterboxd";
        if (trimmed is "goodreads")
            return "goodreads";

        var merged = MediaMerger.NormalizeSourceKey(trimmed);
        return merged is "myanimelist" ? "mal" : merged;
    }

    internal static IReadOnlyList<string> ExtractIdVariants(string normalizedSource, string rawId)
    {
        var id = rawId.Trim().ToLowerInvariant();
        if (string.IsNullOrWhiteSpace(id)) return [];

        var variants = new List<string>();
        if (normalizedSource == "sociallib")
        {
            foreach (var prefix in (string[])["ru/anime/", "ru/manga/", "ru/book/", "anime/", "manga/", "book/"])
            {
                if (id.StartsWith(prefix, StringComparison.Ordinal))
                {
                    id = id[prefix.Length..];
                }
            }
            variants.Add(id);

            var dashIdx = id.IndexOf("--", StringComparison.Ordinal);
            if (dashIdx > 0)
            {
                var numericPart = id[..dashIdx];
                if (numericPart.All(char.IsDigit))
                {
                    variants.Add(numericPart);
                }
            }
        }
        else if (normalizedSource is "shikimori" or "mal")
        {
            variants.Add(id);
            var dashIdx = id.IndexOf('-', StringComparison.Ordinal);
            if (dashIdx > 0)
            {
                var numericPart = id[..dashIdx];
                if (numericPart.All(char.IsDigit))
                {
                    variants.Add(numericPart);
                }
            }
        }
        else
        {
            variants.Add(id);
        }

        return variants;
    }

    internal static bool LooksLikeUrl(string? value) =>
        !string.IsNullOrWhiteSpace(value) &&
        (value.StartsWith("http://", StringComparison.OrdinalIgnoreCase) ||
         value.StartsWith("https://", StringComparison.OrdinalIgnoreCase));

    internal static string? NormalizeExternalUrl(string? rawUrl)
    {
        if (string.IsNullOrWhiteSpace(rawUrl)) return null;
        var s = rawUrl.Trim().ToLowerInvariant();
        if (s.StartsWith("https://", StringComparison.Ordinal)) s = s["https://".Length..];
        else if (s.StartsWith("http://", StringComparison.Ordinal)) s = s["http://".Length..];

        if (s.StartsWith("www.", StringComparison.Ordinal)) s = s["www.".Length..];

        var qIdx = s.IndexOfAny(['?', '#']);
        if (qIdx >= 0) s = s[..qIdx];
        s = s.TrimEnd('/');
        if (s.Length == 0 || !s.Contains('.')) return null;

        // Normalize Shikimori mirror domains to a shared canonical host
        foreach (var mirror in (string[])["shikimori.io/", "shikimori.one/", "shikimori.me/", "shiki.one/"])
        {
            if (s.StartsWith(mirror, StringComparison.Ordinal))
            {
                s = "shikimori.one/" + s[mirror.Length..];
                break;
            }
        }

        return s;
    }

    internal static HashSet<string> TokenizeAuthor(string? author)
    {
        var set = new HashSet<string>(StringComparer.Ordinal);
        if (string.IsNullOrWhiteSpace(author)) return set;

        var latin = ImportMatchScorer.RemoveDiacritics(ImportMatchScorer.TransliterateCyrillicToLatin(author));
        var sb = new StringBuilder(latin.Length);
        foreach (var ch in latin)
        {
            if (char.IsLetterOrDigit(ch))
            {
                sb.Append(char.ToLowerInvariant(ch));
            }
            else
            {
                if (sb.Length >= 2)
                {
                    var token = sb.ToString();
                    if (!AuthorStopWords.Contains(token)) set.Add(token);
                }
                sb.Clear();
            }
        }
        if (sb.Length >= 2)
        {
            var token = sb.ToString();
            if (!AuthorStopWords.Contains(token)) set.Add(token);
        }

        return set;
    }

    internal static string? GetItemAuthor(MediaItem item) => item switch
    {
        Manga m => m.Author,
        Book b => b.Author,
        Movie mv => mv.Director ?? mv.Studio,
        TvShow tv => tv.Studio,
        VideoGame vg => vg.Studio,
        _ => null,
    };

    internal static int? GetItemPrimaryCount(MediaItem item) => item switch
    {
        Manga m => m.TotalChapters is > 0 ? m.TotalChapters : null,
        Book b => b.Format is "light_novel" or "web_novel"
            ? (b.TotalChapters is > 0 ? b.TotalChapters : null)
            : (b.TotalPages > 0 ? b.TotalPages : null),
        TvShow tv => tv.Seasons is { Count: > 0 } && tv.TotalEpisodesCount > 0 ? tv.TotalEpisodesCount : null,
        _ => null,
    };

    internal static int? GetItemSecondaryVolumes(MediaItem item) => item switch
    {
        Manga m => m.TotalVolumes is > 0 ? m.TotalVolumes : null,
        Book b => b.TotalVolumes is > 0 ? b.TotalVolumes : null,
        _ => null,
    };

    internal static List<string?> CollectItemTitles(MediaItem item)
    {
        var raw = new List<string?> { item.Title, item.OriginalTitle };
        switch (item)
        {
            case Manga m:
                raw.Add(m.RomajiTitle);
                break;
            case Movie mv:
                raw.Add(mv.RomajiTitle);
                break;
            case TvShow tv:
                raw.Add(tv.RomajiTitle);
                break;
        }
        raw.AddRange(MediaMetadataApplier.DeserializeAltTitles(item.AltTitles));
        return raw;
    }

    private static List<string?> CollectCandidateTitles(ParsedMediaItemDto candidate)
    {
        var raw = new List<string?> { candidate.Title, candidate.RomajiTitle, candidate.OriginalTitle };
        if (candidate.AlternativeTitles is { Count: > 0 })
        {
            raw.AddRange(candidate.AlternativeTitles);
        }
        return raw;
    }

    internal static List<LibraryDuplicateIndex.NormalizedTitleEntry> BuildNormalizedTitles(IEnumerable<string?> rawTitles)
    {
        var result = new List<LibraryDuplicateIndex.NormalizedTitleEntry>();
        var seen = new HashSet<string>(StringComparer.Ordinal);

        void TryAdd(string? value, bool isSubtitle)
        {
            if (string.IsNullOrWhiteSpace(value)) return;
            var words = NormalizeToWords(value);
            var compact = words.Replace(" ", "", StringComparison.Ordinal);
            if (string.IsNullOrEmpty(compact)) return;

            var dedupKey = isSubtitle ? $"sub:{compact}" : $"full:{compact}";
            if (!seen.Add(dedupKey)) return;

            var wordTokens = words.Split(' ', StringSplitOptions.RemoveEmptyEntries).ToHashSet(StringComparer.Ordinal);
            var significantTokens = ExtractSignificantTokens(words);
            var properNouns = ExtractProperNounTokens(value, significantTokens);
            var isCjk = ContainsCjk(value);
            var translit = MediaTitleHelper.IsCyrillic(value)
                ? NormalizeToWords(ImportMatchScorer.TransliterateCyrillicToLatin(value))
                : null;
            var phoneticKorean = !isCjk && !MediaTitleHelper.IsCyrillic(value) && compact.Length >= 10
                ? NormalizeKoreanRomanization(words)
                : null;

            result.Add(new LibraryDuplicateIndex.NormalizedTitleEntry(
                compact,
                words,
                wordTokens,
                significantTokens,
                properNouns,
                translit,
                IsCjk: isCjk,
                IsSubtitle: isSubtitle,
                PhoneticKorean: phoneticKorean));
        }

        void AddWithSubtitles(string raw)
        {
            TryAdd(raw, isSubtitle: false);
            if (raw.IndexOfAny(SubtitleSeparators) >= 0)
            {
                var parts = raw.Split(SubtitleSeparators, StringSplitOptions.RemoveEmptyEntries);
                if (parts.Length >= 2)
                {
                    foreach (var part in parts)
                    {
                        var trimmedPart = part.Trim();
                        var cjk = ContainsCjk(trimmedPart);
                        if ((cjk && trimmedPart.Length >= 3) || (!cjk && trimmedPart.Length >= 5))
                        {
                            TryAdd(trimmedPart, isSubtitle: true);
                        }
                    }
                }
            }
        }

        foreach (var raw in rawTitles)
        {
            if (string.IsNullOrWhiteSpace(raw)) continue;
            var stripped = MediaTitleHelper.StripGarbageSuffixes(raw);
            AddWithSubtitles(stripped);
            if (!string.Equals(stripped, raw, StringComparison.Ordinal))
            {
                TryAdd(raw, isSubtitle: false);
            }
            if (MediaTitleHelper.ExtractLatinFromTitle(stripped) is { } latinPart)
            {
                AddWithSubtitles(latinPart);
            }
            var cleanedRu = MediaTitleHelper.CleanRussianTitle(stripped);
            if (!string.Equals(cleanedRu, stripped, StringComparison.Ordinal))
            {
                AddWithSubtitles(cleanedRu);
            }
        }

        return result;
    }

    private static bool ContainsCjk(string text)
    {
        foreach (var c in text)
        {
            if ((c >= '\uAC00' && c <= '\uD7AF') // Hangul syllables
                || (c >= '\u1100' && c <= '\u11FF') // Hangul Jamo
                || (c >= '\u3130' && c <= '\u318F') // Hangul Compatibility Jamo
                || (c >= '\u3040' && c <= '\u30FF') // Hiragana + Katakana
                || (c >= '\u4E00' && c <= '\u9FFF')) // CJK Unified Ideographs
            {
                return true;
            }
        }
        return false;
    }

    /// <summary>
    /// Collapses common Korean romanization spelling variations (McCune-Reischauer / Revised / ad-hoc:
    /// l/r, g/k, d/t, b/p, ng/n, eo/o, eu/u, double consonants) so variants like
    /// "jangleuleul bakkwobodolog hagessseubnida" and "Jangneureul Bakkwobodorok Hagetseumnida" match cleanly.
    /// </summary>
    private static string NormalizeKoreanRomanization(string words)
    {
        var s = words
            .Replace("ss", "s", StringComparison.Ordinal)
            .Replace("jj", "j", StringComparison.Ordinal)
            .Replace("dd", "t", StringComparison.Ordinal)
            .Replace("tt", "t", StringComparison.Ordinal)
            .Replace("bb", "p", StringComparison.Ordinal)
            .Replace("pp", "p", StringComparison.Ordinal)
            .Replace("kk", "k", StringComparison.Ordinal)
            .Replace("gg", "k", StringComparison.Ordinal)
            .Replace("eo", "o", StringComparison.Ordinal)
            .Replace("eu", "u", StringComparison.Ordinal)
            .Replace("ae", "e", StringComparison.Ordinal)
            .Replace("oe", "e", StringComparison.Ordinal)
            .Replace("ng", "n", StringComparison.Ordinal);

        var sb = new StringBuilder(s.Length);
        foreach (var ch in s)
        {
            sb.Append(ch switch
            {
                'l' => 'r',
                'g' => 'k',
                'd' => 't',
                'b' => 'p',
                _ => ch,
            });
        }
        return sb.ToString();
    }

    private static string NormalizeToWords(string value)
    {
        var sb = new StringBuilder(value.Length);
        var lastWasSpace = true;
        foreach (var ch in value)
        {
            if (char.IsLetterOrDigit(ch))
            {
                var lower = char.ToLowerInvariant(ch);
                sb.Append(lower == 'ё' ? 'е' : lower);
                lastWasSpace = false;
            }
            else if (!lastWasSpace)
            {
                sb.Append(' ');
                lastWasSpace = true;
            }
        }
        return sb.ToString().Trim();
    }

    private static List<string> ExtractSignificantTokens(string normalizedWords)
    {
        var tokens = new List<string>();
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (var raw in normalizedWords.Split(' ', StringSplitOptions.RemoveEmptyEntries))
        {
            if (TitleStopWords.Contains(raw)) continue;
            if (raw.Length < 2 && !ContainsCjk(raw)) continue;
            if (seen.Add(raw))
            {
                tokens.Add(raw);
            }
        }
        return tokens;
    }

    private static HashSet<string> ExtractProperNounTokens(string rawValue, IReadOnlyList<string> significantTokens)
    {
        var proper = new HashSet<string>(StringComparer.Ordinal);
        if (significantTokens.Count == 0) return proper;

        var rawWords = new List<string>();
        var sb = new StringBuilder();
        foreach (var ch in rawValue)
        {
            if (char.IsLetterOrDigit(ch))
            {
                sb.Append(ch);
            }
            else if (sb.Length > 0)
            {
                rawWords.Add(sb.ToString());
                sb.Clear();
            }
        }
        if (sb.Length > 0) rawWords.Add(sb.ToString());
        if (rawWords.Count == 0) return proper;

        // Detect mixed/sentence-case titles so English Title Case does not promote every word to a proper noun.
        var hasLowercaseWord = rawWords.Any(w => w.Length > 0 && char.IsLower(w[0]));
        if (!hasLowercaseWord) return proper;

        var sigSet = significantTokens.ToHashSet(StringComparer.Ordinal);
        for (var i = 0; i < rawWords.Count; i++)
        {
            var word = rawWords[i];
            if (word.Length < 4 || !char.IsUpper(word[0])) continue;
            // Mid-sentence capitalized word in sentence-case text (e.g. "Кровь мадам Жизель")
            if (i > 0)
            {
                var norm = NormalizeToWords(word);
                if (sigSet.Contains(norm)) proper.Add(norm);
            }
        }

        return proper;
    }

    private static bool IsWordBoundaryPhraseContained(
        LibraryDuplicateIndex.NormalizedTitleEntry a,
        LibraryDuplicateIndex.NormalizedTitleEntry b)
    {
        var shorter = a.Compact.Length <= b.Compact.Length ? a : b;
        var longer = a.Compact.Length <= b.Compact.Length ? b : a;

        if (shorter.IsCjk && longer.IsCjk && shorter.Compact.Length >= 3)
        {
            return longer.Compact.Contains(shorter.Compact, StringComparison.Ordinal);
        }

        if (shorter.Compact.Length < 5 || shorter.SignificantTokens.Count == 0 || shorter.WordTokens.Count < 2)
        {
            return false;
        }

        return $" {longer.Words} ".Contains($" {shorter.Words} ", StringComparison.Ordinal);
    }

    private static double ComputeTitlePairSimilarity(
        LibraryDuplicateIndex.NormalizedTitleEntry a,
        LibraryDuplicateIndex.NormalizedTitleEntry b)
    {
        var direct = PairSimilarity(
            a.SignificantTokens, a.ProperNounTokens,
            b.SignificantTokens, b.ProperNounTokens);

        if (a.PhoneticKorean is not null && b.PhoneticKorean is not null)
        {
            var pTokensA = ExtractSignificantTokens(a.PhoneticKorean);
            var pTokensB = ExtractSignificantTokens(b.PhoneticKorean);
            var pSim = PairSimilarity(pTokensA, [], pTokensB, []);
            direct = Math.Max(direct, pSim * 0.96);

            // Korean romanizations frequently split/join syllables differently ("dal-eul" vs "dareul");
            // compare space-collapsed phonetic forms as well when lengths align closely and tokens overlap.
            var pCompactA = a.PhoneticKorean.Replace(" ", "", StringComparison.Ordinal);
            var pCompactB = b.PhoneticKorean.Replace(" ", "", StringComparison.Ordinal);
            var compactLenRatio = Math.Min(pCompactA.Length, pCompactB.Length) / (double)Math.Max(1, Math.Max(pCompactA.Length, pCompactB.Length));
            if (compactLenRatio >= 0.88 && (pSim > 0.0 || Math.Abs(pTokensA.Count - pTokensB.Count) <= 1))
            {
                var pCompactJw = JaroWinklerSimilarity(pCompactA, pCompactB);
                if (pCompactJw >= 0.92)
                {
                    direct = Math.Max(direct, pCompactJw * 0.96);
                }
            }
        }

        if (a.LatinTranslit is not null && b.LatinTranslit is null)
        {
            var tTokens = ExtractSignificantTokens(a.LatinTranslit);
            var tSim = PairSimilarity(tTokens, [], b.SignificantTokens, b.ProperNounTokens);
            direct = Math.Max(direct, tSim * 0.95);
        }
        else if (b.LatinTranslit is not null && a.LatinTranslit is null)
        {
            var tTokens = ExtractSignificantTokens(b.LatinTranslit);
            var tSim = PairSimilarity(a.SignificantTokens, a.ProperNounTokens, tTokens, []);
            direct = Math.Max(direct, tSim * 0.95);
        }

        return direct;
    }

    private static double PairSimilarity(
        IReadOnlyList<string> sigA, HashSet<string> properA,
        IReadOnlyList<string> sigB, HashSet<string> properB)
    {
        if (sigA.Count == 0 || sigB.Count == 0) return 0.0;

        if (!PassesTokenIntersectionGate(sigA, sigB, properA, properB, out var matchedCount, out var sigDice))
        {
            return 0.0;
        }

        if (sigA.Count == sigB.Count && matchedCount == sigA.Count)
        {
            var sigWordsA = string.Join(' ', sigA);
            var sigWordsB = string.Join(' ', sigB);
            return Math.Max(0.90, JaroWinklerSimilarity(sigWordsA, sigWordsB));
        }

        var wordsA = string.Join(' ', sigA);
        var wordsB = string.Join(' ', sigB);
        var jw = JaroWinklerSimilarity(wordsA, wordsB);
        var lenRatio = Math.Min(wordsA.Length, wordsB.Length) / (double)Math.Max(1, Math.Max(wordsA.Length, wordsB.Length));
        return (sigDice * 0.70) + (jw * lenRatio * 0.30);
    }

    private static bool PassesTokenIntersectionGate(
        IReadOnlyList<string> sigA,
        IReadOnlyList<string> sigB,
        HashSet<string> properA,
        HashSet<string> properB,
        out int matchedCount,
        out double sigDice)
    {
        matchedCount = 0;
        sigDice = 0.0;
        if (sigA.Count == 0 || sigB.Count == 0) return false;

        var usedB = new bool[sigB.Count];
        var hasProperMatch = false;

        for (var i = 0; i < sigA.Count; i++)
        {
            var tokenA = sigA[i];
            for (var j = 0; j < sigB.Count; j++)
            {
                if (usedB[j]) continue;
                var tokenB = sigB[j];
                if (!AreSignificantTokensEquivalent(tokenA, tokenB)) continue;

                usedB[j] = true;
                matchedCount++;
                if (properA.Contains(tokenA) || properB.Contains(tokenB))
                {
                    hasProperMatch = true;
                }
                break;
            }
        }

        if (matchedCount == 0) return false;

        sigDice = (2.0 * matchedCount) / (sigA.Count + sigB.Count);
        var maxCount = Math.Max(sigA.Count, sigB.Count);

        if (maxCount > 2 && matchedCount < 2)
        {
            // Allow 1 matched token only when it is an explicit proper noun and the shorter title is focused on it.
            if (!(hasProperMatch && Math.Min(sigA.Count, sigB.Count) == 1 && sigDice >= 0.5))
            {
                return false;
            }
        }

        var ratioAgainstMax = matchedCount / (double)maxCount;
        return ratioAgainstMax >= 0.5 || (sigDice >= 0.5 && (matchedCount >= 2 || hasProperMatch));
    }

    private static bool AreSignificantTokensEquivalent(string a, string b)
    {
        if (string.Equals(a, b, StringComparison.Ordinal)) return true;

        if (a.Length >= 5 && b.Length >= 5 && Math.Abs(a.Length - b.Length) <= 1)
        {
            if (ImportMatchScorer.LevenshteinDistance(a, b) <= 1)
            {
                return true;
            }
        }

        var stemA = LightStem(a);
        var stemB = LightStem(b);
        return stemA.Length >= 4 && string.Equals(stemA, stemB, StringComparison.Ordinal);
    }

    private static string LightStem(string token)
    {
        if (token.Length <= 4) return token;

        if (MediaTitleHelper.IsCyrillic(token))
        {
            foreach (var suffix in RussianSuffixes)
            {
                if (token.Length - suffix.Length >= 4 && token.EndsWith(suffix, StringComparison.Ordinal))
                {
                    return token[..^suffix.Length];
                }
            }
            return token;
        }

        if (token.EndsWith("ies", StringComparison.Ordinal) && token.Length - 3 >= 4)
        {
            return string.Concat(token.AsSpan(0, token.Length - 3), "y");
        }
        if ((token.EndsWith("sses", StringComparison.Ordinal) ||
             token.EndsWith("shes", StringComparison.Ordinal) ||
             token.EndsWith("ches", StringComparison.Ordinal) ||
             token.EndsWith("xes", StringComparison.Ordinal) ||
             token.EndsWith("zes", StringComparison.Ordinal)) &&
            token.Length - 2 >= 4)
        {
            return token[..^2];
        }
        if (token.EndsWith("ed", StringComparison.Ordinal) && token.Length - 2 >= 4)
        {
            return token[..^2];
        }
        if (token.EndsWith("ing", StringComparison.Ordinal) && token.Length - 3 >= 4)
        {
            return token[..^3];
        }
        if (token.EndsWith('s') && !token.EndsWith("ss", StringComparison.Ordinal) && token.Length - 1 >= 4)
        {
            return token[..^1];
        }

        return token;
    }

    internal static double JaroWinklerSimilarity(string s1, string s2)
    {
        if (s1 == s2) return 1.0;
        if (s1.Length == 0 || s2.Length == 0) return 0.0;

        var matchDistance = Math.Max(0, Math.Max(s1.Length, s2.Length) / 2 - 1);
        var s1Matches = new bool[s1.Length];
        var s2Matches = new bool[s2.Length];

        var matches = 0;
        for (var i = 0; i < s1.Length; i++)
        {
            var start = Math.Max(0, i - matchDistance);
            var end = Math.Min(i + matchDistance + 1, s2.Length);
            for (var j = start; j < end; j++)
            {
                if (s2Matches[j] || s1[i] != s2[j]) continue;
                s1Matches[i] = true;
                s2Matches[j] = true;
                matches++;
                break;
            }
        }

        if (matches == 0) return 0.0;

        var transpositions = 0;
        var k = 0;
        for (var i = 0; i < s1.Length; i++)
        {
            if (!s1Matches[i]) continue;
            while (!s2Matches[k]) k++;
            if (s1[i] != s2[k]) transpositions++;
            k++;
        }

        var m = (double)matches;
        var jaro = ((m / s1.Length) + (m / s2.Length) + ((m - transpositions / 2.0) / m)) / 3.0;

        var prefix = 0;
        var maxPrefix = Math.Min(4, Math.Min(s1.Length, s2.Length));
        while (prefix < maxPrefix && s1[prefix] == s2[prefix]) prefix++;

        return jaro + (prefix * 0.1 * (1.0 - jaro));
    }
}
