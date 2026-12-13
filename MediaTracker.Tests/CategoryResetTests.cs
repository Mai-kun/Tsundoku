using FluentAssertions;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Settings.ResetData;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CategoryResetTests
{
    [Theory]
    [InlineData("anime", 2)]
    [InlineData("tvshow", 1)]
    [InlineData("movie", 1)]
    [InlineData("manga", 1)]
    [InlineData("game", 1)]
    [InlineData("book", 1)]
    [InlineData("game", 1, "book")]
    public async Task ResetCategories_DeleteOnlySelectedTitlesAndTheirOwnedAssets(
        string category, int expectedCount, string? additionalCategory = null)
    {
        var root = Path.Combine(Path.GetTempPath(), $"tsundoku_category_reset_{Guid.NewGuid():N}");
        try
        {
            var paths = new AppPaths(root, isDevelopment: true, isDevSandbox: false);
            Directory.CreateDirectory(root);
            await using var db = new AppDbContext($"Data Source={Path.Combine(root, "test.db")};Pooling=False");
            await db.EnsureSchemaAsync();
            var entries = new (string Category, MediaItem Item)[]
            {
                ("anime", new Movie { Title = "Anime film", IsAnime = true }),
                ("anime", new TvShow { Title = "Anime series", IsAnime = true }),
                ("tvshow", new TvShow { Title = "TV series" }),
                ("movie", new Movie { Title = "Film" }),
                ("manga", new Manga { Title = "Manga" }),
                ("game", new VideoGame { Title = "Game", Platform = "PC" }),
                ("book", new Book { Title = "Light novel", Author = "Author", Format = "light_novel" }),
            };
            var list = new CustomList { Name = "Collection" };
            await db.CreateCustomListAsync(list);
            foreach (var (_, item) in entries)
            {
                item.Notes = "Notes";
                item.QuotesJson = "[]";
                await db.InsertMediaItemAsync(item);
                await db.AddCustomListItemAsync(list.Id, item.Id, CancellationToken.None);
                await db.InsertMediaEventAsync(new MediaEvent { MediaId = item.Id, Type = MediaEventType.StatusChanged });
                var mediaDirectory = Path.Combine(paths.MediaDirectory, item.Id.ToString());
                Directory.CreateDirectory(mediaDirectory);
                await File.WriteAllTextAsync(Path.Combine(mediaDirectory, "cover.webp"), "cover");
            }

            var options = Options.Create(new ExternalApiOptions { SteamApiKey = "configured" });
            using var cache = new MemoryCache(new MemoryCacheOptions());
            using var searchCache = new SearchCacheService(paths);
            using var http = new HttpClient();
            var handler = new ResetDataHandler(db, paths, options, cache, searchCache,
                new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance));

            (await handler.GetCategoryCountsAsync(CancellationToken.None))[category].Should().Be(expectedCount);
            var stale = additionalCategory is null
                ? await handler.HandleAsync(new ResetDataRequest(MediaType: category, ExpectedCount: expectedCount + 1), CancellationToken.None)
                : await handler.ResetCategoriesAsync(new() { [category] = expectedCount, [additionalCategory] = 2 }, CancellationToken.None);
            stale.Error!.Type.Should().Be(ErrorType.Conflict);
            (await db.GetMediaEventsAsync()).Should().HaveCount(entries.Length);
            (await db.GetCustomListItemsAsync(list.Id, CancellationToken.None)).Should().HaveCount(entries.Length);
            (await handler.GetCategoryCountsAsync(CancellationToken.None))[category].Should().Be(expectedCount);
            foreach (var (_, item) in entries)
            {
                Directory.Exists(Path.Combine(paths.MediaDirectory, item.Id.ToString())).Should().BeTrue();
            }

            var result = additionalCategory is null
                ? await handler.HandleAsync(new ResetDataRequest(MediaType: category, ExpectedCount: expectedCount), CancellationToken.None)
                : await handler.ResetCategoriesAsync(new() { [category] = expectedCount, [additionalCategory] = 1 }, CancellationToken.None);

            result.IsSuccess.Should().BeTrue();
            options.Value.SteamApiKey.Should().Be("configured");
            var remainingCount = entries.Length - expectedCount - (additionalCategory is null ? 0 : 1);
            (await db.GetMediaEventsAsync()).Should().HaveCount(remainingCount);
            var members = await db.GetCustomListItemsAsync(list.Id, CancellationToken.None);
            members.Should().HaveCount(remainingCount);
            foreach (var (type, item) in entries)
            {
                var deleted = type == category || type == additionalCategory;
                var stored = await db.LoadMediaItemAsync(item.Id, CancellationToken.None);
                (stored is null).Should().Be(deleted);
                Directory.Exists(Path.Combine(paths.MediaDirectory, item.Id.ToString())).Should().Be(!deleted);
            }
        }
        finally
        {
            if (Directory.Exists(root)) Directory.Delete(root, recursive: true);
        }
    }
}
