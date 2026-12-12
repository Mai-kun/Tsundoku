using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.Desktop;
using MediaTracker.Server.Infrastructure.Storage;

namespace MediaTracker.Server.Features.System.Updates;

internal sealed record PackageUpdateFile(string Path, string IncomingHash, string? PreviousHash);

internal sealed record PackageUpdatePlan(
    string Id, int OwnerPid, long OwnerStarted, string[] Arguments, PackageUpdateFile[] Files);

/// <summary>Installs a desktop package independently of the library restore journal.</summary>
internal sealed partial class PackageUpdateTransaction(string applicationDirectory)
{
    internal const string JournalName = ".tsundoku-package-update";
    internal const string WorkerArgument = "--tsundoku-package-worker";
    internal const string RecoverArgument = "--tsundoku-package-recover";
    private const string TrialVariable = "TSUNDOKU_PACKAGE_TRIAL";
    private string Root => Path.Combine(applicationDirectory, JournalName);
    internal string Pending => Path.Combine(Root, "pending");
    private string TargetExecutable => OperatingSystem.IsWindows() ? "Tsundoku.exe" : "Tsundoku";
    private StringComparison PathComparison => OperatingSystem.IsWindows()
        ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;

    internal PackageUpdatePlan Prepare(string payload, string dataDirectory, string[] arguments, CancellationToken ct)
    {
        Directory.CreateDirectory(Root);
        BackupArchive.EnsureRegular(Root, allowDirectory: true);
        if (OperatingSystem.IsLinux())
        {
            File.SetUnixFileMode(Root, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
            SyncDirectory(applicationDirectory);
        }
        using var guard = OpenGuard("operation.lock");
        if (Path.Exists(Pending)) throw new IOException("An interrupted package update must be recovered first.");
        CleanInactive();
        var stage = Path.Combine(Root, "preparing");
        Directory.CreateDirectory(stage);
        try
        {
            var dataPath = Path.TrimEndingDirectorySeparator(Path.GetFullPath(dataDirectory));
            var files = new List<PackageUpdateFile>();
            foreach (var source in Directory.EnumerateFiles(payload, "*", SearchOption.AllDirectories))
            {
                ct.ThrowIfCancellationRequested();
                var name = BackupArchive.ValidateName(Path.GetRelativePath(payload, source).Replace('\\', '/'));
                if (UpdatePayloadApplier.IsProtected(name)) continue;
                var destination = CheckedPath(applicationDirectory, name);
                if (string.Equals(destination, dataPath, PathComparison) ||
                    destination.StartsWith(Path.EndsInDirectorySeparator(dataPath) ? dataPath : dataPath + Path.DirectorySeparatorChar, PathComparison) ||
                    dataPath.StartsWith(destination + Path.DirectorySeparatorChar, PathComparison))
                    throw new IOException("The update overlaps the configured data directory.");
                var incoming = PayloadFile(stage, "incoming", name);
                CopyDurably(source, incoming, executable: UpdatePayloadApplier.IsLinuxExecutable(name));
                string? previousHash = null;
                if (Path.Exists(destination))
                {
                    var previous = PayloadFile(stage, "previous", name);
                    CopyDurably(destination, previous);
                    previousHash = Fingerprint(previous);
                }
                files.Add(new PackageUpdateFile(name, Fingerprint(incoming), previousHash));
            }
            if (!files.Any(file => file.Path == TargetExecutable && file.PreviousHash is not null))
                throw new IOException("The installed and incoming packages must both have a launcher.");

            using var owner = Process.GetCurrentProcess();
            var plan = new PackageUpdatePlan(Guid.NewGuid().ToString("N"), owner.Id, ProcessStartIdentity(owner),
                arguments, files.OrderBy(file => file.Path == TargetExecutable).ToArray());
            WriteMarker(stage, "plan.json", JsonSerializer.SerializeToUtf8Bytes(plan, AppJsonSerializerContext.Default.PackageUpdatePlan));
            if (OperatingSystem.IsWindows())
                CopyDurably(Path.Combine(applicationDirectory, TargetExecutable), CheckedPath(Root, "worker.exe"));
            SyncTree(stage);
            ct.ThrowIfCancellationRequested();
            Rename(stage, Pending);
            return plan;
        }
        catch
        {
            if (Directory.Exists(stage)) Directory.Delete(stage, recursive: true);
            throw;
        }
    }

    internal void StartWorker(string id)
    {
        var path = OperatingSystem.IsWindows() ? Path.Combine(Root, "worker.exe") :
            Path.Combine(applicationDirectory, TargetExecutable);
        var start = StartInfo(path, [WorkerArgument, applicationDirectory, id]);
        try
        {
            using var worker = Process.Start(start) ?? throw new IOException("The package update worker could not start.");
        }
        catch
        {
            using var guard = OpenGuard("operation.lock");
            if (ReadPlan().Id == id && !File.Exists(Marker("installing"))) Retire();
            throw;
        }
    }

    internal static async Task<int?> RunInternalCommandAsync(string[] arguments)
    {
        if (arguments is [WorkerArgument, var directory, var id])
        {
            var transaction = new PackageUpdateTransaction(Path.GetFullPath(directory));
            return await transaction.RunWorkerAsync(id);
        }
        if (arguments is [RecoverArgument])
        {
            // The retained launcher also works when the installed executable cannot be loaded.
            var directoryPath = Path.TrimEndingDirectorySeparator(AppContext.BaseDirectory);
            if (OperatingSystem.IsWindows() && Path.GetFileName(directoryPath) == JournalName)
            {
                new PackageUpdateTransaction(Path.GetDirectoryName(directoryPath)!).Recover();
                return 0;
            }
            if (Path.GetFileName(directoryPath) != "previous" ||
                Path.GetFileName(Path.GetDirectoryName(directoryPath)) != "pending" ||
                Path.GetFileName(Path.GetDirectoryName(Path.GetDirectoryName(directoryPath))) != JournalName)
                throw new IOException("Run recovery from the retained launcher in the package journal.");
            new PackageUpdateTransaction(Path.GetFullPath(Path.Combine(directoryPath, "..", "..", ".."))).Recover();
            return 0;
        }
        return null;
    }

    internal PackageTrial? EnterStartup()
    {
        if (!Path.Exists(Root)) return null;
        if (Environment.GetEnvironmentVariable(TrialVariable) is { } id)
        {
            var lease = OpenGuard("trial.lock");
            try
            {
                var plan = ReadPlan();
                if (!string.Equals(id, plan.Id, StringComparison.Ordinal) || !File.Exists(Marker("installing")))
                    throw new IOException("Invalid package update startup.");
                Environment.SetEnvironmentVariable(TrialVariable, null);
                return new PackageTrial(Pending, lease);
            }
            catch
            {
                lease.Dispose();
                throw;
            }
        }
        Recover();
        return null;
    }

    internal void Recover()
    {
        using var guard = OpenGuard("operation.lock");
        using var trial = OpenGuard("trial.lock");
        if (Path.Exists(Pending))
        {
            var plan = ReadPlan();
            using var owner = GetOwner(plan);
            if (owner is not null) throw new IOException("The application is still handing off a package update.");
            if (File.Exists(Marker("installing")) && !File.Exists(Marker("committed"))) Rollback(plan);
            Retire();
        }
        CleanInactive();
    }

    internal async Task<int> RunWorkerAsync(string id)
    {
        using var guard = OpenGuard("operation.lock");
        var plan = ReadPlan();
        if (id != plan.Id || File.Exists(Marker("installing")))
            throw new IOException("Invalid or already started package handoff.");

        using var owner = GetOwner(plan);
        if (owner is not null)
            await owner.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(30));

        Process? candidate = null;
        var accepted = false;
        try
        {
            VerifyStage(plan);
            WriteMarker(Pending, "installing", []);
            foreach (var file in plan.Files)
            {
                var source = PayloadFile(Pending, "incoming", file.Path);
                var target = CheckedPath(applicationDirectory, file.Path);
                EnsureTargetDirectory(Path.GetDirectoryName(target)!);
                Rename(source, target);
            }

            var start = StartInfo(Path.Combine(applicationDirectory, TargetExecutable), plan.Arguments);
            start.Environment[TrialVariable] = plan.Id;
            start.RedirectStandardInput = true;
            candidate = Process.Start(start) ?? throw new IOException("The updated application could not start.");
            var deadline = Stopwatch.StartNew();
            while (!File.Exists(Marker("ready")))
            {
                if (candidate.HasExited || deadline.Elapsed > TimeSpan.FromSeconds(90))
                    throw new IOException("The updated application did not acknowledge a healthy startup.");
                await Task.Delay(100);
            }
            if (candidate.HasExited) throw new IOException("The updated application exited during startup.");
            WriteMarker(Pending, "committed", []);
            accepted = true;
            await candidate.StandardInput.BaseStream.WriteAsync(new byte[] { 1 });
            await candidate.StandardInput.BaseStream.FlushAsync();
            Retire();
            return 0;
        }
        catch (Exception error) when (!accepted && !File.Exists(Marker("committed")))
        {
            if (candidate is { HasExited: false })
            {
                candidate.Kill(entireProcessTree: true);
                await candidate.WaitForExitAsync();
            }
            using (OpenGuard("trial.lock"))
            {
                if (File.Exists(Marker("installing"))) Rollback(plan);
                Retire();
            }
            Console.Error.WriteLine($"Package update reverted: {error.Message}");
            guard.Dispose();
            using var previous = Process.Start(StartInfo(Path.Combine(applicationDirectory, TargetExecutable), plan.Arguments));
            return 1;
        }
        finally
        {
            candidate?.Dispose();
        }
    }

    private ProcessStartInfo StartInfo(string executable, IEnumerable<string> arguments)
    {
        var start = new ProcessStartInfo(executable)
        {
            UseShellExecute = false,
            WorkingDirectory = applicationDirectory,
        };
        foreach (var argument in arguments) start.ArgumentList.Add(argument);
        return start;
    }

    private void VerifyStage(PackageUpdatePlan plan)
    {
        foreach (var file in plan.Files)
        {
            if (Fingerprint(PayloadFile(Pending, "incoming", file.Path)) != file.IncomingHash ||
                CurrentHash(CheckedPath(applicationDirectory, file.Path)) != file.PreviousHash ||
                (file.PreviousHash is not null && Fingerprint(PayloadFile(Pending, "previous", file.Path)) != file.PreviousHash))
                throw new IOException($"Package files changed before installation: {file.Path}");
        }
    }

    private void Rollback(PackageUpdatePlan plan)
    {
        // Restore the launcher first. A retry can recognize a previous file already moved into place.
        foreach (var file in plan.Files.Reverse())
        {
            var target = CheckedPath(applicationDirectory, file.Path);
            var current = CurrentHash(target);
            if (current == file.PreviousHash) continue;
            if (current != file.IncomingHash)
                throw new IOException($"Unexpected package file during rollback: {file.Path}");
            if (file.PreviousHash is null)
            {
                File.Delete(target);
                SyncDirectory(Path.GetDirectoryName(target)!);
            }
            else
            {
                var previous = CheckedPath(Path.Combine(Pending, "previous"), file.Path);
                if (Fingerprint(previous) != file.PreviousHash)
                    throw new IOException($"The retained original file changed: {file.Path}");
                Rename(previous, target);
            }
        }
    }

    private PackageUpdatePlan ReadPlan()
    {
        var file = CheckedPath(Pending, "plan.json");
        BackupArchive.EnsureRegular(file);
        using var input = File.OpenRead(file);
        var plan = JsonSerializer.Deserialize(input, AppJsonSerializerContext.Default.PackageUpdatePlan)
            ?? throw new IOException("The package update journal is empty.");
        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (!Guid.TryParseExact(plan.Id, "N", out _) || plan.OwnerPid <= 0 || plan.OwnerStarted <= 0 ||
            plan.Arguments is null || plan.Files is not { Length: > 0 and <= 20000 } ||
            plan.Files.Any(entry => entry is null || BackupArchive.ValidateName(entry.Path) != entry.Path ||
                UpdatePayloadApplier.IsProtected(entry.Path) || !names.Add(entry.Path) ||
                !IsHash(entry.IncomingHash) || (entry.PreviousHash is { } previous && !IsHash(previous))) ||
            plan.Files[^1].Path != TargetExecutable || plan.Files[^1].PreviousHash is null)
            throw new IOException("The package update journal is invalid.");
        return plan;
    }

    private static bool IsHash(string value) => value is { Length: 64 } && value.All(Uri.IsHexDigit);

    private static Process? GetOwner(PackageUpdatePlan plan)
    {
        Process? owner = null;
        try
        {
            owner = Process.GetProcessById(plan.OwnerPid);
            if (!owner.HasExited && ProcessStartIdentity(owner) == plan.OwnerStarted) return owner;
        }
        catch (ArgumentException) { }
        catch (InvalidOperationException) { }
        catch (FileNotFoundException) { }
        catch (DirectoryNotFoundException) { }
        owner?.Dispose();
        return null;
    }

    private FileStream OpenGuard(string name)
    {
        BackupArchive.EnsureRegular(Root, allowDirectory: true);
        var path = CheckedPath(Root, name);
        return new FileStream(path, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None);
    }

    private string Marker(string name) => Path.Combine(Pending, name);

    private void Retire()
    {
        CleanInactive();
        Rename(Pending, Path.Combine(Root, "retired"));
        CleanInactive();
    }

    private void CleanInactive()
    {
        foreach (var name in new[] { "preparing", "retired" })
        {
            var path = Path.Combine(Root, name);
            if (!Path.Exists(path)) continue;
            BackupArchive.EnsureRegular(path, allowDirectory: true);
            Directory.Delete(path, recursive: true);
        }
    }

    private static long ProcessStartIdentity(Process process)
    {
        if (!OperatingSystem.IsLinux()) return process.StartTime.ToUniversalTime().Ticks;
        var status = File.ReadAllText($"/proc/{process.Id}/stat");
        return long.Parse(status[(status.LastIndexOf(')') + 2)..].Split(' ')[19],
            CultureInfo.InvariantCulture);
    }

    private static string? CurrentHash(string path) => Path.Exists(path) ? Fingerprint(path) : null;

    private static string Fingerprint(string path)
    {
        BackupArchive.EnsureRegular(path);
        using var stream = File.OpenRead(path);
        return Convert.ToHexString(SHA256.HashData(stream));
    }

    private static string PayloadFile(string directory, string tree, string name) =>
        Path.Combine(directory, tree, name.Replace('/', Path.DirectorySeparatorChar));

    private static string CheckedPath(string directory, string name)
    {
        BackupArchive.EnsureRegular(directory, allowDirectory: true);
        var segments = name.Split('/');
        for (var index = 0; index < segments.Length; index++)
        {
            directory = Path.Combine(directory, segments[index]);
            if (Path.Exists(directory))
            {
                BackupArchive.EnsureRegular(directory, allowDirectory: index < segments.Length - 1);
                if (index < segments.Length - 1 && !Directory.Exists(directory))
                    throw new IOException($"Package target has a non-directory parent: {name}");
            }
        }
        return directory;
    }

    private static void CopyDurably(string source, string destination, bool executable = false)
    {
        BackupArchive.EnsureRegular(source);
        Directory.CreateDirectory(Path.GetDirectoryName(destination)!);
        using var input = File.OpenRead(source);
        using var output = new FileStream(destination, FileMode.Create, FileAccess.Write, FileShare.None);
        input.CopyTo(output);
        if (OperatingSystem.IsLinux())
        {
            var mode = executable
                ? UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute |
                  UnixFileMode.GroupRead | UnixFileMode.GroupExecute | UnixFileMode.OtherRead | UnixFileMode.OtherExecute
                : File.GetUnixFileMode(source);
            File.SetUnixFileMode(destination, mode);
        }
        output.Flush(flushToDisk: true);
    }

    private static void EnsureTargetDirectory(string directory)
    {
        if (Directory.Exists(directory)) return;
        var parent = Path.GetDirectoryName(directory)!;
        EnsureTargetDirectory(parent);
        Directory.CreateDirectory(directory);
        SyncDirectory(parent);
    }

    internal static void WriteMarker(string directory, string name, ReadOnlySpan<byte> contents)
    {
        var temporary = Path.Combine(directory, name + "." + Guid.NewGuid().ToString("N") + ".new");
        using (var stream = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
        {
            stream.Write(contents);
            stream.Flush(flushToDisk: true);
        }
        Rename(temporary, Path.Combine(directory, name));
    }

    private static void SyncTree(string path)
    {
        foreach (var child in Directory.EnumerateDirectories(path)) SyncTree(child);
        SyncDirectory(path);
    }

    private static void Rename(string source, string destination)
    {
        // Do not fall back to copying across mount/volume boundaries.
        var renamed = OperatingSystem.IsWindows()
            ? MoveFileWindows(source, destination, flags: 1 | 8)
            : RenameLinux(source, destination) == 0;
        if (!renamed) throw new IOException($"Cannot rename '{source}' to '{destination}': OS error {Marshal.GetLastPInvokeError()}.");
        SyncDirectory(Path.GetDirectoryName(source)!);
        SyncDirectory(Path.GetDirectoryName(destination)!);
    }

    private static void SyncDirectory(string path)
    {
        if (!OperatingSystem.IsLinux()) return;
        var descriptor = OpenLinux(path, 0);
        if (descriptor < 0) throw new IOException($"Cannot open package directory '{path}': OS error {Marshal.GetLastPInvokeError()}.");
        try
        {
            if (SyncLinux(descriptor) != 0)
                throw new IOException($"Cannot flush package directory '{path}': OS error {Marshal.GetLastPInvokeError()}.");
        }
        finally
        {
            CloseLinux(descriptor);
        }
    }

    [LibraryImport("libc", EntryPoint = "rename", StringMarshalling = StringMarshalling.Utf8, SetLastError = true)]
    private static partial int RenameLinux(string source, string destination);

    [LibraryImport("libc", EntryPoint = "open", StringMarshalling = StringMarshalling.Utf8, SetLastError = true)]
    private static partial int OpenLinux(string path, int flags);

    [LibraryImport("libc", EntryPoint = "fsync", SetLastError = true)]
    private static partial int SyncLinux(int descriptor);

    [LibraryImport("libc", EntryPoint = "close")]
    private static partial int CloseLinux(int descriptor);

    [LibraryImport("kernel32.dll", EntryPoint = "MoveFileExW", StringMarshalling = StringMarshalling.Utf16, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool MoveFileWindows(string source, string destination, int flags);
}

internal sealed class PackageTrial : IDisposable
{
    private readonly string _pending;
    private readonly FileStream _lease;
    private readonly Task _approval;

    internal PackageTrial(string pending, FileStream lease)
    {
        _pending = pending;
        _lease = lease;
        // A dead supervisor closes the pipe. Do not leave an orphaned candidate using the package.
        _approval = Task.Run(async () =>
        {
            using var input = Console.OpenStandardInput();
            var reply = new byte[1];
            if (await input.ReadAsync(reply) != 1 || reply[0] != 1)
            {
                BrowserLauncher.CloseBrowser();
                Environment.Exit(3);
            }
        });
    }

    internal async Task ConfirmStartedAsync()
    {
        PackageUpdateTransaction.WriteMarker(_pending, "ready", []);
        await _approval;
        _lease.Dispose();
    }

    public void Dispose() => _lease.Dispose();
}
