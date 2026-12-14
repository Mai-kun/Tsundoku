using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class ImportCommitTests
{
    private static ImportMediaHandler Handler(AppDbContext db) =>
        new(db, null!, new ConfigurationBuilder().Build(), Options.Create(new ExternalApiOptions()));

    private static ParsedMediaItemDto Anime() =>
        new("Test show", "anime", MediaStatus.InProgress, CurrentProgress: 3, TotalCount: 12,
            ExternalSource: "mal", ExternalId: "123", IsCustomFolder: true, FolderName: "Watch later");

    [Theory]
    [InlineData("anilist", "anilist", false)]
    [InlineData("mal", "shikimori", false)]
    [InlineData("goodreads", "mal", true)]
    public async Task BookImportResolvesSharedMangaSourcesAndKeepsExistingDetail(
        string source, string linkedSource, bool useMalId)
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var manga = new Manga
        {
            Title = "Manga record",
            Author = "Author",
            Notes = "Library notes",
            Description = "Original description",
            QuotesJson = "[]",
            ExternalSource = "mangadex",
            ExternalId = "local",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([
                new("mangadex", "local", null, true, null, null),
                new(linkedSource, "123", null, false, null, null)]),
        };
        await db.InsertMediaItemAsync(manga);
        var incoming = new ParsedMediaItemDto("Different translated novel", "book", MediaStatus.Planned,
            ExternalSource: source, ExternalId: useMalId ? "999" : "123", MalId: useMalId ? "123" : null);

        var result = await Handler(db).CommitAsync(new([incoming]), default);

        Assert.Equal(1, result.SkippedDuplicates);
        Assert.Equal(manga.Id, Assert.Single(result.Items!).MatchedLibraryItemId);
        var saved = Assert.IsType<Manga>(Assert.Single(await db.LoadAllMediaItemsAsync()));
        Assert.Equal(manga.Notes, saved.Notes);
        Assert.Equal(manga.Description, saved.Description);
        Assert.Equal(manga.QuotesJson, saved.QuotesJson);
    }

    [Fact]
    public async Task MatchingSnapshotUsesCompatibleTypesAndRefreshesForEachRequest()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var book = new Book { Title = "Novel", Author = "Author A", Notes = "Only needed for writes" };
        var manga = new Manga { Title = "Comic", Author = "Author B" };
        var animeShow = new TvShow { Title = "Show", IsAnime = true };
        var animeFilm = new Movie { Title = "Film", IsAnime = true };
        var show = new TvShow { Title = "Ordinary show" };
        foreach (var item in new MediaItem[] { book, manga, animeShow, animeFilm, show })
            await db.InsertMediaItemAsync(item);
        using var legacy = db.Connection.CreateCommand();
        legacy.CommandText = """
            UPDATE MediaItems SET MediaType = char(9) || lower(MediaType) || char(160)
            WHERE MediaType IN ('Movie', 'TvShow', 'Book');
            """;
        await legacy.ExecuteNonQueryAsync();
        var ordinaryBook = new ParsedMediaItemDto("New", "book", MediaStatus.Planned, ExternalSource: "goodreads");

        var preview = await LibraryDuplicateDetector.LoadCandidatesAsync(db, [ordinaryBook], forUpdate: false, default);
        var first = Assert.Single(preview);
        Assert.Equal(book.Id, first.Id);
        Assert.Null(first.Notes);
        var sameInput = await LibraryDuplicateDetector.LoadCandidatesAsync(db, [ordinaryBook], forUpdate: true, default);
        Assert.Equal(book.Notes, Assert.Single(sameInput).Notes);
        var mixed = await LibraryDuplicateDetector.LoadCandidatesAsync(db,
            [ordinaryBook with { ExternalSource = "AniList" }, Anime()], forUpdate: false, default);
        Assert.Equal(new[] { book.Id, manga.Id, animeFilm.Id, animeShow.Id }.Order(), mixed.Select(row => row.Id).Order());

        var later = new Book { Title = "Added after preview", Author = "Author C" };
        await db.InsertMediaItemAsync(later);
        var fresh = await LibraryDuplicateDetector.LoadCandidatesAsync(db, [ordinaryBook], forUpdate: true, default);
        Assert.Equal(new[] { book.Id, later.Id }.Order(), fresh.Select(row => row.Id).Order());
    }

    [Fact]
    public async Task ExplicitAndSkippedTargetsOutsideInferredCategoryRetainTheirOwnIdentities()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var first = new Movie { Title = "Previously selected" };
        var second = new Book { Title = "Skipped by user", Author = "Author" };
        await db.InsertMediaItemAsync(first);
        await db.InsertMediaItemAsync(second);
        var merge = Anime() with { MatchedLibraryItemId = first.Id, ResolutionAction = DuplicateResolutionActions.Merge };
        var skipped = Anime() with { MatchedLibraryItemId = second.Id, ExternalId = "456" };

        var result = await Handler(db).CommitAsync(new([merge], SkippedItems: [skipped]), default);

        Assert.Equal(1, result.MergedCount);
        Assert.Equal(1, result.SkippedDuplicates);
        Assert.Equal(new Guid?[] { first.Id, second.Id }, result.Items!.Select(row => row.MatchedLibraryItemId));
        Assert.Equal(2, (await db.LoadAllMediaItemsAsync()).Count);
    }

    [Fact]
    public async Task PreviewPreservesAliasScoringAndCreatedOrderExcludingConflictRows()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var created = DateTime.UnixEpoch;
        var target = new Book
        {
            Title = "First visible copy",
            Author = "Elena Kirk",
            CreatedAt = created.AddDays(1),
            TotalPages = 250,
            Score = 9,
            AltTitles = MediaMetadataApplier.SerializeAltTitles(["Cloud Harbour"]),
        };
        await db.InsertMediaItemAsync(target);
        await db.InsertMediaItemAsync(new Book
        {
            Title = "Earlier visible copy",
            Author = target.Author,
            CreatedAt = created,
            TotalPages = 250,
            AltTitles = target.AltTitles,
        });
        await db.InsertMediaItemAsync(new Book
        {
            Title = "Hidden conflict",
            Author = target.Author,
            CreatedAt = created.AddDays(2),
            ExternalSource = "goodreads",
            ExternalId = "982",
            SyncStatus = SyncStatus.NeedsReview,
            PendingMatchesJson = "{}",
        });
        var request = new ImportPreviewRequest("goodreads", FileName: "titles.csv",
            Content: "Book Id,Title,Author,Number of Pages\n982,Cloud Harbour,Elena Kirk,250\n");

        var response = await Handler(db).PreviewAsync(request, default);

        var row = Assert.Single(response.Value.Items);
        Assert.Equal(DuplicateStatusNames.ExactMatch, row.DuplicateStatus);
        Assert.Equal(target.Id, row.MatchedLibraryItemId);
        Assert.Equal(target.Title, row.MatchedLibraryTitle);
        Assert.Equal(target.Score, row.MatchedLibraryScore);
        Assert.Equal(target.TotalPages, row.MatchedLibraryTotalCount);
    }

    [Theory]
    [InlineData("TvSeasons")]
    [InlineData("CustomListItems")]
    public async Task FailureRollsBackParentSeasonAndListsAndAllowsRetry(string table)
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        using var cmd = db.Connection.CreateCommand();
        cmd.CommandText = $"CREATE TRIGGER reject_insert BEFORE INSERT ON {table} BEGIN SELECT RAISE(ABORT, 'fixture'); END;";
        await cmd.ExecuteNonQueryAsync();

        var request = new ImportCommitRequest([Anime()], NewListName: "Selected", CreateCustomLists: true);
        var handler = Handler(db);
        await Assert.ThrowsAsync<SqliteException>(() => handler.CommitAsync(request, default));
        Assert.Empty(await db.GetCustomListsAsync());
        Assert.Empty(await db.LoadAllMediaItemsAsync());

        cmd.CommandText = "DROP TRIGGER reject_insert;";
        await cmd.ExecuteNonQueryAsync();
        var result = await handler.CommitAsync(request, default);
        Assert.Equal(1, result.ImportedCount);
        var saved = Assert.IsType<TvShow>(Assert.Single(await db.LoadAllMediaItemsAsync()));
        var season = Assert.Single(saved.Seasons);
        Assert.Equal(3, season.CurrentEpisode);
        Assert.Equal(12, season.TotalEpisodes);
        var lists = await db.GetCustomListsAsync();
        Assert.Equal(2, lists.Count);
        foreach (var list in lists)
            Assert.Equal(saved.Id, Assert.Single(await db.GetCustomListItemsAsync(list.Id)).MediaItemId);
        var repeated = await handler.CommitAsync(request with { NewListName = null }, default);
        Assert.Equal(1, repeated.SkippedDuplicates);
        Assert.Single(await db.LoadAllMediaItemsAsync());
        cmd.CommandText = "PRAGMA integrity_check;";
        Assert.Equal("ok", await cmd.ExecuteScalarAsync());
        cmd.CommandText = "PRAGMA foreign_key_check;";
        Assert.Null(await cmd.ExecuteScalarAsync());
    }

    [Fact]
    public async Task CancellationAtWriteBoundaryRollsBackWholeSelection()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        using var source = new CancellationTokenSource();
        db.Connection.CreateFunction("stop_import", () => { source.Cancel(); return 1; });
        using var cmd = db.Connection.CreateCommand();
        cmd.CommandText = "CREATE TRIGGER stop AFTER INSERT ON MediaItems BEGIN SELECT stop_import(); END;";
        await cmd.ExecuteNonQueryAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            Handler(db).CommitAsync(new([Anime()], NewListName: "Selected"), source.Token));
        Assert.Empty(await db.LoadAllMediaItemsAsync());
        Assert.Empty(await db.GetCustomListsAsync());
    }

    [Fact]
    public async Task CompetingCommitBeforeWriterLockReconcilesAgainstFreshLibrary()
    {
        var path = Path.Combine(Path.GetTempPath(), $"tsundoku_import_{Guid.NewGuid():N}.db");
        var connection = $"Data Source={path};Pooling=False";
        try
        {
            using var db = new AppDbContext(connection);
            using var other = new AppDbContext(connection);
            await db.EnsureSchemaAsync();
            var handler = Handler(db);
            int attempts = 0;
            handler.BeforeImportWrite = async () =>
            {
                if (++attempts == 1)
                    await Handler(other).CommitAsync(new([Anime()]), default);
            };

            var result = await handler.CommitAsync(new([Anime()]), default);
            Assert.Equal(2, attempts);
            Assert.Equal(1, result.SkippedDuplicates);
            Assert.Single(await db.LoadAllMediaItemsAsync());
        }
        finally
        {
            File.Delete(path);
        }
    }

    [Fact]
    public async Task StaleExplicitMergeDoesNotRedirectToAnotherExactMatch()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var handler = Handler(db);
        await handler.CommitAsync(new([Anime()]), default);
        var selected = Anime() with
        {
            MatchedLibraryItemId = Guid.NewGuid(),
            ResolutionAction = DuplicateResolutionActions.Merge,
            CurrentProgress = 9,
        };

        await Assert.ThrowsAsync<FormatException>(() =>
            handler.CommitAsync(new([selected], NewListName: "Stale selection"), default));
        var existing = Assert.IsType<TvShow>(Assert.Single(await db.LoadAllMediaItemsAsync()));
        Assert.Equal(3, Assert.Single(existing.Seasons).CurrentEpisode);
        Assert.Empty(await db.GetCustomListsAsync());
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ImportReleasesSyncFlagsForFullQueueOrCancelledBatch(bool full)
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var jobs = new JobManager(releaseSync: (manager, ids) => MediaSyncRecovery.Release(db, manager, ids));
        if (full)
        {
            for (var i = 0; i < JobManager.QueueCapacity; i++)
                jobs.Enqueue(null, "unrelated", (_, _, _) => Task.CompletedTask);
        }
        var handler = new ImportMediaHandler(db, null!, new ConfigurationBuilder().Build(),
            Options.Create(new ExternalApiOptions()), jobs: jobs);
        var result = await handler.CommitAsync(new([Anime()], NewListName: "Queued"), default);
        Assert.Equal(1, result.ImportedCount);
        if (full)
        {
            Assert.Equal(JobManager.QueueCapacity, jobs.GetSnapshot().Count);
            Assert.All(jobs.GetSnapshot(), job => Assert.Equal("unrelated", job.Title));
        }
        else
        {
            var job = Assert.Single(jobs.GetSnapshot());
            Assert.Equal(JobStatus.Queued, job.Status);
            Assert.Equal(SyncStatus.Syncing, Assert.Single(await db.LoadAllMediaItemsAsync()).SyncStatus);
            Assert.True(jobs.CancelJob(job.JobId));
            Assert.Equal(JobStatus.Cancelled, Assert.Single(jobs.GetSnapshot()).Status);
        }
        var item = Assert.IsType<TvShow>(Assert.Single(await db.LoadAllMediaItemsAsync()));
        Assert.Equal(SyncStatus.Ready, item.SyncStatus);
        Assert.Equal(3, Assert.Single(item.Seasons).CurrentEpisode);
        var list = Assert.Single(await db.GetCustomListsAsync());
        Assert.Equal(item.Id, Assert.Single(await db.GetCustomListItemsAsync(list.Id)).MediaItemId);
        jobs.Stop();
    }

    [Fact]
    public async Task RejectedEnrichmentPreservesCommittedItemsWithoutStuckSyncFlag()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var jobs = new RejectedJobs();
        var handler = new ImportMediaHandler(db, null!, new ConfigurationBuilder().Build(),
            Options.Create(new ExternalApiOptions()), jobs: jobs);
        var result = await handler.CommitAsync(new([Anime()]), default);
        Assert.True(jobs.Rejected);
        Assert.Equal(1, result.ImportedCount);
        var saved = Assert.IsType<TvShow>(Assert.Single(await db.LoadAllMediaItemsAsync()));
        Assert.Equal(SyncStatus.Ready, saved.SyncStatus);
        Assert.Equal(3, Assert.Single(saved.Seasons).CurrentEpisode);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task SocialLibFetchHasOneTerminalOutcome(bool cancel)
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        using var cancellation = new CancellationTokenSource();
        var jobs = new RejectedJobs();
        var handler = new ImportMediaHandler(db, new SocialLibStub(cancel ? cancellation : null),
            new ConfigurationBuilder().Build(), Options.Create(new ExternalApiOptions()), jobs: jobs);
        var request = new ImportPreviewRequest("mangalib", ProfileUrlOrId: "123", SiteIds: [1], StatusIds: [1]);
        if (cancel)
            await Assert.ThrowsAnyAsync<OperationCanceledException>(() => handler.PreviewAsync(request, cancellation.Token));
        else
            Assert.True((await handler.PreviewAsync(request, default)).IsFailure);

        Assert.Equal(JobStatus.Running, jobs.Updates.First().Status);
        Assert.Equal(cancel ? JobStatus.Cancelled : JobStatus.Failed, jobs.Updates.Last().Status);
        Assert.Single(jobs.Updates, x => x.Status != JobStatus.Running);
        Assert.Single(jobs.Updates.Select(x => x.Id).Distinct());
    }

    private sealed class SocialLibStub(CancellationTokenSource? cancellation) : HttpMessageHandler, IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(this, disposeHandler: false);

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            cancellation?.Cancel();
            ct.ThrowIfCancellationRequested();
            return Task.FromResult(new HttpResponseMessage(System.Net.HttpStatusCode.OK)
            {
                Content = new StringContent("""{"data":[]}""")
            });
        }
    }

    private sealed class RejectedJobs : IJobManager
    {
        public bool Rejected { get; private set; }
        public List<(Guid Id, JobStatus Status)> Updates { get; } = [];

        public void ReportProgress(Guid jobId, string title, int percent, string step, JobStatus status, string? error = null) =>
            Updates.Add((jobId, status));

        public Guid Enqueue(Guid? mediaId, string title,
            Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> work,
            bool highPriority = false, string initialStep = "")
        {
            Rejected = true;
            throw new JobQueueFullException();
        }

        public bool CancelJob(Guid jobId) => throw new NotSupportedException();
        public IReadOnlyList<JobProgressDto> GetSnapshot() => throw new NotSupportedException();
        public IAsyncEnumerable<JobProgressDto> SubscribeAsync(CancellationToken ct) => throw new NotSupportedException();
    }
}
