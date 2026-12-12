using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Win32.SafeHandles;

namespace MediaTracker.Server.Features.System.Updates;

internal sealed partial class PackageUpdateTransaction
{
    internal const string AppImageWorkerArgument = "--tsundoku-appimage-worker";
    private const string AppImageJournalPrefix = ".tsundoku-appimage-update-";
    private const string AppImageProcessTempVariable = "TSUNDOKU_APPIMAGE_PROCESS_TMPDIR";
    private string AppImagePath => Path.Combine(applicationDirectory, TargetExecutable);

    private static string AppImageJournalName(string imageName) =>
        AppImageJournalPrefix + Convert.ToHexStringLower(
            global::System.Security.Cryptography.SHA256.HashData(Encoding.UTF8.GetBytes(imageName)));

    internal static bool IsAppImageJournal(string name) =>
        name.StartsWith(AppImageJournalPrefix, StringComparison.OrdinalIgnoreCase);

    internal static PackageUpdateTransaction ForAppImage(string path)
    {
        if (!OperatingSystem.IsLinux() || !Path.IsPathFullyQualified(path))
            throw new IOException("An installed AppImage requires an absolute Linux path.");

        var parent = Path.GetDirectoryName(Path.GetFullPath(path))
            ?? throw new IOException("The installed AppImage has no parent directory.");
        var fileName = BackupArchive.ValidateName(Path.GetFileName(path));
        var canonicalParent = RealPathLinux(parent, IntPtr.Zero);
        if (canonicalParent == IntPtr.Zero)
            throw new IOException("Cannot resolve the installed AppImage directory.");
        try
        {
            var directory = Marshal.PtrToStringUTF8(canonicalParent)!;
            var target = Path.Combine(directory, fileName);
            // The runtime supplies the physical image path even when the desktop launcher is a symlink.
            // A direct recovery request must target that regular file too.
            const FileAttributes unsupported = FileAttributes.ReparsePoint | FileAttributes.Device | FileAttributes.Directory;
            if (Path.Exists(target) && (File.GetAttributes(target) & unsupported) != 0)
                throw new IOException("The installed AppImage must be a regular file.");
            return new PackageUpdateTransaction(directory, fileName);
        }
        finally
        {
            FreeLinux(canonicalParent);
        }
    }

    internal PackageUpdatePlan PrepareAppImage(string image, string dataDirectory, string[] arguments,
        CancellationToken ct, string? expectedReleaseTag = null)
    {
        if (!OperatingSystem.IsLinux() || !IsAppImage || Environment.ProcessPath is not { } worker)
            throw new IOException("AppImage preparation requires an installed AppImage and its native launcher.");
        ValidateType2AppImage(image);
        ValidateType2AppImage(AppImagePath);
        var runtime = AppImageRuntimeIdentity();
        var mode = File.GetUnixFileMode(AppImagePath);
        const UnixFileMode special = UnixFileMode.SetUser | UnixFileMode.SetGroup | UnixFileMode.StickyBit;
        if ((mode & UnixFileMode.UserExecute) == 0 || (mode & special) != 0)
            throw new IOException("The installed AppImage has an unsupported executable mode.");
        var (uid, gid) = AppImageOwner(AppImagePath);
        return PrepareCore([(image, TargetExecutable)], dataDirectory, arguments, ct, expectedReleaseTag,
            plan => plan with
            {
                AppImageRuntimePid = runtime?.Pid,
                AppImageRuntimeStarted = runtime?.Started,
                ExtractAppImage = IsExtractedAppImage(),
                AppImageWorkingDirectory = Directory.GetCurrentDirectory(),
            },
            worker,
            (path, output) =>
            {
                if (SetOwnerLinux(output.SafeFileHandle, uid, gid) != 0)
                    throw new IOException("Cannot preserve the installed AppImage owner and group.");
                File.SetUnixFileMode(path, mode);
            });
    }

    internal void RestartRecoveredAppImage(string[] arguments)
    {
        var start = StartInfo(AppImagePath, arguments, Directory.GetCurrentDirectory());
        if (IsExtractedAppImage()) ConfigureAppImageExtraction(start);
        using var previous = Process.Start(start) ??
            throw new IOException("Cannot restart the restored AppImage.");
    }

    private string ConfigureAppImageExtraction(ProcessStartInfo start)
    {
        if (!OperatingSystem.IsLinux()) throw new PlatformNotSupportedException();
        BackupArchive.EnsureRegular(Root, allowDirectory: true);
        var rootMode = File.GetUnixFileMode(Root);
        if ((rootMode & (UnixFileMode.GroupWrite | UnixFileMode.OtherWrite)) != 0)
            throw new IOException("The AppImage update journal must not be writable by other accounts.");
        AppImageOwner(Root);
        // The Type 2 runtime reuses same-size files in its content-named cache.
        // Each updater launch needs an empty, private temp base for verified bytes.
        var path = Path.Combine(Root, $"extract-{Guid.NewGuid():N}");
        Directory.CreateDirectory(path, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        start.Environment.TryGetValue("TMPDIR", out var originalTemp);
        start.Environment[AppImageProcessTempVariable] = originalTemp ?? string.Empty;
        start.Environment["TMPDIR"] = path;
        start.Environment["APPIMAGE_EXTRACT_AND_RUN"] = "1";
        start.Environment.Remove("NO_CLEANUP");
        return path;
    }

    private static void RemoveInactiveAppImageExtraction(string? path)
    {
        if (path is null || !Directory.Exists(path)) return;
        try
        {
            BackupArchive.EnsureRegular(path, allowDirectory: true);
            Directory.Delete(path, recursive: true);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or InvalidDataException)
        {
            Console.Error.WriteLine($"Could not clean the inactive AppImage extraction: {error.Message}");
        }
    }

    private static void ConfigureAppImageEnvironment(ProcessStartInfo start)
    {
        if (start.Environment.TryGetValue("APPDIR", out var previousMount) &&
            !string.IsNullOrEmpty(previousMount))
        {
            var mountBinaryDirectory = Path.Combine(previousMount, "bin");
            foreach (var variable in new[] { "LD_LIBRARY_PATH", "PATH" })
            {
                if (!start.Environment.TryGetValue(variable, out var path) || path is null) continue;
                var clean = string.Join(':', path.Split(':').Where(segment =>
                    !string.Equals(segment, mountBinaryDirectory, StringComparison.Ordinal)));
                if (clean.Length == 0) start.Environment.Remove(variable);
                else start.Environment[variable] = clean;
            }
        }

        foreach (var variable in new[] { "APPIMAGE", "APPDIR", "ARGV0", "OWD", "TARGET_APPIMAGE",
            "DOTNET_CONTENTROOT", "ASPNETCORE_CONTENTROOT", "TSUNDOKU_PACKAGE_TRIAL", AppImageProcessTempVariable })
        {
            start.Environment.Remove(variable);
        }
    }

    private static bool IsExtractedAppImage() =>
        Environment.GetEnvironmentVariable("APPIMAGE_EXTRACT_AND_RUN") is not null ||
        Path.GetFileName(Environment.GetEnvironmentVariable("APPDIR") ?? string.Empty)
            .StartsWith("appimage_extracted_", StringComparison.Ordinal);

    private (int Pid, long Started)? AppImageRuntimeIdentity()
    {
        if (!IsExtractedAppImage()) return null;

        var status = File.ReadAllText("/proc/self/stat");
        var fields = status[(status.LastIndexOf(')') + 2)..].Split(' ');
        var parentPid = int.Parse(fields[1], global::System.Globalization.CultureInfo.InvariantCulture);
        var parentExecutable = File.ResolveLinkTarget($"/proc/{parentPid}/exe", false)?.FullName;
        if (!string.Equals(parentExecutable, AppImagePath, StringComparison.Ordinal)) return null;
        using var process = Process.GetProcessById(parentPid);
        return (parentPid, ProcessStartIdentity(process));
    }

    private static (uint Uid, uint Gid) AppImageOwner(string path)
    {
        const int cwd = -100, noFollow = 0x100;
        const uint ownerMask = 0x18;
        if (ReadFileStatusLinux(cwd, path, noFollow, ownerMask, out var status) != 0 ||
            (status.Mask & ownerMask) != ownerMask || status.Uid != EffectiveUserLinux())
            throw new IOException("The installed AppImage and its update journal must be owned by the account performing the update.");
        return (status.Uid, status.Gid);
    }

    private static void ValidateType2AppImage(string path)
    {
        BackupArchive.EnsureRegular(path);
        Span<byte> header = stackalloc byte[11];
        using var file = File.OpenRead(path);
        if (file.Length < 1024 || file.ReadAtLeast(header, header.Length, throwOnEndOfStream: false) != header.Length ||
            !header[..4].SequenceEqual(new byte[] { 0x7f, (byte)'E', (byte)'L', (byte)'F' }) ||
            !header[8..].SequenceEqual(new byte[] { (byte)'A', (byte)'I', 2 }))
        {
            throw new InvalidDataException("The update must contain a type 2 AppImage.");
        }
    }

    [StructLayout(LayoutKind.Explicit, Size = 256)]
    private struct LinuxFileStatus
    {
        [FieldOffset(0)] public uint Mask;
        [FieldOffset(20)] public uint Uid;
        [FieldOffset(24)] public uint Gid;
    }

    [LibraryImport("libc", EntryPoint = "statx", StringMarshalling = StringMarshalling.Utf8)]
    private static partial int ReadFileStatusLinux(int directory, string path, int flags, uint mask, out LinuxFileStatus status);

    [LibraryImport("libc", EntryPoint = "geteuid")]
    private static partial uint EffectiveUserLinux();

    [LibraryImport("libc", EntryPoint = "fchown")]
    private static partial int SetOwnerLinux(SafeFileHandle file, uint owner, uint group);

    [LibraryImport("libc", EntryPoint = "realpath", StringMarshalling = StringMarshalling.Utf8)]
    private static partial IntPtr RealPathLinux(string path, IntPtr resolved);

    [LibraryImport("libc", EntryPoint = "free")]
    private static partial void FreeLinux(IntPtr pointer);
}
