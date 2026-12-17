using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.ManageAttachments;
using MediaTracker.Server.Features.Media.ManageCovers;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class MediaAssetDeletionTests : IDisposable
{
    private readonly DirectoryInfo root = Directory.CreateTempSubdirectory("tsundoku-assets-");

    public void Dispose() => root.Delete(true);

    [Fact]
    public async Task CleanupDoesNotQueueStaleDecisionsBehindBackup()
    {
        using var paths = new AppPaths(root.FullName, isDevelopment: true, isDevSandbox: false);
        using var http = new HttpClient();
        var storage = new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance);
        var owner = Guid.NewGuid();
        var folder = Directory.CreateDirectory(Path.Combine(paths.MediaDirectory, owner.ToString(), "covers", "abc"));
        var poster = Path.Combine(folder.FullName, "thumb.webp");
        var legacy = Path.Combine(paths.CoversDirectory, "shared.webp");
        await File.WriteAllTextAsync(poster, "poster");
        await File.WriteAllTextAsync(legacy, "legacy");

        // A backup holds the lease while a writer can assign new references.
        // Cleanup must finish while the lease is still held, without queuing a deletion.
        var backup = await paths.LockMediaAsync(default);
        var cleanup = Task.Run(() =>
        {
            storage.DeleteCoverVariant(owner, "abc");
            storage.DeleteCover("/covers/shared.webp");
            storage.DeleteMediaFolder(owner);
        });
        try
        {
            await cleanup.WaitAsync(TimeSpan.FromSeconds(10));
        }
        finally
        {
            backup.Dispose();
            await cleanup.WaitAsync(TimeSpan.FromSeconds(10));
        }

        Assert.True(File.Exists(poster));
        Assert.True(File.Exists(legacy));
    }

    [Fact]
    public void VariantDeletionDoesNotTraverseLinkedParent()
    {
        using var paths = new AppPaths(root.FullName, isDevelopment: true, isDevSandbox: false);
        using var http = new HttpClient();
        var storage = new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance);
        var owner = Guid.NewGuid();
        var folder = Directory.CreateDirectory(Path.Combine(paths.MediaDirectory, owner.ToString()));
        var other = Directory.CreateDirectory(Path.Combine(root.FullName, "other"));
        var variant = Directory.CreateDirectory(Path.Combine(other.FullName, "abc"));
        var original = Path.Combine(variant.FullName, "original.webp");
        File.WriteAllText(original, "image");
        var link = Directory.CreateSymbolicLink(Path.Combine(folder.FullName, "covers"), other.FullName);
        try
        {
            storage.DeleteCoverVariant(owner, "abc");
            Assert.True(File.Exists(original));
        }
        finally
        {
            link.Delete();
        }
    }

    [Theory]
    [InlineData("unshared")]
    [InlineData("shared")]
    [InlineData("concurrent")]
    [InlineData("malformed")]
    public async Task LegacyVariantOnlyRemovesConfirmedUnsharedFlatCover(string scenario)
    {
        using var paths = new AppPaths(root.FullName, isDevelopment: true, isDevSandbox: false);
        using var db = MediaFixtures.CreateDatabase($"Data Source={Path.Combine(root.FullName, "test.db")};Pooling=False");
        using var http = new HttpClient();
        var storage = new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance);
        const string url = "/covers/shared.webp";
        var film = new Movie
        {
            Title = "Film",
            CoverUrl = url,
            CoversJson = MediaCoverCollection.Serialize([new(MediaCoverCollection.LegacyCoverId, url, url, null, DateTime.UtcNow)]),
        };
        await db.SeedMediaAsync(film, new Movie
        {
            Title = "Other",
            CoverUrl = scenario == "shared" ? url + "?v=1" : null,
            GalleryJson = scenario == "malformed" ? "{" : null,
        });

        using var writer = new SqliteConnection(db.Connection.ConnectionString);
        var changed = 0;
        if (scenario == "concurrent")
        {
            // The surviving URL scan uses LIKE. Commit another reference during its WAL snapshot.
            await writer.OpenAsync();
            db.Connection.CreateFunction("like", (string pattern, string? value) =>
            {
                if (pattern == "/%" && changed == 0)
                {
                    using var command = writer.CreateCommand();
                    command.CommandText = "UPDATE MediaItems SET CoverUrl = $url WHERE Title = 'Other'";
                    command.Parameters.AddWithValue("$url", url);
                    changed = command.ExecuteNonQuery();
                }

                return value?.StartsWith('/') == true;
            });
        }

        var path = Path.Combine(Directory.CreateDirectory(paths.CoversDirectory).FullName, "shared.webp");
        await File.WriteAllTextAsync(path, "poster");

        var covers = new CoverManager(db, storage, null!);
        Assert.True((await covers.DeleteAsync(new DeleteCoverCommand(film.Id, MediaCoverCollection.LegacyCoverId), default)).IsSuccess);
        if (scenario == "concurrent") Assert.Equal(1, changed);
        Assert.Equal(scenario != "unshared", File.Exists(path));
    }

    [Theory]
    [InlineData("covers", false)]
    [InlineData("covers", true)]
    [InlineData("cover", false)]
    [InlineData("cover", true)]
    [InlineData("gallery", false)]
    [InlineData("gallery", true)]
    public async Task RemovingImagePreservesFilesOnRollbackAndProtectsSharedRenditions(string kind, bool shared)
    {
        using var paths = new AppPaths(root.FullName, isDevelopment: true, isDevSandbox: false);
        using var db = MediaFixtures.CreateDatabase($"Data Source={Path.Combine(root.FullName, "test.db")};Pooling=False");
        using var http = new HttpClient();
        var storage = new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance);
        var film = new Movie { Title = "Film" };
        var id = kind == "cover" ? MediaCoverCollection.LegacyCoverId : "0123456789";
        var relative = kind == "cover" ? kind : $"{kind}/{id}";
        var prefix = $"/media-assets/{film.Id}/{relative}/";
        var thumb = prefix + "thumb.webp";
        var original = prefix + "original.webp";
        var folder = Directory.CreateDirectory(Path.Combine(paths.MediaDirectory, film.Id.ToString(), relative));
        var files = new[] { "thumb.webp", "original.webp" }.Select(name => Path.Combine(folder.FullName, name)).ToArray();
        foreach (var file in files) await File.WriteAllTextAsync(file, "image");

        if (kind == "gallery")
            film.GalleryJson = MediaAttachmentCollection.SerializeGallery([new(id, thumb, original, null, DateTime.UtcNow)]);
        else
        {
            film.CoverUrl = thumb;
            film.CoversJson = MediaCoverCollection.Serialize([new(id, thumb, original, null, DateTime.UtcNow)]);
        }
        var other = new Movie { Title = "Other", CoverUrl = shared ? thumb + "?v=1" : null };
        await db.SeedMediaAsync(film, other);

        async Task DeleteAsync()
        {
            if (kind == "gallery")
            {
                var gallery = new AttachmentManager(db, paths, storage, NullLogger<AttachmentManager>.Instance);
                Assert.True((await gallery.DeleteGalleryImageAsync(film.Id, id, default)).IsSuccess);
            }
            else
            {
                var covers = new CoverManager(db, storage, null!);
                Assert.True((await covers.DeleteAsync(new DeleteCoverCommand(film.Id, id), default)).IsSuccess);
            }
        }

        if (!shared)
        {
            await db.ExecuteFixtureSqlAsync("""
                CREATE TRIGGER stop_update BEFORE UPDATE ON MediaItems
                BEGIN SELECT RAISE(ABORT, 'stop image update'); END;
                """);
            var version = MediaListCache.Version;
            var failure = await Assert.ThrowsAsync<SqliteException>(DeleteAsync);
            Assert.Contains("stop image update", failure.Message);
            Assert.Equal(version, MediaListCache.Version);
            var retained = await db.LoadMediaItemAsync(film.Id, default);
            Assert.Equal(film.CoversJson, retained!.CoversJson);
            Assert.Equal(film.GalleryJson, retained.GalleryJson);
            Assert.All(files, file => Assert.True(File.Exists(file)));
            await db.ExecuteFixtureSqlAsync("DROP TRIGGER stop_update;");
        }

        await DeleteAsync();
        var updated = await db.LoadMediaItemAsync(film.Id, default);
        Assert.Null(updated!.CoversJson);
        Assert.Null(updated.GalleryJson);
        Assert.Null(updated.CoverUrl);
        Assert.All(files, file => Assert.Equal(shared, File.Exists(file)));
    }
}
