using System.Runtime.Versioning;
using MediaTracker.Server.Features.System.Updates;
using Xunit;

namespace MediaTracker.Tests;

public sealed class AppImagePackageUpdateTests
{
    [LinuxFact]
    [SupportedOSPlatform("linux")]
    public void AppImagePrepareRetainsTheOriginalAndExecutablePermissions()
    {
        using var root = new AppImageFixture();
        var installed = root.WriteImage("My Library.AppImage", 1);
        var candidate = root.WriteImage("downloaded", 2);
        var other = root.WriteImage("Other Library.AppImage", 3);
        const UnixFileMode mode = UnixFileMode.UserRead | UnixFileMode.UserWrite |
            UnixFileMode.UserExecute | UnixFileMode.GroupRead;
        File.SetUnixFileMode(installed, mode);
        var transaction = PackageUpdateTransaction.ForAppImage(installed);

        var plan = transaction.PrepareAppImage(candidate, Path.Combine(root.Path, "data"), ["--headless"],
            CancellationToken.None, "v1.2.3");

        Assert.Equal("v1.2.3", plan.ExpectedReleaseTag);
        Assert.Equal("My Library.AppImage", Assert.Single(plan.Files).Path);
        Assert.Equal(1, File.ReadAllBytes(installed)[^1]);
        Assert.Equal(2, File.ReadAllBytes(candidate)[^1]);
        Assert.Equal(3, File.ReadAllBytes(other)[^1]);
        Assert.NotEqual(transaction.Pending, PackageUpdateTransaction.ForAppImage(other).Pending);
        var previous = Path.Combine(transaction.Pending, "previous", plan.Files[0].Path);
        var incoming = Path.Combine(transaction.Pending, "incoming", plan.Files[0].Path);
        Assert.Equal(1, File.ReadAllBytes(previous)[^1]);
        Assert.Equal(2, File.ReadAllBytes(incoming)[^1]);
        Assert.Equal(mode, File.GetUnixFileMode(previous));
        Assert.Equal(mode, File.GetUnixFileMode(incoming));
    }

    [LinuxFact]
    [SupportedOSPlatform("linux")]
    public void AppImagePrepareRejectsSymlinkTargetsAndNonAppImagePayloads()
    {
        using var root = new AppImageFixture();
        var installed = root.WriteImage("Tsundoku.AppImage", 1);
        var link = Path.Combine(root.Path, "linked.AppImage");
        File.CreateSymbolicLink(link, installed);
        Assert.ThrowsAny<IOException>(() => PackageUpdateTransaction.ForAppImage(link));

        var invalid = root.WriteImage("downloaded", 2);
        using (var stream = File.OpenWrite(invalid))
        {
            stream.Position = 10;
            stream.WriteByte(0);
        }

        var transaction = PackageUpdateTransaction.ForAppImage(installed);
        Assert.Throws<InvalidDataException>(() => transaction.PrepareAppImage(invalid, Path.Combine(root.Path, "data"),
            [], CancellationToken.None));
        Assert.False(Directory.Exists(transaction.Pending));
        Assert.Equal(1, File.ReadAllBytes(installed)[^1]);
        Assert.True(File.GetAttributes(link).HasFlag(FileAttributes.ReparsePoint));
    }

    private sealed class LinuxFactAttribute : FactAttribute
    {
        public LinuxFactAttribute()
        {
            if (!OperatingSystem.IsLinux()) Skip = "The AppImage package transaction requires Linux.";
        }
    }

    private sealed class AppImageFixture : IDisposable
    {
        private readonly DirectoryInfo _root = Directory.CreateTempSubdirectory("tsundoku-appimage-test-");
        public string Path => _root.FullName;

        public string WriteImage(string name, byte marker)
        {
            var bytes = new byte[1024];
            new byte[] { 0x7f, (byte)'E', (byte)'L', (byte)'F' }.CopyTo(bytes, 0);
            new byte[] { (byte)'A', (byte)'I', 2 }.CopyTo(bytes, 8);
            bytes[^1] = marker;
            var path = System.IO.Path.Combine(Path, name);
            File.WriteAllBytes(path, bytes);
            return path;
        }

        public void Dispose() => _root.Delete(recursive: true);
    }
}
