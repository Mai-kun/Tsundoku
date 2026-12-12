using MediaTracker.Server.Features.System.Updates;
using Xunit;

namespace MediaTracker.Tests;

public sealed class UpdateTransferWorkspaceTests : IDisposable
{
    private readonly DirectoryInfo _fixture = Directory.CreateTempSubdirectory("tsundoku-transfer-");

    [Fact]
    public void RecoveryRemovesAbandonedScratchAndPreservesAnActiveTransfer()
    {
        var settings = Path.Combine(_fixture.FullName, "settings.jsonc");
        File.WriteAllText(settings, "fixture settings");
        string path;
        using (var transfer = UpdateTransferWorkspace.Open(_fixture.FullName))
        {
            path = transfer.ActivePath;
            File.WriteAllText(Path.Combine(path, "partial.zip"), "partial download");
            UpdateTransferWorkspace.CleanInterruptedTransfer(_fixture.FullName);
            Assert.True(File.Exists(Path.Combine(path, "partial.zip")));
            Assert.Throws<IOException>(() => UpdateTransferWorkspace.Open(_fixture.FullName));
        }

        Assert.False(Path.Exists(path));
        Directory.CreateDirectory(path);
        File.WriteAllText(Path.Combine(path, "partial.zip"), "abandoned download");
        UpdateTransferWorkspace.CleanInterruptedTransfer(_fixture.FullName);

        Assert.False(Path.Exists(path));
        Assert.Equal("fixture settings", File.ReadAllText(settings));
    }

    [Fact]
    public void RecoveryLeavesAnUnownedDirectoryUntouched()
    {
        var path = Path.Combine(_fixture.FullName, ".tsundoku-update-transfer", "active");
        Directory.CreateDirectory(path);
        var file = Path.Combine(path, "keep.txt");
        File.WriteAllText(file, "unowned data");

        UpdateTransferWorkspace.CleanInterruptedTransfer(_fixture.FullName);
        Assert.Throws<IOException>(() => UpdateTransferWorkspace.Open(_fixture.FullName));
        Assert.Equal("unowned data", File.ReadAllText(file));
    }

    public void Dispose() => _fixture.Delete(recursive: true);
}
