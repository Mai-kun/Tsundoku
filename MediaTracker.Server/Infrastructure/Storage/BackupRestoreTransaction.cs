using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Infrastructure.Storage;

/// <summary>Installs verified restore data before the server opens any live SQLite handles.</summary>
internal sealed partial class BackupRestoreTransaction(AppPaths paths, Action<string>? beforeInstall = null)
{
    private const string Verified = "verified.json";
    private const string Plan = "installing";
    private const string Installed = "installed";
    private const string Committed = "committed";
    private string Journal => Path.Combine(paths.DataDirectory, ".restore-" + Path.GetFileName(paths.DatabaseFilePath));
    private string Pending => Path.Combine(Journal, "pending");

    internal bool HasPending => Path.Exists(Pending);

    // A restore retains all previous file names together, including SQLite sidecars.
    private (string Destination, string Staged, bool Directory, bool Replace)[] Parts =>
    [
        (paths.DatabaseFilePath, BackupArchive.Database, false, true),
        (paths.DatabaseFilePath + "-wal", "", false, false),
        (paths.DatabaseFilePath + "-shm", "", false, false),
        (paths.DatabaseFilePath + "-journal", "", false, false),
        (paths.MediaDirectory, "media", true, true),
        (paths.CoversDirectory, "covers", true, true),
        (paths.SettingsJsoncPath, BackupArchive.Settings, false, true),
    ];

    internal string CreateStagingDirectory()
    {
        BackupArchive.EnsureRegular(paths.DataDirectory, allowDirectory: true);
        SafeDirectory(Journal);
        SyncDirectory(paths.DataDirectory);
        var staging = Path.Combine(Journal, "preparing-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(NewPayload(staging));
        return staging;
    }

    internal static string NewPayload(string staging) => Path.Combine(staging, "new");

    internal static IEnumerable<(string Name, string Path)> PayloadFiles(
        string database, string settings, string media, string covers)
    {
        yield return (BackupArchive.Database, database);
        if (File.Exists(settings)) yield return (BackupArchive.Settings, settings);
        foreach (var file in BackupArchive.EnumerateAssets(media, "media")) yield return file;
        foreach (var file in BackupArchive.EnumerateAssets(covers, "covers")) yield return file;
    }

    internal void Publish(string staging, BackupManifest manifest)
    {
        var bytes = JsonSerializer.SerializeToUtf8Bytes(manifest, AppJsonSerializerContext.Default.BackupManifest);
        WriteMarker(staging, Verified, bytes);
        SyncStagedDirectories(NewPayload(staging));
        Move(staging, Pending, directory: true);
    }

    /// <summary>Returns true only when an installation needs to be committed after startup validation.</summary>
    internal async Task<bool> InstallPendingAsync(ILogger logger, CancellationToken ct = default)
    {
        if (!HasPending) return false;
        BackupArchive.EnsureRegular(paths.DataDirectory, allowDirectory: true);
        BackupArchive.EnsureRegular(Journal, allowDirectory: true);
        BackupArchive.EnsureRegular(Pending, allowDirectory: true);
        if (File.Exists(Path.Combine(Pending, Committed)))
        {
            Retain("committed");
            return false;
        }

        var parts = Parts;
        foreach (var part in parts) CheckTargetParent(part.Destination);
        var planPath = Path.Combine(Pending, Plan);
        if (File.Exists(planPath))
        {
            logger.LogWarning("Interrupted backup restore detected. Rolling back before opening SQLite.");
            Rollback(ReadPlan(planPath, parts.Length));
            Retain("interrupted");
            return false;
        }

        var payload = NewPayload(Pending);
        BackupManifest manifest;
        try
        {
            manifest = ReadManifest();
            SqliteSchemaInitializer.RequireSupportedSchemaVersion(manifest.SchemaVersion);
            var incoming = PayloadFiles(Path.Combine(payload, BackupArchive.Database),
                Path.Combine(payload, BackupArchive.Settings), Path.Combine(payload, "media"), Path.Combine(payload, "covers"));
            await VerifyPayloadAsync(manifest, incoming, ct);
        }
        catch (Exception error) when (error is InvalidDataException or JsonException or FileNotFoundException or DirectoryNotFoundException
            or UnsupportedSqliteSchemaVersionException)
        {
            var rejected = Retain("rejected");
            logger.LogError(error, "Staged backup failed verification. The live library is intact. Rejected files are in {Path}", rejected);
            return false;
        }

        SafeDirectory(Path.Combine(Pending, "previous"));
        var plan = new string(parts.Select(part => Present(part.Destination, part.Directory) ? '1' : '0').ToArray());
        WriteMarker(Pending, Plan, Encoding.ASCII.GetBytes(plan));

        try
        {
            var settings = Path.Combine(payload, BackupArchive.Settings);
            // Legacy backups had only SQLite settings. Keep the current JSONC until
            // the settings merger reconciles it with the restored database.
            if (!File.Exists(settings) && File.Exists(paths.SettingsJsoncPath))
            {
                BackupArchive.EnsureRegular(paths.SettingsJsoncPath);
                File.Copy(paths.SettingsJsoncPath, settings);
                using var copied = new FileStream(settings, FileMode.Open, FileAccess.ReadWrite, FileShare.None);
                copied.Flush(flushToDisk: true);
                SyncDirectory(payload);
            }
            for (var index = 0; index < parts.Length; index++)
            {
                var part = parts[index];
                if (plan[index] == '1')
                {
                    Move(part.Destination, PreviousPath(part.Destination), part.Directory);
                }
                if (part.Replace)
                {
                    var staged = Path.Combine(payload, part.Staged);
                    if (part.Staged != BackupArchive.Settings || File.Exists(staged))
                    {
                        beforeInstall?.Invoke(part.Staged);
                        Move(staged, part.Destination, part.Directory);
                    }
                }
            }

            var installed = PayloadFiles(paths.DatabaseFilePath, paths.SettingsJsoncPath,
                paths.MediaDirectory, paths.CoversDirectory);
            if (!manifest.Files.Any(file => file.Path == BackupArchive.Settings))
            {
                installed = installed.Where(file => file.Name != BackupArchive.Settings);
            }
            await VerifyPayloadAsync(manifest, installed, ct);
            WriteMarker(Pending, Installed, "1"u8);
            return true;
        }
        catch (Exception installError)
        {
            try
            {
                Rollback(plan);
                Retain("failed");
            }
            catch (Exception rollbackError)
            {
                throw new IOException($"Restore rollback could not finish. Recovery data is in '{Pending}'.",
                    new AggregateException(installError, rollbackError));
            }
            throw;
        }
    }

    internal bool NeedsLegacySettings => !ReadManifest().Files.Any(file => file.Path == BackupArchive.Settings);

    private BackupManifest ReadManifest()
    {
        var path = Path.Combine(Pending, Verified);
        BackupArchive.EnsureRegular(path);
        using var input = File.OpenRead(path);
        return JsonSerializer.Deserialize(input, AppJsonSerializerContext.Default.BackupManifest)
            ?? throw BackupArchive.Invalid("Restore verification marker is missing.");
    }

    internal string Commit()
    {
        WriteMarker(Pending, Committed, "1"u8);
        return Retain("committed");
    }

    private void Rollback(string plan)
    {
        var payload = NewPayload(Pending);
        var parts = Parts;
        var mayHaveNewSidecars = File.Exists(Path.Combine(Pending, Installed));
        for (var index = parts.Length - 1; index >= 0; index--)
        {
            var part = parts[index];
            var previous = PreviousPath(part.Destination);
            var storedPrevious = Present(previous, part.Directory);
            var active = Present(part.Destination, part.Directory);
            if (active && (storedPrevious || plan[index] == '0') && (part.Replace || mayHaveNewSidecars))
            {
                // Keep the installed version for diagnosis. A second crash after this
                // move is recoverable because the previous version still exists.
                var name = part.Replace ? part.Staged : Path.GetFileName(part.Destination);
                var staged = Path.Combine(payload, name);
                Move(part.Destination, staged, part.Directory);
            }
            if (storedPrevious)
            {
                Move(previous, part.Destination, part.Directory);
            }
        }
    }

    private string PreviousPath(string path) => Path.Combine(Pending, "previous", Path.GetFileName(path));

    private string Retain(string outcome)
    {
        var retained = Path.Combine(Journal, $"{outcome}-{Guid.NewGuid():N}");
        Move(Pending, retained, directory: true);
        return retained;
    }

    private void CheckTargetParent(string target)
    {
        for (var directory = Path.GetDirectoryName(target)!; directory != paths.DataDirectory;
            directory = Path.GetDirectoryName(directory) ?? throw new IOException("Restore target leaves the data directory."))
        {
            SafeDirectory(directory);
        }
    }

    private static bool Present(string path, bool directory)
    {
        if (!Path.Exists(path)) return false;
        BackupArchive.EnsureRegular(path, allowDirectory: directory);
        if (directory != Directory.Exists(path)) throw new IOException($"Unexpected restore target type: '{path}'.");
        return true;
    }

    private static void SafeDirectory(string path)
    {
        Directory.CreateDirectory(path);
        BackupArchive.EnsureRegular(path, allowDirectory: true);
    }

    private static string ReadPlan(string path, int length)
    {
        BackupArchive.EnsureRegular(path);
        var plan = File.ReadAllText(path);
        if (plan.Length != length || plan.Any(value => value is not ('0' or '1')))
        {
            throw new IOException($"Invalid restore journal. Preserve '{Path.GetDirectoryName(path)}' for recovery.");
        }
        return plan;
    }

    private static async Task VerifyPayloadAsync(
        BackupManifest manifest, IEnumerable<(string Name, string Path)> files, CancellationToken ct)
    {
        if (manifest.FormatVersion != 1 || manifest.Files is null ||
            !BackupArchive.Matches(manifest.Files, await BackupArchive.FingerprintAsync(files, ct)))
        {
            throw BackupArchive.Invalid("Restore files changed after archive verification.");
        }
    }

    private static void WriteMarker(string directory, string name, ReadOnlySpan<byte> contents)
    {
        var temporary = Path.Combine(directory, name + ".new");
        using (var stream = new FileStream(temporary, FileMode.Create, FileAccess.Write, FileShare.None))
        {
            stream.Write(contents);
            stream.Flush(flushToDisk: true);
        }
        Move(temporary, Path.Combine(directory, name), directory: false);
    }

    private static void SyncStagedDirectories(string path)
    {
        foreach (var child in Directory.EnumerateDirectories(path))
        {
            BackupArchive.EnsureRegular(child, allowDirectory: true);
            SyncStagedDirectories(child);
        }
        SyncDirectory(path);
    }

    private static void Move(string source, string destination, bool directory)
    {
        if (Path.Exists(destination)) throw new IOException($"Restore destination already exists: '{destination}'.");
        // Use native renames with no copy fallback. A target mounted on another
        // volume must fail before bytes are copied into an active library.
        if (OperatingSystem.IsLinux())
        {
            if (RenameLinux(source, destination) != 0) throw MoveError(source, destination);
            SyncDirectory(Path.GetDirectoryName(source)!);
            SyncDirectory(Path.GetDirectoryName(destination)!);
        }
        else if (OperatingSystem.IsWindows())
        {
            const int writeThrough = 0x8;
            if (!MoveFileExWindows(source, destination, writeThrough)) throw MoveError(source, destination);
        }
        else if (directory)
        {
            Directory.Move(source, destination);
        }
        else
        {
            File.Move(source, destination);
        }
    }

    private static IOException MoveError(string source, string destination) =>
        new($"Cannot rename '{source}' to '{destination}'. OS error {Marshal.GetLastPInvokeError()}.");

    private static void SyncDirectory(string path)
    {
        if (!OperatingSystem.IsLinux()) return;
        var fd = OpenLinux(path, 0);
        if (fd < 0) throw new IOException($"Cannot open restore directory '{path}'. OS error {Marshal.GetLastPInvokeError()}.");
        try
        {
            if (FsyncLinux(fd) != 0) throw new IOException($"Cannot flush restore directory '{path}'. OS error {Marshal.GetLastPInvokeError()}.");
        }
        finally
        {
            CloseLinux(fd);
        }
    }

    [LibraryImport("libc", EntryPoint = "rename", StringMarshalling = StringMarshalling.Utf8, SetLastError = true)]
    private static partial int RenameLinux(string source, string destination);

    [LibraryImport("libc", EntryPoint = "open", StringMarshalling = StringMarshalling.Utf8, SetLastError = true)]
    private static partial int OpenLinux(string path, int flags);

    [LibraryImport("libc", EntryPoint = "fsync", SetLastError = true)]
    private static partial int FsyncLinux(int fd);

    [LibraryImport("libc", EntryPoint = "close")]
    private static partial int CloseLinux(int fd);

    [LibraryImport("kernel32.dll", EntryPoint = "MoveFileExW", StringMarshalling = StringMarshalling.Utf16, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool MoveFileExWindows(string source, string destination, int flags);
}
