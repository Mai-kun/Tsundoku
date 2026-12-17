using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class MediaAssetDeletionTests : IDisposable
{
    private readonly DirectoryInfo root = Directory.CreateTempSubdirectory("tsundoku-assets-");

    public void Dispose() => root.Delete(true);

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
}
