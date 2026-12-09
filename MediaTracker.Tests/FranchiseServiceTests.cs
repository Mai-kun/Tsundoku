using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Persistence.Franchises;
using Xunit;

namespace MediaTracker.Tests;

public class FranchiseServiceTests
{
    private static AppDbContext CreateContext()
    {
        var db = new AppDbContext($"Data Source={Path.Combine(Path.GetTempPath(), $"{Guid.NewGuid():N}.db")}");
        db.Database.EnsureCreated();
        return db;
    }

    private static List<ExternalRelationDto> Relations(string relationType, string targetTitle) =>
    [
        new(relationType, new ExternalMediaDto { ExternalId = "rel-1", Title = targetTitle, Type = "MANGA" }),
    ];

    [Theory]
    [InlineData("Dune: Part One", "Dune")]
    [InlineData("Matrix - Reloaded", "Matrix")]
    [InlineData("Star Wars/New Hope", "Star Wars")]
    [InlineData("Season 2", null)]
    [InlineData("Part 1", null)]
    [InlineData("Abc", null)]
    [InlineData("ABCD: Test", "ABCD")]
    public void InferFranchiseName_ShouldHandlePrefixesAndSuffixes(string title, string? expected)
    {
        var service = new FranchiseService();
        service.InferFranchiseName(title).Should().Be(expected);
    }

    [Theory]
    [InlineData("Noragami Aragoto 2nd Season", "noragamiaragoto")]
    [InlineData("Noragami: Aragoto", "noragami")]
    [InlineData("Клинок, рассекающий демонов: Поезд «Бесконечный»", "клинокрассекающийдемонов")]
    [InlineData("Kimi no Na wa. Movie", "kiminonawa")]
    [InlineData(null, null)]
    public void ExtractBaseTitle_ShouldStripSeasonSuffixesAndSubtitles(string? title, string? expected) =>
        new FranchiseService().ExtractBaseTitle(title).Should().Be(expected);

    [Fact]
    public async Task Accept_ShouldGroupSuggestedCrossLanguagePartsInChronologicalOrder()
    {
        using var db = CreateContext();
        db.MediaItems.AddRange(
            // Season 1 added from Shikimori, in Russian — but its alt titles carry the romaji root.
            new Manga
            {
                Title = "Бездомный бог",
                AltTitles = MediaMetadataApplier.SerializeAltTitles(["Noragami", "Stray God"]),
                ReleaseDate = new DateTime(2014, 1, 5, 0, 0, 0, DateTimeKind.Utc),
            },
            // Season 2 added from AniList, in English/romaji.
            new Manga
            {
                Title = "Noragami Aragoto",
                RomajiTitle = "Noragami Aragoto",
                ReleaseDate = new DateTime(2015, 10, 5, 0, 0, 0, DateTimeKind.Utc),
            });
        await db.SaveChangesAsync();

        var service = new FranchiseGroupingService(db);
        (await service.ScanAsync(default)).SuggestionsCreated.Should().Be(1);
        var pending = (await service.GetSuggestionsAsync(default)).Suggestions.Single();
        (await service.AcceptAsync(pending.Id, default)).IsSuccess.Should().BeTrue();
        var franchises = await db.GetAllFranchisesAsync();
        franchises.Should().ContainSingle(f => f.Name == "Noragami");
        var franchise = franchises.Single();

        var first = db.MediaItems.Single(m => m.Title == "Бездомный бог");
        var second = db.MediaItems.Single(m => m.Title == "Noragami Aragoto");
        first.FranchiseId.Should().Be(franchise.Id);
        second.FranchiseId.Should().Be(franchise.Id);
        first.FranchiseOrder.Should().Be(1);
        second.FranchiseOrder.Should().Be(2);
    }

    [Fact]
    public async Task Scan_ShouldUseCachedSequelGraphAcrossUnrelatedTitles()
    {
        using var db = CreateContext();
        db.MediaItems.AddRange(
            new Manga
            {
                Title = "Alpha Saga",
                RelatedMediaJson = MediaJsonCache.Serialize(Relations("SEQUEL", "Beta Saga")),
            },
            new Manga { Title = "Beta Saga" });
        await db.SaveChangesAsync();

        var service = new FranchiseGroupingService(db);
        (await service.ScanAsync(default)).SuggestionsCreated.Should().Be(1);
        (await service.GetSuggestionsAsync(default)).Suggestions.Single().MatchConfidence.Should().Be(100);
        db.MediaItems.ToList().Should().OnlyContain(item => item.FranchiseId == null);
    }

    [Fact]
    public async Task Scan_ShouldPreserveSeparatelyConfirmedFranchises()
    {
        using var db = CreateContext();
        var splitA = new Franchise { Id = Guid.NewGuid(), Name = "Split A" };
        var splitB = new Franchise { Id = Guid.NewGuid(), Name = "Split B" };
        await db.CreateFranchiseAsync(splitA);
        await db.CreateFranchiseAsync(splitB);

        db.MediaItems.AddRange(
            new Manga { Title = "Long Series: Part 1", FranchiseId = splitA.Id },
            new Manga { Title = "Long Series: Part 2", FranchiseId = splitB.Id });
        await db.SaveChangesAsync();

        (await new FranchiseGroupingService(db).ScanAsync(default)).SuggestionsCreated.Should().Be(0);

        var items = db.MediaItems.ToList();
        items.Select(item => item.FranchiseId).Should().BeEquivalentTo(new Guid?[] { splitA.Id, splitB.Id });
        (await db.GetAllFranchisesAsync()).Should().HaveCount(2);
    }

    [Fact]
    public async Task AddingNewTitle_ShouldSuggestWithoutGroupingIt()
    {
        using var db = CreateContext();
        var existing = new Manga
        {
            Title = "Noragami",
            ReleaseDate = new DateTime(2014, 1, 5, 0, 0, 0, DateTimeKind.Utc),
        };
        db.MediaItems.Add(existing);
        await db.SaveChangesAsync();

        var newcomer = new Manga { Title = "Noragami Aragoto", RomajiTitle = "Noragami Aragoto" };
        await db.InsertMediaItemAsync(newcomer);
        var service = new FranchiseGroupingService(db);
        await service.SuggestForAsync([newcomer.Id], default);
        (await service.GetSuggestionsAsync(default)).Suggestions.Single().MemberItemIds
            .Should().BeEquivalentTo(new[] { existing.Id, newcomer.Id });
        (await db.LoadAllMediaItemsAsync()).Should().OnlyContain(item => item.FranchiseId == null);
    }
}
