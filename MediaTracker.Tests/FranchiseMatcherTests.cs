using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class FranchiseMatcherTests
{
    [Fact]
    public void SeedRetainsTransitiveIncomingRelationsAndUnmarkedSeriesBase()
    {
        var first = new Book { Title = "Northern Cycle", Author = "Author A" };
        var bridge = new Book
        {
            Title = "Separate Voyage",
            Author = "Author A",
            AltTitles = MediaMetadataApplier.SerializeAltTitles(["Northern Cycle, Volume 2"]),
        };
        var seed = new Book { Title = "Clouds over Snow", Author = "Author C", ExternalSource = "goodreads", ExternalId = "10" };
        bridge.RelatedMediaJson = RelatedMediaCache.Serialize([Edge("SEQUEL", seed, "book")]);
        var unrelated = new Book { Title = "Northern Cycle, Volume 3", Author = "Author B" };
        var matcher = new FranchiseMatcher([bridge, unrelated, seed, first], []);

        var candidate = Assert.Single(matcher.Find(new HashSet<Guid> { seed.Id }));
        Assert.Equal(new[] { first.Id, bridge.Id, seed.Id }.Order(), candidate.MemberIds);
        Assert.Equal(93, candidate.Confidence);
        Assert.Empty(matcher.Find(new HashSet<Guid> { unrelated.Id }));
        Assert.False(matcher.SupportsProposal(null, "book", [seed.Id, first.Id]));
    }

    [Fact]
    public void TitleFallbackNeedsUniqueCategoryNameAndUnknownProviderId()
    {
        var source = new Movie { Title = "Departure", ExternalSource = "tmdb", ExternalId = "2" };
        var target = new Movie { Title = "Return" };
        var alias = new Movie { Title = "Return" };
        var otherType = new Book { Title = target.Title, Author = "Author A" };
        source.RelatedMediaJson = RelatedMediaCache.Serialize(
        [
            new("SEQUEL", new ExternalMediaDto
            {
                ExternalId = "77", ExternalSource = "tmdb", Title = target.Title, Type = "movie",
            }),
        ]);

        Assert.Single(new FranchiseMatcher([source, target, otherType], []).Find(null));
        Assert.Empty(new FranchiseMatcher([source, target, alias], []).Find(null));

        var duplicateIdentity = new Movie { Title = "Third", ExternalSource = "tmdb", ExternalId = "77" };
        alias.Title = "Fourth";
        alias.ExternalSource = "tmdb";
        alias.ExternalId = "77";
        Assert.Empty(new FranchiseMatcher([source, target, alias, duplicateIdentity], []).Find(null));
    }

    [Fact]
    public void EqualEvidenceKeepsGuidTieOrderWithCompetingEstablishedGroups()
    {
        static Book Part(int number) => new()
        {
            Id = new Guid(number, 0, 0, new byte[8]),
            Title = $"North Wind, Volume {number}",
            Author = "Author A",
            FranchiseId = number == 3 ? null : Guid.NewGuid(),
        };
        var first = Part(1);
        var second = Part(2);
        var seed = Part(3);
        var matcher = new FranchiseMatcher([seed, second, first], []);

        var candidate = Assert.Single(matcher.Find(new HashSet<Guid> { seed.Id }));
        Assert.Equal(first.FranchiseId, candidate.TargetFranchiseId);
        Assert.Equal(new[] { first.Id, seed.Id }, candidate.MemberIds);
    }

    [Fact]
    public void UnrelatedManhwaDoNotGroupThroughVillainTermsOrNonStructuralRelations()
    {
        var first = VillainManhwa("Соблазнить отца злодея", "Злодей: Отец", "11");
        var second = VillainManhwa("Я вошла в семью злодея по контракту", "Злодей: Семья", "12");
        var third = VillainManhwa("Меня растят злодеи", "Злодей: Детство", "13");
        first.RelatedMediaJson = RelatedMediaCache.Serialize(
        [
            Edge("SIMILAR", second, "manga"),
            Edge("RECOMMENDATION", third, "manga"),
        ]);
        second.RelatedMediaJson = RelatedMediaCache.Serialize([Edge("CHARACTER", third, "manga")]);

        Assert.Empty(new FranchiseMatcher([first, second, third], []).Find(null));

        var group = Guid.NewGuid();
        first.FranchiseId = group;
        var obsolete = Dismissed(group, first, second, third);
        Assert.Empty(new FranchiseMatcher([first, second, third], []).Recommend(group, [first], [obsolete]));
    }

    [Theory]
    [InlineData("SEQUEL")]
    [InlineData("PREQUEL")]
    [InlineData("SIDE_STORY")]
    [InlineData("PARENT_STORY")]
    [InlineData("SPIN_OFF")]
    [InlineData("ALTERNATIVE")]
    [InlineData("FULL_STORY")]
    [InlineData("COLLECTION")]
    [InlineData("belongs_to_collection")]
    [InlineData("sequel")]
    [InlineData("side-story")]
    public void ExplicitStructuralEdgesConnectDistinctTitles(string kind)
    {
        var first = new Movie { Title = "Unexpected Journey", ExternalSource = "tmdb", ExternalId = "10" };
        var second = new Movie { Title = "Desolation", ExternalSource = "tmdb", ExternalId = "22" };
        first.RelatedMediaJson = RelatedMediaCache.Serialize([Edge(kind, second, "movie")]);

        var candidate = Assert.Single(new FranchiseMatcher([first, second], []).Find(null));
        Assert.Equal(100, candidate.Confidence);
        Assert.Equal(2, candidate.MemberIds.Count);
    }

    [Theory]
    [InlineData("Villain")]
    [InlineData("Злодей")]
    [InlineData("Siren")]
    [InlineData("Dites")]
    public void GenericSingleTopicCannotServeAsSeriesBase(string topic)
    {
        var first = new Manga { Title = $"{topic}: First Story", Author = "Author A" };
        var second = new Manga { Title = $"{topic}: Unrelated Story", Author = "Author A" };
        Assert.Empty(new FranchiseMatcher([first, second], []).Find(null));
    }

    [Fact]
    public void SummaryIsNotAStructuralEdge()
    {
        var first = new Manga { Title = "First Story", ExternalSource = "anilist", ExternalId = "1" };
        var second = new Manga { Title = "Unrelated Story", ExternalSource = "anilist", ExternalId = "2" };
        first.RelatedMediaJson = RelatedMediaCache.Serialize([Edge("SUMMARY", second, "manga")]);
        Assert.Empty(new FranchiseMatcher([first, second], []).Find(null));
    }

    [Theory]
    [InlineData("GAME_SERIES", "rawg", "19", true)]
    [InlineData("GAME_SERIES", "steam", "19", false)]
    [InlineData("GAME_SERIES", "rawg", "unknown", false)]
    [InlineData("OTHER", "rawg", "19", false)]
    public void RawgRequiresAValidatedSeriesEdge(string kind, string provider, string targetId, bool matches)
    {
        var first = new VideoGame { Title = "One Game", Platform = "PC", ExternalSource = "steam", ExternalId = "1" };
        var second = new VideoGame { Title = "The Other Game", Platform = "PC", ExternalSource = "rawg", ExternalId = "19" };
        first.RelatedSource = provider;
        first.RelatedMediaJson = $$"""[{"id":"{{targetId}}","title":"The Other Game","type":"game","rawRelationType":"{{kind}}"}]""";

        var candidates = new FranchiseMatcher([first, second], []).Find(null);
        if (matches) Assert.Single(candidates); else Assert.Empty(candidates);
    }

    [Fact]
    public void StructuralLinkDoesNotUseAnExactTitleToOverrideAContradictoryProviderIdentity()
    {
        var first = new Movie { Title = "A Story", ExternalSource = "tmdb", ExternalId = "1" };
        var wrongMovie = new Movie { Title = "Desolation", ExternalSource = "tmdb", ExternalId = "22" };
        first.RelatedMediaJson = RelatedMediaCache.Serialize(
        [
            new("COLLECTION", new ExternalMediaDto
            {
                ExternalId = "23", ExternalSource = "tmdb", Title = wrongMovie.Title, Type = "movie",
            }),
        ]);

        Assert.Empty(new FranchiseMatcher([first, wrongMovie], []).Find(null));
    }

    [Fact]
    public void CollectionTitleFallbackRejectsAnUnlinkedRemakeFromAnotherYear()
    {
        var first = new Movie { Title = "A Story", ExternalSource = "tmdb", ExternalId = "1" };
        var remake = new Movie { Title = "Desolation", ReleaseYear = 2024 };
        first.RelatedMediaJson = RelatedMediaCache.Serialize(
        [
            new("COLLECTION", new ExternalMediaDto
            {
                ExternalId = "23", ExternalSource = "tmdb", Title = remake.Title, Type = "movie", ReleaseYear = 1985,
            }),
        ]);

        Assert.Empty(new FranchiseMatcher([first, remake], []).Find(null));
    }

    [Fact]
    public void StrictTitleEvidenceRequiresAFormattedPartAndCorroboration()
    {
        var first = new Book { Title = "Northern Cycle, Volume 1", Author = "Author A" };
        var sequel = new Book { Title = "Northern Cycle: The Second Journey", Author = "Author A" };
        var otherAuthor = new Book { Title = "Northern Cycle, Volume 2", Author = "Author B" };
        var unstructuredFirst = new Book { Title = "Eastern Cycle of Light", Author = "Author A" };
        var unstructuredSecond = new Book { Title = "Eastern Cycle of Darkness", Author = "Author A" };
        var studioOnlyFirst = new TvShow { Title = "Galactic Shores, Season 1", Studio = "Same studio" };
        var studioOnlySecond = new TvShow { Title = "Galactic Shores, Season 2", Studio = "Same studio" };

        var result = Assert.Single(new FranchiseMatcher(
            [first, sequel, otherAuthor, unstructuredFirst, unstructuredSecond, studioOnlyFirst, studioOnlySecond], [])
            .Find(null));
        Assert.Equal(new[] { first.Id, sequel.Id }.Order(), result.MemberIds);
    }

    [Fact]
    public void MatchingSeriesMetadataCanCorroboratePartNumbersWithoutMatchingAuthors()
    {
        var first = new Book { Title = "A Long Road", Author = "Author A", SeriesTitle = "Northern Cycle, Volume 1" };
        var second = new Book { Title = "Last Road", Author = "Author B", SeriesTitle = "Northern Cycle, Volume 2" };
        var unmarked = new Book { Title = "A Different Work", Author = "Author B", SeriesTitle = "Collected Works" };
        var otherUnmarked = new Book { Title = "Unrelated Work", Author = "Author B", SeriesTitle = "Collected Works" };

        var result = Assert.Single(new FranchiseMatcher([first, second, unmarked, otherUnmarked], []).Find(null));
        Assert.Equal(new[] { first.Id, second.Id }.Order(), result.MemberIds);
    }

    [Fact]
    public void DismissedSuggestionsRetainCurrentlySupportedTransitiveRecommendations()
    {
        var group = Guid.NewGuid();
        var member = new Manga { Title = "Opening Arc", FranchiseId = group, ExternalSource = "shikimori", ExternalId = "1" };
        var bridge = new Manga { Title = "Sauntering Tide", ExternalSource = "shikimori", ExternalId = "2" };
        var sequel = new Manga { Title = "Quiet Sunset", ExternalSource = "shikimori", ExternalId = "3" };
        member.RelatedMediaJson = RelatedMediaCache.Serialize([Edge("SEQUEL", bridge, "manga")]);
        bridge.RelatedMediaJson = RelatedMediaCache.Serialize([Edge("SEQUEL", sequel, "manga")]);
        var prior = Dismissed(group, member, bridge, sequel);

        var recommendations = new FranchiseMatcher([member, bridge, sequel], []).Recommend(group, [member], [prior]);
        Assert.Equal(new[] { bridge.Id, sequel.Id }.Order(), recommendations.Select(item => item.MediaId).Order());
        var blacklist = new FranchiseBlacklistEntry("manga", FranchiseMatcher.FranchiseKey(group), bridge.Id.ToString());
        Assert.Empty(new FranchiseMatcher([member, bridge, sequel], [blacklist]).Recommend(group, [member], [prior]));
    }

    private static Manga VillainManhwa(string title, string alias, string id) => new()
    {
        Title = title,
        Author = "Same credited author",
        Format = "manhwa",
        ExternalSource = "shikimori",
        ExternalId = id,
        AltTitles = MediaMetadataApplier.SerializeAltTitles([alias]),
    };

    private static ExternalRelationDto Edge(string kind, MediaItem target, string mediaType) => new(
        kind,
        new ExternalMediaDto
        {
            ExternalId = target.ExternalId ?? "",
            ExternalSource = target.ExternalSource,
            Title = target.Title,
            Type = mediaType,
        });

    private static FranchiseSuggestionDto Dismissed(Guid group, params MediaItem[] items) =>
        new(Guid.NewGuid(), group, "manga", items.Select(item => item.Id).ToArray(),
            90, "Shared base title with distinct part titles", "Dismissed", DateTime.UnixEpoch);
}
