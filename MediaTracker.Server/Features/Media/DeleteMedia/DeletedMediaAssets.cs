using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Features.Media.DeleteMedia;

internal static class DeletedMediaAssets
{
    // After commit, never use the request token or report a failed deletion for optional cleanup.
    // Attachment IDs resolve under their owner's folder. Cover URLs can reference another owner.
    internal static async Task CleanupAsync(AppDbContext db, IReadOnlyList<(Guid Id, string? Cover)> items,
        IImageStorageService storage, AppPaths? paths, ILogger? logger)
    {
        const string legacy = "/covers/";
        const string current = "/media-assets/";
        var folders = new HashSet<Guid>();
        var covers = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var (id, cover) in items)
        {
            if (paths is null || Directory.Exists(Path.Combine(paths.MediaDirectory, id.ToString())))
                folders.Add(id);
            if (cover?.StartsWith(legacy, StringComparison.OrdinalIgnoreCase) == true &&
                cover[legacy.Length..].IndexOfAny(['/', '\\', '%', '?', '#', ':']) < 0 && StoragePathGuard.IsRasterImage(cover))
                covers.Add(cover);
        }
        if (folders.Count == 0 && covers.Count == 0) return;

        try
        {
            // One streaming pass for the entire batch. Retain only deletion candidates, never
            // materialize the surviving library. A malformed gallery makes cleanup unsafe.
            var connection = await db.OpenConnectionAsync(default);
            using var cmd = connection.CreateCommand();
            cmd.CommandText = """
                WITH assets(url) AS (
                    SELECT CoverUrl FROM MediaItems
                    UNION ALL SELECT CreatorImageUrl FROM MediaItems
                    UNION ALL SELECT CoverUrl FROM TvSeasons
                    UNION ALL SELECT CoverUrl FROM MangaVolumes
                    UNION ALL SELECT CoverUrl FROM Franchises
                    UNION ALL SELECT CustomCoverUrl FROM Franchises
                    UNION ALL SELECT j.value FROM MediaItems m, json_tree(m.CoversJson) j WHERE j.type = 'text'
                    UNION ALL SELECT j.value FROM MediaItems m, json_tree(m.GalleryJson) j WHERE j.type = 'text'
                )
                SELECT url FROM assets WHERE url LIKE '/%';
                """;
            using var reader = await cmd.ExecuteReaderAsync();
            while (await reader.ReadAsync())
            {
                var url = reader.GetString(0);
                var end = url.IndexOfAny(['?', '#']);
                if (end >= 0) url = url[..end];
                url = Uri.UnescapeDataString(url).Replace('\\', '/');
                if (url.StartsWith(legacy, StringComparison.OrdinalIgnoreCase))
                    covers.Remove(url);
                if (url.StartsWith(current, StringComparison.OrdinalIgnoreCase))
                {
                    var separator = url.IndexOf('/', current.Length);
                    if (separator > current.Length &&
                        Guid.TryParse(url.AsSpan(current.Length, separator - current.Length), out var owner))
                        folders.Remove(owner);
                }
                if (folders.Count == 0 && covers.Count == 0) return;
            }
        }
        catch (SqliteException ex)
        {
            logger?.LogWarning(ex, "Leaving deleted media assets in place because reference checks failed");
            return;
        }

        foreach (var id in folders)
        {
            try { storage.DeleteMediaFolder(id); }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                logger?.LogWarning(ex, "Failed to clean up deleted media folder {Id}", id);
            }
        }
        foreach (var cover in covers)
        {
            try { storage.DeleteCover(cover); }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                logger?.LogWarning(ex, "Failed to clean up a deleted legacy cover");
            }
        }
    }
}
