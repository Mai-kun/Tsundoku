using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.CreateMedia;
using MediaTracker.Server.Features.Media.MediaContract;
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
