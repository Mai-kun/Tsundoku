using System.Collections.Concurrent;
using System.Net;
using System.Text;
using FluentAssertions;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.EnrichMetadata;
using MediaTracker.Server.Features.External.GetGameAchievements;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.DeleteMedia;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Media.PendingMatches;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Offline;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.AniList;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Rawg;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public class BatchImportEnrichmentTests : IDisposable
{
    private readonly string _tempDir;

    public BatchImportEnrichmentTests()
    {
        _tempDir = Path.Combine(Path.GetTempPath(), $"tsundoku_batch_enrich_{Guid.NewGuid():N}");
        Directory.CreateDirectory(_tempDir);
    }

    public void Dispose()
    {
        try { Directory.Delete(_tempDir, recursive: true); } catch { }
    }

    private AppDbContext CreateDbContext()
    {
        var dbPath = Path.Combine(_tempDir, $"{Guid.NewGuid():N}.db");
        return MediaFixtures.CreateDatabase($"Data Source={dbPath}");
    }

    [Theory]
    [InlineData("refresh")]
    [InlineData("enrich")]
    [InlineData("create")]
    [InlineData("pending")]
    [InlineData("batch")]
    public async Task CancelledBody_CannotReleaseAnotherLanesClaim(string work)
    {
        await using var db = CreateDbContext();
        await using var other = new AppDbContext(db.Connection.ConnectionString);
        await other.OpenConnectionAsync(default);
        var item = new Movie { Title = "Original", SyncStatus = SyncStatus.Syncing };
        await db.InsertMediaItemAsync(item);
        var jobs = new JobManager(releaseSync: (manager, ids) => MediaSyncRecovery.Release(db, manager, ids));
        using var services = BuildServiceProvider(db, [], null, [], null, jobs: jobs);

        switch (work)
        {
            case "refresh":
                await new RefreshMetadataHandler(db, jobs).HandleAsync(new(item.Id), default);
                break;
            case "enrich":
                await new EnrichMetadataHandler(db, jobs, NullLogger<EnrichMetadataHandler>.Instance)
                    .HandleAsync(new(item.Id), default);
                break;
            case "create":
                jobs.EnqueueMedia(item.Id, item.Title, (sp, token, progress) =>
                    MediaEnrichmentJob.RunAsync(sp, item.Id, token, progress), [item.Id], highPriority: true);
                break;
            case "pending":
                jobs.EnqueueMedia(item.Id, item.Title,
                    PendingMatchEnrichment.CreateWork(item.Id, "1", "tmdb", null, item.Title, null),
                    [item.Id], highPriority: true);
                break;
            case "batch":
                jobs.EnqueueMedia(null, "Batch", (sp, token, progress) =>
                    BatchImportEnrichmentJob.RunAsync(sp, [item.Id], token, progress), [item.Id], highPriority: true);
                break;
        }

        Assert.Single(jobs.GetSnapshot());
        var (job, token) = (await jobs.TakeAsync(highPriority: true))!.Value;
        var progress = new CancelAtFirstReport(() =>
        {
            Assert.True(jobs.CancelJob(job.JobId));
            jobs.EnqueueMedia(item.Id, "Next", (_, _, _) => Task.CompletedTask, [item.Id]);
            using var cmd = other.Connection.CreateCommand();
            cmd.CommandText = "UPDATE MediaItems SET Title = 'Newer', SyncStatus = @syncing WHERE Id = @id";
            cmd.Parameters.AddWithValue("@syncing", (int)SyncStatus.Syncing);
            cmd.Parameters.AddWithValue("@id", item.Id.ToString().ToUpperInvariant());
            Assert.Equal(1, cmd.ExecuteNonQuery());
            token.ThrowIfCancellationRequested();
        });
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => job.Work(services, token, progress));
        await jobs.FinishAsync(job.JobId, null, null);

        var stored = await other.LoadMediaItemAsync(item.Id);
        Assert.Equal(SyncStatus.Syncing, stored!.SyncStatus);
        Assert.Equal("Newer", stored.Title);
        jobs.Stop();
        Assert.Equal(SyncStatus.Ready, (await other.LoadMediaItemAsync(item.Id))!.SyncStatus);
    }

    private sealed class CancelAtFirstReport(Action cancel) : IProgress<JobProgressDto>
    {
        public void Report(JobProgressDto value)
        {
            if (value.Status == JobStatus.Running) cancel();
        }
    }

    private sealed class RecordingProgress(Action<JobProgressDto> report) : IProgress<JobProgressDto>
    {
        public void Report(JobProgressDto value) => report(value);
    }

    [Fact]
    public async Task SourceOnlyIndexRetainsConflictIdentityAndEpisodeTotals()
    {
        await using var db = CreateDbContext();
        var existing = new TvShow
        {
            Title = "Library series",
            OriginalTitle = "Original",
            Studio = "Studio",
            Score = 7,
            ReleaseYear = 2021,
            IsAnime = true,
            ExternalSource = "kitsu",
            ExternalId = "456",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([
                new("kitsu", "456", null, true, null, null),
                new("shikimori", "123", null, false, null, null)]),
        };
        await db.InsertMediaItemAsync(existing);
        foreach (var number in new[] { 1, 2 })
            await db.InsertTvSeasonAsync(new TvSeason
            {
                TvShowId = existing.Id,
                Title = $"Season {number}",
                SeasonNumber = number,
                TotalEpisodes = 12,
            });
        var incoming = new Movie { Title = "Incoming", IsAnime = true, ExternalSource = "mal", ExternalId = "123" };
        DuplicateConflictDto Conflict(LibraryDuplicateIndex index)
        {
            var collision = LibraryDuplicateDetector.FindLinkedSourceCollision(incoming, index);
            Assert.NotNull(collision);
            return LibraryDuplicateDetector.CreateDuplicateConflict(
                collision.MatchedItem!, incoming, collision.Confidence, collision.MatchReason);
        }

        var expected = Conflict(LibraryDuplicateDetector.BuildIndex(await db.LoadAllMediaItemsAsync()));
        var actual = Conflict(LibraryDuplicateIndex.ForSourceCollisions(await db.LoadMatchingMediaAsync(default), default));
        Assert.Equal(24, expected.ExistingTotalCount);
        Assert.Equal(expected, actual);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task OfflineMergedTitleOnlyReportsCompletionAfterClaimReleaseAndSuggestions(bool cancel)
    {
        await using var db = CreateDbContext();
        await AppSettingStore.SetAsync(db, AppSettingStore.OfflineModeKey, "true", default);
        var first = new Book { Title = "Northern Cycle, Volume 1", Author = "Author A" };
        var last = new Book { Title = "Northern Cycle, Volume 2", Author = "Author A", SyncStatus = SyncStatus.Syncing };
        await db.InsertMediaItemAsync(first);
        await db.InsertMediaItemAsync(last);
        using var services = BuildServiceProvider(db, [], null, [], null,
            new OfflineDatabaseManager(new AppPaths(_tempDir, isDevelopment: true)), registerGrouping: true);
        using var cancellation = new CancellationTokenSource();
        var percentages = new List<int>();
        var progress = new RecordingProgress(update =>
        {
            percentages.Add(update.ProgressPercent);
            if (cancel && update.ProgressPercent == 99) cancellation.Cancel();
            if (update.ProgressPercent != 100) return;
            using var command = db.Connection.CreateCommand();
            command.CommandText = "SELECT SyncStatus FROM MediaItems WHERE Id = @id";
            command.Parameters.AddWithValue("@id", last.Id.ToString().ToUpperInvariant());
            Assert.Equal((long)SyncStatus.Ready, command.ExecuteScalar());
            command.CommandText = "SELECT COUNT(*) FROM FranchisePendingSuggestions";
            Assert.Equal(1L, command.ExecuteScalar());
        });

        var task = BatchImportEnrichmentJob.RunAsync(services, [], cancellation.Token, progress, mergedIds: [last.Id]);
        if (cancel) await Assert.ThrowsAnyAsync<OperationCanceledException>(() => task);
        else await task;

        Assert.Contains(99, percentages);
        Assert.Equal(percentages.Order(), percentages);
        Assert.Equal(cancel ? 0 : 1, percentages.Count(value => value == 100));
        Assert.Equal(SyncStatus.Ready, (await db.LoadMediaItemAsync(last.Id))!.SyncStatus);
    }

    [Fact]
    public async Task BatchImportAndSearchAdd_CacheSteamSchemaPercentagesAndPlayerUnlocks()
    {
        await using var db = CreateDbContext();
        var added = new VideoGame
        {
            Title = "Search game",
            Platform = "PC",
            ExternalSource = "RAWG",
            ExternalId = "200",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([
                new LinkedSourceDto("RAWG", "200", null, true, "Search game", null),
                new LinkedSourceDto("Steam", "300", null, false, "Search game", null),
            ]),
        };
        await db.InsertMediaItemAsync(added);

        var requests = new ConcurrentQueue<Uri>();
        var factory = new StubHttpFactory(request =>
        {
            var uri = request.RequestUri!;
            requests.Enqueue(uri);
            var payload = uri.AbsolutePath.Split('/')[2] switch
            {
                "GetSchemaForGame" => """{"game":{"availableGameStats":{"achievements":[{"name":"FIRST","displayName":"First","description":"An achievement"}]}}}""",
                "GetGlobalAchievementPercentagesForApp" => """{"achievementpercentages":{"achievements":[{"name":"FIRST","percent":"72.5"}]}}""",
                "GetPlayerAchievements" => """{"playerstats":{"success":true,"achievements":[{"apiname":"FIRST","name":"First","achieved":1}]}}""",
                _ => throw new InvalidOperationException($"Unexpected request {uri.AbsolutePath}"),
            };
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(payload, Encoding.UTF8, "application/json"),
            };
        });
        var options = Options.Create(new ExternalApiOptions { SteamApiKey = "configured-key" });
        var gameService = new RawgGameService(factory, options, NullLogger<RawgGameService>.Instance);
        var steam = new StubProvider("steam", "Steam", _ => [], (id, title) =>
            new ExternalMediaDto { ExternalSource = "Steam", ExternalId = id, Title = title, Type = "game" });
        var rawg = new StubProvider("rawg", "RAWG", _ => [], (id, title) =>
            new ExternalMediaDto { ExternalSource = "RAWG", ExternalId = id, Title = title, Type = "game" });
        using var services = BuildServiceProvider(db, ["steam", "rawg"], null, [steam, rawg], gameService);
        var progress = new Progress<JobProgressDto>();
        var jobs = new CapturingJobManager();
        var import = new ImportMediaHandler(db, factory, new ConfigurationBuilder().Build(), options, jobs: jobs);
        const string steamId64 = "76561198000000000";

        var imported = await import.CommitAsync(new ImportCommitRequest(
            [new ParsedMediaItemDto(Title: "Imported game", Type: "game", Status: MediaStatus.Planned,
                ExternalSource: "Steam", ExternalId: "100", Platform: "PC")],
            SteamId64: steamId64, SteamApiKey: "one-time-key"), CancellationToken.None);
        (await AppSettingStore.ReadAsync(db, "Steam_SteamId64", CancellationToken.None)).Should().Be(steamId64);
        var job = jobs.Jobs.Should().ContainSingle().Subject;
        await job.Work(services, CancellationToken.None, progress);
        await MediaEnrichmentJob.RunAsync(services, added.Id, CancellationToken.None, progress);

        var importedId = imported.Items.Should().ContainSingle().Subject.MediaItemId!.Value;
        foreach (var (id, externalId) in new[] { (importedId, "100"), (added.Id, "200") })
        {
            var saved = await db.LoadMediaItemAsync(id, CancellationToken.None);
            saved!.AchievementsJson.Should().Contain("First").And.Contain("72.5");
            saved.UnlockedAchievements.Should().Contain("First");
            saved.ExternalId.Should().Be(externalId);
        }
        requests.Should().Contain(uri => uri.Query.Contains("appid=100") && uri.Query.Contains("key=one-time-key"));
        requests.Should().Contain(uri => uri.Query.Contains("appid=300") && uri.Query.Contains("key=configured-key"));
        options.Value.SteamApiKey.Should().Be("configured-key");
        (await db.GetMediaEventsAsync()).Should().HaveCount(2);
    }

    [Fact]
    public async Task ManualAchievementSync_RefreshesSteamLinkedGameAndPreservesManualUnlocks()
    {
        await using var db = CreateDbContext();
        var game = new VideoGame
        {
            Title = "Linked game",
            Platform = "PC",
            ExternalSource = "RAWG",
            ExternalId = "20",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([new LinkedSourceDto("Steam", "300", null, false, "Linked game", null)]),
            AchievementsJson = """{"total":1,"items":[{"name":"Old schema"}],"steamAppId":"300"}""",
            UnlockedAchievements = """["Manual"]""",
        };
        await db.InsertMediaItemAsync(game);
        await AppSettingStore.SetAsync(db, "Steam_SteamId64", "76561198000000000");
        var failPlayerRequest = true;
        var factory = new StubHttpFactory(request =>
        {
            var uri = request.RequestUri!;
            var payload = uri.AbsolutePath.Split('/')[2] switch
            {
                "GetSchemaForGame" when uri.Query.Contains("appid=300") => """{"game":{"availableGameStats":{"achievements":[{"name":"FIRST","displayName":"First"},{"name":"MANUAL","displayName":"Manual"}]}}}""",
                "GetGlobalAchievementPercentagesForApp" => """{"achievementpercentages":{"achievements":[{"name":"FIRST","percent":72.5}]}}""",
                "GetPlayerAchievements" when uri.Query.Contains("steamid=76561198000000000") && uri.Query.Contains("appid=300") => failPlayerRequest
                    ? """{"playerstats":{"success":false}}"""
                    : """{"playerstats":{"success":true,"achievements":[{"apiname":"FIRST","name":"First","achieved":1},{"apiname":"MANUAL","name":"Manual","achieved":0}]}}""",
                _ => throw new InvalidOperationException($"Unexpected request {uri.AbsolutePath}"),
            };
            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(payload, Encoding.UTF8, "application/json") };
        });
        var service = new RawgGameService(factory, Options.Create(new ExternalApiOptions { SteamApiKey = "configured-key" }), NullLogger<RawgGameService>.Instance);
        var handler = new GetGameAchievementsHandler(service, db);

        var failed = await handler.SyncSteamAsync(game.Id, CancellationToken.None);
        failed.Error!.Type.Should().Be(ErrorType.Unavailable);
        var unchanged = await db.LoadMediaItemAsync(game.Id, CancellationToken.None);
        unchanged!.AchievementsJson.Should().Contain("Old schema");
        unchanged.UnlockedAchievements.Should().Be("""["Manual"]""");

        failPlayerRequest = false;
        var result = await handler.SyncSteamAsync(game.Id, CancellationToken.None);
        result.IsSuccess.Should().BeTrue();
        var saved = await db.LoadMediaItemAsync(game.Id, CancellationToken.None);
        saved!.AchievementsJson.Should().Contain("First").And.Contain("72.5").And.NotContain("Old schema");
        saved.UnlockedAchievements.Should().Be("""["Manual","First"]""");
        (await db.GetMediaEventsAsync()).Should().HaveCount(1);
    }

    [Fact]
    public async Task ManualAchievementStore_RejectsSteamLinkChangedAfterValidation()
    {
        await using var db = CreateDbContext();
        const string previousSchema = """{"total":0,"items":[],"steamAppId":"300"}""";
        var game = new VideoGame
        {
            Title = "Linked game",
            Platform = "PC",
            ExternalSource = "RAWG",
            ExternalId = "20",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([new LinkedSourceDto("Steam", "300", null, false, "Linked game", null)]),
            AchievementsJson = previousSchema,
        };
        await db.InsertMediaItemAsync(game);

        var relinked = (VideoGame)(await db.LoadMediaItemAsync(game.Id, CancellationToken.None))!;
        relinked.LinkedSourcesJson = LinkedSourceCatalog.Serialize([new LinkedSourceDto("Steam", "301", null, false, "Linked game", null)]);
        await db.UpdateMediaItemAsync(relinked, CancellationToken.None);

        var stored = await db.StoreGameAchievementsAsync(game, "stale schema", ["Stale unlock"], CancellationToken.None, requireUnchangedLinks: true);

        stored.Should().BeFalse();
        var current = await db.LoadMediaItemAsync(game.Id, CancellationToken.None);
        current!.AchievementsJson.Should().Be(previousSchema);
        current.UnlockedAchievements.Should().BeNull();
        (await db.GetMediaEventsAsync()).Should().HaveCount(0);
    }

    [Fact]
    public async Task SteamWithoutApiKey_UsesCommunitySchemaAndGlobalRates()
    {
        var responses = new StubHttpFactory(request =>
        {
            var uri = request.RequestUri!;
            var payload = uri.Host == "steamcommunity.com"
                ? """
                  <script type="application/json" id="valve-ssr-data">{"renderContext":{"queryData":"{\"queries\":[{\"state\":{}},{\"state\":{\"data\":{\"groups\":[{\"achievements\":[{\"api_name\":\"FIRST\",\"name\":\"Dive\",\"icon_achieved\":\"first.jpg\"}]}]}}}]}"}}</script>
                  """
                : """{"achievementpercentages":{"achievements":[{"name":"FIRST","percent":44.2}]}}""";
            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(payload, Encoding.UTF8, "application/json") };
        });
        var service = new RawgGameService(responses, Options.Create(new ExternalApiOptions()), NullLogger<RawgGameService>.Instance);

        var result = await service.GetAchievementsAsync("3862670", null, "Shelldiver", "steam", "3862670", CancellationToken.None);

        var item = result.Achievements.Should().ContainSingle().Subject;
        item.Name.Should().Be("Dive");
        item.GlobalPercent.Should().Be(44.2);
        item.IconUrl.Should().EndWith("/3862670/first.jpg");
    }

    [Fact]
    public async Task BatchImportEnrichment_UsesCleanSteamTitleAndKeepsOwnedBinding()
    {
        await using var db = CreateDbContext();
        var item = new VideoGame
        {
            Title = "Dishonored RHCP",
            Platform = "PC",
            ExternalSource = "Steam",
            ExternalId = "217980",
            HoursPlayed = 23,
            ReleaseYear = 2012,
            SyncStatus = SyncStatus.Syncing,
        };
        await db.InsertMediaItemAsync(item);

        var steam = new StubProvider("steam", "Steam", _ => [], (_, _) => null);
        var igdb = new StubProvider("igdb", "IGDB", title => title == "Dishonored"
            ? [new ExternalMediaDto
            {
                ExternalId = "123",
                ExternalSource = "IGDB",
                Type = "game",
                Title = "Dishonored",
                ReleaseYear = 2012,
                Description = "Found via IGDB",
            }]
            : [],
            (_, _) => null,
            searchReturnsFullDetails: true);
        using var services = BuildServiceProvider(db, ["steam", "igdb"], steam, igdb);

        await BatchImportEnrichmentJob.RunAsync(services, [item.Id], CancellationToken.None, new Progress<JobProgressDto>());

        steam.SearchQueries.Should().ContainSingle().Which.Should().Be("Dishonored");
        igdb.SearchQueries.Should().ContainSingle().Which.Should().Be("Dishonored");
        var result = (VideoGame)(await db.LoadMediaItemAsync(item.Id, CancellationToken.None))!;
        result.SyncStatus.Should().Be(SyncStatus.Ready);
        result.ExternalSource.Should().Be("Steam");
        result.ExternalId.Should().Be("217980");
        result.Title.Should().Be("Dishonored RHCP");
        result.HoursPlayed.Should().Be(23);
        result.Description.Should().Be("Found via IGDB");
        var sources = LinkedSourceCatalog.GetFor(result);
        sources.Should().Contain(link => link.IsPrimary && link.ExternalId == "217980");
        sources.Should().Contain(link => !link.IsPrimary && link.Source == "IGDB" && link.ExternalId == "123");
    }

    [Theory]
    [InlineData(false, false, false)]
    [InlineData(false, true, false)]
    [InlineData(true, false, false)]
    [InlineData(true, true, false)]
    [InlineData(true, false, true)]
    public async Task Jormungand_UsesProviderPriorityAndLinksConfirmedMatches(
        bool queued, bool sameProviderTie, bool libraryCollision)
    {
        await using var db = CreateDbContext();
        var aniListMatch = new ExternalMediaDto
        {
            ExternalId = "12413",
            ExternalSource = "AniList",
            Title = "Jormungand",
            Type = "anime",
            ReleaseYear = 2012,
            TotalCount = 12,
            Format = "TV",
        };
        var shikimoriMatch = aniListMatch with
        {
            ExternalId = "12413",
            ExternalSource = "Shikimori",
            Title = "Ёрмунганд",
            RomajiTitle = "Jormungand",
            Description = "Synopsis from Shikimori",
        };
        ExternalMediaDto[] fromAniList = sameProviderTie
            ? [aniListMatch, aniListMatch with { ExternalId = "duplicate-entry" }]
            : [aniListMatch];
        var existingItem = new TvShow
        {
            Title = "Jormungand",
            IsAnime = true,
            ReleaseYear = 2012,
            ExternalSource = "Kitsu",
            ExternalId = "1234",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize(
                [new LinkedSourceDto("Shikimori", shikimoriMatch.ExternalId, null, false, shikimoriMatch.Title, null)]),
        };
        if (libraryCollision)
        {
            await db.InsertMediaItemAsync(existingItem, CancellationToken.None);
        }

        var item = new TvShow
        {
            Title = "Ёрмунганд",
            RomajiTitle = "Jormungand",
            ReleaseYear = 2012,
            IsAnime = true,
            Seasons = [new TvSeason { Title = "Season 1", TotalEpisodes = 12 }],
            SyncStatus = queued ? SyncStatus.NeedsReview : SyncStatus.Syncing,
            ExternalSource = queued ? "Kitsu" : null,
            ExternalId = queued ? "99" : null,
            LinkedSourcesJson = queued
                ? LinkedSourceCatalog.Serialize([new LinkedSourceDto("Kitsu", "99", null, true, "Jormungand", null)])
                : null,
            PendingMatchesJson = queued ? MediaJsonCache.Serialize([shikimoriMatch, .. fromAniList]) : null,
        };
        await db.InsertMediaItemAsync(item, CancellationToken.None);
        ImportMatchScorer.ScoreCandidate(item, aniListMatch).Should().Be(100);
        ImportMatchScorer.ScoreCandidate(item, shikimoriMatch).Should().Be(100);

        var shikimoriSearches = 0;
        var aniList = new StubProvider("anilist", "AniList", _ => fromAniList,
            (_, _) => aniListMatch,
            searchReturnsFullDetails: true);
        var shikimori = new StubProvider("shikimori", "Shikimori",
            _ => Interlocked.Increment(ref shikimoriSearches) == 1 ? [shikimoriMatch] : [],
            (_, _) => shikimoriMatch with { ExternalId = "another-title", Description = "Unrelated synopsis" });
        using var services = BuildServiceProvider(db, ["anilist", "shikimori"], aniList, shikimori);
        var ct = CancellationToken.None;
        var progress = new Progress<JobProgressDto>();
        if (queued)
        {
            var jobs = new CapturingJobManager();
            var handler = new ResolveAllByPriorityHandler(db, jobs, services.GetRequiredService<ISourcePriorityService>());
            var result = await handler.HandleAsync(ct);
            result.ResolvedCount.Should().Be(sameProviderTie || libraryCollision ? 0 : 1);
            foreach (var job in jobs.Jobs)
            {
                await job.Work(services, ct, progress);
            }
        }
        else
        {
            await BatchImportEnrichmentJob.RunAsync(services, [item.Id], ct, progress);
        }

        var saved = (await db.LoadMediaItemAsync(item.Id, ct))!;
        if (sameProviderTie || libraryCollision)
        {
            saved.SyncStatus.Should().Be(SyncStatus.NeedsReview);
            saved.PendingMatchesJson.Should().NotBeNull();
            if (libraryCollision)
            {
                var pending = await new GetPendingMatchesHandler(db).HandleAsync(ct);
                pending.Should().ContainSingle(entry => entry.Duplicate != null &&
                    entry.Duplicate.ExistingMediaId == existingItem.Id);
            }
        }
        else
        {
            saved.SyncStatus.Should().Be(SyncStatus.Ready);
            saved.PendingMatchesJson.Should().BeNull();
            saved.ExternalSource.Should().Be("AniList");
            saved.Description.Should().Be(shikimoriMatch.Description);
            var linked = LinkedSourceCatalog.Parse(saved.LinkedSourcesJson);
            linked.Should()
                .Contain(link => link.Source == "AniList" && link.IsPrimary)
                .And.Contain(link => link.Source == "Shikimori" && link.ExternalId == shikimoriMatch.ExternalId && !link.IsPrimary);
            if (queued)
            {
                linked.Should().Contain(link => link.Source == "Kitsu" && link.ExternalId == "99" && !link.IsPrimary);
            }
            shikimori.SearchQueries.Should().HaveCount(queued ? 0 : 1);
        }
    }

    [Theory]
    [InlineData(false, false)]
    [InlineData(true, false)]
    [InlineData(false, true)]
    public async Task ResolveAllByPriority_EnrichesQueuedJormungandFromVerifiedDetails(
        bool peerSearchReturnsFullDetails, bool primaryDetailsUnavailable)
    {
        await using var db = CreateDbContext();
        var ct = CancellationToken.None;
        var aniListMatch = new ExternalMediaDto
        {
            ExternalSource = "AniList",
            ExternalId = "12413",
            Title = "Jormungand",
            Type = "anime",
            ReleaseYear = 2012,
            TotalCount = 12,
            Format = "TV",
        };
        var shikimoriMatch = aniListMatch with
        {
            ExternalSource = "Shikimori",
            ExternalId = "4242",
            Title = "Ёрмунганд",
            RomajiTitle = "Jormungand",
            Rating = 8.0,
        };
        var item = new TvShow
        {
            Title = "Ёрмунганд",
            RomajiTitle = "Jormungand",
            ReleaseYear = 2012,
            IsAnime = true,
            Seasons = [new TvSeason { Title = "Season 1", TotalEpisodes = 12 }],
            SyncStatus = SyncStatus.NeedsReview,
            PendingMatchesJson = MediaJsonCache.Serialize([shikimoriMatch, aniListMatch]),
        };
        await db.InsertMediaItemAsync(item, ct);

        var aniListDetails = aniListMatch with
        {
            Description = "Synopsis from AniList details",
            Studio = "White Fox",
            ReleaseDate = "2012-04-10",
            TrailerVideoId = "jormungand-trailer",
            Cast = [new CastMemberDto("Shizuka Itou", "Koko Hekmatyar", null)],
            Staff = [new ExternalStaffMemberDto("Keitaro Motonaga", "Director", null)],
        };
        const string coverUrl = "https://example.com/jormungand.jpg";
        const string castPhotoUrl = "https://example.com/shizuka-itou.jpg";
        var shikimoriDetails = shikimoriMatch with
        {
            CoverUrl = coverUrl,
            Genres = ["Action"],
            Cast = [new CastMemberDto("Shizuka Itou", "Koko Hekmatyar", castPhotoUrl)],
        };
        var aniList = new StubProvider("anilist", "AniList", _ => [],
            (id, _) => id == aniListMatch.ExternalId && !primaryDetailsUnavailable ? aniListDetails : null,
            searchReturnsFullDetails: true);
        var shikimori = new StubProvider("shikimori", "Shikimori", _ => [],
            (id, _) => id == shikimoriMatch.ExternalId ? shikimoriDetails : null,
            searchReturnsFullDetails: peerSearchReturnsFullDetails);
        using var services = BuildServiceProvider(db, ["anilist", "shikimori"],
            new LocalCoverStubImageStorage(), aniList, shikimori);

        var jobs = new CapturingJobManager();
        var handler = new ResolveAllByPriorityHandler(db, jobs, services.GetRequiredService<ISourcePriorityService>());
        var result = await handler.HandleAsync(ct);
        result.ResolvedCount.Should().Be(1);
        var job = jobs.Jobs.Should().ContainSingle(entry => entry.MediaId == item.Id).Subject;
        aniList.DetailsCalls.Should().Be(0);
        shikimori.DetailsCalls.Should().Be(0);
        var progress = new Progress<JobProgressDto>();

        if (primaryDetailsUnavailable)
        {
            Func<Task> run = () => job.Work(services, ct, progress);
            await run.Should().ThrowAsync<InvalidOperationException>();
            var pending = (await db.LoadMediaItemAsync(item.Id, ct))!;
            pending.SyncStatus.Should().Be(SyncStatus.NeedsReview);
            pending.PendingMatchesJson.Should().Be(item.PendingMatchesJson);
            return;
        }

        await job.Work(services, ct, progress);
        aniList.DetailsCalls.Should().Be(1);
        shikimori.DetailsCalls.Should().Be(1);
        aniList.SearchQueries.Should().BeEmpty();
        shikimori.SearchQueries.Should().BeEmpty();

        var saved = (await db.LoadMediaItemAsync(item.Id, ct))!;
        saved.SyncStatus.Should().Be(SyncStatus.Ready);
        saved.PendingMatchesJson.Should().BeNull();
        saved.ExternalId.Should().Be(aniListMatch.ExternalId);
        saved.Description.Should().Be(aniListDetails.Description);
        saved.Genres.Should().Contain("action");
        saved.CoverUrl.Should().StartWith($"/media-assets/{item.Id}/");
        MediaJsonCache.Deserialize<CastMemberDto>(saved.CastJson).Should()
            .ContainSingle(member => member.PhotoUrl == castPhotoUrl);
        MediaJsonCache.Deserialize<ExternalStaffMemberDto>(saved.StaffJson).Should()
            .ContainSingle(member => member.Name == "Keitaro Motonaga");
        LinkedSourceCatalog.Parse(saved.LinkedSourcesJson).Should()
            .Contain(link => link.Source == "AniList" && link.IsPrimary)
            .And.Contain(link => link.Source == "Shikimori" && link.ExternalId == shikimoriMatch.ExternalId && !link.IsPrimary);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task OfflineBatch_DoesNotContactLinkedProvidersOrDownloadImages(bool merged)
    {
        await using var db = CreateDbContext();
        await AppSettingStore.SetAsync(db, AppSettingStore.OfflineModeKey, "true", CancellationToken.None);
        var item = new Book
        {
            Title = "Cedar",
            Author = "Fixture",
            ExternalSource = "openlibrary",
            ExternalId = "901",
            CoverUrl = "https://example.invalid/cover.png",
            SyncStatus = SyncStatus.Syncing,
        };
        await db.InsertMediaItemAsync(item);
        var provider = new StubProvider("openlibrary", "OpenLibrary", _ => [], (_, _) => null);
        var images = new StubImageStorage();
        using var services = BuildServiceProvider(db, ["openlibrary"], images, [provider], null,
            new OfflineDatabaseManager(new AppPaths(_tempDir, isDevelopment: true)));

        await BatchImportEnrichmentJob.RunAsync(services, [item.Id], CancellationToken.None,
            new Progress<JobProgressDto>(), mergedIds: merged ? [item.Id] : null);

        provider.DetailsCalls.Should().Be(0);
        provider.SearchQueries.Should().BeEmpty();
        images.Downloads.Should().Be(0);
        var saved = await db.LoadMediaItemAsync(item.Id, CancellationToken.None);
        saved!.SyncStatus.Should().Be(SyncStatus.Ready);
        saved.ExternalId.Should().Be("901");
    }

    [Fact]
    public async Task BatchImportEnrichment_KeepsLinkedSteamGameOutOfEmptyClarificationQueue()
    {
        await using var db = CreateDbContext();
        var item = new VideoGame
        {
            Title = "Dishonored RHCP",
            Platform = "PC",
            ExternalSource = "Steam",
            ExternalId = "217980",
            SyncStatus = SyncStatus.NeedsReview,
            PendingMatchesJson = "[]",
        };
        await db.InsertMediaItemAsync(item);

        var pendingHandler = new GetPendingMatchesHandler(db);
        var pending = (await pendingHandler.HandleAsync(CancellationToken.None)).Should().ContainSingle().Subject;
        pending.RomajiTitle.Should().Be("Dishonored");
        pending.AltTitles.Should().Contain("Dishonored");

        var steam = new StubProvider("steam", "Steam", _ => [], (_, _) => null);
        using var services = BuildServiceProvider(db, ["steam"], steam);

        await BatchImportEnrichmentJob.RunAsync(services, [item.Id], CancellationToken.None, new Progress<JobProgressDto>());

        var saved = await db.LoadMediaItemAsync(item.Id, CancellationToken.None);
        saved!.SyncStatus.Should().Be(SyncStatus.Ready);
        saved.PendingMatchesJson.Should().BeNull();
        saved.ExternalId.Should().Be("217980");
        (await pendingHandler.HandleAsync(CancellationToken.None)).Should().BeEmpty();
    }

    [Fact]
    public async Task BatchImportEnrichmentJob_TwoPhaseSocialLibImport_FillsMissingVolumesRatingsAndLinksAllConfidentSources()
    {
        await using var db = CreateDbContext();

        var item = new Manga
        {
            Title = "Попала в руки безумного злодея",
            Status = MediaStatus.InProgress,
            SyncStatus = SyncStatus.Syncing,
            ExternalSource = "MangaLib",
            ExternalId = "12345--slug",
            ImportSource = "MangaLib",
        };
        await db.InsertMediaItemAsync(item);

        var socialLib = new StubProvider(
            "sociallib",
            "SocialLib",
            onGetDetails: (id, _) => id == "12345--slug"
                ? new ExternalMediaDto
                {
                    ExternalId = "12345--slug",
                    ExternalSource = "MangaLib",
                    Type = "manga",
                    Title = "Попала в руки безумного злодея",
                    RomajiTitle = "Caught by the Villain",
                    Synonyms = ["I Fell Into the Arms of a Mad Villain"],
                    Author = "Yeonseo",
                    Chapters = 120,
                    Volumes = null,
                    ReleaseYear = 2020,
                    Genres = ["Romance", "Fantasy"],
                    Rating = 8.9,
                    RatingVotes = 3100,
                }
                : null,
            onSearch: _ => []);

        var anilist = new StubProvider(
            "anilist",
            "AniList",
            onSearch: query => query is "Caught by the Villain" or "I Fell Into the Arms of a Mad Villain"
                ? [new ExternalMediaDto
                {
                    ExternalId = "119922",
                    ExternalSource = "AniList",
                    Type = "manga",
                    Title = "Caught by the Villain",
                    Author = "Yeonseo",
                    ReleaseYear = 2020,
                    Rating = 8.1,
                }]
                : [],
            onGetDetails: (id, _) => id == "119922"
                ? new ExternalMediaDto
                {
                    ExternalId = "119922",
                    ExternalSource = "AniList",
                    Type = "manga",
                    Title = "Caught by the Villain",
                    Author = "Yeonseo",
                    ReleaseYear = 2020,
                    Volumes = 5,
                    Rating = 8.1,
                    RatingVotes = 5400,
                    Cast = [new CastMemberDto("Selena", "Main", null)],
                }
                : null);

        var shikimori = new StubProvider(
            "shikimori",
            "Shikimori",
            onSearch: query => query.Contains("Попала в руки", StringComparison.OrdinalIgnoreCase)
                ? [new ExternalMediaDto
                {
                    ExternalId = "130011",
                    ExternalSource = "Shikimori",
                    Type = "manga",
                    Title = "Попала в руки безумного злодея",
                    RomajiTitle = "Caught by the Villain",
                    ReleaseYear = 2020,
                    Rating = 8.3,
                }]
                : [],
            onGetDetails: (id, _) => id == "130011"
                ? new ExternalMediaDto
                {
                    ExternalId = "130011",
                    ExternalSource = "Shikimori",
                    Type = "manga",
                    Title = "Попала в руки безумного злодея",
                    RomajiTitle = "Caught by the Villain",
                    ReleaseYear = 2020,
                    Rating = 8.3,
                    RatingVotes = 1200,
                }
                : null);

        var mangaupdates = new StubProvider(
            "mangaupdates",
            "MangaUpdates",
            onSearch: _ => [new ExternalMediaDto
            {
                ExternalId = "999999",
                ExternalSource = "MangaUpdates",
                Type = "manga",
                Title = "Completely Different Villain Story",
                ReleaseYear = 2015,
            }],
            onGetDetails: (_, _) => null);

        var services = BuildServiceProvider(db, ["sociallib", "anilist", "shikimori", "mangaupdates"], socialLib, anilist, shikimori, mangaupdates);

        await BatchImportEnrichmentJob.RunAsync(
            services,
            [item.Id],
            CancellationToken.None,
            new Progress<JobProgressDto>());

        var updated = (Manga)(await db.LoadMediaItemAsync(item.Id, CancellationToken.None))!;

        updated.SyncStatus.Should().Be(SyncStatus.Ready);
        updated.PendingMatchesJson.Should().BeNull();
        updated.Title.Should().Be("Попала в руки безумного злодея");
        updated.Author.Should().Be("Yeonseo");
        updated.TotalChapters.Should().Be(120);
        updated.TotalVolumes.Should().Be(5);
        updated.Genres.Should().Contain("romance").And.Contain("fantasy");

        // SocialLib was queried once in Phase 1 and NOT re-queried in Phase 2.
        socialLib.DetailsCalls.Should().Be(1);
        // AniList was searched with Latin title first, not Cyrillic.
        anilist.SearchQueries.First().Should().Be("Caught by the Villain");

        var linked = LinkedSourceCatalog.GetFor(updated);
        linked.Should().Contain(s => s.Source == "MangaLib" && s.IsPrimary && s.ExternalId == "12345--slug");
        linked.Should().Contain(s => s.Source == "AniList" && !s.IsPrimary && s.ExternalId == "119922");
        linked.Should().Contain(s => s.Source == "Shikimori" && !s.IsPrimary && s.ExternalId == "130011");
        linked.Should().NotContain(s => s.Source == "MangaUpdates");

        var ratings = MediaMetadataApplier.ReadStoredRatings(updated.ExternalRatingsJson);
        ratings.Should().Contain(r => r.Source == "MangaLib" && Math.Abs(r.Rating - 8.9) < 0.01);
        ratings.Should().Contain(r => r.Source == "AniList" && Math.Abs(r.Rating - 8.1) < 0.01);
        ratings.Should().Contain(r => r.Source == "Shikimori" && Math.Abs(r.Rating - 8.3) < 0.01);
    }

    [Fact]
    public async Task BatchImportEnrichmentJob_RespectsSafetyReserve5_SkipsRedundantAniListDetails_AndFlagsPostEnrichCollision()
    {
        await using var db = CreateDbContext();

        var existingCard = new Manga
        {
            Title = "Для Дафны",
            OriginalTitle = "다프네를 위하여",
            Author = "Three legged Island",
            ReleaseYear = 2025,
            TotalChapters = 55,
            Status = MediaStatus.Planned,
            SyncStatus = SyncStatus.Ready,
            ExternalSource = "MangaLib",
            ExternalId = "181668--dapeuneleul-wihayeo",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([
                new LinkedSourceDto("MangaLib", "181668--dapeuneleul-wihayeo", null, true, "Для Дафны", null),
                new LinkedSourceDto("MangaUpdates", "51373304408", null, false, "For the Goddesses: For Daphne", null),
            ]),
        };
        var incomingItem = new Manga
        {
            Title = "For the Goddesses: For Daphne",
            OriginalTitle = "다프네를 위하여",
            Author = "Yu-Yeon Kim",
            ReleaseYear = 2025,
            TotalChapters = 46,
            Status = MediaStatus.Planned,
            SyncStatus = SyncStatus.Syncing,
            ExternalSource = "AniList",
            ExternalId = "999999",
            ImportSource = "CustomCsv",
        };
        // Treat it as an imported MangaLib/CSV item that has no AniList or MangaUpdates link yet.
        incomingItem.ExternalSource = "CustomCsv";
        await db.InsertMediaItemAsync(existingCard);
        await db.InsertMediaItemAsync(incomingItem);

        var anilistSearchCalls = 0;
        var anilist = new StubProvider(
            "anilist",
            "AniList",
            onSearch: _ =>
            {
                Interlocked.Increment(ref anilistSearchCalls);
                return
                [
                    new ExternalMediaDto
                    {
                        ExternalId = "201733",
                        ExternalSource = "AniList",
                        Type = "manga",
                        Title = "For the Goddesses: For Daphne",
                        OriginalTitle = "다프네를 위하여",
                        Author = "Yu-Yeon Kim",
                        Chapters = 46,
                        ReleaseYear = 2025,
                        Rating = 7.9,
                        Genres = ["Romance", "Fantasy"],
                    }
                ];
            },
            onGetDetails: (_, _) => throw new InvalidOperationException("GetDetailsAsync should not be called when SearchReturnsFullDetails is true"),
            searchReturnsFullDetails: true);

        var mangaUpdates = new StubProvider(
            "mangaupdates",
            "MangaUpdates",
            onSearch: _ =>
            [
                new ExternalMediaDto
                {
                    ExternalId = "51373304408",
                    ExternalSource = "MangaUpdates",
                    Type = "manga",
                    Title = "For the Goddesses: For Daphne",
                    ReleaseYear = 2025,
                    Rating = 8.0,
                    Description = "Webtoon about Daphne.",
                }
            ],
            onGetDetails: (_, _) => null);

        var services = BuildServiceProvider(db, ["anilist", "mangaupdates"], anilist, mangaUpdates);
        var rateLimiter = services.GetRequiredService<RateLimitTracker>();
        // Simulate AniList at the safety-reserve boundary (5/30) with reset in 1s -> must wait and NOT skip AniList.
        rateLimiter.Update("anilist", "AniList", remaining: 5, limit: 30, resetSecondsRemaining: 1);

        await BatchImportEnrichmentJob.RunAsync(
            services,
            [incomingItem.Id],
            CancellationToken.None,
            new Progress<JobProgressDto>());

        // Wait restored quota above 5 before proceeding, and AniList search payload was used directly (no extra GetDetails call).
        rateLimiter.GetStatus("anilist")!.Remaining.Should().BeGreaterThan(RateLimitTracker.DefaultSafetyReserve);
        anilistSearchCalls.Should().BeGreaterThan(0);
        anilist.DetailsCalls.Should().Be(0);

        var pending = await new MediaTracker.Server.Features.Media.PendingMatches.GetPendingMatchesHandler(db)
            .HandleAsync(CancellationToken.None);
        var parked = pending.Should().ContainSingle(p => p.Id == incomingItem.Id).Subject;
        parked.Duplicate.Should().NotBeNull();
        parked.Duplicate!.ExistingMediaId.Should().Be(existingCard.Id);
        parked.Duplicate.MatchPercentage.Should().Be(100);
    }

    [Fact]
    public async Task ImportCommit_MergedDuplicate_EnqueuesBatchEnrichmentAndLoadsStaffAndCastFromNewSource()
    {
        await using var db = CreateDbContext();

        var existing = new Manga
        {
            Title = "Для Дафны",
            OriginalTitle = "다프네를 위하여",
            Author = "Three legged Island",
            ReleaseYear = 2025,
            TotalChapters = 55,
            CurrentChapter = 55,
            CoverUrl = "/media-assets/local/cover.webp",
            Description = "Existing Russian synopsis",
            Genres = "romance",
            ExternalSource = "MangaLib",
            ExternalId = "181668--dapeuneleul-wihayeo",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([
                new LinkedSourceDto("MangaLib", "181668--dapeuneleul-wihayeo", null, true, "Для Дафны",
                    ["Название", "Главы", "Синопсис", "Жанры"]),
            ]),
        };
        existing.SetStatus(MediaStatus.Completed);
        await db.InsertMediaItemAsync(existing);

        var jobQueue = new CapturingJobManager();
        var httpFactory = new StubHttpFactory(_ => new HttpResponseMessage(HttpStatusCode.OK));
        var handler = new ImportMediaHandler(
            db,
            httpFactory,
            new ConfigurationBuilder().Build(),
            Options.Create(new ExternalApiOptions()),
            jobs: jobQueue);

        var mergedDto = new ParsedMediaItemDto(
            Title: "For the Goddesses: For Daphne",
            Type: "manga",
            Status: MediaStatus.Planned,
            TotalCount: 46,
            Author: "Yu-Yeon Kim",
            ReleaseYear: 2025,
            ExternalId: "201733",
            ExternalSource: "AniList",
            RomajiTitle: "Yeosindeureul Wihayeo: Daphne-reul Wihayeo",
            OriginalTitle: "여신들을 위하여 : 다프네를 위하여",
            SourceProvider: "anilist",
            SourceSiteName: "AniList",
            MatchedLibraryItemId: existing.Id,
            ResolutionAction: DuplicateResolutionActions.Merge);

        var commit = await handler.CommitAsync(
            new ImportCommitRequest([mergedDto], SkipDuplicates: true),
            CancellationToken.None);

        commit.MergedCount.Should().Be(1);
        jobQueue.Jobs.Should().ContainSingle();

        var socialLib = new StubProvider(
            "sociallib",
            "SocialLib",
            onSearch: _ => [],
            onGetDetails: (_, _) => null);
        var anilist = new StubProvider(
            "anilist",
            "AniList",
            onSearch: _ => [],
            onGetDetails: (id, _) => id == "201733"
                ? new ExternalMediaDto
                {
                    ExternalId = "201733",
                    ExternalSource = "AniList",
                    Type = "manga",
                    Title = "For the Goddesses: For Daphne",
                    Chapters = 46,
                    Rating = 7.9,
                    Genres = ["Fantasy"],
                    Staff = [new ExternalStaffMemberDto("Yu-Yeon Kim", "Story & Art", "https://s4.anilist.co/file/anilistcdn/staff/large/real.jpg")],
                    Cast = [new CastMemberDto("Daphne", "Daphne", "https://s4.anilist.co/file/anilistcdn/character/large/daphne.jpg")],
                }
                : null,
            searchReturnsFullDetails: true);

        var services = BuildServiceProvider(db, ["sociallib", "anilist"], socialLib, anilist);
        await jobQueue.Jobs[0].Work(services, CancellationToken.None, new Progress<JobProgressDto>());

        var updated = (Manga)(await db.LoadMediaItemAsync(existing.Id, CancellationToken.None))!;
        updated.SyncStatus.Should().Be(SyncStatus.Ready);
        updated.Status.Should().Be(MediaStatus.Completed);
        updated.CurrentChapter.Should().Be(55);
        updated.TotalChapters.Should().Be(55);
        updated.CoverUrl.Should().Be("/media-assets/local/cover.webp");
        updated.Description.Should().Be("Existing Russian synopsis");

        var staff = MediaJsonCache.Deserialize<ExternalStaffMemberDto>(updated.StaffJson);
        staff.Should().ContainSingle(s => s.Name == "Yu-Yeon Kim");
        var cast = MediaJsonCache.Deserialize<CastMemberDto>(updated.CastJson);
        cast.Should().ContainSingle(c => c.Character == "Daphne");
        var ratings = MediaMetadataApplier.ReadStoredRatings(updated.ExternalRatingsJson);
        ratings.Should().Contain(r => r.Source == "AniList" && Math.Abs(r.Rating - 7.9) < 0.01);
    }

    [Fact]
    public async Task AniListMetadataProvider_ReturnsNullImageUrlForDefaultJpgPlaceholders()
    {
        const string graphQlJson = """
        {
          "data": {
            "Media": {
              "id": 201733,
              "type": "MANGA",
              "format": "MANGA",
              "title": { "romaji": "Daphne", "english": "For Daphne", "native": "다프네를 위하여" },
              "chapters": 46,
              "staff": {
                "edges": [
                  {
                    "role": "Story",
                    "node": {
                      "name": { "full": "NoPhoto Author" },
                      "image": { "large": "https://s4.anilist.co/file/anilistcdn/staff/large/default.jpg" }
                    }
                  },
                  {
                    "role": "Art",
                    "node": {
                      "name": { "full": "Inko" },
                      "image": { "large": "https://s4.anilist.co/file/anilistcdn/staff/large/n12345-abc.jpg" }
                    }
                  }
                ]
              },
              "characters": {
                "edges": [
                  {
                    "role": "MAIN",
                    "node": {
                      "name": { "full": "Placeholder Char" },
                      "image": { "large": "https://s4.anilist.co/file/anilistcdn/character/large/default.jpg" }
                    }
                  },
                  {
                    "role": "SUPPORTING",
                    "node": {
                      "name": { "full": "Real Char" },
                      "image": { "large": "https://s4.anilist.co/file/anilistcdn/character/large/b999-xyz.png" }
                    }
                  }
                ]
              }
            }
          }
        }
        """;

        var httpFactory = new StubHttpFactory(_ => new HttpResponseMessage(HttpStatusCode.OK)
        {
            Content = new StringContent(graphQlJson, Encoding.UTF8, "application/json")
        });
        var provider = new AniListMetadataProvider(httpFactory, "anilist:manga");

        var details = await provider.GetDetailsAsync("201733", "For Daphne", CancellationToken.None);

        details.Should().NotBeNull();
        details!.Staff.Should().HaveCount(2);
        details.Staff![0].ImageUrl.Should().BeNull();
        details.Staff![1].ImageUrl.Should().Be("https://s4.anilist.co/file/anilistcdn/staff/large/n12345-abc.jpg");

        details.Cast.Should().HaveCount(2);
        details.Cast![0].PhotoUrl.Should().BeNull();
        details.Cast![0].CharacterImageUrl.Should().BeNull();
        details.Cast![1].PhotoUrl.Should().Be("https://s4.anilist.co/file/anilistcdn/character/large/b999-xyz.png");
    }

    [Fact]
    public async Task MediaMetadataApplier_ApplyOverwrite_NeverShrinksTotalBelowProgressOrCompletedTotal()
    {
        var completedManga = new Manga
        {
            Title = "Для Дафны",
            TotalChapters = 55,
            CurrentChapter = 55,
            TotalVolumes = 3,
            CurrentVolume = 3,
        };
        completedManga.SetStatus(MediaStatus.Completed);

        var anilistSmaller = new ExternalMediaDto
        {
            ExternalId = "201733",
            ExternalSource = "AniList",
            Type = "manga",
            Title = "For Daphne",
            Chapters = 46,
            TotalCount = 46,
            Volumes = 1,
        };

        await MediaMetadataApplier.ApplyOverwriteAsync(
            completedManga,
            anilistSmaller,
            new StubImageStorage(),
            CancellationToken.None);

        completedManga.TotalChapters.Should().Be(55);
        completedManga.TotalVolumes.Should().Be(3);

        // InProgress item where user read 50/55 chapters must also never drop below 50 (stays 55).
        var readingManga = new Manga
        {
            Title = "Для Дафны",
            TotalChapters = 55,
            CurrentChapter = 50,
        };
        readingManga.SetStatus(MediaStatus.InProgress);

        await MediaMetadataApplier.ApplyOverwriteAsync(
            readingManga,
            anilistSmaller,
            new StubImageStorage(),
            CancellationToken.None);

        readingManga.TotalChapters.Should().Be(55);

        // When incoming chapters is larger (e.g. new chapters released 46 -> 60), total updates normally.
        await MediaMetadataApplier.ApplyOverwriteAsync(
            readingManga,
            anilistSmaller with { Chapters = 60, TotalCount = 60 },
            new StubImageStorage(),
            CancellationToken.None);

        readingManga.TotalChapters.Should().Be(60);
    }

    [Fact]
    public async Task EnrichItemAsync_SeedsPrimarySourceAndLinksSecondarySourcesConsistentlyWithHandler()
    {
        await using var db = CreateDbContext();

        var item = new Manga
        {
            Title = "Попала в руки безумного злодея",
            AltTitles = MediaMetadataApplier.SerializeAltTitles(["Caught by the Villain"]),
            Status = MediaStatus.InProgress,
            SyncStatus = SyncStatus.Ready,
            ExternalSource = "MangaLib",
            ExternalId = "12345--slug",
            Author = "Yeonseo",
            TotalChapters = 120,
            ReleaseYear = 2020,
        };
        await db.InsertMediaItemAsync(item);

        var socialLib = new StubProvider(
            "sociallib",
            "SocialLib",
            onGetDetails: (id, _) => id == "12345--slug"
                ? new ExternalMediaDto
                {
                    ExternalId = "12345--slug",
                    ExternalSource = "MangaLib",
                    Type = "manga",
                    Title = "Попала в руки безумного злодея",
                    RomajiTitle = "Caught by the Villain",
                    Author = "Yeonseo",
                    Chapters = 120,
                    ReleaseYear = 2020,
                }
                : null,
            onSearch: _ => []);

        var anilist = new StubProvider(
            "anilist",
            "AniList",
            onSearch: query => query == "Caught by the Villain"
                ? [new ExternalMediaDto
                {
                    ExternalId = "119922",
                    ExternalSource = "AniList",
                    Type = "manga",
                    Title = "Caught by the Villain",
                    Author = "Yeonseo",
                    ReleaseYear = 2020,
                    Rating = 8.1,
                }]
                : [],
            onGetDetails: (id, _) => id == "119922"
                ? new ExternalMediaDto
                {
                    ExternalId = "119922",
                    ExternalSource = "AniList",
                    Type = "manga",
                    Title = "Caught by the Villain",
                    Author = "Yeonseo",
                    ReleaseYear = 2020,
                    Volumes = 5,
                    Rating = 8.1,
                }
                : null);

        var services = BuildServiceProvider(db, ["sociallib", "anilist"], socialLib, anilist);
        var aggregator = services.GetRequiredService<MetadataAggregatorService>();

        var enriched = await aggregator.GetDetailsAsync(
            "manga",
            item.ExternalId!,
            item.Title,
            CancellationToken.None,
            item.ExternalSource,
            LinkedSourceCatalog.GetFor(item),
            MediaMetadataApplier.DeserializeAltTitles(item.AltTitles),
            TimeSpan.FromSeconds(10),
            targetItem: item);

        enriched.Should().NotBeNull();
        MediaMetadataApplier.ApplyIfMissing(item, enriched!, _ => { });
        LinkedSourceCatalog.ApplyContributions(item, enriched!.SourceContributions);

        item.TotalVolumes.Should().Be(5);
        var linked = LinkedSourceCatalog.GetFor(item);
        linked.Should().Contain(s => s.Source == "MangaLib" && s.IsPrimary && s.ExternalId == "12345--slug");
        linked.Should().Contain(s => s.Source == "AniList" && !s.IsPrimary && s.ExternalId == "119922");
    }

    [Fact]
    public async Task DismissMatch_And_DismissAllMatches_ForClarificationConflicts_EnqueuesEnrichmentAndSavesCoverAndMetadata()
    {
        await using var db = CreateDbContext();

        var existingId = Guid.NewGuid();
        var itemSingle = new Manga
        {
            Title = "Кровь мадам Жизель",
            Status = MediaStatus.Completed,
            SyncStatus = SyncStatus.NeedsReview,
            ExternalSource = "MangaLib",
            ExternalId = "101--madam-giselle",
            ImportSource = "MangaLib",
            PendingMatchesJson = System.Text.Json.JsonSerializer.Serialize(
                new DuplicateConflictDto("ProbableImportDuplicate", existingId, "Other", "MangaLib", "101--madam-giselle", "Кровь мадам Жизель", 65),
                AppJsonSerializerContext.Default.DuplicateConflictDto),
        };
        var itemBulkA = new Manga
        {
            Title = "Тайтл А",
            Status = MediaStatus.Planned,
            SyncStatus = SyncStatus.NeedsReview,
            ExternalSource = "MangaLib",
            ExternalId = "202--title-a",
            ImportSource = "MangaLib",
            PendingMatchesJson = System.Text.Json.JsonSerializer.Serialize(
                new DuplicateConflictDto("ProbableImportDuplicate", existingId, "Other", "MangaLib", "202--title-a", "Тайтл А", 62),
                AppJsonSerializerContext.Default.DuplicateConflictDto),
        };
        var itemBulkB = new Manga
        {
            Title = "Тайтл Б",
            Status = MediaStatus.InProgress,
            SyncStatus = SyncStatus.NeedsReview,
            ExternalSource = "MangaLib",
            ExternalId = "303--title-b",
            ImportSource = "MangaLib",
            PendingMatchesJson = System.Text.Json.JsonSerializer.Serialize(
                new DuplicateConflictDto("ProbableImportDuplicate", existingId, "Other", "MangaLib", "303--title-b", "Тайтл Б", 64),
                AppJsonSerializerContext.Default.DuplicateConflictDto),
        };

        await db.InsertMediaItemAsync(itemSingle);
        await db.InsertMediaItemAsync(itemBulkA);
        await db.InsertMediaItemAsync(itemBulkB);

        var jobQueue = new CapturingJobManager();

        // 1. "Оставить отдельной записью" for a single item
        var dismissSingle = new DismissMatchHandler(db, jobQueue);
        (await dismissSingle.HandleAsync(new DismissMatchCommand(itemSingle.Id), CancellationToken.None)).Should().BeTrue();
        jobQueue.Jobs.Should().ContainSingle(j => j.MediaId == itemSingle.Id);

        var reloadedSingleAfterDismiss = (await db.LoadMediaItemAsync(itemSingle.Id, CancellationToken.None))!;
        reloadedSingleAfterDismiss.PendingMatchesJson.Should().BeNull();
        reloadedSingleAfterDismiss.SyncStatus.Should().Be(SyncStatus.Syncing);

        // 2. "Оставить все как есть" for the remaining 2 clarification items
        var dismissAll = new DismissAllMatchesHandler(db, jobQueue);
        var dismissedCount = await dismissAll.HandleAsync(CancellationToken.None);
        dismissedCount.Should().Be(2);
        jobQueue.Jobs.Should().HaveCount(2);

        var socialLib = new StubProvider(
            "sociallib",
            "SocialLib",
            onSearch: _ => [],
            onGetDetails: (id, title) => new ExternalMediaDto
            {
                ExternalId = id,
                ExternalSource = "MangaLib",
                Type = "manga",
                Title = title,
                RomajiTitle = $"Romaji {id}",
                Author = $"Author {id}",
                Description = $"Description {id}",
                CoverUrl = $"https://cover.imglib.info/{id}.jpg",
                Genres = ["Drama", "Fantasy"],
                Chapters = 61,
                ReleaseYear = 2020,
            });
        var anilist = new StubProvider(
            "anilist",
            "AniList",
            onSearch: query =>
            [
                new ExternalMediaDto
                {
                    ExternalId = $"al-{query}",
                    ExternalSource = "AniList",
                    Type = "manga",
                    Title = query,
                    ReleaseYear = 2020,
                    Rating = 8.4,
                    RatingVotes = 500,
                }
            ],
            onGetDetails: (_, _) => null,
            searchReturnsFullDetails: true);

        var services = BuildServiceProvider(db, ["sociallib", "anilist"], new LocalCoverStubImageStorage(), socialLib, anilist);
        foreach (var job in jobQueue.Jobs)
        {
            await job.Work(services, CancellationToken.None, new Progress<JobProgressDto>());
        }

        foreach (var id in new[] { itemSingle.Id, itemBulkA.Id, itemBulkB.Id })
        {
            var enriched = (Manga)(await db.LoadMediaItemAsync(id, CancellationToken.None))!;
            enriched.SyncStatus.Should().Be(SyncStatus.Ready);
            enriched.PendingMatchesJson.Should().BeNull();
            enriched.CoverUrl.Should().StartWith("/media-assets/");
            enriched.Author.Should().StartWith("Author ");
            enriched.Description.Should().StartWith("Description ");
            enriched.Genres.Should().Contain("drama");
            LinkedSourceCatalog.GetFor(enriched).Should().Contain(s => s.Source == "AniList");
        }
    }

    [Fact]
    public async Task MergeDuplicateHandler_MergesSourcesDeletesDuplicateAndEnqueuesBatchEnrichment()
    {
        await using var db = CreateDbContext();

        var existing = new Manga
        {
            Title = "Для Дафны",
            Status = MediaStatus.Completed,
            SyncStatus = SyncStatus.Ready,
            ExternalSource = "MangaLib",
            ExternalId = "181668--dapeuneleul-wihayeo",
            TotalChapters = 55,
            CurrentChapter = 55,
            CoverUrl = "/media-assets/existing/cover.webp",
            Description = "Описание",
            Genres = "romance",
        };
        var duplicate = new Manga
        {
            Title = "For the Goddesses: For Daphne",
            Status = MediaStatus.Planned,
            SyncStatus = SyncStatus.NeedsReview,
            ExternalSource = "AniList",
            ExternalId = "201733",
            PendingMatchesJson = "{}",
        };
        await db.InsertMediaItemAsync(existing);
        await db.InsertMediaItemAsync(duplicate);

        var jobQueue = new CapturingJobManager();
        var deleteHandler = new StubDeleteMediaHandler(db);
        var mergeHandler = new MergeDuplicateHandler(db, deleteHandler, jobQueue);

        var res = await mergeHandler.HandleAsync(new MergeDuplicateCommand(existing.Id, duplicate.Id), CancellationToken.None);
        res.IsSuccess.Should().BeTrue();
        deleteHandler.DeletedIds.Should().ContainSingle().Which.Should().Be(duplicate.Id);
        jobQueue.Jobs.Should().ContainSingle(j => j.MediaId == existing.Id);

        var socialLib = new StubProvider("sociallib", "SocialLib", _ => [], (_, _) => null);
        var anilist = new StubProvider(
            "anilist",
            "AniList",
            onSearch: _ => [],
            onGetDetails: (id, _) => id == "201733"
                ? new ExternalMediaDto
                {
                    ExternalId = "201733",
                    ExternalSource = "AniList",
                    Type = "manga",
                    Title = "For the Goddesses: For Daphne",
                    Rating = 7.9,
                    Staff = [new ExternalStaffMemberDto("Yu-Yeon Kim", "Story", null)],
                }
                : null,
            searchReturnsFullDetails: true);

        var services = BuildServiceProvider(db, ["sociallib", "anilist"], socialLib, anilist);
        await jobQueue.Jobs[0].Work(services, CancellationToken.None, new Progress<JobProgressDto>());

        var survived = (Manga)(await db.LoadMediaItemAsync(existing.Id, CancellationToken.None))!;
        survived.SyncStatus.Should().Be(SyncStatus.Ready);
        MediaJsonCache.Deserialize<ExternalStaffMemberDto>(survived.StaffJson).Should().ContainSingle(s => s.Name == "Yu-Yeon Kim");
        LinkedSourceCatalog.GetFor(survived).Should().Contain(s => s.Source == "AniList" && s.ExternalId == "201733");
    }

    [Theory]
    [InlineData("100", true)]
    [InlineData("200", false)]
    [InlineData(null, true)]
    public async Task MergeDuplicateHandler_PreservesSteamLastPlayedForMatchingAppId(string? existingSteamId, bool shouldTransfer)
    {
        await using var db = CreateDbContext();
        var oldDate = new DateTime(2025, 1, 1, 0, 0, 0, DateTimeKind.Utc);
        var newDate = oldDate.AddMonths(1);
        var existing = new VideoGame
        {
            Title = "Existing game",
            Platform = "PC",
            ExternalSource = existingSteamId is null ? "RAWG" : "Steam",
            ExternalId = existingSteamId ?? "999",
            SteamLastPlayedAt = existingSteamId is null ? null : oldDate,
        };
        var duplicate = new VideoGame
        {
            Title = "Imported game",
            Platform = "PC",
            ExternalSource = "Steam",
            ExternalId = "100",
            SteamLastPlayedAt = newDate,
        };
        await db.InsertMediaItemAsync(existing);
        await db.InsertMediaItemAsync(duplicate);

        var handler = new MergeDuplicateHandler(db, new StubDeleteMediaHandler(db));
        var result = await handler.HandleAsync(new MergeDuplicateCommand(existing.Id, duplicate.Id), default);

        result.IsSuccess.Should().BeTrue();
        var kept = (VideoGame)(await db.LoadMediaItemAsync(existing.Id))!;
        kept.SteamLastPlayedAt.Should().Be(shouldTransfer ? newDate : oldDate);
    }

    private sealed class StubDeleteMediaHandler(AppDbContext db) : IDeleteMediaHandler
    {
        public List<Guid> DeletedIds { get; } = [];
        public async Task<Result> HandleAsync(DeleteMediaCommand command, CancellationToken ct)
        {
            DeletedIds.Add(command.Id);
            await db.DeleteMediaItemAsync(command.Id, ct);
            return Result.Success();
        }
    }

    private sealed class LocalCoverStubImageStorage : IImageStorageService
    {
        public Task<string?> SaveCoverAsync(string externalUrl, Guid itemId, CancellationToken ct = default, string folder = "cover") =>
            Task.FromResult<string?>($"/media-assets/{itemId}/cover/thumb.webp");
        public Task<MediaCoverItemDto?> SaveCoverVariantAsync(string externalUrl, Guid itemId, string? source = null, CancellationToken ct = default) =>
            Task.FromResult<MediaCoverItemDto?>(new MediaCoverItemDto("v1", $"/media-assets/{itemId}/covers/v1_thumb.webp", $"/media-assets/{itemId}/covers/v1_orig.webp", source, DateTime.UtcNow, externalUrl));
        public Task<MediaCoverItemDto?> SaveCoverVariantAsync(Stream content, Guid itemId, string? source = null, CancellationToken ct = default) =>
            Task.FromResult<MediaCoverItemDto?>(null);
        public Task<MediaGalleryItemDto?> SaveGalleryImageAsync(Stream content, Guid itemId, string? title = null, CancellationToken ct = default) =>
            Task.FromResult<MediaGalleryItemDto?>(null);
        public void DeleteCoverVariant(Guid itemId, string coverId) { }
        public void DeleteGalleryImage(Guid itemId, string imageId) { }
        public void DeleteCover(string? localCoverUrl) { }
        public void DeleteMediaFolder(Guid mediaId) { }
    }

    private static ServiceProvider BuildServiceProvider(
        AppDbContext db,
        string[] priorities,
        params StubProvider[] providers) =>
        BuildServiceProvider(db, priorities, imageStorage: null, providers);

    private static ServiceProvider BuildServiceProvider(
        AppDbContext db,
        string[] priorities,
        IImageStorageService? imageStorage,
        params StubProvider[] providers) =>
        BuildServiceProvider(db, priorities, imageStorage, providers, null);

    private static ServiceProvider BuildServiceProvider(
        AppDbContext db,
        string[] priorities,
        IImageStorageService? imageStorage,
        StubProvider[] providers,
        RawgGameService? gameService,
        OfflineDatabaseManager? offline = null,
        JobManager? jobs = null,
        bool registerGrouping = false)
    {
        var services = new ServiceCollection();
        if (jobs is not null) services.AddSingleton(jobs);
        if (registerGrouping) services.AddScoped<FranchiseGroupingService>();
        services.AddSingleton(db);
        if (offline is not null) services.AddSingleton(offline);
        services.AddMemoryCache();
        services.AddLogging();
        services.AddSingleton<RateLimitTracker>();
        services.AddSingleton<IMetadataProviderResolver>(new StubResolver(providers));
        services.AddSingleton<ISourcePriorityService>(new StubPriorityService(priorities));
        if (gameService is not null) services.AddSingleton(gameService);
        if (imageStorage is not null)
        {
            services.AddSingleton(imageStorage);
        }
        else
        {
            services.AddSingleton<IImageStorageService, StubImageStorage>();
        }
        services.AddSingleton(sp => new MetadataAggregatorService(
            sp.GetRequiredService<IMetadataProviderResolver>(),
            sp.GetRequiredService<ISourcePriorityService>(),
            sp.GetRequiredService<IMemoryCache>(),
            NullLogger<MetadataAggregatorService>.Instance,
            rateLimiter: sp.GetRequiredService<RateLimitTracker>()));
        return services.BuildServiceProvider();
    }

    private sealed class StubProvider(
        string id,
        string name,
        Func<string, IReadOnlyList<ExternalMediaDto>> onSearch,
        Func<string, string, ExternalMediaDto?> onGetDetails,
        bool searchReturnsFullDetails = false) : IMetadataProvider
    {
        public string Id => id;
        public string Name => name;
        public string Description => string.Empty;
        public IReadOnlyList<string> MediaTypes => ["manga", "book", "anime"];
        public bool RequiresApiKey => false;
        public bool OptionalApiKey => false;
        public bool IsDefault => false;
        public bool IsScraper => false;
        public bool SearchReturnsFullDetails => searchReturnsFullDetails;
        public ConcurrentQueue<string> SearchQueries { get; } = new();
        public int DetailsCalls;

        public Task<IReadOnlyList<ExternalMediaDto>> SearchAsync(string query, CancellationToken ct)
        {
            SearchQueries.Enqueue(query);
            return Task.FromResult(onSearch(query));
        }

        public Task<IReadOnlyList<ExternalMediaDto>> SearchByCreatorAsync(string creator, CancellationToken ct) =>
            SearchAsync(creator, ct);

        public Task<ExternalMediaDto?> GetDetailsAsync(string externalId, string title, CancellationToken ct)
        {
            Interlocked.Increment(ref DetailsCalls);
            return Task.FromResult(onGetDetails(externalId, title));
        }

        public Task<ConnectionTestResult> TestConnectionAsync(CancellationToken ct) =>
            Task.FromResult(new ConnectionTestResult(true, 0, "ok"));
    }

    private sealed class StubResolver(params StubProvider[] providers) : IMetadataProviderResolver
    {
        public IMetadataProvider? Resolve(string type, string? source = null)
        {
            if (string.IsNullOrWhiteSpace(source)) return providers.FirstOrDefault();
            var norm = MediaMerger.NormalizeSourceKey(source);
            return providers.FirstOrDefault(p =>
                string.Equals(p.Id, norm, StringComparison.OrdinalIgnoreCase) ||
                string.Equals(p.Id, source, StringComparison.OrdinalIgnoreCase));
        }
    }

    private sealed class StubPriorityService(params string[] sources) : ISourcePriorityService
    {
        public int Version => 1;
        public ValueTask<IReadOnlyList<string>> GetPrioritiesAsync(string type, CancellationToken ct) =>
            ValueTask.FromResult<IReadOnlyList<string>>(sources);
        public Task<IReadOnlySet<string>> GetDisabledSourcesAsync(CancellationToken ct) =>
            Task.FromResult<IReadOnlySet<string>>(new HashSet<string>());
        public Task SetSourceEnabledAsync(string sourceId, bool enabled, CancellationToken ct) => Task.CompletedTask;
        public void InvalidateCache() { }
    }

    private sealed class StubImageStorage : IImageStorageService
    {
        public int Downloads;
        public Task<string?> SaveCoverAsync(string externalUrl, Guid itemId, CancellationToken ct = default, string folder = "cover")
        {
            Interlocked.Increment(ref Downloads);
            return Task.FromResult<string?>(null);
        }
        public Task<MediaCoverItemDto?> SaveCoverVariantAsync(string externalUrl, Guid itemId, string? source = null, CancellationToken ct = default)
        {
            Interlocked.Increment(ref Downloads);
            return Task.FromResult<MediaCoverItemDto?>(null);
        }
        public Task<MediaCoverItemDto?> SaveCoverVariantAsync(Stream content, Guid itemId, string? source = null, CancellationToken ct = default) =>
            Task.FromResult<MediaCoverItemDto?>(null);
        public Task<MediaGalleryItemDto?> SaveGalleryImageAsync(Stream content, Guid itemId, string? title = null, CancellationToken ct = default) =>
            Task.FromResult<MediaGalleryItemDto?>(null);
        public void DeleteCoverVariant(Guid itemId, string coverId) { }
        public void DeleteGalleryImage(Guid itemId, string imageId) { }
        public void DeleteCover(string? localCoverUrl) { }
        public void DeleteMediaFolder(Guid mediaId) { }
    }

    private sealed class StubHttpFactory(Func<HttpRequestMessage, HttpResponseMessage> handler) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(new StubHttpHandler(handler))
        {
            BaseAddress = new Uri("https://graphql.anilist.co/")
        };
    }

    private sealed class StubHttpHandler(Func<HttpRequestMessage, HttpResponseMessage> handler) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(handler(request));
    }

    private sealed class CapturingJobManager : IJobManager
    {
        private readonly System.Threading.Channels.Channel<QueuedJob> _channel =
            System.Threading.Channels.Channel.CreateUnbounded<QueuedJob>();

        public List<QueuedJob> Jobs { get; } = [];

        public System.Threading.Channels.ChannelReader<QueuedJob> Reader => _channel.Reader;

        public Guid Enqueue(
            Guid? mediaId,
            string title,
            Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> work,
            bool highPriority = false,
            string initialStep = "В очереди")
        {
            var id = Guid.NewGuid();
            Jobs.Add(new QueuedJob(id, mediaId, title, DateTime.UtcNow, work));
            return id;
        }

        public IReadOnlyList<JobProgressDto> GetSnapshot() => [];
        public bool CancelJob(Guid jobId) => false;
        public async IAsyncEnumerable<JobProgressDto> SubscribeAsync(
            [System.Runtime.CompilerServices.EnumeratorCancellation] CancellationToken ct)
        {
            await Task.CompletedTask;
            yield break;
        }
        public CancellationTokenSource CreateRunnerToken(Guid jobId, CancellationToken stoppingToken) =>
            CancellationTokenSource.CreateLinkedTokenSource(stoppingToken);
    }
}
