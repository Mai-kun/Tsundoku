using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.CreateMedia;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Media.UpdateMedia;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Persistence.Franchises;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class EditorPersistenceTests : IDisposable
{
    private readonly DirectoryInfo _root = Directory.CreateTempSubdirectory("tsundoku-editor-");
    private readonly MemoryCache _cache = new(new MemoryCacheOptions());

    [Theory]
    [InlineData("book")]
    [InlineData("manga")]
    [InlineData("movie")]
    [InlineData("tvshow")]
    [InlineData("game")]
    public async Task Create_RoundTripsExplicitStatusDatesScoreAndQuotesInOneWrite(string type)
    {
        var created = await CreateAsync($$"""
            {"type":"{{type}}","title":"Test","author":"Author","platform":"PC","score":9,"status":2,
             "startedAt":"2024-01-02T03:04:05Z","finishedAt":"2024-02-01T04:05:06Z",
             "quotesJson":"[{\"text\":\"A quote\"}]"}
            """);
        await using var reopened = await OpenAsync();
        var saved = Assert.IsAssignableFrom<MediaItem>(await reopened.LoadMediaItemAsync(created.Id));

        var started = new DateTime(2024, 1, 2, 3, 4, 5, DateTimeKind.Utc);
        var finished = new DateTime(2024, 2, 1, 4, 5, 6, DateTimeKind.Utc);
        Assert.Equal(MediaStatus.Completed, saved.Status);
        Assert.Equal(9, saved.Score);
        Assert.Equal(started, saved.StartedAt);
        Assert.Equal(finished, saved.FinishedAt);
        Assert.Equal("""[{"text":"A quote"}]""", saved.QuotesJson);
        Assert.Equal(saved.Status, created.Status);
        Assert.Equal(saved.Score, created.Score);
        Assert.Equal(saved.StartedAt, created.StartedAt);
        Assert.Equal(saved.FinishedAt, created.FinishedAt);
        Assert.Equal(saved.QuotesJson, created.QuotesJson);
    }

    [Fact]
    public async Task Dates_OmissionKeepsAutomaticDatesAndExplicitClearRemovesThem()
    {
        var created = await CreateAsync("""{"type":"movie","title":"Test","status":2,"score":7}""");
        Assert.NotNull(created.FinishedAt);
        var updated = await EditAsync(created.Id, """{"startedAt":"2024-01-02T03:00:00Z"}""");
        Assert.Equal(created.FinishedAt, updated.FinishedAt);
        Assert.NotNull(updated.StartedAt);
        await EditAsync(created.Id, """{"clearStartedAt":true,"clearFinishedAt":true,"clearScore":true}""");
        await using var reopened = await OpenAsync();
        var saved = Assert.IsType<Movie>(await reopened.LoadMediaItemAsync(created.Id));
        Assert.Null(saved.Score);
        Assert.Null(saved.StartedAt);
        Assert.Null(saved.FinishedAt);
    }

    [Theory]
    [InlineData("movie")]
    [InlineData("tvshow")]
    public async Task Edit_SavesStudioAnimeAndTypeSpecificFields(string type)
    {
        var created = await CreateAsync($$"""
            {"type":"{{type}}","title":"Test","durationMinutes":90,"studio":"Before","network":"Old","isAnime":true}
            """);
        var unchanged = await EditAsync(created.Id, """{"studio":"Before","isAnime":true}""");
        Assert.False(unchanged.IsCustomEdited);
        var changed = await EditAsync(created.Id, """
            {"studio":"New","network":"Channel","durationMinutes":0,"isAnime":false}
            """);
        Assert.True(changed.IsCustomEdited);
        var updated = await EditAsync(created.Id, """{"notes":"unrelated edit"}""");
        await using var reopened = await OpenAsync();
        var saved = await reopened.LoadMediaItemAsync(created.Id);
        if (type == "movie")
        {
            var movie = Assert.IsType<Movie>(saved);
            Assert.Equal(0, movie.DurationMinutes);
            Assert.Equal(movie.DurationMinutes, updated.DurationMinutes);
            Assert.False(movie.IsAnime);
            Assert.Equal("New", movie.Studio);
        }
        else
        {
            var show = Assert.IsType<TvShow>(saved);
            Assert.Equal("Channel", show.Network);
            Assert.Equal(show.Network, updated.Network);
            Assert.Equal(90, show.EpisodeDurationMinutes);
            Assert.False(show.IsAnime);
            Assert.Equal("New", show.Studio);
        }
        Assert.False(updated.IsAnime);
        Assert.Equal("New", updated.Studio);
    }

    [Fact]
    public async Task AnimeChange_DoesNotReclassifyAnExistingFranchiseMember()
    {
        var group = new Franchise { Id = Guid.NewGuid(), Name = "Group", MediaType = "movie", IsUserConfirmed = true };
        var movie = new Movie { Title = "Original", FranchiseId = group.Id };
        await using (var db = await OpenAsync())
        {
            await db.CreateFranchiseAsync(group);
            await db.InsertMediaItemAsync(movie);
            var request = JsonSerializer.Deserialize("""{"isAnime":true,"title":"Other"}""",
                AppJsonSerializerContext.Default.UpdateMediaRequest)!;
            var handler = new UpdateMediaHandler(db, new UpdateMediaRequestValidator(), _cache);
            Assert.True((await handler.HandleAsync(new(movie.Id, request), default)).IsFailure);
        }
        await using var reopened = await OpenAsync();
        var saved = Assert.IsType<Movie>(await reopened.LoadMediaItemAsync(movie.Id));
        Assert.False(saved.IsAnime);
        Assert.Equal("Original", saved.Title);
        Assert.Equal(group.Id, saved.FranchiseId);
    }

    [Theory]
    [InlineData("hoursPlayed")]
    [InlineData("durationMinutes")]
    public void Edit_RejectsNegativeHoursOrDuration(string field)
    {
        var request = JsonSerializer.Deserialize($$"""{"{{field}}":-1}""",
            AppJsonSerializerContext.Default.UpdateMediaRequest)!;
        Assert.False(new UpdateMediaRequestValidator().Validate(request).IsValid);
    }

    [Fact]
    public async Task Game_EditPreservesZeroHoursAndAllowsExplicitClear()
    {
        var created = await CreateAsync("""{"type":"game","title":"Test","platform":"PC","hoursPlayed":42}""");
        var edited = await EditAsync(created.Id, """{"hoursPlayed":0}""");
        Assert.Equal(0, edited.HoursPlayed);
        var unrelated = await EditAsync(created.Id, """{"notes":"still zero"}""");
        Assert.Equal(0, unrelated.HoursPlayed);
        await EditAsync(created.Id, """{"clearHoursPlayed":true}""");
        await using var reopened = await OpenAsync();
        Assert.Null(Assert.IsType<VideoGame>(await reopened.LoadMediaItemAsync(created.Id)).HoursPlayed);
    }

    [Theory]
    [InlineData("manga")]
    [InlineData("book")]
    public async Task Reading_EditPreservesZeroVolumeAndCanClearOptionalTotals(string type)
    {
        var created = await CreateAsync($$"""
            {"type":"{{type}}","author":"Author","title":"Test","currentVolume":3,"totalChapters":20,"totalVolumes":8}
            """);
        await EditAsync(created.Id, """{"currentVolume":0,"clearTotalVolumes":true,"clearTotalChapters":true}""");
        var saved = await EditAsync(created.Id, """{"notes":"unrelated edit"}""");
        Assert.Equal(0, saved.CurrentVolume);
        Assert.Null(saved.TotalVolumes);
        Assert.Null(saved.TotalChapters);
    }

    private async Task<MediaDetailDto> CreateAsync(string json)
    {
        using var paths = new AppPaths(_root.FullName, hasExplicitDataDir: true, isDevSandbox: false);
        using var http = new HttpClient();
        var storage = new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance);
        await using var db = await OpenAsync();
        var handler = new CreateMediaHandler(db, new CreateMediaRequestValidator(), storage,
            new FranchiseService(), new JobManager(), _cache);
        var request = JsonSerializer.Deserialize(json, AppJsonSerializerContext.Default.CreateMediaRequest)!;
        var result = await handler.HandleAsync(new(request), default);
        Assert.True(result.IsSuccess);
        return result.Value!;
    }

    private async Task<MediaDetailDto> EditAsync(Guid id, string json)
    {
        await using var db = await OpenAsync();
        var handler = new UpdateMediaHandler(db, new UpdateMediaRequestValidator(), _cache);
        var request = JsonSerializer.Deserialize(json, AppJsonSerializerContext.Default.UpdateMediaRequest)!;
        var result = await handler.HandleAsync(new(id, request), default);
        Assert.True(result.IsSuccess);
        return result.Value!;
    }

    private async Task<AppDbContext> OpenAsync()
    {
        var db = new AppDbContext($"Data Source={Path.Combine(_root.FullName, "tracker.db")};Pooling=False");
        await db.EnsureSchemaAsync();
        return db;
    }

    public void Dispose()
    {
        _cache.Dispose();
        _root.Delete(recursive: true);
    }
}
