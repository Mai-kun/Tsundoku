using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Media.PendingMatches;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using Xunit;

namespace MediaTracker.Tests;

public class PendingMatchesTests
{
    private static AppDbContext CreateContext()
    {
        return MediaFixtures.CreateDatabase($"Data Source={Path.Combine(Path.GetTempPath(), $"{Guid.NewGuid():N}.db")}");
    }

    private static ExternalMediaDto Candidate(string id, string title, string source = "TMDb") => new()
    {
        ExternalId = id,
        Title = title,
        Type = "movie",
        ExternalSource = source,
    };

    [Fact]
    public async Task OptionalHandoff_ResolveMatchSurvivesOlderCancellationAfterCommitBeforeAdmission()
    {
        var connectionString = $"Data Source={Guid.NewGuid():N};Mode=Memory;Cache=Shared;Pooling=False";
        await using var db = new AppDbContext(connectionString);
        await using var cleanup = new AppDbContext(connectionString);
        await db.EnsureSchemaAsync();
        await cleanup.OpenConnectionAsync(default);
        var row = new Movie { Title = "Original", SyncStatus = SyncStatus.Syncing };
        await db.InsertMediaItemAsync(row);
        var clock = new AdmissionClock();
        var jobs = new JobManager(clock, (manager, ids) => MediaSyncRecovery.Release(cleanup, manager, ids));
        var old = jobs.EnqueueMedia(row.Id, "Older", (_, _, _) => Task.CompletedTask, [row.Id]);

        // EnqueueMedia reads the clock when constructing the job, before acquiring the queue lock.
        var cancelled = false;
        clock.BeforeAdmission = () =>
        {
            using var check = cleanup.Connection.CreateCommand();
            check.CommandText = "SELECT SyncStatus FROM MediaItems WHERE ExternalId = 'choice'";
            Assert.Equal((long)SyncStatus.Syncing, check.ExecuteScalar());
            cancelled = jobs.CancelJob(old);
        };
        var handler = new ResolveMatchHandler(db, jobs);
        await handler.HandleAsync(new(row.Id, new ResolveMatchRequest("choice", "TMDb")), default);
        Assert.True(cancelled);
        Assert.Equal(SyncStatus.Syncing, (await db.LoadMediaItemAsync(row.Id))!.SyncStatus);
        jobs.Stop();
        var after = await db.LoadMediaItemAsync(row.Id);
        Assert.Equal("choice", after!.ExternalId);
        Assert.Equal(SyncStatus.Ready, after.SyncStatus);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task OptionalHandoff_WithdrawsOnRejectionOrInterruptedAdmission(bool full)
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var row = new Movie { Title = "Chosen", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = "[]" };
        await db.InsertMediaItemAsync(row);
        var clock = new AdmissionClock();
        var jobs = new JobManager(clock, (manager, ids) => MediaSyncRecovery.Release(db, manager, ids));
        var handler = new ResolveMatchHandler(db, jobs);
        var request = new ResolveMatchCommand(row.Id, new ResolveMatchRequest("choice", "TMDb"));
        if (full)
        {
            for (var i = 0; i < JobManager.QueueCapacity; i++)
                jobs.Enqueue(null, "unrelated", (_, _, _) => Task.CompletedTask, highPriority: true);
            await handler.HandleAsync(request, default);
        }
        else
        {
            clock.BeforeAdmission = () => throw new InvalidOperationException("interrupted");
            await Assert.ThrowsAsync<InvalidOperationException>(() => handler.HandleAsync(request, default));
        }
        var after = await db.LoadMediaItemAsync(row.Id);
        Assert.Equal("choice", after!.ExternalId);
        Assert.Equal(SyncStatus.Ready, after.SyncStatus);
        jobs.Stop();
    }

    private sealed class AdmissionClock : TimeProvider
    {
        public Action? BeforeAdmission { get; set; }

        public override DateTimeOffset GetUtcNow()
        {
            var action = BeforeAdmission;
            BeforeAdmission = null;
            action?.Invoke();
            return base.GetUtcNow();
        }
    }

    [Fact]
    public async Task GetPendingMatches_ShouldMapNeedsReviewRows()
    {
        using var db = CreateContext();
        await db.SeedMediaAsync(
            new Manga { Title = "Ван Пис", Author = "Oda", RomajiTitle = "One Piece", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = MediaJsonCache.Serialize([Candidate("m1", "One Piece")]) },
            new Movie { Title = "Akira", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = "not json", IsAnime = true },
            new Book { Title = "Not pending", Author = "x", SyncStatus = SyncStatus.Ready },
            new TvShow { Title = "Lost", SyncStatus = SyncStatus.Syncing });
        var handler = new GetPendingMatchesHandler(db);

        var result = await handler.HandleAsync(CancellationToken.None);

        var manga = result.Should().ContainSingle(d => d.Type == "manga").Subject;
        manga.Title.Should().Be("Ван Пис");
        manga.RomajiTitle.Should().Be("One Piece");
        manga.Candidates.Should().ContainSingle(c => c.ExternalId == "m1");

        var movie = result.Should().ContainSingle(d => d.Title == "Akira").Subject;
        movie.Type.Should().Be("movie");
        movie.IsAnime.Should().BeTrue();
        movie.Candidates.Should().BeEmpty(); // unreadable json degrades to empty
        movie.RomajiTitle.Should().Be("Akira"); // latin extractor fallback
    }

    [Fact]
    public async Task GetPendingMatches_ShouldMapProgressAndTotals()
    {
        using var db = CreateContext();
        var show = new TvShow { Title = "Show", SyncStatus = SyncStatus.NeedsReview };
        show.Seasons.Add(new TvSeason { SeasonNumber = 1, Title = "S1", TotalEpisodes = 12, CurrentEpisode = 8 });
        var game = new VideoGame { Title = "Game", Platform = "PC", SyncStatus = SyncStatus.NeedsReview, HoursPlayed = 42 };
        var book = new Book { Title = "Book", Author = "x", SyncStatus = SyncStatus.NeedsReview, CurrentPage = 150, TotalPages = 310 };
        await db.SeedMediaAsync(show, game, book);
        var handler = new GetPendingMatchesHandler(db);

        var result = await handler.HandleAsync(CancellationToken.None);

        result.Single(d => d.Title == "Show").CurrentProgress.Should().Be(8);
        result.Single(d => d.Title == "Show").TotalCount.Should().Be(12);
        result.Single(d => d.Title == "Game").CurrentProgress.Should().Be(42);
        result.Single(d => d.Title == "Game").TotalCount.Should().BeNull();
        result.Single(d => d.Title == "Book").CurrentProgress.Should().Be(150);
        result.Single(d => d.Title == "Book").TotalCount.Should().Be(310);
    }

    [Fact]
    public async Task ResolveMatch_ShouldRejectInvalidPayloadAndMissingRow()
    {
        using var db = CreateContext();
        var handler = new ResolveMatchHandler(db, jobs: null, logger: null);

        var validation = await handler.HandleAsync(new(Guid.NewGuid(), new ResolveMatchRequest(" ", "", null, null)), CancellationToken.None);
        validation.IsFailure.Should().BeTrue();
        validation.Error!.Type.Should().Be(ErrorType.Validation);

        var missing = await handler.HandleAsync(new(Guid.NewGuid(), new ResolveMatchRequest("1", "TMDb")), CancellationToken.None);
        missing.IsFailure.Should().BeTrue();
        missing.Error!.Type.Should().Be(ErrorType.NotFound);
    }

    [Fact]
    public async Task ResolveMatch_ShouldRecordPick_WithoutBackgroundWork()
    {
        using var db = CreateContext();
        var item = new Movie { Title = "Акира", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = MediaJsonCache.Serialize([Candidate("akira-1", "Akira")]) };
        await db.InsertMediaItemAsync(item);
        var handler = new ResolveMatchHandler(db, jobs: null, logger: null);

        var result = await handler.HandleAsync(new(item.Id, new ResolveMatchRequest("akira-1", "TMDb", "movie", "Akira")), CancellationToken.None);

        result.IsSuccess.Should().BeTrue();
        var reloaded = await db.LoadMediaItemAsync(item.Id);
        reloaded.ExternalId.Should().Be("akira-1");
        reloaded.ExternalSource.Should().Be("TMDb");
        reloaded.SyncStatus.Should().Be(SyncStatus.Syncing);
        reloaded.PendingMatchesJson.Should().BeNull();
    }

    [Fact]
    public async Task ResolveAllByPriority_ShouldResolveStrongAndKeepWeak()
    {
        using var db = CreateContext();
        await db.SeedMediaAsync(
            // Exact title match scores high enough for a bulk pick
            new Movie { Title = "Akira", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = MediaJsonCache.Serialize([new ExternalMediaDto { ExternalId = "t1", Title = "Akira", Type = "movie", ExternalSource = "TMDb" }]) },
            new Movie { Title = "Complete nonsense", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = MediaJsonCache.Serialize([new ExternalMediaDto { ExternalId = "", Title = "", Type = "movie", ExternalSource = "Rawg" }]) });
        var handler = new ResolveAllByPriorityHandler(db, jobs: null);

        var result = await handler.HandleAsync(CancellationToken.None);

        result.ResolvedCount.Should().Be(1);
        result.SkippedCount.Should().Be(1);
        var saved = await db.LoadAllMediaItemsAsync();
        saved.Single(m => m.Title == "Akira").SyncStatus.Should().Be(SyncStatus.Syncing);
        saved.Single(m => m.Title == "Complete nonsense").SyncStatus.Should().Be(SyncStatus.NeedsReview);
    }

    [Fact]
    public async Task ResolveAllByPriority_ShouldRescorePreviouslyQueuedAnimeCandidates()
    {
        using var db = CreateContext();
        var series = Candidate("3588", "Black Butler", "AniList") with
        {
            Type = "anime",
            RomajiTitle = "Kuroshitsuji",
            Format = "TV",
            ReleaseYear = 2008,
            TotalCount = 24,
        };
        var sequel = series with
        {
            ExternalId = "21502",
            Title = "Black Butler: Book of the Atlantic",
            RomajiTitle = "Kuroshitsuji Movie: Book of the Atlantic",
            Synonyms = ["Kuroshitsuji"],
            Format = "MOVIE",
            ReleaseYear = 2017,
            TotalCount = 1,
        };
        var item = new TvShow
        {
            Title = "Тёмный Дворецкий",
            RomajiTitle = "Kuroshitsuji",
            IsAnime = true,
            SyncStatus = SyncStatus.NeedsReview,
            PendingMatchesJson = MediaJsonCache.Serialize([sequel, series]),
        };
        await db.InsertMediaItemAsync(item);

        var review = await new GetPendingMatchesHandler(db).HandleAsync(CancellationToken.None);
        review.Single().Candidates.Select(candidate => candidate.MatchScore).Should().Equal(50, 95);
        var result = await new ResolveAllByPriorityHandler(db).HandleAsync(CancellationToken.None);

        result.ResolvedCount.Should().Be(1);
        (await db.LoadMediaItemAsync(item.Id)).ExternalId.Should().Be(series.ExternalId);
    }

    [Fact]
    public async Task DismissMatch_ShouldResetRowToReady()
    {
        using var db = CreateContext();
        var item = new Movie { Title = "Акира", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = MediaJsonCache.Serialize([Candidate("1", "Akira")]) };
        await db.InsertMediaItemAsync(item);
        var handler = new DismissMatchHandler(db);

        (await handler.HandleAsync(new(item.Id), CancellationToken.None)).Should().BeTrue();
        (await handler.HandleAsync(new(Guid.NewGuid()), CancellationToken.None)).Should().BeFalse();

        var reloaded = await db.LoadMediaItemAsync(item.Id);
        reloaded.SyncStatus.Should().Be(SyncStatus.Ready);
        reloaded.PendingMatchesJson.Should().BeNull();
    }

    [Fact]
    public async Task DismissAllMatches_ShouldResetEveryNeedsReviewRow()
    {
        using var db = CreateContext();
        await db.SeedMediaAsync(
            new Movie { Title = "A", SyncStatus = SyncStatus.NeedsReview, PendingMatchesJson = MediaJsonCache.Serialize([Candidate("1", "A")]) },
            new Movie { Title = "B", SyncStatus = SyncStatus.NeedsReview },
            new Movie { Title = "C", SyncStatus = SyncStatus.Ready });
        var handler = new DismissAllMatchesHandler(db);

        var dismissed = await handler.HandleAsync(CancellationToken.None);

        dismissed.Should().Be(2);
        var saved = await db.LoadAllMediaItemsAsync();
        saved.Should().HaveCount(3).And.OnlyContain(m => m.SyncStatus == SyncStatus.Ready && m.PendingMatchesJson == null);
    }
}
