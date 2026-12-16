using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.GetCreatorSummary;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CreatorSummaryTests
{
    [Fact]
    public async Task Director_EmptyLibraryReturnsAnEmptySummary()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");

        var summary = await new GetCreatorSummaryHandler(db).HandleAsync("Lee", "director", null, default);

        Assert.Equal(0, summary.TotalCount);
        Assert.Equal(0, summary.CompletedCount);
        Assert.Null(summary.AverageScore);
        Assert.Empty(summary.OtherItems);
    }

    [Fact]
    public async Task Director_MatchesTheStoredCreditAndExcludesTheCurrentFilmOnlyFromRecommendations()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        const string name = "O'Lee";
        const string credit = "O'Lee, Reyes";
        var current = new Movie { Title = "Current", Director = name, Score = 6, Status = MediaStatus.Completed };
        var shared = new Movie { Title = "Shared", Director = credit };
        await db.SeedMediaAsync(
            current, shared,
            new Movie { Title = "Unrated", Director = name },
            new Movie { Title = "B", Director = name, Score = 8 },
            new Movie { Title = "A", Director = name, Score = 8 },
            new Movie { Title = "Uncredited" },
            new Movie { Title = "Other", Director = "O'LEE" },
            new Book { Title = "Book", Author = name });
        var handler = new GetCreatorSummaryHandler(db);

        var summary = await handler.HandleAsync(name, "director", current.Id, default);

        Assert.Equal(name, summary.Name);
        Assert.Equal("director", summary.Role);
        Assert.Equal(4, summary.TotalCount);
        Assert.Equal(1, summary.CompletedCount);
        Assert.Equal(7.3, summary.AverageScore);
        Assert.Equal(new[] { "A", "B", "Unrated" }, summary.OtherItems.Select(item => item.Title));

        var joint = await handler.HandleAsync(credit, "director", null, default);
        Assert.Equal(shared.Id, Assert.Single(joint.OtherItems).Id);
    }

    [Fact]
    public async Task Author_StillIncludesBooksAndMangaWithoutMatchingFilmDirectors()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        await db.SeedMediaAsync(
            new Book { Title = "Book", Author = "Lee", Score = 9 },
            new Manga { Title = "Manga", Author = "Lee", Score = 7, Status = MediaStatus.Completed },
            new Movie { Title = "Film", Director = "Lee" });

        var summary = await new GetCreatorSummaryHandler(db).HandleAsync("Lee", "author", null, default);

        Assert.Equal(2, summary.TotalCount);
        Assert.Equal(1, summary.CompletedCount);
        Assert.Equal(8.0, summary.AverageScore);
        Assert.Equal(new[] { "Book", "Manga" }, summary.OtherItems.Select(item => item.Title));
    }
}
