using System.Net;
using System.Text;
using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.External.RelinkMedia;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.AniList;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.MangaUpdates;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public class LinkedSourcesPrimarySwitchTests : IDisposable
{
    private readonly string _tempDir;

    public LinkedSourcesPrimarySwitchTests()
    {
        _tempDir = Path.Combine(Path.GetTempPath(), $"tsundoku_linked_switch_{Guid.NewGuid():N}");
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

    [Fact]
    public async Task RelinkInvalidatesThePreviousTitlesRecommendationsOnlyOnSuccess()
    {
        await using var db = CreateDbContext();
        var manga = new Manga { Title = "Original", ExternalSource = "AniList", ExternalId = "10" };
        const string previous = """[{"id":"11","source":"AniList","title":"Old suggestion"}]""";
        manga.CacheRecommendations(previous, DateTime.UtcNow);
        await db.InsertMediaItemAsync(manga);
        var provider = new StubProvider("anilist", "AniList", _ => [], (id, _) =>
            id == "20"
                ? new ExternalMediaDto
                {
                    ExternalId = id,
                    ExternalSource = "AniList",
                    Type = "manga",
                    Title = "Replacement",
                }
                : null);
        using var services = (ServiceProvider)BuildServices(db, ["anilist"], provider);
        var handler = new RelinkMediaHandler(
            db, services.GetRequiredService<MetadataAggregatorService>(),
            services.GetRequiredService<IImageStorageService>(), services.GetRequiredService<IMemoryCache>());

        var missing = await handler.HandleAsync(new(manga.Id, new("19", "anilist", "manga")), default);
        Assert.True(missing.IsFailure);
        var unchanged = (await db.LoadMediaItemAsync(manga.Id))!;
        Assert.Equal(previous, unchanged.RecommendationsJson);
        Assert.True(unchanged.HasFreshRecommendations(DateTime.UtcNow));

        var result = await handler.HandleAsync(new(manga.Id, new("20", "anilist", "manga")), default);
        Assert.True(result.TryGetValue(out var detail));
        Assert.Equal("20", detail.ExternalId);
        Assert.Empty(detail.Recommendations);
        Assert.Null(detail.RecommendationsUpdatedAt);
        var reloaded = (await db.LoadMediaItemAsync(manga.Id))!;
        Assert.Null(reloaded.RecommendationsJson);
        Assert.Null(reloaded.RecommendationsUpdatedAt);
    }

    [Theory]
    [InlineData("AniList", true)]
    [InlineData("Kitsu", true)]
    [InlineData("Kitsu", false)]
    public async Task RelinkUsesTheSelectedRecommendationIdAndPreservesOtherBindings(string primary, bool storedLinks)
    {
        await using var db = CreateDbContext();
        var manga = new Manga
        {
            Title = "Original",
            ExternalSource = primary,
            ExternalId = primary == "AniList" ? "10" : "30",
            LinkedSourcesJson = storedLinks ? LinkedSourceCatalog.Serialize(
            [
                new("AniList", "10", "https://anilist.co/manga/10", primary == "AniList", "Original", null),
                new("Kitsu", "30", null, primary == "Kitsu", "Other title", null),
            ]) : null,
        };
        await db.InsertMediaItemAsync(manga);
        var provider = new StubProvider("anilist", "AniList", _ => [], (id, _) =>
            new ExternalMediaDto { ExternalId = id, ExternalSource = "AniList", Type = "manga", Title = "New" });
        using var services = (ServiceProvider)BuildServices(db, ["anilist"], provider);
        var handler = new RelinkMediaHandler(
            db, services.GetRequiredService<MetadataAggregatorService>(),
            services.GetRequiredService<IImageStorageService>(), services.GetRequiredService<IMemoryCache>());

        var result = await handler.HandleAsync(new(manga.Id, new("20", "anilist", "manga")), default);

        Assert.True(result.IsSuccess);
        var reloaded = (await db.LoadMediaItemAsync(manga.Id))!;
        Assert.Equal("AniList", reloaded.ExternalSource);
        Assert.Equal("20", reloaded.ExternalId);
        var links = LinkedSourceCatalog.GetFor(reloaded);
        var selected = Assert.Single(links, link => link.IsPrimary);
        Assert.Equal("AniList", selected.Source);
        Assert.Equal("20", selected.ExternalId);
        Assert.Equal("https://anilist.co/manga/20", selected.Url);
        Assert.Equal("30", Assert.Single(links, link => link.Source == "Kitsu").ExternalId);
    }

    [Fact]
    public async Task CrownSwitch_FromMangaLibToAniListWithUrlId_NormalizesIdOverwritesAndPreservesMangaLibAndUserFields()
    {
        await using var db = CreateDbContext();
        var started = new DateTime(2025, 1, 10, 0, 0, 0, DateTimeKind.Utc);
        var finished = new DateTime(2025, 2, 15, 0, 0, 0, DateTimeKind.Utc);

        var manga = new Manga
        {
            Title = "Человек-бензопила",
            OriginalTitle = "Old Original",
            Description = "Old MangaLib description",
            Author = "Old Author",
            Genres = "экшен",
            ExternalSource = "MangaLib",
            ExternalId = "12345--chainsaw-man",
            ImportSource = "MangaLib",
            Score = 9,
            CurrentChapter = 45,
            TotalChapters = 50,
            StartedAt = started,
            FinishedAt = finished,
            Notes = "Keep my personal note",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize(
            [
                new LinkedSourceDto("MangaLib", "12345--chainsaw-man", "https://mangalib.me/ru/manga/12345--chainsaw-man", true, "Человек-бензопила", ["Название", "Описание", "Автор", "Жанры", "Главы", "Постер", "Рейтинг"]),
                new LinkedSourceDto("AniList", "https://anilist.co/manga/105778/Chainsaw-Man/", null, false, "Chainsaw Man", ["Рейтинг"]),
            ]),
        };
        manga.SetStatus(MediaStatus.InProgress);
        await db.InsertMediaItemAsync(manga);

        var capturedAniListId = string.Empty;
        var aniListProvider = new StubProvider(
            "anilist",
            "AniList",
            onGetDetails: (id, _) =>
            {
                capturedAniListId = id;
                return id == "105778"
                    ? new ExternalMediaDto
                    {
                        ExternalId = "105778",
                        ExternalSource = "AniList",
                        ExternalUrl = "https://anilist.co/manga/105778",
                        Type = "manga",
                        Title = "Chainsaw Man",
                        OriginalTitle = "チェンソーマン",
                        RomajiTitle = "Chainsaw Man",
                        Description = "Denji has a simple dream—to live a happy and peaceful life.",
                        CoverUrl = "https://s4.anilist.co/file/anilistcdn/media/manga/cover/large/bx105778.jpg",
                        Author = "Tatsuki Fujimoto",
                        ReleaseYear = 2018,
                        Genres = ["Action", "Horror"],
                        Chapters = 97,
                        Volumes = null, // Intentionally missing from AniList so MangaLib fills the gap
                        Staff = [new ExternalStaffMemberDto("Tatsuki Fujimoto", "Story & Art", null)],
                        Cast = [new CastMemberDto("Denji", "Denji", null)],
                        Rating = 8.7,
                    }
                    : null;
            },
            onSearch: _ => []);

        var mangaLibProvider = new StubProvider(
            "sociallib",
            "SocialLib",
            onGetDetails: (id, _) => id == "12345--chainsaw-man"
                ? new ExternalMediaDto
                {
                    ExternalId = "12345--chainsaw-man",
                    ExternalSource = "MangaLib",
                    ExternalUrl = "https://mangalib.me/ru/manga/12345--chainsaw-man",
                    Type = "manga",
                    Title = "Человек-бензопила",
                    Description = "Old MangaLib description",
                    Author = "Тацуки Фудзимото",
                    Volumes = 11,
                    Rating = 9.2,
                }
                : null,
            onSearch: _ => []);

        var services = BuildServices(db, ["anilist", "sociallib"], aniListProvider, mangaLibProvider);

        // Simulate PUT /linked-sources/AniList/primary promotion + RefreshMetadataCommand(FillMissingOnly: false, UpdateMainCover: true)
        var initial = LinkedSourceCatalog.GetFor(manga);
        var target = initial.First(s => s.Source.Equals("AniList", StringComparison.OrdinalIgnoreCase));
        var normalizedId = LinkedSourceCatalog.NormalizeExternalId(target.Source, target.ExternalId);
        var updatedSources = initial.Select(s => s.Source == target.Source
            ? s with { IsPrimary = true, ExternalId = normalizedId, Url = LinkedSourceCatalog.BuildSourcePageUrl(s.Source, normalizedId, manga) }
            : s with { IsPrimary = false }).ToList();

        manga.ExternalSource = target.Source;
        manga.ExternalId = normalizedId;
        LinkedSourceCatalog.SaveFor(manga, updatedSources);
        await db.UpdateMediaItemAsync(manga, CancellationToken.None);

        var jobManager = new CapturingJobManager();
        var refreshHandler = new RefreshMetadataHandler(db, jobManager);
        var command = new RefreshMetadataCommand(manga.Id, FillMissingOnly: false, UpdateMainCover: true);
        var enqueueResult = await refreshHandler.HandleAsync(command, CancellationToken.None);

        enqueueResult.IsSuccess.Should().BeTrue();
        jobManager.Jobs.Should().ContainSingle();
        command.EnqueuedJobId.Should().Be(jobManager.Jobs[0].JobId);
        await jobManager.Jobs[0].Work(services, CancellationToken.None, new Progress<JobProgressDto>());

        var reloaded = await db.LoadMediaItemAsync(manga.Id, CancellationToken.None) as Manga;
        reloaded.Should().NotBeNull();
        capturedAniListId.Should().Be("105778");

        // Primary binding updated atomically; AniList data overwrote card metadata; MangaLib filled Volumes gap & kept user fields
        reloaded!.ExternalSource.Should().Be("AniList");
        reloaded.ExternalId.Should().Be("105778");
        reloaded.OriginalTitle.Should().Be("チェンソーマン");
        reloaded.Description.Should().Contain("Denji has a simple dream");
        reloaded.Author.Should().Be("Tatsuki Fujimoto");
        reloaded.ReleaseYear.Should().Be(2018);
        reloaded.TotalChapters.Should().Be(97);
        reloaded.TotalVolumes.Should().Be(11);
        reloaded.CoverUrl.Should().Be("/covers/test.webp");
        reloaded.StaffJson.Should().Contain("Tatsuki Fujimoto");
        reloaded.CastJson.Should().Contain("Denji");

        // User progress, score, dates and notes must remain untouched
        reloaded.CurrentChapter.Should().Be(45);
        reloaded.Score.Should().Be(9);
        reloaded.StartedAt.Should().Be(started);
        reloaded.FinishedAt.Should().Be(finished);
        reloaded.Notes.Should().Be("Keep my personal note");

        // LinkedSourcesJson preserves MangaLib with recalculated ProvidedFields & promotes AniList with full CollectItemFields
        var finalSources = LinkedSourceCatalog.GetFor(reloaded);
        var aniListRow = finalSources.Single(s => s.Source == "AniList");
        aniListRow.IsPrimary.Should().BeTrue();
        aniListRow.ExternalId.Should().Be("105778");
        aniListRow.Url.Should().Be("https://anilist.co/manga/105778");
        aniListRow.ProvidedFields.Should().NotBeNullOrEmpty();

        var mangaLibRow = finalSources.Single(s => s.Source == "MangaLib");
        mangaLibRow.IsPrimary.Should().BeFalse();
        mangaLibRow.ExternalId.Should().Be("12345--chainsaw-man");
        mangaLibRow.Url.Should().Be("https://mangalib.me/ru/manga/12345--chainsaw-man");
        mangaLibRow.ProvidedFields.Should().Contain(["Тома", "Рейтинг"]);
        mangaLibRow.ProvidedFields.Should().NotContain("Описание");
    }

    [Fact]
    public async Task CrownSwitch_FromMangaLibToRatingOnlyAniList_ClearsOldSlugAndResolvesViaOriginalTitle()
    {
        await using var db = CreateDbContext();
        var manga = new Manga
        {
            Title = "Поднятие уровня в одиночку",
            OriginalTitle = "Solo Leveling",
            ExternalSource = "MangaLib",
            ExternalId = "99999--solo-leveling",
            ExternalRatingsJson = MediaMetadataApplier.SerializeRatings(
                [new ExternalRatingDto { Source = "AniList", Rating = 8.6 }]),
            LinkedSourcesJson = LinkedSourceCatalog.Serialize(
            [
                new LinkedSourceDto("MangaLib", "99999--solo-leveling", null, true, "Поднятие уровня в одиночку", null),
            ]),
        };
        await db.InsertMediaItemAsync(manga);

        string? searchedTitle = null;
        var aniListProvider = new StubProvider(
            "anilist",
            "AniList",
            onGetDetails: (id, title) =>
            {
                searchedTitle = title;
                return string.IsNullOrEmpty(id) && title == "Solo Leveling"
                    ? new ExternalMediaDto
                    {
                        ExternalId = "105398",
                        ExternalSource = "AniList",
                        ExternalUrl = "https://anilist.co/manga/105398",
                        Type = "manga",
                        Title = "Solo Leveling",
                        Description = "Ten years ago, the Gate appeared.",
                        Chapters = 179,
                    }
                    : null;
            },
            onSearch: _ => []);

        var services = BuildServices(db, ["anilist"], aniListProvider);

        var sources = LinkedSourceCatalog.GetFor(manga);
        var aniTarget = sources.Single(s => s.Source == "AniList");
        aniTarget.ExternalId.Should().BeEmpty();

        manga.ExternalSource = aniTarget.Source;
        manga.ExternalId = LinkedSourceCatalog.NormalizeExternalId(aniTarget.Source, aniTarget.ExternalId);
        LinkedSourceCatalog.SaveFor(manga, sources.Select(s => s with { IsPrimary = s.Source == "AniList" }).ToList());
        await db.UpdateMediaItemAsync(manga, CancellationToken.None);

        var jobManager = new CapturingJobManager();
        var handler = new RefreshMetadataHandler(db, jobManager);
        await handler.HandleAsync(new RefreshMetadataCommand(manga.Id, FillMissingOnly: false, UpdateMainCover: true), CancellationToken.None);
        await jobManager.Jobs[0].Work(services, CancellationToken.None, new Progress<JobProgressDto>());

        searchedTitle.Should().Be("Solo Leveling");
        var reloaded = await db.LoadMediaItemAsync(manga.Id, CancellationToken.None) as Manga;
        reloaded!.ExternalSource.Should().Be("AniList");
        reloaded.ExternalId.Should().Be("105398");
        var linked = LinkedSourceCatalog.GetFor(reloaded);
        linked.Single(s => s.Source == "AniList").ExternalId.Should().Be("105398");
        linked.Single(s => s.Source == "AniList").Url.Should().Be("https://anilist.co/manga/105398");
        linked.Single(s => s.Source == "MangaLib").ExternalId.Should().Be("99999--solo-leveling");
    }

    [Fact]
    public async Task AniListMetadataProvider_NormalizesUrlAndPrefixedIdsInGetDetails()
    {
        string? capturedBody = null;
        var factory = new StubHttpFactory(req =>
        {
            capturedBody = req.Content!.ReadAsStringAsync().GetAwaiter().GetResult();
            const string json = """{"data":{"Media":{"id":105778,"type":"MANGA","format":"MANGA","title":{"english":"Chainsaw Man","romaji":"Chainsaw Man","native":"チェンソーマン"}}}}""";
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(json, Encoding.UTF8, "application/json")
            };
        }, "https://graphql.anilist.co/");

        var provider = new AniListMetadataProvider(factory, "anilist:manga");
        var dto = await provider.GetDetailsAsync("https://anilist.co/manga/105778/Chainsaw-Man/", "Chainsaw Man", CancellationToken.None);

        dto.Should().NotBeNull();
        dto!.ExternalId.Should().Be("105778");
        dto.ExternalUrl.Should().Be("https://anilist.co/manga/105778");
        using var doc = JsonDocument.Parse(capturedBody!);
        doc.RootElement.GetProperty("variables").GetProperty("id").GetInt32().Should().Be(105778);
    }

    [Fact]
    public async Task MangaUpdatesMetadataProvider_ExtractsUrlAndResolvesFallbackPageLinks()
    {
        var factory = new StubHttpFactory(_ =>
        {
            const string json = """{"series_id":47228290987,"url":"https://www.mangaupdates.com/series/abc123/chainsaw-man","title":"Chainsaw Man"}""";
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(json, Encoding.UTF8, "application/json")
            };
        }, "https://api.mangaupdates.com/v1/");

        var provider = new MangaUpdatesMetadataProvider(factory);
        var dto = await provider.GetDetailsAsync("https://www.mangaupdates.com/series.html?id=47228290987", "Chainsaw Man", CancellationToken.None);

        dto.Should().NotBeNull();
        dto!.ExternalId.Should().Be("47228290987");
        dto.ExternalUrl.Should().Be("https://www.mangaupdates.com/series/abc123/chainsaw-man");

        var item = new Manga
        {
            Title = "Chainsaw Man",
            ExternalSource = "MangaUpdates",
            ExternalId = "47228290987",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize(
            [
                new LinkedSourceDto("MangaUpdates", "47228290987", null, true, "Chainsaw Man", null),
                new LinkedSourceDto("AniList", "105778", null, false, "Chainsaw Man", null),
                new LinkedSourceDto("MangaDex", "a1c7c817-4e59-43b7-9365-09675a149a6f", null, false, "Chainsaw Man", null),
            ]),
        };

        var links = LinkedSourceCatalog.GetFor(item);
        links.Single(s => s.Source == "MangaUpdates").Url.Should().Be("https://www.mangaupdates.com/series.html?id=47228290987");
        links.Single(s => s.Source == "AniList").Url.Should().Be("https://anilist.co/manga/105778");
        links.Single(s => s.Source == "MangaDex").Url.Should().Be("https://mangadex.org/title/a1c7c817-4e59-43b7-9365-09675a149a6f");
    }

    private static IServiceProvider BuildServices(
        AppDbContext db,
        string[] priorities,
        params StubProvider[] providers)
    {
        var services = new ServiceCollection();
        services.AddSingleton(db);
        services.AddMemoryCache();
        services.AddLogging();
        services.AddSingleton<RateLimitTracker>();
        services.AddSingleton<IMetadataProviderResolver>(new StubResolver(providers));
        services.AddSingleton<ISourcePriorityService>(new StubPriorityService(priorities));
        services.AddSingleton<IImageStorageService, StubImageStorage>();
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
        Func<string, string, ExternalMediaDto?> onGetDetails) : IMetadataProvider
    {
        public string Id => id;
        public string Name => name;
        public string Description => string.Empty;
        public IReadOnlyList<string> MediaTypes => ["manga", "book", "anime"];
        public bool RequiresApiKey => false;
        public bool OptionalApiKey => false;
        public bool IsDefault => false;
        public bool IsScraper => false;
        public bool SearchReturnsFullDetails => true;

        public Task<IReadOnlyList<ExternalMediaDto>> SearchAsync(string query, CancellationToken ct) =>
            Task.FromResult(onSearch(query));

        public Task<IReadOnlyList<ExternalMediaDto>> SearchByCreatorAsync(string creator, CancellationToken ct) =>
            SearchAsync(creator, ct);

        public Task<ExternalMediaDto?> GetDetailsAsync(string externalId, string title, CancellationToken ct) =>
            Task.FromResult(onGetDetails(externalId, title));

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
        public Task<string?> SaveCoverAsync(string externalUrl, Guid itemId, CancellationToken ct = default, string folder = "cover") =>
            Task.FromResult<string?>("/covers/test.webp");
        public Task<MediaCoverItemDto?> SaveCoverVariantAsync(string externalUrl, Guid itemId, string? source = null, CancellationToken ct = default) =>
            Task.FromResult<MediaCoverItemDto?>(null);
        public Task<MediaCoverItemDto?> SaveCoverVariantAsync(Stream content, Guid itemId, string? source = null, CancellationToken ct = default) =>
            Task.FromResult<MediaCoverItemDto?>(null);
        public Task<MediaGalleryItemDto?> SaveGalleryImageAsync(Stream content, Guid itemId, string? title = null, CancellationToken ct = default) =>
            Task.FromResult<MediaGalleryItemDto?>(null);
        public void DeleteCoverVariant(Guid itemId, string coverId) { }
        public void DeleteGalleryImage(Guid itemId, string imageId) { }
        public void DeleteCover(string? localCoverUrl) { }
        public void DeleteMediaFolder(Guid mediaId) { }
    }

    private sealed class StubHttpFactory(Func<HttpRequestMessage, HttpResponseMessage> handler, string baseAddress) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(new StubHttpHandler(handler))
        {
            BaseAddress = new Uri(baseAddress)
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
        public Guid Enqueue(Guid? mediaId, string title, Func<IServiceProvider, CancellationToken, IProgress<JobProgressDto>, Task> work, bool highPriority = false, string initialStep = "В очереди")
        {
            var id = Guid.NewGuid();
            Jobs.Add(new QueuedJob(id, mediaId, title, DateTime.UtcNow, work));
            return id;
        }
        public IReadOnlyList<JobProgressDto> GetSnapshot() => [];
        public bool CancelJob(Guid jobId) => false;
        public async IAsyncEnumerable<JobProgressDto> SubscribeAsync([System.Runtime.CompilerServices.EnumeratorCancellation] CancellationToken ct) { await Task.CompletedTask; yield break; }
        public CancellationTokenSource CreateRunnerToken(Guid jobId, CancellationToken stoppingToken) =>
            CancellationTokenSource.CreateLinkedTokenSource(stoppingToken);
    }
}
