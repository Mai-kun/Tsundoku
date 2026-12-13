using Dapper;
using MediaTracker.Server.Features.Settings.UnifiedConfig;
using MediaTracker.Server.Infrastructure.Desktop;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;

namespace MediaTracker.Server.Features.Settings.ResetData;

public sealed record ResetDataRequest(bool KeepApiKeys = true, string? MediaType = null, int? ExpectedCount = null);

public interface IResetDataHandler
{
    Task<Result> HandleAsync(ResetDataRequest request, CancellationToken ct);
    Task<Result> ResetCategoriesAsync(Dictionary<string, int> expectedCounts, CancellationToken ct);
    Task<Dictionary<string, int>> GetCategoryCountsAsync(CancellationToken ct);
}

public sealed class ResetDataHandler(
    AppDbContext db,
    AppPaths appPaths,
    IOptions<ExternalApiOptions> apiOptions,
    IMemoryCache cache,
    SearchCacheService searchCache,
    IImageStorageService imageStorage,
    ILogger<ResetDataHandler>? logger = null,
    IUnifiedSettingsService? settings = null) : IResetDataHandler
{
    // Anime occupies Movie and TvShow rows; those two ordinary categories exclude it.
    // Novels and light novels use the same Book discriminator.
    private const string CategoryExpression = """
        CASE
            WHEN MediaType = 'Movie' AND COALESCE(Movie_IsAnime, 0) = 1 THEN 'anime'
            WHEN MediaType = 'TvShow' AND COALESCE(TvShow_IsAnime, 0) = 1 THEN 'anime'
            ELSE LOWER(MediaType)
        END
        """;

    public async Task<Dictionary<string, int>> GetCategoryCountsAsync(CancellationToken ct)
    {
        await db.EnsureSchemaAsync(ct);
        var conn = db.Connection;

        using var cmd = conn.CreateCommand();
        cmd.CommandText = $"SELECT {CategoryExpression} AS Category, COUNT(*) FROM MediaItems GROUP BY Category;";
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var counts = new Dictionary<string, int>(StringComparer.Ordinal);
        while (await reader.ReadAsync(ct))
        {
            counts.Add(reader.GetString(0), reader.GetInt32(1));
        }
        return counts;
    }

    public async Task<Result> HandleAsync(ResetDataRequest request, CancellationToken ct)
    {
        if (request.MediaType is not null)
        {
            var category = request.MediaType.Trim().ToLowerInvariant();
            if (!IsLibraryCategory(category))
            {
                return Result.Failure(Error.Validation("Invalid library category."));
            }
            return await DeleteCategoriesAsync([(category, request.ExpectedCount)], ct);
        }
        if (request.ExpectedCount is not null)
        {
            return Result.Failure(Error.Validation("A category is required when specifying an expected count."));
        }

        ArgumentNullException.ThrowIfNull(settings);

        // Same lock order as backup. A failed publication also rolls back the library reset.
        using (await appPaths.LockMediaAsync(ct))
        {
            var keys = apiOptions.Value;
            if (!request.KeepApiKeys) await keys.KeyWrites.WaitAsync(ct);
            try
            {
                var saved = await settings.MutateAsync(config =>
                {
                    var sources = config.SourcesAndSearch;
                    sources.SourcePriorities.Clear();
                    sources.EnabledSources.Clear();
                    sources.CategoryOrder = new SourcesAndSearchSettings().CategoryOrder;
                    if (!request.KeepApiKeys)
                    {
                        sources.PromotedSubcategories.Clear();
                        config.Window.CloseBehavior = "tray";
                        config.Network.ProxyEnabled = false;
                        config.Network.ProxyUrl = string.Empty;
                        config.Network.ProxyUsername = null;
                        config.Network.ProxiedSources.Clear();
                        config.ReadingAndPace.BookMinutesPerPage = ReadingSettings.GetReadingSettingsHandler.DefaultBookPageMinutes;
                        config.ReadingAndPace.MangaMinutesPerChapter = ReadingSettings.GetReadingSettingsHandler.DefaultMangaChapterMinutes;
                    }
                    return null;
                }, ct, new LegacySettingsWrite
                {
                    LaunchMode = request.KeepApiKeys ? null : BrowserLauncher.DefaultLaunchMode,
                    ProxyPassword = request.KeepApiKeys ? null : string.Empty,
                    ResetRows = ResetRowsAsync,
                });
                if (saved.IsFailure) return Result.Failure(saved.Error!);
                if (!request.KeepApiKeys) keys.ClearKeys();
            }
            finally
            {
                if (!request.KeepApiKeys) keys.KeyWrites.Release();
            }

            ResetDirectory(appPaths.MediaDirectory);
            ResetDirectory(appPaths.CoversDirectory);
        }

        async Task ResetRowsAsync(SqliteConnection connection, SqliteTransaction tx)
        {
            await connection.ExecuteAsync("DELETE FROM CustomListItems;", transaction: tx);
            await connection.ExecuteAsync("DELETE FROM CustomLists;", transaction: tx);
            await connection.ExecuteAsync("DELETE FROM Events;", transaction: tx);
            await connection.ExecuteAsync("DELETE FROM TvSeasons;", transaction: tx);
            await connection.ExecuteAsync("DELETE FROM MangaVolumes;", transaction: tx);
            await connection.ExecuteAsync("DELETE FROM Goals;", transaction: tx);
            await connection.ExecuteAsync("DELETE FROM UnknownGenreTags;", transaction: tx);
            await connection.ExecuteAsync("DELETE FROM FranchisePendingSuggestions;", transaction: tx);
            await connection.ExecuteAsync("DELETE FROM FranchiseSuggestionBlacklist;", transaction: tx);
            await connection.ExecuteAsync("DELETE FROM MediaItems;", transaction: tx);
            await connection.ExecuteAsync("DELETE FROM Franchises;", transaction: tx);

            if (!request.KeepApiKeys) await connection.ExecuteAsync("DELETE FROM Settings;", transaction: tx);
        }

        var conn = db.Connection;
        if (conn.State != global::System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        SqliteConnection.ClearAllPools();
        await conn.ExecuteAsync("VACUUM;");
        await searchCache.ClearAsync(ct);

        if (cache is MemoryCache memoryCache)
        {
            memoryCache.Clear();
        }

        return Result.Success();
    }

    public Task<Result> ResetCategoriesAsync(Dictionary<string, int> expectedCounts, CancellationToken ct)
    {
        if (expectedCounts.Count == 0 || expectedCounts.Any(entry => !IsLibraryCategory(entry.Key) || entry.Value <= 0))
        {
            return Task.FromResult(Result.Failure(Error.Validation("Select library categories with positive expected counts.")));
        }

        return DeleteCategoriesAsync(expectedCounts.Select(entry => (entry.Key, (int?)entry.Value)), ct);
    }

    private static bool IsLibraryCategory(string category) =>
        category is "tvshow" or "movie" or "anime" or "manga" or "game" or "book";

    private async Task<Result> DeleteCategoriesAsync(
        IEnumerable<(string Category, int? ExpectedCount)> categories, CancellationToken ct)
    {
        await db.EnsureSchemaAsync(ct);
        var conn = db.Connection;
        using var tx = conn.BeginTransaction();
        using var cmd = conn.CreateCommand();
        cmd.Transaction = tx;
        var categoryParameter = cmd.Parameters.Add("@category", SqliteType.Text);

        var items = new List<(Guid Id, string? Cover)>();
        foreach (var (category, expectedCount) in categories)
        {
            categoryParameter.Value = category;
            var startCount = items.Count;
            cmd.CommandText = $"SELECT Id, CoverUrl FROM MediaItems WHERE ({CategoryExpression}) = @category;";
            using (var reader = await cmd.ExecuteReaderAsync(ct))
            {
                while (await reader.ReadAsync(ct))
                {
                    items.Add((Guid.Parse(reader.GetString(0)), reader.IsDBNull(1) ? null : reader.GetString(1)));
                }
            }

            if (expectedCount.HasValue && expectedCount.Value != items.Count - startCount)
            {
                return Result.Failure(Error.Conflict("A category count changed. Refresh the counts and confirm again."));
            }

            foreach (var (table, key) in new[]
            {
                ("CustomListItems", "MediaItemId"),
                ("Events", "MediaId"),
                ("TvSeasons", "TvShowId"),
                ("MangaVolumes", "MangaId"),
            })
            {
                cmd.CommandText = $"DELETE FROM {table} WHERE {key} IN (SELECT Id FROM MediaItems WHERE ({CategoryExpression}) = @category);";
                await cmd.ExecuteNonQueryAsync(ct);
            }
            cmd.CommandText = $"DELETE FROM MediaItems WHERE ({CategoryExpression}) = @category;";
            await cmd.ExecuteNonQueryAsync(ct);
        }
        tx.Commit();

        MediaListCache.Invalidate();
        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);
        foreach (var (id, cover) in items)
        {
            try
            {
                imageStorage.DeleteMediaFolder(id);
                if (cover?.StartsWith("/covers/", StringComparison.OrdinalIgnoreCase) == true)
                {
                    imageStorage.DeleteCover(cover);
                }
                else if (Uri.TryCreate(cover, UriKind.Absolute, out var remoteCover) && remoteCover.Scheme is "http" or "https")
                {
                    searchCache.RemoveImage(cover.Trim());
                }
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                logger?.LogWarning(ex, "Failed to clean up cover files for deleted media {Id}", id);
            }
        }
        return Result.Success();
    }

    private static void ResetDirectory(string path)
    {
        if (Directory.Exists(path))
        {
            Directory.Delete(path, recursive: true);
        }

        Directory.CreateDirectory(path);
    }
}
