using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.Json.Serialization.Metadata;
using MediaTracker.Server.Common.Cli;
using MediaTracker.Server.Common.Json;

namespace MediaTracker.Server.Infrastructure.Storage;

public sealed class StorageConfig
{
    public string Mode { get; set; } = "default";
    public string? CustomPath { get; set; }
}

public sealed record ServerInstanceInfo(string Url, int Pid);

public sealed class AppPaths : IDisposable
{
    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNameCaseInsensitive = true
    };
    private readonly bool _hasExplicitDataDir;
    private readonly SemaphoreSlim _mediaWrites = new(1, 1);
    internal bool StorageChangePending { get; set; }

    public static bool IsDevSandbox => DetectDevSandbox();

    public bool IsDevSandboxEnabled { get; }

    public bool IsFirstRunSetupRequired => !IsDevSandboxEnabled &&
                                           !CommandLineOptions.IsRunningInContainer &&
                                           !_hasExplicitDataDir &&
                                           !File.Exists(GetStorageConfigPath(IsDevSandboxEnabled));

    public AppPaths(
        string dataDirectory,
        bool isDevelopment = false,
        bool hasExplicitDataDir = false,
        string mode = "default",
        string? customPath = null,
        bool? isDevSandbox = null)
    {
        IsDevSandboxEnabled = isDevSandbox ?? AppPaths.IsDevSandbox;

        if (IsDevSandboxEnabled && !IsAllowedDevSandboxPath(dataDirectory))
        {
            dataDirectory = GetDevSandboxRoot();
            mode = "portable";
            customPath = null;
        }

        var layout = ResolveLayout(dataDirectory, isDevelopment, mode, IsDevSandboxEnabled);
        DataDirectory = layout.RootDirectory;
        IsDevelopment = isDevelopment;
        _hasExplicitDataDir = hasExplicitDataDir;
        StorageMode = mode;
        CustomPath = customPath;

        DatabaseFilePath = layout.DatabaseFilePath;
        CoversDirectory = layout.CoversDirectory;
        MediaDirectory = layout.MediaDirectory;
        LogsDirectory = layout.LogsDirectory;

        Directory.CreateDirectory(DataDirectory);
        // Recovery uses path presence to distinguish an old directory from one
        // already moved into its journal. Startup creates these after recovery.
        if (!new BackupRestoreTransaction(this).HasPending)
        {
            EnsureMediaDirectories();
        }
        Directory.CreateDirectory(LogsDirectory);
    }

    internal void EnsureMediaDirectories()
    {
        Directory.CreateDirectory(CoversDirectory);
        Directory.CreateDirectory(MediaDirectory);
    }

    internal async ValueTask<IDisposable> LockMediaAsync(CancellationToken ct)
    {
        await _mediaWrites.WaitAsync(ct);
        return new MediaLease(_mediaWrites);
    }

    // A reference check can become stale while a backup or upload owns the lease.
    // Optional cleanup skips busy storage. Required operations still use LockMediaAsync.
    internal IDisposable? TryLockMedia() => _mediaWrites.Wait(0) ? new MediaLease(_mediaWrites) : null;

    private sealed class MediaLease(SemaphoreSlim semaphore) : IDisposable
    {
        public void Dispose() => semaphore.Release();
    }

    public void Dispose() => _mediaWrites.Dispose();

    public sealed record ResolvedStorageLayout(
        string RootDirectory,
        string DatabaseFilePath,
        string MediaDirectory,
        string CoversDirectory,
        string LogsDirectory)
    {
        public StoragePathsDto ToDto() => new(
            RootDirectory,
            DatabaseFilePath,
            MediaDirectory,
            CoversDirectory,
            LogsDirectory);
    }

    /// <summary>
    /// Computes the exact paths for a storage root without creating directories on disk.
    /// In portable mode (and development mode), all files and subfolders live directly inside
    /// <paramref name="dataDirectory"/> (e.g. <c>&lt;appDir&gt;\data\</c>).
    /// </summary>
    public static ResolvedStorageLayout ResolveLayout(
        string dataDirectory,
        bool isDevelopment = false,
        string mode = "default",
        bool? isDevSandbox = null)
    {
        var normalizedRoot = Path.GetFullPath(dataDirectory);
        var dbFileName = isDevelopment ? "tracker.dev.db" : "tracker.db";
        var databaseFilePath = Path.Combine(normalizedRoot, dbFileName);

        var isPortable = string.Equals(mode, "portable", StringComparison.OrdinalIgnoreCase);
        var rootLeaf = Path.GetFileName(
            normalizedRoot.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar));
        var subDir = (isDevelopment || isPortable || (isDevSandbox ?? false)
                      || rootLeaf.Equals("data", StringComparison.OrdinalIgnoreCase)
                      || rootLeaf.Equals("data-dev", StringComparison.OrdinalIgnoreCase))
            ? normalizedRoot
            : Path.Combine(normalizedRoot, "data");

        return new ResolvedStorageLayout(
            RootDirectory: normalizedRoot,
            DatabaseFilePath: databaseFilePath,
            MediaDirectory: Path.Combine(subDir, "media"),
            CoversDirectory: Path.Combine(subDir, "covers"),
            LogsDirectory: Path.Combine(subDir, "logs"));
    }

    public static string GetPortableDataRoot() =>
        Path.GetFullPath(Path.Combine(GetAppDirectory(), "data"));

    public StoragePathsDto ToStoragePathsDto() => new(
        DataDirectory,
        DatabaseFilePath,
        MediaDirectory,
        CoversDirectory,
        LogsDirectory);

    public bool IsDevelopment { get; }

    public string DataDirectory { get; }

    public string StorageMode { get; }

    public string? CustomPath { get; }

    public FileLockGuard? LockGuard { get; set; }

    /// <summary>Legacy flat cover folder; kept mounted at /covers so stored URLs keep resolving.</summary>
    public string CoversDirectory { get; }

    /// <summary>Root of the per-title folders, served at /media-assets.</summary>
    public string MediaDirectory { get; }

    public string LogsDirectory { get; }

    public string DatabaseFilePath { get; }

    public string SettingsJsoncPath => Path.Combine(DataDirectory, "settings.jsonc");

    public string ServerInstanceFilePath => Path.Combine(
        IsDevSandboxEnabled || _hasExplicitDataDir
            ? DataDirectory
            : string.Equals(StorageMode, "portable", StringComparison.OrdinalIgnoreCase)
                ? DataDirectory
                : GetSystemDataRoot(),
        "server-instance.json");

    public string OfflineDirectory => Path.Combine(DataDirectory, "offline");

    /// <summary>
    /// Persistent external-search cache. Kept next to the main database in data/ but in its own
    /// file so user backups of tracker.db never carry throwaway cache rows.
    /// </summary>
    public string SearchCacheDbPath => Path.Combine(DataDirectory, "search_cache.db");

    /// <summary>
    /// Disk cache of external search preview images. Strictly separate from
    /// <see cref="MediaDirectory"/>: only throwaway previews with a short TTL ever land here,
    /// the permanent library is never touched by the search cache. The directory is created
    /// lazily on the first cached write, so a cold start does no extra work.
    /// </summary>
    public string SearchImageCacheDirectory => Path.Combine(DataDirectory, "search_cache_images");

    public string OfflineDatabasePath
    {
        get
        {
            var primary = Path.Combine(OfflineDirectory, "anime_offline.db");
            if (File.Exists(primary)) return primary;
            var secondary = Path.Combine(GetAppDirectory(), "data", "offline", "anime_offline.db");
            if (File.Exists(secondary)) return secondary;
            return primary;
        }
    }

    public StorageConfig GetOrRecreateStorageConfig()
    {
        var configPath = GetStorageConfigPath(IsDevSandboxEnabled);
        try
        {
            if (File.Exists(configPath))
            {
                var text = File.ReadAllText(configPath);
                var config = JsonSerializer.Deserialize(text, AppJsonSerializerContext.Default.StorageConfig);
                if (config != null)
                {
                    return config;
                }
            }
        }
        catch (Exception ex) when (ex is FileNotFoundException or DirectoryNotFoundException or IOException)
        {
            // Missing or deleted externally
        }

        // Return in-memory fallback without writing to disk
        return new StorageConfig
        {
            Mode = StorageMode,
            CustomPath = CustomPath
        };
    }

    public void SaveStorageConfig(string configPath, StorageConfig config)
    {
        var dir = Path.GetDirectoryName(configPath);
        if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
        var temporary = configPath + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            using (var stream = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            {
                JsonSerializer.Serialize(stream, config, AppJsonSerializerContext.Default.StorageConfig);
                stream.Flush(flushToDisk: true);
            }
            LockGuard?.ReleaseStorageLock();
            try
            {
                File.Move(temporary, configPath, overwrite: true);
            }
            finally
            {
                LockGuard?.TryAcquireStorageLock(configPath);
            }
        }
        finally
        {
            File.Delete(temporary);
        }
    }

    /// <summary>
    /// Returns the directory where the application binary lives.
    /// Under Linux AppImage, this resolves to the directory containing the .AppImage file
    /// rather than the temporary mount directory in /tmp/.mount_xxx/.
    /// </summary>
    public static string GetAppDirectory()
    {
        var appImage = Environment.GetEnvironmentVariable("APPIMAGE");
        if (!string.IsNullOrWhiteSpace(appImage))
        {
            try
            {
                var fullAppImage = Path.GetFullPath(appImage);
                var dir = Path.GetDirectoryName(fullAppImage);
                if (!string.IsNullOrEmpty(dir) && Directory.Exists(dir))
                {
                    return dir;
                }
            }
            catch
            {
                // Fall back
            }
        }

        return AppContext.BaseDirectory;
    }

    /// <summary>
    /// Returns the executable path for launching or restarting.
    /// Under Linux AppImage, this returns the .AppImage file path rather than the extracted binary.
    /// </summary>
    public static string GetExecutablePath()
    {
        var appImage = Environment.GetEnvironmentVariable("APPIMAGE");
        if (!string.IsNullOrWhiteSpace(appImage))
        {
            try
            {
                var fullAppImage = Path.GetFullPath(appImage);
                if (File.Exists(fullAppImage))
                {
                    return fullAppImage;
                }
            }
            catch
            {
                // Fall back
            }
        }

        return Environment.ProcessPath ?? Environment.GetCommandLineArgs()[0];
    }

    private static bool DetectDevSandbox()
    {
#if DEBUG
        return true;
#else
        var aspnetEnv = Environment.GetEnvironmentVariable("ASPNETCORE_ENVIRONMENT");
        if (string.Equals(aspnetEnv, "Development", StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        var dotnetEnv = Environment.GetEnvironmentVariable("DOTNET_ENVIRONMENT");
        if (string.Equals(dotnetEnv, "Development", StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        return false;
#endif
    }

    public static string? FindRepoRoot()
    {
        try
        {
            var dir = new DirectoryInfo(AppContext.BaseDirectory);
            while (dir is not null)
            {
                if (File.Exists(Path.Combine(dir.FullName, "MediaTracker.slnx")))
                {
                    return dir.FullName;
                }
                dir = dir.Parent;
            }
        }
        catch
        {
            // Ignore filesystem errors during repo root probe
        }

        return null;
    }

    public static string GetDevSandboxRoot()
    {
        var baseDir = FindRepoRoot() ?? GetAppDirectory();
        return Path.GetFullPath(Path.Combine(baseDir, "data-dev"));
    }

    public static bool IsPathInsideDirectory(string candidatePath, string rootDirectory)
    {
        try
        {
            var comparison = OperatingSystem.IsWindows()
                ? StringComparison.OrdinalIgnoreCase
                : StringComparison.Ordinal;
            var fullCandidate = Path.GetFullPath(candidatePath)
                .TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
            var fullRoot = Path.GetFullPath(rootDirectory)
                .TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);

            return string.Equals(fullCandidate, fullRoot, comparison)
                || fullCandidate.StartsWith(fullRoot + Path.DirectorySeparatorChar, comparison);
        }
        catch
        {
            return false;
        }
    }

    public static bool IsPathInsideSystemDataRoot(string candidatePath) =>
        IsPathInsideDirectory(candidatePath, GetSystemDataRoot());

    internal static bool IsAllowedDevSandboxPath(string candidatePath)
    {
        if (string.IsNullOrWhiteSpace(candidatePath) || IsPathInsideSystemDataRoot(candidatePath))
        {
            return false;
        }

        if (IsPathInsideDirectory(candidatePath, GetDevSandboxRoot())
            || IsPathInsideDirectory(candidatePath, Path.GetTempPath()))
        {
            return true;
        }

        if (FindRepoRoot() is { } repoRoot && IsPathInsideDirectory(candidatePath, repoRoot))
        {
            return true;
        }

        return IsPathInsideDirectory(candidatePath, GetAppDirectory());
    }

    /// <summary>
    /// The per-user data root (~/.local/share/Tsundoku). GetFolderPath(LocalApplicationData)
    /// returns an empty string when neither XDG_DATA_HOME nor HOME is resolvable, which silently
    /// turned every derived path relative and scattered "Tsundoku/" folders into the working
    /// directory — fall back to $HOME explicitly and to the app dir only as a last resort.
    /// </summary>
    public static string GetSystemDataRoot()
    {
        var baseDir = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        if (string.IsNullOrWhiteSpace(baseDir) || !Path.IsPathRooted(baseDir))
        {
            var home = Environment.GetEnvironmentVariable("HOME");
            baseDir = string.IsNullOrWhiteSpace(home) || !Path.IsPathRooted(home)
                ? GetAppDirectory()
                : Path.Combine(home, ".local", "share");
        }

        return Path.Combine(baseDir, "Tsundoku");
    }

    public static string GetStorageConfigPath(bool? isDevSandbox = null)
    {
        if (isDevSandbox ?? AppPaths.IsDevSandbox)
        {
            return Path.Combine(GetDevSandboxRoot(), "storage.json");
        }

        var appDir = GetAppDirectory();
        var localConfig = Path.Combine(appDir, "storage.json");
        if (File.Exists(localConfig)) return localConfig;

        var currentConfig = Path.Combine(Directory.GetCurrentDirectory(), "storage.json");
        if (File.Exists(currentConfig)) return currentConfig;

        var systemConfig = Path.Combine(GetSystemDataRoot(), "storage.json");
        if (File.Exists(systemConfig)) return systemConfig;

        return localConfig;
    }

    public static string GetWritableStorageConfigPath(string mode, bool? isDevSandbox = null)
    {
        if (isDevSandbox ?? AppPaths.IsDevSandbox)
        {
            return Path.Combine(GetDevSandboxRoot(), "storage.json");
        }

        var appDir = GetAppDirectory();
        var appDirConfig = Path.Combine(appDir, "storage.json");

        if (string.Equals(mode, "portable", StringComparison.OrdinalIgnoreCase))
        {
            return appDirConfig;
        }

        try
        {
            var testFile = Path.Combine(appDir, ".test_write_" + Guid.NewGuid().ToString("N"));
            File.WriteAllText(testFile, "test");
            File.Delete(testFile);
            return appDirConfig;
        }
        catch
        {
            var systemDir = GetSystemDataRoot();
            Directory.CreateDirectory(systemDir);
            return Path.Combine(systemDir, "storage.json");
        }
    }

    public static AppPaths Create(CommandLineOptions options, bool isDevelopment, bool? isDevSandbox = null)
    {
        var effectiveDevSandbox = isDevSandbox ?? (options.IsDevMode || AppPaths.IsDevSandbox);
        string dataDirectory;
        var appDir = GetAppDirectory();
        var hasExplicitDir = false;
        var mode = "default";
        string? customPath = null;

        if (effectiveDevSandbox)
        {
            if (options.DataDirectory is { Length: > 0 } configuredDevDirectory)
            {
                var fullConfigured = Path.GetFullPath(configuredDevDirectory);
                if (IsAllowedDevSandboxPath(fullConfigured))
                {
                    dataDirectory = fullConfigured;
                    hasExplicitDir = true;
                }
                else
                {
                    dataDirectory = GetDevSandboxRoot();
                }

                mode = "portable";
                return new AppPaths(dataDirectory, isDevelopment, hasExplicitDir, mode, customPath: null, isDevSandbox: true);
            }

            var devStorageConfigPath = GetStorageConfigPath(isDevSandbox: true);
            if (File.Exists(devStorageConfigPath))
            {
                StorageConfig? devConfig = null;
                try
                {
                    devConfig = JsonSerializer.Deserialize(
                        File.ReadAllText(devStorageConfigPath),
                        AppJsonSerializerContext.Default.StorageConfig);
                }
                catch
                {
                    // Fall back to default Dev Sandbox root when storage.json is unreadable.
                }

                if (devConfig is not null
                    && string.Equals(devConfig.Mode, "custom", StringComparison.OrdinalIgnoreCase)
                    && !string.IsNullOrWhiteSpace(devConfig.CustomPath))
                {
                    var fullCustom = Path.GetFullPath(devConfig.CustomPath);
                    if (IsAllowedDevSandboxPath(fullCustom))
                    {
                        return new AppPaths(
                            fullCustom,
                            isDevelopment,
                            hasExplicitDataDir: false,
                            mode: "custom",
                            customPath: fullCustom,
                            isDevSandbox: true);
                    }
                }
            }

            dataDirectory = GetDevSandboxRoot();
            mode = "portable";
            return new AppPaths(dataDirectory, isDevelopment, hasExplicitDir, mode, customPath: null, isDevSandbox: true);
        }

        var storageConfigPath = GetStorageConfigPath(isDevSandbox: false);

        if (options.DataDirectory is { Length: > 0 } configuredDirectory)
        {
            dataDirectory = Path.GetFullPath(configuredDirectory);
            hasExplicitDir = true;
            mode = "custom";
            customPath = dataDirectory;
        }
        else if (File.Exists(storageConfigPath) && !CommandLineOptions.IsRunningInContainer)
        {
            StorageConfig? config = null;
            try
            {
                config = JsonSerializer.Deserialize(File.ReadAllText(storageConfigPath), AppJsonSerializerContext.Default.StorageConfig);
            }
            catch
            {
                // Fallback if missing or malformed
            }

            mode = config?.Mode?.ToLowerInvariant() switch
            {
                "p" or "portable" => "portable",
                "c" or "custom" => "custom",
                _ => "default"
            };
            customPath = config?.CustomPath;
            if (mode == "portable") dataDirectory = GetPortableDataRoot();
            else if (mode == "custom" && !string.IsNullOrEmpty(customPath)) dataDirectory = Path.GetFullPath(customPath);
            else dataDirectory = GetSystemDataRoot();
        }
        else if (!isDevelopment && !CommandLineOptions.IsRunningInContainer && (File.Exists(Path.Combine(appDir, ".portable")) || File.Exists(Path.Combine(AppContext.BaseDirectory, ".portable"))))
        {
            mode = "portable";
            dataDirectory = GetPortableDataRoot();
        }
        else if (isDevelopment)
        {
            var currentDir = Directory.GetCurrentDirectory();
            if (File.Exists(Path.Combine(currentDir, "MediaTracker.Server.csproj")) && Directory.GetParent(currentDir) != null)
            {
                dataDirectory = Path.Combine(Directory.GetParent(currentDir)!.FullName, "data");
            }
            else
            {
                dataDirectory = Path.Combine(currentDir, "data");
            }
        }
        else if (CommandLineOptions.IsRunningInContainer)
        {
            dataDirectory = Path.Combine(Directory.GetCurrentDirectory(), "data");
        }
        else
        {
            // First run (no storage.json yet): the user has not chosen where data lives, so the
            // provisional database goes to the system dir — NOT next to the binary. Creating
            // ./data here would leave a stray folder beside the program the moment the user
            // picks a different mode in the setup modal. After the choice the restart relocates
            // everything; picking "default" needs no restart at all.
            dataDirectory = GetSystemDataRoot();
        }

        return new AppPaths(dataDirectory, isDevelopment, hasExplicitDir, mode, customPath, isDevSandbox: false);
    }

    public static IReadOnlyList<string> GetServerInstancePaths(bool? isDevSandbox = null)
    {
        if (isDevSandbox ?? AppPaths.IsDevSandbox)
        {
            return [Path.GetFullPath(Path.Combine(GetDevSandboxRoot(), "server-instance.json"))];
        }

        var candidates = new[]
        {
            Path.GetFullPath(Path.Combine(GetSystemDataRoot(), "server-instance.json")),
            Path.GetFullPath(Path.Combine(GetAppDirectory(), "data", "server-instance.json")),
        };
        return candidates.Distinct(StringComparer.OrdinalIgnoreCase).ToArray();
    }

    public static void WriteServerInstance(int port, int? pid = null, IEnumerable<string>? paths = null)
        => WriteServerInstance($"http://127.0.0.1:{port}", pid, paths);

    public static void WriteServerInstance(string url, int? pid = null, IEnumerable<string>? paths = null)
    {
        var info = new ServerInstanceInfo(url, pid ?? Environment.ProcessId);
        var json = JsonSerializer.Serialize(info, AppJsonSerializerContext.Default.ServerInstanceInfo);
        foreach (var path in paths ?? GetServerInstancePaths().Take(1))
        {
            try
            {
                var dir = Path.GetDirectoryName(path);
                if (!string.IsNullOrEmpty(dir))
                {
                    Directory.CreateDirectory(dir);
                }
                File.WriteAllText(path, json);
            }
            catch (Exception ex)
            {
                Serilog.Log.Warning(ex, "Failed to write discovery file {Path}", path);
            }
        }
    }

    public static void RemoveServerInstance(int? expectedPid = null, IEnumerable<string>? paths = null)
    {
        foreach (var path in paths ?? GetServerInstancePaths())
        {
            try
            {
                if (!File.Exists(path))
                {
                    continue;
                }

                if (expectedPid is { } pid)
                {
                    try
                    {
                        var info = JsonSerializer.Deserialize(
                            File.ReadAllText(path),
                            AppJsonSerializerContext.Default.ServerInstanceInfo);
                        if (info is not null && info.Pid != pid)
                        {
                            continue;
                        }
                    }
                    catch
                    {
                        // Malformed file: safe to clean up on shutdown.
                    }
                }

                File.Delete(path);
            }
            catch (Exception ex)
            {
                Serilog.Log.Debug(ex, "Failed to remove discovery file {Path}", path);
            }
        }
    }
}

public sealed class FileLockGuard : IDisposable
{
    private readonly object _sync = new();
    private FileStream? _storageLockStream;
    private FileStream? _dataLockStream;
    private bool _disposed;
    internal bool HasDataLock => _dataLockStream is not null;

    public FileLockGuard(AppPaths paths)
    {
        AcquireDataLock(paths.DataDirectory);
        var configPath = AppPaths.GetStorageConfigPath(paths.IsDevSandboxEnabled);
        if (File.Exists(configPath))
        {
            TryAcquireStorageLock(configPath);
        }
    }

    public FileLockGuard(string dataDirectory, string? storageConfigPath = null)
    {
        AcquireDataLock(dataDirectory);
        if (!string.IsNullOrEmpty(storageConfigPath) && File.Exists(storageConfigPath))
        {
            TryAcquireStorageLock(storageConfigPath);
        }
    }

    private void AcquireDataLock(string dataDirectory)
    {
        try
        {
            Directory.CreateDirectory(dataDirectory);
            var sentinelPath = Path.Combine(dataDirectory, ".data.lock");
            var stream = new FileStream(
                sentinelPath,
                FileMode.OpenOrCreate,
                FileAccess.ReadWrite,
                OperatingSystem.IsLinux() ? FileShare.ReadWrite : FileShare.Read);

            if (OperatingSystem.IsLinux() &&
                MediaTracker.Server.Infrastructure.Desktop.LinuxFlock.TryLockExclusive(stream) is not true)
            {
                stream.Dispose();
                return;
            }
            _dataLockStream = stream;
        }
        catch (Exception ex)
        {
            Serilog.Log.Warning(ex, "Failed to acquire lock guard on data directory: {DataDir}", dataDirectory);
        }
    }

    public void TryAcquireStorageLock(string storageConfigPath)
    {
        lock (_sync)
        {
            if (_disposed) return;
            if (!File.Exists(storageConfigPath)) return;

            try
            {
                _storageLockStream?.Dispose();
                _storageLockStream = new FileStream(
                    storageConfigPath,
                    FileMode.Open,
                    FileAccess.ReadWrite,
                    FileShare.Read);
            }
            catch (Exception ex)
            {
                Serilog.Log.Warning(ex, "Failed to acquire lock guard on storage config: {Path}", storageConfigPath);
            }
        }
    }

    public void ReleaseStorageLock()
    {
        lock (_sync)
        {
            _storageLockStream?.Dispose();
            _storageLockStream = null;
        }
    }

    public void Dispose()
    {
        lock (_sync)
        {
            if (_disposed) return;
            _disposed = true;

            try { _storageLockStream?.Dispose(); } catch { }
            _storageLockStream = null;

            try { _dataLockStream?.Dispose(); } catch { }
            _dataLockStream = null;
        }
    }
}
