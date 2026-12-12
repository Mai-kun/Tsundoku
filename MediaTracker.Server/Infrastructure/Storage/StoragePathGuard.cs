namespace MediaTracker.Server.Infrastructure.Storage;

internal static class StoragePathGuard
{
    internal static string? ResolveExisting(string root, string path)
    {
        try
        {
            var fullRoot = Path.GetFullPath(root);
            var fullPath = Path.GetFullPath(path, fullRoot);
            var relative = Path.GetRelativePath(fullRoot, fullPath);
            if (Path.IsPathRooted(relative) || relative == ".." ||
                relative.StartsWith(".." + Path.DirectorySeparatorChar, StringComparison.Ordinal))
            {
                return null;
            }

            var current = fullRoot;
            if (IsLink(current)) return null;
            if (relative != ".")
            {
                foreach (var segment in relative.Split(Path.DirectorySeparatorChar))
                {
                    if (segment.Contains(':')) return null;
                    current = Path.Combine(current, segment);
                    if (IsLink(current)) return null;
                }
            }
            return fullPath;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException)
        {
            return null;
        }
    }

    internal static bool IsRasterImage(string path) => Path.GetExtension(path).ToLowerInvariant() is
        ".webp" or ".jpg" or ".jpeg" or ".png" or ".gif" or ".bmp" or ".avif" or ".ico";

    private static bool IsLink(string path) => (File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0;
}
