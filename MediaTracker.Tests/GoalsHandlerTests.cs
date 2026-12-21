using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Goals;
using MediaTracker.Server.Features.Media.Cycles;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class GoalsHandlerTests
{
    private static readonly CreateGoalRequest Retro = new(
        "Retro", "Movies", "film", 2026, 5, "movie", """{"releaseYearTo":1999,"sortOrder":"desc"}""");

    [Fact]
    public async Task AnnualModesCountOnlyDatedCompletionsAndKeepLiveCoversAndLegacyCreditSeparate()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var cycles = new CycleService(db, cache);
        var handler = new GoalsHandler(db);
        var movie = new Movie
        {
            Title = "Retro",
            Status = MediaStatus.Completed,
            IsAnime = true,
            ReleaseYear = 1995,
            FinishedAt = new DateTime(2026, 1, 1),
        };
        await db.InsertMediaItemAsync(movie);
        var original = (await cycles.ReadAsync(movie.Id, 0, 10, default)).Value!;
        var again = (await cycles.StartAsync(movie.Id, new(original.Current.Id, original.Revision,
            new DateTime(2026, 12, 31), true), default)).Value!;
        var second = (await cycles.StartAsync(movie.Id, new(again.Current.Id, again.Revision,
            new DateTime(2027, 1, 1)), default)).Value!;
        var unique = Retro with
        {
            SmartQueryJson = """{"goalCountMode":"uniqueWorks","statuses":[2],"releaseYearTo":1999}""",
        };
        var all = unique with
        {
            SmartQueryJson = """{"goalCountMode":"allCompletions","limit":1,"releaseYearTo":1999}""",
        };
        Assert.Equal(2, (await handler.PreviewAsync(all, default)).Value!.CurrentCount);
        Assert.Empty(await db.GetGoalsByYearAsync(2026));
        var legacy = (await handler.CreateAsync(Retro, default)).Value!;
        var distinct = (await handler.CreateAsync(unique, default)).Value!;
        var completions = (await handler.CreateAsync(all, default)).Value!;
        Assert.Equal(0, legacy.CurrentCount);
        Assert.Equal(1, distinct.CurrentCount);
        Assert.Equal(2, completions.CurrentCount);
        Assert.Single(completions.CompletedItems);
        Assert.Equal(0, (await handler.PreviewAsync(all with { Year = 2027 }, default)).Value!.CurrentCount);
        var updated = (await cycles.CorrectAsync(movie.Id, original.Current.Id, new(
            second.Current.Id, second.Revision, 2, null, new DateTime(2025, 12, 31), original.Current.Progress), default)).Value!;
        Assert.Equal(1, (await handler.PreviewAsync(all with { Year = 2025 }, default)).Value!.CurrentCount);
        Assert.Equal(1, (await handler.GetGoalsAsync(2026, default)).Value!.Single(g => g.Id == completions.Id).CurrentCount);
        var restored = await cycles.RemoveAsync(movie.Id, updated.Current.Id, new(updated.Current.Id, updated.Revision), default);
        Assert.True(restored.IsSuccess);
        var goals = (await handler.GetGoalsAsync(2026, default)).Value!;
        Assert.All(goals, goal => Assert.Equal(1, goal.CurrentCount));
    }

    [Fact]
    public async Task AnnualCreditAndSmartLimitsAreGlobalAcrossProjectionPages()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var handler = new GoalsHandler(db);
        for (var index = 0; index < 260; index++)
        {
            await db.InsertMediaItemAsync(new Movie
            {
                Title = $"Film {index}",
                Status = MediaStatus.Completed,
                FinishedAt = new DateTime(2026, 6, 1),
            });
        }
        var all = Retro with { SmartQueryJson = """{"goalCountMode":"allCompletions"}""" };
        var limited = Retro with { SmartQueryJson = """{"goalCountMode":"uniqueWorks","limit":3}""" };
        var result = (await handler.PreviewAsync(all, default)).Value!;
        Assert.Equal(260, result.CurrentCount);
        Assert.Equal(6, result.CompletedItems.Count);
        Assert.Equal(3, (await handler.PreviewAsync(limited, default)).Value!.CurrentCount);
    }

    [Fact]
    public async Task UnknownDatesAndMetricsAreNeverAssumedToBeDatedCredit()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var handler = new GoalsHandler(db);
        await db.InsertMediaItemAsync(new Movie
        {
            Title = "Unknown",
            Status = MediaStatus.Completed,
            ReleaseYear = 1999,
            UpdatedAt = new DateTime(2026, 2, 1),
        });
        var legacy = (await handler.CreateAsync(Retro, default)).Value!;
        Assert.Equal(1, legacy.CurrentCount);
        var dated = Retro with { SmartQueryJson = """{"goalCountMode":"uniqueWorks"}""" };
        var saved = (await handler.UpdateAsync(legacy.Id, dated, default)).Value!;
        Assert.Equal(0, saved.CurrentCount);
        var bad = await handler.UpdateAsync(saved.Id, dated with { SmartQueryJson = """{"goalCountMode":"invalid"}""" }, default);
        Assert.Equal(ErrorType.Validation, bad.Error!.Type);
        Assert.Equal(dated.SmartQueryJson, Assert.Single(await db.GetGoalsByYearAsync(2026)).SmartQueryJson);
    }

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
