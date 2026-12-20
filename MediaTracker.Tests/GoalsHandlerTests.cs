using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Goals;
using Xunit;

namespace MediaTracker.Tests;

public sealed class GoalsHandlerTests
{
    private static readonly CreateGoalRequest Retro = new(
        "Retro", "Movies", "film", 2026, 5, "movie", """{"releaseYearTo":1999,"sortOrder":"desc"}""");

    [Fact]
    public async Task UpdateMovesGoalInPlaceAndRecomputesProgressForCompletedAnimeMovies()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var handler = new GoalsHandler(db);
        var finished = new DateTime(2028, 1, 1, 12, 0, 0, DateTimeKind.Utc);
        foreach (var releaseYear in new[] { 1999, 2000 })
        {
            await db.InsertMediaItemAsync(new Movie
            {
                Title = $"Film {releaseYear}",
                IsAnime = true,
                ReleaseYear = releaseYear,
                FinishedAt = finished,
                Status = MediaStatus.Completed,
            });
        }

        var created = (await handler.CreateAsync(Retro, default)).Value!;
        Assert.Equal(0, created.CurrentCount);
        var original = Assert.Single(await db.GetGoalsByYearAsync(2026));

        var update = Retro with { Title = " New ", Year = 2028, TargetCount = 1 };
        var saved = (await handler.UpdateAsync(created.Id, update, default)).Value!;
        Assert.Equal(created.Id, saved.Id);
        Assert.Equal(1, saved.CurrentCount);
        Assert.True(saved.IsCompleted);
        Assert.Empty(await db.GetGoalsByYearAsync(2026));
        var stored = Assert.Single(await db.GetGoalsByYearAsync(2028));
        Assert.Equal(original.CreatedAt, stored.CreatedAt);
        Assert.Equal("New", stored.Title);
        Assert.Equal(Retro.SmartQueryJson, stored.SmartQueryJson);
        Assert.Equal(1, stored.TargetCount);

        var broader = update with { SmartQueryJson = null };
        var result = await handler.UpdateAsync(created.Id, broader, default);
        Assert.Equal(2, result.Value!.CurrentCount);
        Assert.Null(Assert.Single(await db.GetGoalsByYearAsync(2028)).SmartQueryJson);
    }

    [Fact]
    public async Task UpdateRejectsInvalidOrDeletedGoalWithoutCreatingAnotherRow()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var handler = new GoalsHandler(db);
        var id = (await handler.CreateAsync(Retro, default)).Value!.Id;
        var inverted = Retro with { SmartQueryJson = """{"releaseYearFrom":2000,"releaseYearTo":1999}""" };
        var rejected = await handler.CreateAsync(inverted, default);
        Assert.Equal(ErrorType.Validation, rejected.Error!.Type);

        foreach (var bad in new[]
        {
            inverted,
            Retro with { Title = " " }, Retro with { Year = 2201 },
            Retro with { TargetCount = 0 }, Retro with { TargetCount = 100001 },
        })
        {
            var result = await handler.UpdateAsync(id, bad, default);
            Assert.Equal(ErrorType.Validation, result.Error!.Type);
        }
        Assert.Equal(5, Assert.Single(await db.GetGoalsByYearAsync(2026)).TargetCount);

        await handler.DeleteAsync(id, default);
        var missing = await handler.UpdateAsync(id, Retro, default);
        Assert.Equal(ErrorType.NotFound, missing.Error!.Type);
        Assert.Empty(await db.GetGoalsByYearAsync(2026));
    }
}
