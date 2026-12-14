using System.Globalization;
using System.Text.RegularExpressions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Media.GetCreatorSummary;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence.Franchises;

namespace MediaTracker.Server.Features.Franchises;

internal sealed record FranchiseBlacklistEntry(string MediaType, string SourceKey, string RejectedItemId);

internal sealed record FranchiseCandidate(
    Guid? TargetFranchiseId,
    string MediaType,
    IReadOnlyList<Guid> MemberIds,
    int Confidence,
    string Evidence);

internal sealed partial class FranchiseMatcher
{
    private static readonly FranchiseService Titles = new();
    private static readonly HashSet<string> GenericBases = new(StringComparer.Ordinal)
    {
        "series", "book", "volume", "chapter", "part", "season", "anime", "manga", "manhwa",
        "книга", "глава", "часть", "сезон", "манга", "манхва", "серия",
        "villain", "villains", "the villain", "the villains", "злодей", "злодея", "злодеи", "злодеев",
        "siren", "sirens", "the siren", "the sirens", "сирена", "сирены", "сирен",
        "dites", "дети", "детей", "дитя",
    };

    private readonly Dictionary<Guid, Facts> _facts;
    private readonly HashSet<(string Type, string Source, Guid Rejected)> _blacklist;
    private readonly Dictionary<(string Category, string Name), Guid> _uniqueNames;
    private readonly Dictionary<(string Category, string Source, string Id), Guid?> _knownIdentities;

    public FranchiseMatcher(IReadOnlyList<MediaItem> library, IEnumerable<FranchiseBlacklistEntry> blacklist)
    {
        _facts = library.ToDictionary(item => item.Id, BuildFacts);
        _blacklist = blacklist.Select(row => (row.MediaType, row.SourceKey, Guid.Parse(row.RejectedItemId))).ToHashSet();
        _uniqueNames = _facts.Values.SelectMany(facts =>
                facts.Names.Select(name => (facts.Category, Name: name, facts.Item.Id)))
            .GroupBy(entry => (entry.Category, entry.Name))
            .Where(entries => entries.Count() == 1)
            .ToDictionary(entries => entries.Key, entries => entries.Single().Id);
        _knownIdentities = _facts.Values.SelectMany(facts => facts.Sources.Select(identity =>
                (facts.Category, identity.Source, identity.Id, MediaId: facts.Item.Id)))
            .GroupBy(entry => (entry.Category, entry.Source, entry.Id))
            .ToDictionary(entries => entries.Key, entries => entries.Count() == 1 ? (Guid?)entries.Single().MediaId : null);
    }

    [GeneratedRegex(@"[\s,.:;–—-]+(?:(?:(?:vol(?:ume)?\.?|book|part|tome|cycle|season|episode|том|книга|часть|сезон)\s*|#\s*)(?:\d+|[IVXLCDM]+)|\d{1,3}|(?-i:[IVXLCDM]+)|\d+(?:st|nd|rd|th)\s+season|final\s+season)(?:\s*\([^)]*\))?\s*$",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex NumberedTitle();

    [GeneratedRegex(@":\s*(?=\S)|\s+[–—/-]\s+(?=\S)", RegexOptions.CultureInvariant)]
    private static partial Regex SubtitleSeparator();

    [GeneratedRegex(@"[\p{L}\p{Nd}]+", RegexOptions.CultureInvariant)]
    private static partial Regex TitleWord();

    private sealed record Facts(
        MediaItem Item,
        string Category,
        HashSet<string> Names,
        Dictionary<string, bool> Roots,
        string? Author,
        string? SeriesTitle,
        HashSet<(string Source, string Id)> Sources,
        IReadOnlyList<StructuralRelation> Relations);

    private sealed record StructuralRelation(
        string Kind, string Source, string Id, int? ReleaseYear, IReadOnlyList<string> Names);

    private sealed record Evidence(int Confidence, string Summary);

    private sealed class Cluster(Facts initial)
    {
        public List<Facts> Members { get; } = [initial];
        public Guid? FranchiseId => Members[0].Item.FranchiseId;
        public Evidence? Match { get; set; }
    }

    internal static string Category(MediaItem item) => AggregatorTypes.Resolve(item);

    internal static string GroupName(MediaItem item)
    {
        var title = NumberedTitle().Replace(item.Title, "").TrimEnd();
        if (Titles.InferFranchiseName(title) is { } inferred) return inferred;
        return MediaMetadataApplier.DeserializeAltTitles(item.AltTitles).Append(title)
            .Where(name => !string.IsNullOrWhiteSpace(name))
            .MinBy(name => name.Length) ?? item.Title;
    }

    internal static string FranchiseKey(Guid id) => $"franchise:{id:D}";

    internal static string ItemKey(Guid id) => $"item:{id:D}";

    private static Facts BuildFacts(MediaItem item)
    {
        var alternatives = new[] { item.Title, item.OriginalTitle, item switch
        {
            Manga manga => manga.RomajiTitle,
            Movie movie => movie.RomajiTitle,
            TvShow show => show.RomajiTitle,
            _ => null,
        } }.Concat(MediaMetadataApplier.DeserializeAltTitles(item.AltTitles))
            .OfType<string>().Where(name => !string.IsNullOrWhiteSpace(name)).ToArray();

        var roots = new Dictionary<string, bool>(StringComparer.Ordinal);
        foreach (var name in alternatives)
        {
            var title = name.Trim();
            var separator = SubtitleSeparator().Match(title);
            var hasSubtitle = separator.Success && separator.Index > 2;
            var prefix = hasSubtitle ? title[..separator.Index] : title;
            var root = NumberedTitle().Replace(prefix, "");
            AddSeriesRoot(roots, NormalizeWords(root), hasSubtitle || root != prefix);
        }

        string? seriesTitle = null;
        if (item is Book book && !string.IsNullOrWhiteSpace(book.SeriesTitle))
        {
            var title = book.SeriesTitle.Trim();
            var prefix = NumberedTitle().Replace(title, "");
            seriesTitle = NormalizeWords(prefix);
            if (prefix != title)
            {
                AddSeriesRoot(roots, seriesTitle, marked: true);
            }
        }

        var author = item switch { Book bookItem => bookItem.Author, Manga manga => manga.Author, _ => null };
        var authorKey = GetCreatorSummaryHandler.IsPlaceholderName(author) ? null : NormalizeWords(author!);
        var category = Category(item);

        return new Facts(
            item,
            category,
            alternatives.Select(FranchiseService.NormalizeKey).ToHashSet(StringComparer.Ordinal),
            roots,
            authorKey is "неизвестен" or "неизвестно" ? null : authorKey,
            seriesTitle,
            LinkedSourceCatalog.GetFor(item)
                .Where(source => !string.IsNullOrWhiteSpace(source.ExternalId))
                .Select(source => (MediaMerger.NormalizeSourceKey(source.Source), source.ExternalId.Trim().ToLowerInvariant()))
                .ToHashSet(),
            ReadStructuralRelations(item, category));
    }

    private static string NormalizeWords(string value) =>
        string.Join(' ', TitleWord().Matches(value.ToLowerInvariant()).Select(word => word.Value));

    private static void AddSeriesRoot(Dictionary<string, bool> roots, string root, bool marked)
    {
        if (root.Length >= 4 && !GenericBases.Contains(root))
        {
            roots[root] = marked || roots.GetValueOrDefault(root);
        }
    }

    public IEnumerable<FranchiseCandidate> Find(IReadOnlySet<Guid>? seeds, CancellationToken ct = default) =>
        FindCandidates(_facts.Values, seeds, ct);

    internal bool SupportsProposal(Guid? targetId, string category, IReadOnlyCollection<Guid> ids) =>
        FindCandidates(ids.Distinct().Select(id => _facts.GetValueOrDefault(id)).OfType<Facts>().ToArray(), null)
            .Any(candidate => candidate.TargetFranchiseId == targetId &&
                candidate.MediaType == category && candidate.MemberIds.Count == ids.Count);

    private IEnumerable<FranchiseCandidate> FindCandidates(
        IReadOnlyCollection<Facts> cohort, IReadOnlySet<Guid>? seeds, CancellationToken ct = default)
    {
        var seededCategories = seeds is null
            ? null
            : cohort.Where(facts => seeds.Contains(facts.Item.Id)).Select(facts => facts.Category).ToHashSet();
        foreach (var category in cohort.GroupBy(facts => facts.Category))
        {
            if (seededCategories is not null && !seededCategories.Contains(category.Key)) continue;
            var items = category.OrderBy(facts => facts.Item.Id).ToArray();
            var byMember = new Dictionary<Guid, Cluster>();
            foreach (var set in items.Where(facts => facts.Item.FranchiseId is not null)
                         .GroupBy(facts => facts.Item.FranchiseId!.Value))
            {
                var cluster = new Cluster(set.First());
                cluster.Members.AddRange(set.Skip(1));
                foreach (var facts in cluster.Members) byMember.Add(facts.Item.Id, cluster);
            }
            foreach (var facts in items.Where(facts => facts.Item.FranchiseId is null))
                byMember.Add(facts.Item.Id, new Cluster(facts));

            // With equal evidence, extend an existing group before pairing its candidates
            // separately. Otherwise UUID order can let a rejected neighbor claim a valid member.
            foreach (var edge in FindMatches(items, ct).OrderByDescending(match => match.Evidence.Confidence)
                         .ThenByDescending(match => _facts[match.First].Item.FranchiseId.HasValue ||
                             _facts[match.Second].Item.FranchiseId.HasValue)
                         .ThenBy(match => match.First).ThenBy(match => match.Second))
            {
                ct.ThrowIfCancellationRequested();
                var first = byMember[edge.First];
                var second = byMember[edge.Second];
                if (ReferenceEquals(first, second) || (first.FranchiseId is not null && second.FranchiseId is not null))
                    continue;
                if (first.Members.Any(a => second.Members.Any(b => IsBlocked(a.Item, b.Item, category.Key))))
                    continue;
                if (second.FranchiseId is not null) (first, second) = (second, first);
                first.Members.AddRange(second.Members);
                first.Match = edge.Evidence;
                foreach (var member in second.Members) byMember[member.Item.Id] = first;
            }

            foreach (var cluster in byMember.Values.Distinct())
            {
                if (cluster.Match is not { } match) continue;
                var members = cluster.Members.Select(facts => facts.Item.Id).Order().ToArray();
                if (seeds is not null && !members.Any(seeds.Contains)) continue;
                yield return new FranchiseCandidate(cluster.FranchiseId, category.Key, members, match.Confidence, match.Summary);
            }
        }
    }

    // Preserve all edges of a seeded category. An incoming relation or an unseeded
    // bridge can change which group wins. Match still validates each possible pair.
    private IEnumerable<(Guid First, Guid Second, Evidence Evidence)> FindMatches(
        Facts[] items, CancellationToken ct)
    {
        var cohort = items.Select(facts => facts.Item.Id).ToHashSet();
        var matches = new Dictionary<(Guid First, Guid Second), Evidence>();
        var marked = new Dictionary<(string Root, string? Author), List<Facts>>();
        foreach (var facts in items)
        {
            ct.ThrowIfCancellationRequested();
            foreach (var relation in facts.Relations)
            {
                if (relation is { Source.Length: > 0, Id.Length: > 0 } &&
                    _knownIdentities.TryGetValue((facts.Category, relation.Source, relation.Id), out var bound))
                {
                    if (bound is { } id && cohort.Contains(id)) Check(facts, _facts[id]);
                    continue;
                }
                foreach (var name in relation.Names)
                {
                    var target = _uniqueNames.GetValueOrDefault((facts.Category, name));
                    if (cohort.Contains(target)) Check(facts, _facts[target]);
                }
            }

            foreach (var key in Keys(facts, markedOnly: true))
            {
                if (!marked.TryGetValue(key, out var group)) marked[key] = group = [];
                group.Add(facts);
            }
        }

        foreach (var facts in items)
        {
            ct.ThrowIfCancellationRequested();
            foreach (var key in Keys(facts, markedOnly: false))
                if (marked.TryGetValue(key, out var group))
                    foreach (var partner in group) Check(facts, partner);
        }

        return matches.Select(entry => (entry.Key.First, entry.Key.Second, entry.Value));

        void Check(Facts first, Facts second)
        {
            if (ReferenceEquals(first, second) || first.Item.FranchiseId.HasValue && second.Item.FranchiseId.HasValue) return;
            if (first.Item.Id.CompareTo(second.Item.Id) > 0) (first, second) = (second, first);
            var key = (first.Item.Id, second.Item.Id);
            if (!matches.ContainsKey(key) && Match(first, second) is { } evidence) matches.Add(key, evidence);
        }

        // A non-provider match requires a marked root on one side and either
        // the same author or an exact series title equal to that root on both.
        static IEnumerable<(string Root, string? Author)> Keys(Facts item, bool markedOnly)
        {
            foreach (var (root, isMarked) in item.Roots)
            {
                if (markedOnly && !isMarked) continue;
                if (item.Author is { Length: > 0 }) yield return (root, item.Author);
                if (item.SeriesTitle == root) yield return (root, null);
            }
        }
    }

    public IReadOnlyList<FranchiseRecommendationDto> Recommend(
        Guid franchiseId,
        IReadOnlyList<MediaItem> members,
        IReadOnlyList<FranchiseSuggestionDto> dismissed,
        IReadOnlyList<string>? blurredSources = null)
    {
        var category = Category(members[0]);
        var memberIds = members.Select(member => member.Id).ToHashSet();
        var dismissedByItem = ValidDismissals(franchiseId, category, memberIds, dismissed)
            .ToLookup(pair => pair.Id, pair => pair.Evidence);
        var recommendations = new List<FranchiseRecommendationDto>();
        foreach (var facts in _facts.Values)
        {
            if (facts.Category != category || memberIds.Contains(facts.Item.Id) ||
                members.Any(member => IsBlocked(member, facts.Item, category))) continue;
            var evidence = members.Select(member => Match(_facts[member.Id], facts))
                .OfType<Evidence>().MaxBy(match => match.Confidence);
            evidence ??= dismissedByItem[facts.Item.Id].MaxBy(match => match.Confidence);
            if (evidence is not null)
                recommendations.Add(new(facts.Item.Id, facts.Item.Title, facts.Item.CoverUrl, evidence.Confidence, evidence.Summary)
                {
                    IsCoverBlurred = CoverBlurSettings.IsBlurred(facts.Item, blurredSources),
                });
        }
        return recommendations.OrderByDescending(recommendation => recommendation.MatchConfidence)
            .ThenBy(recommendation => recommendation.Title, StringComparer.OrdinalIgnoreCase).ToArray();
    }

    private IEnumerable<(Guid Id, Evidence Evidence)> ValidDismissals(
        Guid franchiseId, string category, IReadOnlySet<Guid> members, IReadOnlyList<FranchiseSuggestionDto> dismissed)
    {
        foreach (var prior in dismissed.Where(suggestion => suggestion.MediaType == category &&
                     (suggestion.TargetFranchiseId == franchiseId || suggestion.MemberItemIds.Any(members.Contains))))
        {
            var cohort = prior.MemberItemIds.Union(members).Select(id => _facts.GetValueOrDefault(id)).OfType<Facts>().ToArray();
            foreach (var candidate in FindCandidates(cohort, null).Where(candidate => candidate.TargetFranchiseId == franchiseId))
            {
                var evidence = new Evidence(candidate.Confidence, candidate.Evidence);
                foreach (var id in candidate.MemberIds.Where(id => !members.Contains(id)))
                {
                    yield return (id, evidence);
                }
            }
        }
    }

    private bool IsBlocked(MediaItem first, MediaItem second, string type) =>
        Against(first, second.Id, type) || Against(second, first.Id, type);

    private bool Against(MediaItem item, Guid candidate, string type) =>
        _blacklist.Contains((type, ItemKey(item.Id), candidate)) ||
        item.FranchiseId is { } groupId && _blacklist.Contains((type, FranchiseKey(groupId), candidate));

    private Evidence? Match(Facts first, Facts second)
    {
        if (first.Category != second.Category) return null;

        var relation = FindEdge(first, second) ?? FindEdge(second, first);
        if (relation is not null) return new Evidence(100, $"Provider relation: {relation}");

        if (first.Names.Overlaps(second.Names)) return null;
        var sameAuthor = first.Author is { Length: > 0 } && first.Author == second.Author;
        var sameSeries = first.SeriesTitle is { Length: > 0 } && first.SeriesTitle == second.SeriesTitle;
        foreach (var (root, firstMarked) in first.Roots)
        {
            if (!second.Roots.TryGetValue(root, out var secondMarked) || (!firstMarked && !secondMarked)) continue;
            if (sameSeries && first.SeriesTitle == root)
                return new Evidence(98, "Exact provider series title and distinct numbered or subtitled parts");
            if (sameAuthor)
                return new Evidence(93, "Same author and exact numbered or subtitled series base");
        }

        return null;
    }

    private static IReadOnlyList<StructuralRelation> ReadStructuralRelations(MediaItem item, string category)
    {
        var result = new List<StructuralRelation>();
        foreach (var relation in RelatedMediaCache.Deserialize(item.RelatedMediaJson, item.RelatedSource))
        {
            var media = relation.Media;
            var relatedType = media.Type?.ToLowerInvariant() switch
            {
                "tv" => "tvshow",
                "novel" or "ranobe" or "light_novel" or "web_novel" => "book",
                var type => type,
            };
            if (!string.IsNullOrEmpty(relatedType) && relatedType != category &&
                !(category == "anime" && relatedType is "tvshow" or "movie"))
                continue;

            var kind = relation.RelationType.Replace('-', '_').Replace(' ', '_');
            var source = MediaMerger.NormalizeSourceKey(media.ExternalSource ?? item.RelatedSource ?? "");
            var id = LinkedSourceCatalog.NormalizeExternalId(source, media.ExternalId).ToLowerInvariant();
            switch (kind)
            {
                case "PARENT" when source == "anilist":
                    kind = "PARENT_STORY";
                    break;
                case "BELONGS_TO_COLLECTION":
                    kind = RelatedMediaCache.Collection;
                    break;
                case "PREQUEL" or "SEQUEL" or "PARENT_STORY" or "SIDE_STORY" or "SPIN_OFF"
                    or "ALTERNATIVE" or "FULL_STORY" or RelatedMediaCache.Collection:
                    break;
                case RelatedMediaCache.GameSeries when category == "game" && relatedType == "game" && source == "rawg" &&
                    long.TryParse(id, NumberStyles.None, CultureInfo.InvariantCulture, out var rawgId) && rawgId > 0:
                    break;
                default:
                    continue;
            }

            var releaseYear = media.ReleaseYear ?? (DateOnly.TryParseExact(media.ReleaseDate, "yyyy-MM-dd",
                CultureInfo.InvariantCulture, DateTimeStyles.None, out var releaseDate) ? releaseDate.Year : null);
            result.Add(new StructuralRelation(kind, source, id, releaseYear,
                [.. new[] { media.Title, media.OriginalTitle, media.RomajiTitle }
                    .Select(FranchiseService.NormalizeKey).Where(name => name.Length > 0).Distinct()]));
        }

        return result;
    }

    private string? FindEdge(Facts from, Facts to)
    {
        foreach (var relation in from.Relations)
        {
            if (relation is { Source.Length: > 0, Id.Length: > 0 })
            {
                if (_knownIdentities.TryGetValue((from.Category, relation.Source, relation.Id), out var bound))
                {
                    if (bound == to.Item.Id) return relation.Kind;
                    continue;
                }

                if (to.Sources.Any(source => source.Source == relation.Source)) continue;
            }

            var targetYear = to.Item.ReleaseYear ?? to.Item.ReleaseDate?.Year;
            if (relation.ReleaseYear is > 0 && targetYear is > 0 && relation.ReleaseYear != targetYear)
                continue;
            if (relation.Names.Any(name => _uniqueNames.GetValueOrDefault((from.Category, name)) == to.Item.Id))
                return relation.Kind;
        }
        return null;
    }
}
