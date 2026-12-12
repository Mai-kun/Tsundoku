using System.IO.Compression;
using System.Text;
using FluentAssertions;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class BackupRestoreTransactionTests
{
    [Theory]
    [InlineData("database.db")]
    [InlineData("media")]
    [InlineData("covers")]
    [InlineData("settings.jsonc")]
    public async Task Install_FailureAfterSavingOldComponent_RestoresOriginalFiles(string component)
    {
        using var root = new Fixture();
        using var paths = root.CreatePaths();
        var transaction = new BackupRestoreTransaction(paths, name =>
        {
            if (name == component) throw new IOException("Synthetic disk full during replacement", unchecked((int)0x80070070));
        });
        await StageAsync(transaction);
        var install = () => transaction.InstallPendingAsync(NullLogger.Instance);
        await install.Should().ThrowAsync<IOException>().WithMessage("*disk full*");
        root.AssertOriginal(paths);
        transaction.HasPending.Should().BeFalse();
    }

    [Fact]
    public async Task Restart_RollsBackUncommittedInstallAndSupportsAnotherRestore()
    {
        using var root = new Fixture();
        using var paths = root.CreatePaths();
        var transaction = new BackupRestoreTransaction(paths);
        await StageAsync(transaction);
        (await transaction.InstallPendingAsync(NullLogger.Instance)).Should().BeTrue();
        File.ReadAllText(paths.DatabaseFilePath).Should().Be("new database");
        // Simulate sidecars from a restarted server that opened the staged DB
        // before startup initialization could commit the restore.
        await File.WriteAllTextAsync(paths.DatabaseFilePath + "-wal", "new wal");
        await File.WriteAllTextAsync(paths.DatabaseFilePath + "-shm", "new shm");

        using var restartedPaths = new AppPaths(root.Directory, isDevSandbox: false);
        var restarted = new BackupRestoreTransaction(restartedPaths);
        (await restarted.InstallPendingAsync(NullLogger.Instance)).Should().BeFalse();
        root.AssertOriginal(restartedPaths);
        await StageAsync(restarted);
        (await restarted.InstallPendingAsync(NullLogger.Instance)).Should().BeTrue();
        var retained = restarted.Commit();
        File.ReadAllText(Path.Combine(retained, "previous", "tracker.db-wal")).Should().Be("old wal");
        File.ReadAllText(restartedPaths.DatabaseFilePath).Should().Be("new database");
        (await restarted.InstallPendingAsync(NullLogger.Instance)).Should().BeFalse();
    }

    [Fact]
    public async Task Restart_RejectsChangedStagedFilesAndKeepsTheOriginalLibrary()
    {
        using var root = new Fixture();
        using var paths = root.CreatePaths();
        var transaction = new BackupRestoreTransaction(paths);
        await StageAsync(transaction);
        var staged = Path.Combine(root.Directory, ".restore-tracker.db", "pending", "new", BackupArchive.Database);
        await File.WriteAllTextAsync(staged, "corrupted while staged");
        (await transaction.InstallPendingAsync(NullLogger.Instance)).Should().BeFalse();
        root.AssertOriginal(paths);
        transaction.HasPending.Should().BeFalse();
        System.IO.Directory.GetDirectories(Path.Combine(root.Directory, ".restore-tracker.db"), "rejected-*")
            .Should().ContainSingle();
    }

    [Fact]
    public async Task Restart_RejectsRestoreStagedByNewerReleaseBeforeReplacingAnyFiles()
    {
        using var root = new Fixture();
        using var paths = root.CreatePaths();
        var transaction = new BackupRestoreTransaction(paths);
        await StageAsync(transaction, SqliteSchemaInitializer.CurrentSchemaVersion + 1);

        (await transaction.InstallPendingAsync(NullLogger.Instance)).Should().BeFalse();
        root.AssertOriginal(paths);
        transaction.HasPending.Should().BeFalse();
        var retained = System.IO.Directory.GetDirectories(Path.Combine(root.Directory, ".restore-tracker.db"), "rejected-*")
            .Should().ContainSingle().Subject;
        File.ReadAllText(Path.Combine(retained, "new", BackupArchive.Database)).Should().Be("new database");
    }

    [Fact]
    public async Task Archive_InterruptedReadOrFullDestinationCannotProduceAValidArchive()
    {
        using var root = new Fixture();
        var source = Path.Combine(root.Directory, "database");
        await File.WriteAllTextAsync(source, new string('a', 100_000));
        using var failed = new FullOutput();
        var create = () => BackupArchive.WriteAsync(failed, [(BackupArchive.Database, source)], 0, default);
        await create.Should().ThrowAsync<IOException>().WithMessage("*disk full*");
        using var good = new MemoryStream();
        await BackupArchive.WriteAsync(good, [(BackupArchive.Database, source)], 0, default);
        var destination = System.IO.Directory.CreateDirectory(Path.Combine(root.Directory, "extract")).FullName;
        using var interrupted = new MemoryStream(good.ToArray()[..^12]);
        var restore = () => BackupArchive.ReadAsync(interrupted, destination, default);
        await restore.Should().ThrowAsync<InvalidDataException>();
        System.IO.Directory.GetFileSystemEntries(destination).Should().BeEmpty();
    }

    [Fact]
    public async Task Archive_RejectsLegacyCrcMismatchAndSymlinkEntry()
    {
        var original = Encoding.ASCII.GetBytes("a known legacy database payload");
        using var stream = new MemoryStream();
        using (var zip = new ZipArchive(stream, ZipArchiveMode.Create, leaveOpen: true))
        {
            using var entry = zip.CreateEntry(BackupArchive.Database, CompressionLevel.NoCompression).Open();
            await entry.WriteAsync(original);
        }
        var contents = stream.ToArray();
        var position = contents.AsSpan().IndexOf(original);
        position.Should().BeGreaterThan(0);
        contents[position] ^= 0x20;
        using var corrupt = new MemoryStream(contents);
        var readCorrupt = () => BackupArchive.ReadAsync(corrupt, destination: null, default);
        await readCorrupt.Should().ThrowAsync<InvalidDataException>().WithMessage("*Corrupt entry*");

        stream.SetLength(0);
        using (var zip = new ZipArchive(stream, ZipArchiveMode.Create, leaveOpen: true))
        {
            var link = zip.CreateEntry(BackupArchive.Database);
            link.ExternalAttributes = unchecked((int)0xA1FF0000);
        }
        stream.Position = 0;
        var readLink = () => BackupArchive.ReadAsync(stream, destination: null, default);
        await readLink.Should().ThrowAsync<InvalidDataException>().WithMessage("*Unsupported entry type*");
    }

    private static async Task StageAsync(BackupRestoreTransaction transaction, int schemaVersion = 0)
    {
        var staging = transaction.CreateStagingDirectory();
        var payload = BackupRestoreTransaction.NewPayload(staging);
        var db = Path.Combine(payload, BackupArchive.Database);
        var settings = Path.Combine(payload, BackupArchive.Settings);
        var media = System.IO.Directory.CreateDirectory(Path.Combine(payload, "media")).FullName;
        var covers = System.IO.Directory.CreateDirectory(Path.Combine(payload, "covers")).FullName;
        await File.WriteAllTextAsync(db, "new database");
        await File.WriteAllTextAsync(settings, "new settings");
        await File.WriteAllTextAsync(Path.Combine(media, "asset.txt"), "new media");
        await File.WriteAllTextAsync(Path.Combine(covers, "asset.txt"), "new cover");
        var files = await BackupArchive.FingerprintAsync(BackupRestoreTransaction.PayloadFiles(db, settings, media, covers), default);
        transaction.Publish(staging, BackupArchive.Describe(schemaVersion, files));
    }

    private sealed class Fixture : IDisposable
    {
        public string Directory { get; } = System.IO.Directory.CreateTempSubdirectory("tsundoku-restore-test-").FullName;

        public AppPaths CreatePaths()
        {
            var paths = new AppPaths(Directory, isDevSandbox: false);
            File.WriteAllText(paths.DatabaseFilePath, "old database");
            File.WriteAllText(paths.DatabaseFilePath + "-wal", "old wal");
            File.WriteAllText(paths.SettingsJsoncPath, "old settings");
            File.WriteAllText(Path.Combine(paths.MediaDirectory, "asset.txt"), "old media");
            File.WriteAllText(Path.Combine(paths.CoversDirectory, "asset.txt"), "old cover");
            return paths;
        }

        public void AssertOriginal(AppPaths paths)
        {
            File.ReadAllText(paths.DatabaseFilePath).Should().Be("old database");
            File.ReadAllText(paths.DatabaseFilePath + "-wal").Should().Be("old wal");
            File.Exists(paths.DatabaseFilePath + "-shm").Should().BeFalse();
            File.ReadAllText(paths.SettingsJsoncPath).Should().Be("old settings");
            File.ReadAllText(Path.Combine(paths.MediaDirectory, "asset.txt")).Should().Be("old media");
            File.ReadAllText(Path.Combine(paths.CoversDirectory, "asset.txt")).Should().Be("old cover");
        }

        public void Dispose() => System.IO.Directory.Delete(Directory, recursive: true);
    }

    private sealed class FullOutput : MemoryStream
    {
        public override void Write(byte[] buffer, int offset, int count) => throw DiskFull();
        public override void Write(ReadOnlySpan<byte> buffer) => throw DiskFull();
        public override void WriteByte(byte value) => throw DiskFull();
        public override ValueTask WriteAsync(ReadOnlyMemory<byte> buffer, CancellationToken cancellationToken = default) =>
            ValueTask.FromException(DiskFull());

        private static IOException DiskFull() => new("Synthetic disk full", unchecked((int)0x80070070));
    }
}
