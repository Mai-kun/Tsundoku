using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;

namespace MediaTracker.Server.Features.Media.Import;

public enum MatchVerdictKind
{
    Confident,
    Ambiguous,
    NoMatch,
}

/// <summary>
/// The decision the batch enrichment reached for one title: a single winner to auto-apply, a short
/// candidate list to put in front of the user, or nothing found at all.
/// </summary>
public sealed record MatchVerdict(
    MatchVerdictKind Kind,
    ExternalMediaDto? Winner,
    IReadOnlyList<ExternalMediaDto> Candidates)
{
    public static MatchVerdict Confident(ExternalMediaDto winner) =>
        new(MatchVerdictKind.Confident, winner, [winner]);

    public static MatchVerdict Ambiguous(IReadOnlyList<ExternalMediaDto> candidates) =>
        new(MatchVerdictKind.Ambiguous, null, candidates);

    public static MatchVerdict NoMatch() =>
        new(MatchVerdictKind.NoMatch, null, []);
}

/// <summary>
/// One found candidate plus the score it earned against the library row. Ranked by the scorer.
/// </summary>
public sealed record ScoredCandidate(ExternalMediaDto Candidate, int Score, bool HasContradiction = false);

/// <summary>
/// Confidence scoring for library-match candidates. A title imported from a private list (MangaLib,
/// Custom CSV, MAL XML, Goodreads...) rarely carries ids for the aggregators, so the enrichment job
/// searches by name and this class decides whether one candidate is clearly the same work or the
/// row has to wait for the user's own verdict.
/// </summary>
public static class ImportMatchScorer
{
    /// <summary>Normalised exact-name hit.</summary>
    private const int ExactTitleBonus = 60;

    /// <summary>Partial-match hit (containment or a large word overlap).</summary>
    private const int SimilarTitleBonus = 40;

    private const int SameYearBonus = 20;

    private const int DivergentYearPenalty = 25;

    private const int AuthorBonus = 15;

    private const int LengthBonus = 10;

    private const int ConfidentScore = 75;

    private const int ConfidentAloneScore = 60;

    private const int ReviewScore = 30;

    private const int NearMissGap = 20;

    private const int TiedGap = 15;

    private const int ProviderConfidence = 85;
    private const int ProviderAmbiguityGap = 10;

    public static int ScoreCandidate(MediaItem item, ExternalMediaDto candidate) =>
        ScoreCandidate(item, candidate, out _);

    public static int ScoreCandidate(MediaItem item, ExternalMediaDto candidate, out bool hasContradiction)
    {
        hasContradiction = false;
        var isVideo = item is TvShow or Movie;

        // Author Guard: If both specify author and they are incompatible, hard contradiction (score = 0)
        var rawItemAuthor = ItemAuthor(item);
        var candAuthorKnown = !string.IsNullOrWhiteSpace(candidate.Author) || !string.IsNullOrWhiteSpace(candidate.Studio);
        if (!string.IsNullOrWhiteSpace(rawItemAuthor) && candAuthorKnown && !AuthorMatches(item, candidate))
        {
            hasContradiction = true;
        }

        var yearDiff = item.ReleaseYear is > 0 && candidate.ReleaseYear is > 0
            ? Math.Abs(item.ReleaseYear.Value - candidate.ReleaseYear.Value)
            : (int?)null;

        // Keep the hard year guard for non-video matches such as book editions.
        if (yearDiff > 3 && !isVideo && !Is100PercentTitleMatch(item, candidate))
        {
            hasContradiction = true;
        }

        // Isolation Guard: classic books must not match Asian light novel/manga providers unless 100% title and author match
        if (MediaMerger.IsClassicBook(item) && MediaMerger.IsAsianNovelOrMangaSource(candidate.ExternalSource))
        {
            if (!Is100PercentTitleMatch(item, candidate) || !AuthorMatches(item, candidate))
            {
                hasContradiction = true;
            }
        }

        if (hasContradiction)
        {
            return 0;
        }

        int best = 0;

        // Materialize titles once so HasDirectQueryMatch avoids rerunning title extraction and stripping.
        var candidateTitles = new List<string>(4);
        foreach (var candName in CandidateTitles(candidate))
        {
            if (!string.IsNullOrWhiteSpace(candName)) candidateTitles.Add(candName);
        }

        var itemTitles = new List<string>(4);
        foreach (var itemName in ItemTitles(item))
        {
            if (!string.IsNullOrWhiteSpace(itemName)) itemTitles.Add(itemName);
        }

        // Every stored name against every source name, so a romaji row can match an English hit and
        // vice versa; the title heuristics take the single best pair rather than stacking.
        foreach (var itemName in itemTitles)
        {
            foreach (var candName in candidateTitles)
            {
                var score = TitlePairScore(itemName, candName);
                if (score > best)
                {
                    best = score;
                }
            }
        }

        // Direct search result base score >= 40% (eliminates false 0% for API matches with shared query tokens)
        if (best == 0 && HasDirectQueryMatch(itemTitles, candidateTitles))
        {
            best = SimilarTitleBonus;
        }

        var sameExternalId = HasSameExternalId(item, candidate);
        var relatedTitle = !sameExternalId && isVideo &&
            HasExtendedPrimaryTitle(itemTitles, candidate);
        if (sameExternalId)
        {
            best = ExactTitleBonus;
        }
        else if (relatedTitle)
        {
            // Providers sometimes attach the original series' full name as a sequel synonym.
            best = SimilarTitleBonus + 10;
        }

        if (best == 0)
        {
            return 0;
        }

        var total = best;
        var videoCeiling = 100;

        // 1. Release Year
        if (yearDiff is <= 1)
        {
            total += SameYearBonus;
        }
        else if (yearDiff is not null)
        {
            if (isVideo) videoCeiling -= DivergentYearPenalty;
            else total -= DivergentYearPenalty;
            hasContradiction = yearDiff > 3;
        }
        else if (best >= ExactTitleBonus)
        {
            total += SameYearBonus;
        }

        // 2. Author / Studio
        if (!string.IsNullOrWhiteSpace(rawItemAuthor) && candAuthorKnown)
        {
            total += AuthorBonus;
        }
        else if (best >= ExactTitleBonus)
        {
            total += AuthorBonus;
        }

        // 3. Chapter / Page / Episode Counts
        var itemCount = ItemCount(item);
        var candCount = CandidateCount(candidate);
        var countMismatch = false;
        if (itemCount is > 0 && candCount is > 0)
        {
            var minCount = Math.Min(itemCount.Value, candCount.Value);
            var maxCount = Math.Max(itemCount.Value, candCount.Value);
            var ratio = minCount / (double)maxCount;
            if (ratio >= 0.8)
            {
                total += LengthBonus;
            }
            else if (ratio < 0.6)
            {
                countMismatch = true;
            }
        }
        else if (best >= ExactTitleBonus)
        {
            total += LengthBonus;
        }

        // A movie's one episode and its movie format usually describe the same
        // difference. Apply a single penalty even when both fields say so.
        var formatMismatch = HasVideoFormatMismatch(item, candidate, itemCount);
        if (countMismatch || formatMismatch)
        {
            if (isVideo) videoCeiling -= 30;
            else total -= 30;
            hasContradiction = true;
        }

        // 4. Format / Country Mismatch (manhwa vs manga / KR vs JP)
        var itemFormat = ResolveItemMangaFormat(item);
        var candFormat = ResolveCandidateMangaFormat(candidate);
        var mangaFormatMismatch = (itemFormat is "manhwa" && candFormat is "manga")
                          || (itemFormat is "manga" && candFormat is "manhwa");

        if (!mangaFormatMismatch && !string.IsNullOrWhiteSpace(item.CountryOfOrigin) && !string.IsNullOrWhiteSpace(candidate.CountryOfOrigin))
        {
            var itemCountry = item.CountryOfOrigin.Trim().ToUpperInvariant();
            var candCountry = candidate.CountryOfOrigin.Trim().ToUpperInvariant();
            if ((itemCountry == "KR" && candCountry == "JP") || (itemCountry == "JP" && candCountry == "KR"))
            {
                mangaFormatMismatch = true;
            }
        }

        if (mangaFormatMismatch)
        {
            total -= 20;
            hasContradiction = true;
        }

        hasContradiction |= relatedTitle;
        var corroborated = yearDiff is <= 1 && (itemCount is not > 0 || candCount is not > 0
            ? item is not (TvShow or Movie)
            : CountsAreClose(itemCount, candCount));
        var perfect = best == ExactTitleBonus && !hasContradiction &&
            (sameExternalId || corroborated);
        return Math.Clamp(total, 0, Math.Min(videoCeiling, perfect ? 100 : relatedTitle ? 65 : 95));
    }

    /// <summary>
    /// Ranks the candidates and classifies the outcome. Two equally scoring hits (an original and its
    /// adaptation, a spin-off with the same title) are exactly the case a lone best score would
    /// silently mis-pick, so a small gap between the top two always degrades to a review list —
    /// unless the two hits come from different sources and both matched reliably, in which case the
    /// user's source order is a safe tie-breaker and no manual review is needed.
    /// </summary>
    public static MatchVerdict EvaluateCandidates(
        MediaItem item,
        IReadOnlyList<ExternalMediaDto> candidates,
        IReadOnlyList<string>? sourcePriorities = null)
    {
        if (candidates.Count == 0)
        {
            return MatchVerdict.NoMatch();
        }

        var rankBySource = sourcePriorities is { Count: > 0 } ? BuildSourceRank(sourcePriorities) : null;
        var topSource = sourcePriorities is { Count: > 0 } ? sourcePriorities[0] : null;

        var scored = new List<ScoredCandidate>(candidates.Count);
        ScoredCandidate? primary = null;
        foreach (var candidate in candidates)
        {
            var score = ScoreCandidate(item, candidate, out var hasContradiction);
            var s = new ScoredCandidate(candidate, score, hasContradiction);
            scored.Add(s);

            if (topSource is not null
                && string.Equals(candidate.ExternalSource, topSource, StringComparison.OrdinalIgnoreCase)
                && (primary is null || score > primary.Score))
            {
                primary = s;
            }
        }

        // Победа приоритетного источника при автовыборе: кандидат из первого источника в
        // настройках (например, AniList) с надёжным баллом (>= 60) автоматически побеждает любого
        // кандидата из более низких источников (например, Shikimori), если удовлетворяет защитному барьеру.
        if (primary is not null && primary.Score >= ConfidentAloneScore && CanChoose(primary))
        {
            return MatchVerdict.Confident(primary.Candidate);
        }

        // Строгая сортировка кандидатов: 1) индекс источника в sourcePriorities,
        // 2) внутри одного источника — по баллу совпадения.
        var ranked = new List<ScoredCandidate>(scored);
        ranked.Sort((a, b) =>
        {
            var aRank = rankBySource is not null && a.Candidate.ExternalSource is not null && rankBySource.TryGetValue(a.Candidate.ExternalSource, out var ra) ? ra : int.MaxValue;
            var bRank = rankBySource is not null && b.Candidate.ExternalSource is not null && rankBySource.TryGetValue(b.Candidate.ExternalSource, out var rb) ? rb : int.MaxValue;
            var rankCmp = aRank.CompareTo(bRank);
            return rankCmp != 0 ? rankCmp : b.Score.CompareTo(a.Score);
        });

        var best = ranked[0];
        var runnerUp = ranked.Count > 1 ? ranked[1].Score : 0;

        if (best.Score < ReviewScore)
        {
            return MatchVerdict.NoMatch();
        }

        var beatenByPeers = best.Score - runnerUp < TiedGap;
        if (beatenByPeers)
        {
            var tieBroken = ranked.Count > 1
                ? BreakCrossSourceTie(ranked[0], ranked[1], rankBySource)
                : null;
            if (tieBroken is not null)
            {
                var winnerScored = ranked[0].Candidate == tieBroken ? ranked[0] : ranked[1];
                if (CanChoose(winnerScored))
                {
                    return MatchVerdict.Confident(tieBroken);
                }
            }

            return MatchVerdict.Ambiguous(TakeTopCandidates(ranked, 12));
        }

        var aloneButStrong = best.Score >= ConfidentAloneScore && best.Score - runnerUp >= NearMissGap;
        if ((best.Score >= ConfidentScore || aloneButStrong) && CanChoose(best))
        {
            return MatchVerdict.Confident(best.Candidate);
        }

        return MatchVerdict.Ambiguous(TakeTopCandidates(ranked, 12));

        bool CanChoose(ScoredCandidate match) =>
            !HasHomonymConflict(match, scored) &&
            (CanAutoMatch(item, match) || HasAnimeProviderConsensus(item, match, scored));
    }

    /// <summary>
    /// Chooses the first enabled provider with a strong match. For a confident verdict,
    /// Candidates contains the winner followed by the independently confirmed links.
    /// </summary>
    internal static MatchVerdict EvaluateProviderCandidates(
        MediaItem item,
        IReadOnlyList<ExternalMediaDto> candidates,
        IReadOnlyList<string>? sourcePriorities)
    {
        var ranks = sourcePriorities is null
            ? null
            : BuildSourceRank(sourcePriorities.Select(ProviderKey).ToArray());
        var providers = candidates
            .Where(c => !string.IsNullOrWhiteSpace(c.ExternalSource) && !string.IsNullOrWhiteSpace(c.ExternalId))
            .GroupBy(c => ProviderKey(c.ExternalSource!), StringComparer.OrdinalIgnoreCase)
            .Where(group => ranks is null || ranks.ContainsKey(group.Key))
            .OrderBy(group => ranks is null ? 0 : ranks[group.Key])
            .Select(group => group.Select(candidate =>
                new ScoredCandidate(candidate, ScoreCandidate(item, candidate, out var contradiction), contradiction))
                .OrderByDescending(match => match.Score)
                .DistinctBy(match => LinkedSourceCatalog.NormalizeExternalId(
                    match.Candidate.ExternalSource, match.Candidate.ExternalId), StringComparer.OrdinalIgnoreCase)
                .ToArray())
            .ToArray();

        if (providers.Length == 0) return MatchVerdict.NoMatch();

        var eligible = providers
            .Select(provider => provider.Where(match => !match.HasContradiction).ToArray())
            .Where(provider => provider is [{ Score: >= ProviderConfidence }, ..])
            .ToArray();
        if (eligible.Length == 0 || IsClose(eligible[0]))
        {
            // Keep the tied runners-up even when higher-priority providers returned many weak hits.
            var candidatesForReview = eligible.Length == 0
                ? providers.SelectMany(group => group)
                : eligible[0].Take(2).Concat(providers.SelectMany(group => group)).Distinct();
            return MatchVerdict.Ambiguous(candidatesForReview.Take(12).Select(match => match.Candidate).ToArray());
        }

        var winner = eligible[0][0].Candidate;
        var matches = new List<ExternalMediaDto> { winner };
        foreach (var provider in eligible.Skip(1))
        {
            var peer = provider[0].Candidate;
            if (!IsClose(provider) && !HasProviderMatchConflict(item, winner, peer))
            {
                matches.Add(peer);
            }
        }

        return new MatchVerdict(MatchVerdictKind.Confident, winner, matches);

        static bool IsClose(ScoredCandidate[] provider) =>
            provider.Length > 1 && provider[0].Score - provider[1].Score <= ProviderAmbiguityGap;
    }

    private static bool HasProviderMatchConflict(MediaItem item, ExternalMediaDto winner, ExternalMediaDto peer)
    {
        if (HasVideoEnrichmentConflict(winner, peer) ||
            (winner.ReleaseYear is > 0 && peer.ReleaseYear is > 0 &&
                Math.Abs(winner.ReleaseYear.Value - peer.ReleaseYear.Value) > 3) ||
            (item is Manga or Book && !AreAuthorsCompatible(winner.Author, peer.Author)))
        {
            return true;
        }

        var winnerFormat = ResolveCandidateMangaFormat(winner);
        var peerFormat = ResolveCandidateMangaFormat(peer);
        return item is Manga && winnerFormat is not null && peerFormat is not null && winnerFormat != peerFormat;
    }

    internal static string ProviderKey(string source) =>
        source.StartsWith("offline:", StringComparison.OrdinalIgnoreCase)
            ? "offline"
            : MediaMerger.NormalizeSourceKey(source);

    private static bool HasAnimeProviderConsensus(MediaItem item, ScoredCandidate match, List<ScoredCandidate> scored)
    {
        var candidate = match.Candidate;
        return item is TvShow { IsAnime: true } &&
            !match.HasContradiction &&
            match.Score >= ConfidentScore &&
            Is100PercentTitleMatch(item, candidate) &&
            candidate.ReleaseYear is > 0 &&
            CandidateCount(candidate) is > 0 &&
            VideoFormat(candidate) is { } format &&
            scored.Any(other => !other.HasContradiction &&
                other.Score >= ConfidentScore &&
                AreMirroredCopies(candidate, other.Candidate) &&
                candidate.ReleaseYear == other.Candidate.ReleaseYear &&
                CandidateCount(candidate) == CandidateCount(other.Candidate) &&
                format == VideoFormat(other.Candidate) &&
                PrimaryTitles(candidate).Any(a => PrimaryTitles(other.Candidate)
                    .Any(b => Is100PercentTitleMatch(a, b))));
    }

    private static IEnumerable<string?> PrimaryTitles(ExternalMediaDto candidate)
    {
        yield return candidate.Title;
        yield return candidate.RomajiTitle;
    }

    private static bool HasExtendedPrimaryTitle(IEnumerable<string?> itemTitles, ExternalMediaDto candidate)
    {
        var targets = itemTitles.Select(NormalizeTitle).OfType<string>().ToArray();
        var primary = PrimaryTitles(candidate).Select(NormalizeTitle).OfType<string>().ToArray();
        return !primary.Any(targets.Contains) &&
            targets.Any(target => target.Length >= 5 && primary.Any(title =>
                title.Length > target.Length && title.StartsWith(target, StringComparison.Ordinal)));
    }

    private static string? VideoFormat(ExternalMediaDto candidate) =>
        candidate.Format?.Trim().ToUpperInvariant() switch
        {
            "TV" or "TV_SHORT" => "tv",
            "MOVIE" => "movie",
            _ => candidate.Type.ToLowerInvariant() switch
            {
                "tvshow" => "tv",
                "movie" => "movie",
                _ => null,
            },
        };

    internal static bool HasVideoEnrichmentConflict(ExternalMediaDto current, ExternalMediaDto candidate)
    {
        if (current.Type is not ("anime" or "tvshow" or "movie"))
        {
            return false;
        }

        var currentFormat = VideoFormat(current);
        var candidateFormat = VideoFormat(candidate);
        var currentCount = CandidateCount(current);
        var candidateCount = CandidateCount(candidate);
        return (currentFormat is not null && candidateFormat is not null && currentFormat != candidateFormat) ||
            (current.ReleaseYear is > 0 && candidate.ReleaseYear is > 0 &&
                Math.Abs(current.ReleaseYear.Value - candidate.ReleaseYear.Value) > 3) ||
            (currentCount is > 0 && candidateCount is > 0 &&
                Math.Min(currentCount.Value, candidateCount.Value) < 0.6 * Math.Max(currentCount.Value, candidateCount.Value)) ||
            HasExtendedPrimaryTitle(CandidateTitles(current), candidate) ||
            HasExtendedPrimaryTitle(CandidateTitles(candidate), current);
    }

    private static bool HasVideoFormatMismatch(MediaItem item, ExternalMediaDto candidate, int? count) =>
        (item, VideoFormat(candidate)) switch
        {
            (Movie, "tv") => true,
            (TvShow { IsAnime: false }, "movie") => true,
            // Anime imports use TvShow even for a film when the source has no format.
            (TvShow, "movie") => count is > 1,
            _ => false,
        };

    private static ExternalMediaDto[] TakeTopCandidates(List<ScoredCandidate> ranked, int maxCount)
    {
        var take = Math.Min(maxCount, ranked.Count);
        var arr = new ExternalMediaDto[take];
        for (var i = 0; i < take; i++)
        {
            arr[i] = ranked[i].Candidate;
        }
        return arr;
    }

    private static Dictionary<string, int> BuildSourceRank(IReadOnlyList<string> sourcePriorities)
    {
        var rank = new Dictionary<string, int>(sourcePriorities.Count, StringComparer.OrdinalIgnoreCase);
        for (var i = 0; i < sourcePriorities.Count; i++)
        {
            rank.TryAdd(sourcePriorities[i], i);
        }

        return rank;
    }

    /// <summary>
    /// Two hits from two different sources that both scored high (both plausibly the same work) are
    /// resolved by the user's source priorities instead of a manual round. Same-source pairs keep
    /// going to review: one provider returning two titles is a data question, not an order question.
    /// </summary>
    private static ExternalMediaDto? BreakCrossSourceTie(
        ScoredCandidate first,
        ScoredCandidate second,
        Dictionary<string, int>? rankBySource)
    {
        if (first.Score < ConfidentAloneScore || second.Score < ConfidentAloneScore)
        {
            return null;
        }

        if (string.Equals(first.Candidate.ExternalSource, second.Candidate.ExternalSource, StringComparison.OrdinalIgnoreCase))
        {
            return null;
        }

        if (rankBySource is null || rankBySource.Count == 0)
        {
            return null;
        }

        var firstRank = first.Candidate.ExternalSource is null || !rankBySource.TryGetValue(first.Candidate.ExternalSource, out var a) ? int.MaxValue : a;
        var secondRank = second.Candidate.ExternalSource is null || !rankBySource.TryGetValue(second.Candidate.ExternalSource, out var b) ? int.MaxValue : b;

        return firstRank == secondRank ? null : firstRank < secondRank ? first.Candidate : second.Candidate;
    }

    /// <summary>Exact normalised hit beats a partial hit; the pair contributes the better one.</summary>
    /// <summary>Chapter/volume noise words stripped when comparing a title to its numbered sibling.</summary>
    private static readonly string[] NoiseWords =
        ["chapter", "ch", "volume", "vol", "season", "episode", "ep", "part", "ova", "special"];

    internal static int TitlePairScore(string? itemTitle, string? candidateTitle)
    {
        var a = NormalizeTitle(itemTitle);
        var b = NormalizeTitle(candidateTitle);
        if (a is null || b is null)
        {
            return 0;
        }

        if (a == b)
        {
            return ExactTitleBonus;
        }

        var similarity = SimilarityOfNormalized(a, b);
        if (similarity >= 0.88)
        {
            return SimilarTitleBonus;
        }

        var longer = Math.Max(a.Length, b.Length);
        var shorter = Math.Min(a.Length, b.Length);
        if (longer >= 5 && shorter >= 5 && (a.Contains(b, StringComparison.Ordinal) || b.Contains(a, StringComparison.Ordinal)))
        {
            // Complete containment of one name in the other: only if remainder is chapter/volume noise
            if (IsNoiseOnlyDifference(a, b))
            {
                return SimilarTitleBonus;
            }
        }

        if (WordOverlap(itemTitle!, candidateTitle!) >= 0.8 && similarity >= 0.70)
        {
            return SimilarTitleBonus;
        }

        return 0;
    }

    /// <summary>Lowercase letters and digits only: brackets, spaces and punctuation never match.</summary>
    internal static string? NormalizeTitle(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return null;
        }

        Span<char> buffer = value.Length <= 128 ? stackalloc char[value.Length] : new char[value.Length];
        var length = 0;
        foreach (var rawCh in value)
        {
            if (char.IsLetterOrDigit(rawCh))
            {
                buffer[length++] = char.ToLowerInvariant(rawCh);
            }
        }

        return length == 0 ? null : new string(buffer[..length]);
    }

    /// <summary>Share of the shorter title's words the other title also contains.</summary>
    private static double WordOverlap(string itemTitle, string candidateTitle)
    {
        var a = Tokens(itemTitle);
        var b = Tokens(candidateTitle);
        if (a.Count == 0 || b.Count == 0)
        {
            return 0;
        }

        var hits = 0;
        for (var i = 0; i < a.Count; i++)
        {
            if (b.Contains(a[i], StringComparer.OrdinalIgnoreCase)) hits++;
        }
        return hits / (double)Math.Min(a.Count, b.Count);
    }

    private static List<string> Tokens(string value)
    {
        var list = new List<string>();
        var span = value.AsSpan();
        var start = 0;
        for (var i = 0; i <= span.Length; i++)
        {
            if (i == span.Length || span[i] == ' ')
            {
                var token = span[start..i].Trim();
                if (!token.IsEmpty && token.Length >= 2)
                {
                    // Raw casing: callers compare with OrdinalIgnoreCase, which avoids one
                    // lowercased string allocation per token on the hot matching path.
                    list.Add(token.ToString());
                }
                start = i + 1;
            }
        }
        return list;
    }

    private static bool HasDirectQueryMatch(List<string> itemTitles, List<string> candidateTitles)
    {
        foreach (var itemName in itemTitles)
        {
            var itemTokens = Tokens(itemName);
            if (itemTokens.Count == 0) continue;

            foreach (var candName in candidateTitles)
            {
                // Subtitle split: if candidate has a colon/dash/slash, check base title
                var splitIdx = candName.IndexOfAny([':', '—', '–', '/']);
                if (splitIdx > 0)
                {
                    var baseTitle = candName[..splitIdx].Trim();
                    var baseNorm = NormalizeTitle(baseTitle);
                    var itemNorm = NormalizeTitle(itemName);
                    if (baseNorm is not null && itemNorm is not null && baseNorm == itemNorm)
                    {
                        return true;
                    }
                }

                var candTokens = Tokens(candName);
                if (candTokens.Count == 0) continue;

                var sharedCount = 0;
                for (var i = 0; i < itemTokens.Count; i++)
                {
                    var t = itemTokens[i];
                    if (t.Length >= 3 && candTokens.Contains(t, StringComparer.OrdinalIgnoreCase))
                    {
                        sharedCount++;
                    }
                }
                if (sharedCount >= 2 && (sharedCount / (double)itemTokens.Count) >= 0.8)
                {
                    if (splitIdx < 0 && (candTokens.Count - sharedCount) > 1)
                    {
                        continue;
                    }

                    var sim = CalculateTitleSimilarity(itemName, candName);
                    if (sim >= 0.70 || splitIdx > 0)
                    {
                        return true;
                    }
                }
            }
        }

        return false;
    }

    private static IEnumerable<string?> ItemTitles(MediaItem item)
    {
        var rawTitle = item.Title;
        var strippedTitle = MediaTitleHelper.StripGarbageSuffixes(rawTitle);

        yield return strippedTitle;
        if (!string.Equals(strippedTitle, rawTitle, StringComparison.Ordinal))
        {
            yield return rawTitle;
        }

        if (item is VideoGame && string.Equals(item.ExternalSource, "steam", StringComparison.OrdinalIgnoreCase))
        {
            var cleanTitle = SteamTitleRules.CleanSteamTitle(rawTitle);
            if (cleanTitle.Length > 0 && cleanTitle != strippedTitle)
            {
                yield return cleanTitle;
            }
        }

        var romaji = item switch
        {
            Manga manga => manga.RomajiTitle,
            Movie movie => movie.RomajiTitle,
            TvShow show => show.RomajiTitle,
            _ => null,
        };
        if (!string.IsNullOrWhiteSpace(romaji))
        {
            yield return MediaTitleHelper.StripGarbageSuffixes(romaji);
        }

        if (!string.IsNullOrWhiteSpace(item.OriginalTitle))
        {
            yield return MediaTitleHelper.StripGarbageSuffixes(item.OriginalTitle);
        }

        if (!string.IsNullOrWhiteSpace(item.AltTitles))
        {
            foreach (var alt in MediaMetadataApplier.DeserializeAltTitles(item.AltTitles))
            {
                if (!string.IsNullOrWhiteSpace(alt))
                {
                    yield return MediaTitleHelper.StripGarbageSuffixes(alt);
                }
            }
        }

        var extractedLatin = MediaTitleHelper.ExtractLatinFromTitle(strippedTitle)
            ?? MediaTitleHelper.ExtractLatinFromTitle(rawTitle);
        if (!string.IsNullOrWhiteSpace(extractedLatin))
        {
            yield return MediaTitleHelper.StripGarbageSuffixes(extractedLatin);
        }

        var cleanedRussian = MediaTitleHelper.CleanRussianTitle(strippedTitle);
        if (!string.IsNullOrWhiteSpace(cleanedRussian) && cleanedRussian != strippedTitle)
        {
            yield return cleanedRussian;
        }
    }

    private static IEnumerable<string?> CandidateTitles(ExternalMediaDto candidate)
    {
        yield return MediaTitleHelper.StripGarbageSuffixes(candidate.Title);
        yield return MediaTitleHelper.StripGarbageSuffixes(candidate.RomajiTitle);
        yield return MediaTitleHelper.StripGarbageSuffixes(candidate.OriginalTitle);
        if (candidate.Synonyms is { Count: > 0 } synonyms)
        {
            foreach (var syn in synonyms)
            {
                if (!string.IsNullOrWhiteSpace(syn))
                {
                    yield return MediaTitleHelper.StripGarbageSuffixes(syn);
                }
            }
        }
    }

    private static string? ItemAuthor(MediaItem item) => item switch
    {
        Manga manga => manga.Author,
        Book book => book.Author,
        VideoGame game => game.Studio,
        Movie movie => movie.Studio,
        TvShow show => show.Studio,
        _ => null,
    };

    /// <summary>One human picks an adaptation by its author as often as by its name.</summary>
    private static bool AuthorMatches(MediaItem item, ExternalMediaDto candidate)
    {
        var rawAuthor = ItemAuthor(item);
        if (string.IsNullOrWhiteSpace(rawAuthor))
        {
            return false;
        }

        if (!string.IsNullOrWhiteSpace(candidate.Author) && AreAuthorsCompatible(rawAuthor, candidate.Author))
        {
            return true;
        }

        if (!string.IsNullOrWhiteSpace(candidate.Studio) && AreAuthorsCompatible(rawAuthor, candidate.Studio))
        {
            return true;
        }

        return false;
    }

    private static bool HasSolidConfirmation(MediaItem item, ExternalMediaDto candidate)
    {
        if (AuthorMatches(item, candidate))
        {
            return true;
        }

        if (item.ReleaseYear is > 0 && candidate.ReleaseYear is > 0)
        {
            var yearDiff = Math.Abs(item.ReleaseYear.Value - candidate.ReleaseYear.Value);
            if (yearDiff <= 1)
            {
                return true;
            }
        }

        if (CountsAreClose(ItemCount(item), CandidateCount(candidate)))
        {
            return true;
        }

        return HasSameExternalId(item, candidate);
    }

    private static bool HasSameExternalId(MediaItem item, ExternalMediaDto candidate) =>
        !string.IsNullOrWhiteSpace(item.ExternalId) &&
        !string.IsNullOrWhiteSpace(item.ExternalSource) &&
        string.Equals(item.ExternalId.Trim(), candidate.ExternalId.Trim(), StringComparison.OrdinalIgnoreCase) &&
        string.Equals(item.ExternalSource.Trim(), candidate.ExternalSource?.Trim(), StringComparison.OrdinalIgnoreCase);

    internal static bool CanAutoMatch(MediaItem item, ScoredCandidate scored)
    {
        if (scored.HasContradiction || !HasSolidConfirmation(item, scored.Candidate))
        {
            return false;
        }

        // Substring containment without strict similarity must not auto-match
        var maxSim = MaxTitleSimilarity(item, scored.Candidate);
        if (maxSim < 0.88 && !HasSameExternalId(item, scored.Candidate))
        {
            return false;
        }

        // Classic books must be isolated from Asian light novel/manga providers
        if (MediaMerger.IsClassicBook(item) && MediaMerger.IsAsianNovelOrMangaSource(scored.Candidate.ExternalSource))
        {
            if (!Is100PercentTitleMatch(item, scored.Candidate) || !AuthorMatches(item, scored.Candidate))
            {
                return false;
            }
        }

        return true;
    }

    public static bool AreAuthorsCompatible(string? authorA, string? authorB)
    {
        if (string.IsNullOrWhiteSpace(authorA) || string.IsNullOrWhiteSpace(authorB))
        {
            return true;
        }

        var a = authorA.Trim();
        var b = authorB.Trim();

        if (string.Equals(a, b, StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        var normA = NormalizeAuthorString(a);
        var normB = NormalizeAuthorString(b);
        if (normA == normB)
        {
            return true;
        }

        var latinA = RemoveDiacritics(TransliterateCyrillicToLatin(normA));
        var latinB = RemoveDiacritics(TransliterateCyrillicToLatin(normB));
        if (latinA == latinB)
        {
            return true;
        }

        var tokensA = GetAuthorTokens(latinA);
        var tokensB = GetAuthorTokens(latinB);

        if (tokensA.Count > 0 && tokensB.Count > 0)
        {
            var sharedSignificant = tokensA.Any(ta => ta.Length >= 4 && tokensB.Contains(ta));
            if (sharedSignificant)
            {
                return true;
            }

            var overlap = tokensA.Count(tokensB.Contains);
            if (overlap > 0 && (double)overlap / Math.Min(tokensA.Count, tokensB.Count) >= 0.5)
            {
                return true;
            }
        }

        return false;
    }

    private static string NormalizeAuthorString(string value)
    {
        var sb = new StringBuilder(value.Length);
        foreach (var c in value)
        {
            if (char.IsLetter(c) || c == ' ')
            {
                sb.Append(char.ToLowerInvariant(c));
            }
        }
        return sb.ToString().Trim();
    }

    private static List<string> GetAuthorTokens(string value)
    {
        var list = new List<string>();
        // Span enumeration instead of string.Split: the input is normalized latin text flowing
        // through the import matcher's hot path, so only surviving tokens are materialized as
        // strings and the intermediate string[] never hits the heap.
        var span = value.AsSpan();
        var start = 0;
        for (var i = 0; i <= span.Length; i++)
        {
            if (i < span.Length && !IsAuthorTokenSeparator(span[i]))
            {
                continue;
            }

            var part = span[start..i].Trim();
            if (part.Length > 1 && !IsAuthorStopWord(part))
            {
                list.Add(part.ToString().ToLowerInvariant());
            }

            start = i + 1;
        }
        return list;
    }

    private static bool IsAuthorTokenSeparator(char c) => c is ' ' or ',' or '.' or '-' or '_';

    private static bool IsAuthorStopWord(ReadOnlySpan<char> token) =>
        token is "de" or "van" or "von" or "der" or "del" or "la" or "le" or "де";

    public static string RemoveDiacritics(string text)
    {
        var normalized = text.Normalize(NormalizationForm.FormD);
        var sb = new StringBuilder(text.Length);
        foreach (var c in normalized)
        {
            if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark)
            {
                sb.Append(c);
            }
        }
        return sb.ToString().Normalize(NormalizationForm.FormC);
    }

    public static string TransliterateCyrillicToLatin(string text)
    {
        var t = text.ToLowerInvariant();
        t = Regex.Replace(t, @"\bантуан\b", "antoine");
        t = Regex.Replace(t, @"\bсент\b", "saint");
        t = Regex.Replace(t, @"\bэкзюпери\b", "exupery");
        t = Regex.Replace(t, @"\bстивен\b", "stephen");
        t = Regex.Replace(t, @"\bкинг\b", "king");
        t = Regex.Replace(t, @"\bджон\b", "john");
        t = Regex.Replace(t, @"\bроулинг\b", "rowling");
        t = Regex.Replace(t, @"\bджордж\b", "george");
        t = Regex.Replace(t, @"\bоруэлл\b", "orwell");
        t = Regex.Replace(t, @"\bартур\b", "arthur");
        t = Regex.Replace(t, @"\bдоил\b", "doyle");
        t = Regex.Replace(t, @"\bдостоевск[а-я]*\b", "dostoevsky");
        t = Regex.Replace(t, @"\bтолст[а-я]*\b", "tolstoy");

        var sb = new StringBuilder(t.Length * 2);
        for (int i = 0; i < t.Length; i++)
        {
            char c = t[i];
            var mapped = c switch
            {
                'а' => "a",
                'б' => "b",
                'в' => "v",
                'г' => "g",
                'д' => "d",
                'е' or 'ё' => "e",
                'ж' => "zh",
                'з' => "z",
                'и' => "i",
                'й' => "y",
                'к' => "k",
                'л' => "l",
                'м' => "m",
                'н' => "n",
                'о' => "o",
                'п' => "p",
                'р' => "r",
                'с' => "s",
                'т' => "t",
                'у' => "u",
                'ф' => "f",
                'х' => "kh",
                'ц' => "ts",
                'ч' => "ch",
                'ш' => "sh",
                'щ' => "shch",
                'ъ' or 'ь' => "",
                'ы' => "y",
                'э' => "e",
                'ю' => "yu",
                'я' => "ya",
                _ => c.ToString()
            };
            sb.Append(mapped);
        }
        return sb.ToString();
    }

    public static double CalculateTitleSimilarity(string? titleA, string? titleB)
    {
        var a = NormalizeTitle(titleA);
        var b = NormalizeTitle(titleB);
        if (a is null || b is null) return 0.0;
        return SimilarityOfNormalized(a, b);
    }

    /// <summary>
    /// Similarity for a pair that is already normalized. TitlePairScore normalizes both names
    /// before comparing, so re-normalizing here would allocate two throwaway strings per pair.
    /// </summary>
    private static double SimilarityOfNormalized(string a, string b)
    {
        if (a == b) return 1.0;

        int maxLen = Math.Max(a.Length, b.Length);
        if (maxLen == 0) return 1.0;

        int distance = LevenshteinDistance(a, b);
        double levenshteinSim = 1.0 - (double)distance / maxLen;
        double diceSim = DiceCoefficient(a, b);

        return Math.Max(levenshteinSim, diceSim);
    }

    public static int LevenshteinDistance(string s, string t)
    {
        if (string.IsNullOrEmpty(s)) return t?.Length ?? 0;
        if (string.IsNullOrEmpty(t)) return s.Length;

        int n = s.Length;
        int m = t.Length;
        int[] d = new int[m + 1];

        for (int j = 0; j <= m; j++) d[j] = j;

        for (int i = 1; i <= n; i++)
        {
            int prevDiag = d[0];
            d[0] = i;
            char sc = s[i - 1];

            for (int j = 1; j <= m; j++)
            {
                int temp = d[j];
                int cost = sc == t[j - 1] ? 0 : 1;
                d[j] = Math.Min(Math.Min(d[j] + 1, d[j - 1] + 1), prevDiag + cost);
                prevDiag = temp;
            }
        }

        return d[m];
    }

    public static double DiceCoefficient(string s, string t)
    {
        if (s == t) return 1.0;
        if (s.Length < 2 || t.Length < 2) return 0.0;

        // Sorted stack buffer instead of a HashSet: titles are short, and this keeps the
        // per-comparison allocation at zero on the matching hot path.
        int sCount = s.Length - 1;
        Span<int> sBigrams = sCount <= 128 ? stackalloc int[sCount] : new int[sCount];
        for (int i = 0; i < sCount; i++)
        {
            sBigrams[i] = (s[i] << 16) | s[i + 1];
        }
        sBigrams.Sort();

        int matches = 0;
        for (int i = 0; i < t.Length - 1; i++)
        {
            if (sBigrams.BinarySearch((t[i] << 16) | t[i + 1]) >= 0)
            {
                matches++;
            }
        }

        int maxBigrams = Math.Max(s.Length - 1, t.Length - 1);
        return maxBigrams > 0 ? (double)matches / maxBigrams : 0.0;
    }

    private static bool IsNoiseOnlyDifference(string a, string b)
    {
        var longer = a.Length >= b.Length ? a : b;
        var shorter = a.Length < b.Length ? a : b;

        var remainder = longer.Replace(shorter, string.Empty);
        if (remainder.Length == 0) return true;

        if (remainder.All(char.IsDigit)) return true;

        var cleaned = remainder;
        foreach (var noise in NoiseWords)
        {
            cleaned = cleaned.Replace(noise, string.Empty);
        }

        return cleaned.All(char.IsDigit);
    }

    public static bool Is100PercentTitleMatch(string? titleA, string? titleB)
    {
        if (string.IsNullOrWhiteSpace(titleA) || string.IsNullOrWhiteSpace(titleB)) return false;
        var a = NormalizeTitle(titleA);
        var b = NormalizeTitle(titleB);
        return a is not null && a == b;
    }

    public static bool Is100PercentTitleMatch(MediaItem item, ExternalMediaDto candidate)
    {
        foreach (var itemName in ItemTitles(item))
        {
            if (string.IsNullOrWhiteSpace(itemName)) continue;
            foreach (var candName in CandidateTitles(candidate))
            {
                if (string.IsNullOrWhiteSpace(candName)) continue;
                if (Is100PercentTitleMatch(itemName, candName)) return true;
            }
        }
        return false;
    }

    public static bool Is100PercentTitleMatch(ExternalMediaDto primary, ExternalMediaDto fallback)
    {
        var primaryTitles = new[] { primary.Title, primary.RomajiTitle, primary.OriginalTitle }
            .Concat(primary.Synonyms ?? [])
            .Where(t => !string.IsNullOrWhiteSpace(t));

        var fallbackTitles = new[] { fallback.Title, fallback.RomajiTitle, fallback.OriginalTitle }
            .Concat(fallback.Synonyms ?? [])
            .Where(t => !string.IsNullOrWhiteSpace(t));

        foreach (var pt in primaryTitles)
        {
            foreach (var ft in fallbackTitles)
            {
                if (Is100PercentTitleMatch(pt, ft)) return true;
            }
        }
        return false;
    }

    public static double MaxTitleSimilarity(MediaItem item, ExternalMediaDto candidate)
    {
        double max = 0.0;
        foreach (var it in ItemTitles(item))
        {
            if (string.IsNullOrWhiteSpace(it)) continue;
            foreach (var ct in CandidateTitles(candidate))
            {
                if (string.IsNullOrWhiteSpace(ct)) continue;
                var sim = CalculateTitleSimilarity(it, ct);
                if (sim > max) max = sim;
            }
        }
        return max;
    }

    public static double MaxTitleSimilarity(ExternalMediaDto primary, ExternalMediaDto fallback)
    {
        var primaryTitles = new[] { primary.Title, primary.RomajiTitle, primary.OriginalTitle }
            .Concat(primary.Synonyms ?? [])
            .Where(t => !string.IsNullOrWhiteSpace(t));

        var fallbackTitles = new[] { fallback.Title, fallback.RomajiTitle, fallback.OriginalTitle }
            .Concat(fallback.Synonyms ?? [])
            .Where(t => !string.IsNullOrWhiteSpace(t));

        double max = 0.0;
        foreach (var pt in primaryTitles)
        {
            foreach (var ft in fallbackTitles)
            {
                var sim = CalculateTitleSimilarity(pt, ft);
                if (sim > max) max = sim;
            }
        }
        return max;
    }

    private static bool HasHomonymConflict(ScoredCandidate target, IReadOnlyList<ScoredCandidate> allScored)
    {
        var targetNorm = NormalizeTitle(target.Candidate.Title) ?? NormalizeTitle(target.Candidate.RomajiTitle);
        if (targetNorm is null)
        {
            return false;
        }

        foreach (var other in allScored)
        {
            if (ReferenceEquals(target, other)) continue;
            if (other.Score < ReviewScore) continue;

            var otherNorm = NormalizeTitle(other.Candidate.Title) ?? NormalizeTitle(other.Candidate.RomajiTitle);
            if (otherNorm is null || targetNorm != otherNorm) continue;

            if (!AreMirroredCopies(target.Candidate, other.Candidate))
            {
                return true;
            }
        }

        return false;
    }

    private static bool AreMirroredCopies(ExternalMediaDto a, ExternalMediaDto b)
    {
        if (string.IsNullOrWhiteSpace(a.ExternalSource) ||
            string.IsNullOrWhiteSpace(b.ExternalSource) ||
            string.Equals(a.ExternalSource, b.ExternalSource, StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var authorA = NormalizeTitle(a.Author) ?? NormalizeTitle(a.Studio);
        var authorB = NormalizeTitle(b.Author) ?? NormalizeTitle(b.Studio);
        if (authorA is not null && authorB is not null && authorA != authorB)
        {
            return false;
        }

        if (a.ReleaseYear is > 0 && b.ReleaseYear is > 0 && Math.Abs(a.ReleaseYear.Value - b.ReleaseYear.Value) > 1)
        {
            return false;
        }

        var formatA = ResolveCandidateMangaFormat(a);
        var formatB = ResolveCandidateMangaFormat(b);
        if ((formatA is "manhwa" && formatB is "manga") || (formatA is "manga" && formatB is "manhwa"))
        {
            return false;
        }

        return true;
    }

    private static string? ResolveItemMangaFormat(MediaItem item)
    {
        if (item is Manga manga && !string.IsNullOrWhiteSpace(manga.Format))
        {
            var f = manga.Format.Trim().ToLowerInvariant();
            if (f is "manhwa" or "manga" or "manhua" or "oel") return f;
        }

        if (!string.IsNullOrWhiteSpace(item.CountryOfOrigin))
        {
            return MangaFormats.FromCountryOfOrigin(item.CountryOfOrigin);
        }

        return null;
    }

    private static string? ResolveCandidateMangaFormat(ExternalMediaDto candidate)
    {
        if (!string.IsNullOrWhiteSpace(candidate.MangaFormat))
        {
            var mf = candidate.MangaFormat.Trim().ToLowerInvariant();
            if (mf is "manhwa" or "manga" or "manhua" or "oel") return mf;
        }

        if (!string.IsNullOrWhiteSpace(candidate.Format))
        {
            var f = candidate.Format.Trim().ToLowerInvariant();
            if (f is "manhwa" or "manga" or "manhua" or "oel") return f;
        }

        if (!string.IsNullOrWhiteSpace(candidate.CountryOfOrigin))
        {
            return MangaFormats.FromCountryOfOrigin(candidate.CountryOfOrigin);
        }

        return null;
    }

    /// <summary>Chapters, pages or episodes; only titles of the same length get the bonus.</summary>
    private static bool CountsAreClose(int? itemCount, int? candidateCount)
    {
        if (itemCount is not > 0 || candidateCount is not > 0)
        {
            return false;
        }

        var ratio = Math.Min(itemCount.Value, candidateCount.Value) / (double)Math.Max(itemCount.Value, candidateCount.Value);
        return ratio >= 0.8;
    }

    private static int? ItemCount(MediaItem item) => item switch
    {
        Manga manga => manga.TotalChapters,
        Book book => book.TotalPages,
        TvShow show => show.Seasons?.Sum(season => season.TotalEpisodes) is int total && total > 0 ? total : null,
        _ => null,
    };

    private static int? CandidateCount(ExternalMediaDto candidate)
    {
        if (candidate.TotalCount is > 0)
        {
            return candidate.TotalCount;
        }

        if (candidate.Chapters is > 0)
        {
            return candidate.Chapters;
        }

        return candidate.Seasons is { Count: > 0 } seasons
            ? seasons.Select(season => season.TotalEpisodes).Where(count => count > 0).Sum()
            : null;
    }
}
