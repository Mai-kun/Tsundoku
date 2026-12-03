using System.Collections.Concurrent;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.EnrichMetadata;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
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
        var db = new AppDbContext($"Data Source={dbPath}");
        db.Database.EnsureCreated();
        return db;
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
        db.MediaItems.Add(item);
        await db.SaveChangesAsync();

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
        db.MediaItems.Add(item);
        await db.SaveChangesAsync();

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

    private static ServiceProvider BuildServiceProvider(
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
        public Task<string?> SaveCoverAsync(string externalUrl, Guid itemId, CancellationToken ct = default, string folder = "cover") =>
            Task.FromResult<string?>(null);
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
}
