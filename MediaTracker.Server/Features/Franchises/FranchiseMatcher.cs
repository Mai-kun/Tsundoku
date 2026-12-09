using System.Text.RegularExpressions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Media.MediaContract;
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

internal sealed partial class FranchiseMatcher(
    IReadOnlyList<MediaItem> library,
    IEnumerable<FranchiseBlacklistEntry> blacklist)
{
    private static readonly FranchiseService Titles = new();
    private static readonly HashSet<string> SeriesEdges = new(StringComparer.OrdinalIgnoreCase)
    {
        "PREQUEL", "SEQUEL", "PARENT", "SIDE_STORY", "SPIN_OFF", "SUMMARY",
        "COLLECTION", "GAME_SERIES", "BOOK_SERIES", "SERIES",
    };

    private readonly Dictionary<Guid, Facts> _facts = library.ToDictionary(item => item.Id, BuildFacts);
    private readonly HashSet<(string Type, string Source, Guid Rejected)> _blacklist = blacklist
        .Select(row => (row.MediaType, row.SourceKey, Guid.Parse(row.RejectedItemId)))
        .ToHashSet();

    [GeneratedRegex(@"[\s,.:;–—-]+(?:(?:vol(?:ume)?\.?|book|part|tome|cycle|том|книга|часть)\s*|#\s*)?\d+(?:\s*\([^)]*\))?\s*$",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex NumberedTitle();

    [GeneratedRegex(@"[\p{L}\p{Nd}]+", RegexOptions.CultureInvariant)]
    private static partial Regex TitleWord();

    private sealed record Facts(
        MediaItem Item,
        string Category,
        HashSet<string> Names,
        HashSet<string> Roots,
        string? Author,
        string? SeriesTitle,
        string[] TitleWords,
        HashSet<(string Source, string Id)> Sources,
        IReadOnlyList<ExternalRelationDto> Relations);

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

        var roots = alternatives
            .Select(name => Titles.ExtractBaseTitle(NumberedTitle().Replace(name.Trim(), "").TrimEnd()))
            .OfType<string>()
            .Where(root => root.Length >= 4)
            .ToHashSet(StringComparer.Ordinal);

        return new Facts(
            item,
            Category(item),
            alternatives.Select(FranchiseService.NormalizeKey).ToHashSet(StringComparer.Ordinal),
            roots,
            item is Book book ? FranchiseService.NormalizeKey(book.Author) : null,
            item is Book { SeriesTitle: { } series }
                ? FranchiseService.NormalizeKey(NumberedTitle().Replace(series, "")) : null,
            item is Book ? TitleWord().Matches(item.Title.ToLowerInvariant()).Select(word => word.Value).ToArray() : [],
            LinkedSourceCatalog.GetFor(item)
                .Where(source => !string.IsNullOrWhiteSpace(source.ExternalId))
                .Select(source => (MediaMerger.NormalizeSourceKey(source.Source), source.ExternalId.Trim().ToLowerInvariant()))
                .ToHashSet(),
            RelatedMediaCache.Deserialize(item.RelatedMediaJson, item.RelatedSource));
    }

    public IEnumerable<FranchiseCandidate> Find(IReadOnlySet<Guid>? seeds)
    {
        var seededCategories = seeds is null
            ? null
            : _facts.Values.Where(facts => seeds.Contains(facts.Item.Id)).Select(facts => facts.Category).ToHashSet();
        foreach (var category in _facts.Values.GroupBy(facts => facts.Category))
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

            var matches = new List<(Guid First, Guid Second, Evidence Evidence)>();
            for (var i = 0; i < items.Length; i++)
            for (var j = i + 1; j < items.Length; j++)
            {
                var first = items[i];
                var second = items[j];
                if (first.Item.FranchiseId is not null && second.Item.FranchiseId is not null) continue;
                if (Match(first, second) is { } evidence)
                    matches.Add((first.Item.Id, second.Item.Id, evidence));
            }

            foreach (var edge in matches.OrderByDescending(match => match.Evidence.Confidence))
            {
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

    public IReadOnlyList<FranchiseRecommendationDto> Recommend(
        Guid franchiseId,
        IReadOnlyList<MediaItem> members,
        IReadOnlyList<FranchiseSuggestionDto> dismissed)
    {
        var category = Category(members[0]);
        var memberIds = members.Select(member => member.Id).ToHashSet();
        var dismissedByItem = dismissed
            .Where(suggestion => suggestion.MediaType == category &&
                (suggestion.TargetFranchiseId == franchiseId || suggestion.MemberItemIds.Any(memberIds.Contains)))
            .SelectMany(suggestion => suggestion.MemberItemIds.Select(id => (Id: id, Suggestion: suggestion)))
            .ToLookup(pair => pair.Id, pair => pair.Suggestion);
        var recommendations = new List<FranchiseRecommendationDto>();
        foreach (var facts in _facts.Values)
        {
            if (facts.Category != category || memberIds.Contains(facts.Item.Id) ||
                members.Any(member => IsBlocked(member, facts.Item, category))) continue;
            var evidence = members.Select(member => Match(_facts[member.Id], facts))
                .OfType<Evidence>().MaxBy(match => match.Confidence);
            if (evidence is null && dismissedByItem[facts.Item.Id].MaxBy(s => s.MatchConfidence) is { } prior)
                evidence = new Evidence(prior.MatchConfidence, prior.EvidenceSummary);
            if (evidence is not null)
                recommendations.Add(new(facts.Item.Id, facts.Item.Title, facts.Item.CoverUrl, evidence.Confidence, evidence.Summary));
        }
        return recommendations.OrderByDescending(recommendation => recommendation.MatchConfidence)
            .ThenBy(recommendation => recommendation.Title, StringComparer.OrdinalIgnoreCase).ToArray();
    }

    private bool IsBlocked(MediaItem first, MediaItem second, string type) =>
        Against(first, second.Id, type) || Against(second, first.Id, type);

    private bool Against(MediaItem item, Guid candidate, string type) =>
        _blacklist.Contains((type, ItemKey(item.Id), candidate)) ||
        item.FranchiseId is { } groupId && _blacklist.Contains((type, FranchiseKey(groupId), candidate));

    private static Evidence? Match(Facts first, Facts second)
    {
        var relation = FindEdge(first, second) ?? FindEdge(second, first);
        if (relation is not null) return new Evidence(100, $"Provider relation: {relation}");

        if (first.Category == "book")
        {
            if (first.Author is not { Length: > 0 } author || author != second.Author ||
                author is "unknown" or "unknownauthor" or "неизвестен" or "неизвестныйавтор") return null;
            if (first.SeriesTitle is { Length: > 0 } series && series == second.SeriesTitle)
                return new Evidence(98, "Same author and provider series title");
            if (first.Roots.Any(root => root.Length >= 6 && second.Roots.Contains(root)) &&
                !first.Names.Overlaps(second.Names))
                return new Evidence(93, "Same author and numbered or subtitled series");
            if (!first.Names.Overlaps(second.Names) && StrongBookPrefix(first.TitleWords, second.TitleWords))
                return new Evidence(90, "Same author and distinctive book title prefix");
            return null;
        }

        if (first.Names.Overlaps(second.Names)) return null;
        if (first.Roots.Any(root => root.Length >= 6 && second.Roots.Contains(root)))
            return new Evidence(90, "Shared base title with distinct part titles");
        if (first.Category is "anime" or "manga" &&
            (HasTitlePrefix(first, second) || HasTitlePrefix(second, first)))
            return new Evidence(86, "Shared title prefix across original or alternate titles");
        return null;
    }

    private static bool HasTitlePrefix(Facts first, Facts second) =>
        first.Roots.Any(root => root.Length >= 7 && second.Roots.Any(candidate =>
            candidate.Length > root.Length && candidate.StartsWith(root, StringComparison.Ordinal)));

    private static bool StrongBookPrefix(string[] first, string[] second)
    {
        var significantWords = 0;
        var significantLength = 0;
        for (var index = 0; index < Math.Min(first.Length, second.Length) && first[index] == second[index]; index++)
        {
            var word = first[index];
            if (word.Length < 3 || word is "the" or "and" or "with" or "book" or "книга" or "том") continue;
            significantWords++;
            significantLength += word.Length;
        }
        return significantWords >= 2 && significantLength >= 10;
    }

    private static string? FindEdge(Facts from, Facts to)
    {
        foreach (var relation in from.Relations)
        {
            if (relation.Media is not { } media) continue;
            var source = MediaMerger.NormalizeSourceKey(media.ExternalSource ?? from.Item.RelatedSource ?? "");
            if (!SeriesEdges.Contains(relation.RelationType) &&
                !(from.Category == "game" && relation.RelationType.Equals("OTHER", StringComparison.OrdinalIgnoreCase) && source == "rawg"))
                continue;
            var relatedType = media.Type?.ToLowerInvariant() switch
            {
                "tv" => "tvshow",
                "novel" or "ranobe" or "light_novel" => "book",
                var type => type,
            };
            if (!string.IsNullOrEmpty(relatedType) && relatedType != from.Category &&
                !(from.Category == "anime" && relatedType is "tvshow" or "movie"))
                continue;
            var id = media.ExternalId?.Trim().ToLowerInvariant();
            if (id is { Length: > 0 } && source.Length > 0 && to.Sources.Contains((source, id)))
                return relation.RelationType;
            if (new[] { media.Title, media.OriginalTitle, media.RomajiTitle }
                .Select(FranchiseService.NormalizeKey).Any(name => name.Length > 0 && to.Names.Contains(name)))
                return relation.RelationType;
        }
        return null;
    }
}
