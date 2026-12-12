using MediaTracker.Server.Features.System.Updates;
using Xunit;

namespace MediaTracker.Tests;

public sealed class PackageUpdateTransactionTests : IDisposable
{
    private readonly DirectoryInfo _fixture = Directory.CreateTempSubdirectory("tsundoku-package-");
    private readonly string _executable = OperatingSystem.IsWindows() ? "Tsundoku.exe" : "Tsundoku";

    [Fact]
    public void Prepare_PreservesPackageAndUserFilesUntilTheWorkerRuns()
    {
        var (installed, incoming, transaction) = CreateFixture();
        File.WriteAllText(Path.Combine(installed, "ui", "connections.json"), "saved connections");
        File.WriteAllText(Path.Combine(incoming, "ui", "connections.json"), "archive connections");
        File.WriteAllText(Path.Combine(installed, "ui", "library"), "previous library");
        File.WriteAllText(Path.Combine(incoming, "ui", "library"), "updated library");

        var plan = transaction.Prepare(incoming, _fixture.CreateSubdirectory("custom-data").FullName,
            ["--headless"], CancellationToken.None);

        Assert.Equal(new[] { "ui/library", _executable }, plan.Files.Select(file => file.Path));
        Assert.Equal(Directory.GetCurrentDirectory(), plan.StartupWorkingDirectory);
        Assert.All(plan.Files, file => Assert.NotEqual(file.IncomingHash, file.PreviousHash));
        Assert.Equal("old launcher", File.ReadAllText(Path.Combine(installed, _executable)));
        Assert.Equal("new launcher", File.ReadAllText(Path.Combine(transaction.Pending, "incoming", _executable)));
        Assert.Equal("old launcher", File.ReadAllText(Path.Combine(transaction.Pending, "previous", _executable)));
        Assert.Equal("previous library", File.ReadAllText(Path.Combine(installed, "ui", "library")));
        Assert.Equal("saved connections", File.ReadAllText(Path.Combine(installed, "ui", "connections.json")));
        Assert.Throws<IOException>(() => transaction.Recover()); // The initiating process still owns this plan.
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void Prepare_RejectsConflictingLibraryOrDataPathBeforeReplacingTheLauncher(bool blockedParent)
    {
        var (installed, incoming, transaction) = CreateFixture();
        var target = Path.Combine(installed, "ui", "library");
        var customData = blockedParent ? _fixture.CreateSubdirectory("custom-data").FullName : target;
        var installedUi = Path.Combine(installed, "ui");
        if (blockedParent)
        {
            Directory.Delete(installedUi);
            File.WriteAllText(installedUi, "existing file blocks the UI directory");
        }
        File.WriteAllText(Path.Combine(incoming, "ui", "library"), "updated library");

        Assert.Throws<IOException>(() => transaction.Prepare(incoming, customData, [], CancellationToken.None));

        Assert.Equal("old launcher", File.ReadAllText(Path.Combine(installed, _executable)));
        Assert.False(Directory.Exists(transaction.Pending));
        Assert.False(Directory.Exists(Path.Combine(installed, PackageUpdateTransaction.JournalName, "preparing")));
        if (blockedParent) Assert.Equal("existing file blocks the UI directory", File.ReadAllText(installedUi));
        Assert.False(Path.Exists(target));
    }

    [Fact]
    public void Prepare_RejectsAPortablePackageThatWouldInheritTheOldDesktopRunner()
    {
        var (installed, incoming, transaction) = CreateFixture();
        var runner = OperatingSystem.IsWindows() ? "tsundoku_flutter.exe" : "tsundoku_flutter";
        var existingRunner = Path.Combine(installed, "ui", runner);
        File.WriteAllText(existingRunner, "old Flutter runner");

        var error = Assert.Throws<IOException>(() =>
            transaction.Prepare(incoming, _fixture.CreateSubdirectory("custom-data").FullName, [], CancellationToken.None));

        Assert.Contains(runner, error.Message, StringComparison.Ordinal);
        Assert.Equal("old Flutter runner", File.ReadAllText(existingRunner));
        Assert.Equal("old launcher", File.ReadAllText(Path.Combine(installed, _executable)));
        Assert.False(Path.Exists(transaction.Pending));
    }

    [Fact]
    public void CancelUnstarted_PreservesTheInstalledLauncherAndRecordsTheFailure()
    {
        var (installed, incoming, transaction) = CreateFixture();
        var plan = transaction.Prepare(incoming, _fixture.CreateSubdirectory("custom-data").FullName,
            [], CancellationToken.None);

        transaction.CancelUnstarted(plan.Id, "The fixture window did not close.");

        Assert.False(Path.Exists(transaction.Pending));
        Assert.Equal("old launcher", File.ReadAllText(Path.Combine(installed, _executable)));
        Assert.Equal("The fixture window did not close.", File.ReadAllText(
            Path.Combine(installed, PackageUpdateTransaction.JournalName, "last-failure.txt")));
    }

    [Fact]
    public void Prepare_CancellationLeavesTheActivePackageUnmodified()
    {
        var (installed, incoming, transaction) = CreateFixture();
        Assert.Throws<OperationCanceledException>(() =>
            transaction.Prepare(incoming, _fixture.FullName, [], new CancellationToken(canceled: true)));
        Assert.Equal("old launcher", File.ReadAllText(Path.Combine(installed, _executable)));
        Assert.False(Directory.Exists(transaction.Pending));
    }

    private (string Installed, string Incoming, PackageUpdateTransaction Transaction) CreateFixture()
    {
        var installed = _fixture.CreateSubdirectory("installed").FullName;
        var incoming = _fixture.CreateSubdirectory("incoming").FullName;
        Directory.CreateDirectory(Path.Combine(installed, "ui"));
        Directory.CreateDirectory(Path.Combine(incoming, "ui"));
        File.WriteAllText(Path.Combine(installed, _executable), "old launcher");
        File.WriteAllText(Path.Combine(incoming, _executable), "new launcher");
        return (installed, incoming, new PackageUpdateTransaction(installed));
    }

    public void Dispose() => _fixture.Delete(recursive: true);
}
