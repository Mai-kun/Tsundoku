using System.Diagnostics;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Infrastructure.Desktop;

/// <summary>
/// Launches the native Flutter desktop UI binary (<c>tsundoku_flutter</c>) and tracks its process
/// so shutdown and tray actions stay synchronized. When the UI binary is missing, the server
/// stays running in headless mode.
/// </summary>
public static class BrowserLauncher
{
    public const string LaunchModeKey = "App_LaunchMode";
    public const string CloseActionKey = "App_CloseAction";
    public const string DefaultLaunchMode = "app_window";
    public const string DefaultCloseAction = "minimize_to_tray";

    /// <summary>The native UI process opened by the last successful launch, if any.</summary>
    private static Process? ActiveBrowserProcess;
    private static readonly object BrowserProcessLock = new();

    private static IHostApplicationLifetime? _hostLifetime;
    private static IServiceProvider? _services;

    /// <summary>Kept for backwards compatibility with /api/settings/app.</summary>
    public static string LaunchMode { get; private set; } = DefaultLaunchMode;

    /// <summary><c>minimize_to_tray</c> or <c>exit_all</c>, applied when the UI window exits.</summary>
    public static string CloseAction { get; private set; } = DefaultCloseAction;

    /// <summary>Wires the host shutdown path and loads the persisted close behavior.</summary>
    public static async Task InitializeAsync(IServiceProvider services, IHostApplicationLifetime lifetime)
    {
        _services = services;
        _hostLifetime = lifetime;

        using var scope = services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        ApplySettings(
            await AppSettingStore.ReadAsync(db, LaunchModeKey) ?? DefaultLaunchMode,
            await AppSettingStore.ReadAsync(db, CloseActionKey) ?? DefaultCloseAction);
    }

    /// <summary>
    /// PID живого окна UI для передачи новому процессу при перезапуске: после execv
    /// child-процессы выживают, но managed-состояние BrowserLauncher теряется.
    /// </summary>
    public static int GetWindowPidForHandoff()
    {
        try
        {
            lock (BrowserProcessLock)
            {
                return ActiveBrowserProcess is { HasExited: false } process ? process.Id : 0;
            }
        }
        catch
        {
            return 0;
        }
    }

    /// <summary>
    /// Усыновляет окно UI, пережившее перезапуск.
    /// </summary>
    public static void AdoptSurvivingWindow(int? pid)
    {
        if (pid is null or <= 0)
        {
            return;
        }

        var windowPid = pid.Value;
        try
        {
            var process = Process.GetProcessById(windowPid);
            if (process.HasExited)
            {
                return;
            }

            lock (BrowserProcessLock)
            {
                TrackWindow(process);
            }
            Serilog.Log.Information(
                "[Desktop] Adopted the UI window (pid {Pid}) surviving from the previous instance.",
                windowPid);
        }
        catch (Exception error)
        {
            Serilog.Log.Debug(error, "Could not adopt the surviving UI window (pid {Pid})", windowPid);
        }
    }

    public static void ApplySettings(string launchMode, string closeAction)
    {
        LaunchMode = launchMode;
        CloseAction = closeAction;
    }

    /// <summary>
    /// Searches for the native Flutter UI binary adjacent to the server or in known layout locations.
    /// Returns the full path to the executable if found, otherwise null.
    /// </summary>
    public static string? FindFlutterUiBinary(string? baseDir = null, string? contentRoot = null)
    {
        var binaryName = OperatingSystem.IsWindows() ? "tsundoku_flutter.exe" : "tsundoku_flutter";
        baseDir ??= AppContext.BaseDirectory;
        contentRoot ??= Environment.GetEnvironmentVariable("DOTNET_CONTENTROOT")
                     ?? Environment.GetEnvironmentVariable("ASPNETCORE_CONTENTROOT");

        var candidates = new List<string>();

        // 1. In ui/ subfolder next to server binary (Portable: dist/Tsundoku-Portable/ui/tsundoku_flutter)
        if (!string.IsNullOrEmpty(baseDir))
        {
            candidates.Add(Path.Combine(baseDir, "ui", binaryName));
            // 2. Parent directory if binary is in bin/ (AppImage: $HERE/bin/Tsundoku -> $HERE/ui/tsundoku_flutter)
            candidates.Add(Path.Combine(baseDir, "..", "ui", binaryName));
        }

        // 3. DOTNET_CONTENTROOT / ASPNETCORE_CONTENTROOT ($HERE/ui/tsundoku_flutter)
        if (!string.IsNullOrEmpty(contentRoot))
        {
            candidates.Add(Path.Combine(contentRoot, "ui", binaryName));
        }

        // 4. Linux system install locations
        if (OperatingSystem.IsLinux())
        {
            candidates.Add(Path.Combine("/opt/tsundoku/ui", binaryName));
            candidates.Add(Path.Combine("/usr/lib/tsundoku/ui", binaryName));
        }

        // 5. Development mode (dotnet run / IDE): look in tsundoku-flutter build folders
        var isDebugOutput = !string.IsNullOrEmpty(baseDir) &&
            baseDir.Contains(Path.Combine("bin", "Debug"), StringComparison.OrdinalIgnoreCase);
        var isDev = !string.IsNullOrEmpty(baseDir) && (
            isDebugOutput ||
            baseDir.Contains(Path.Combine("bin", "Release"), StringComparison.OrdinalIgnoreCase) ||
            string.Equals(Environment.GetEnvironmentVariable("DOTNET_ENVIRONMENT"), "Development", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(Environment.GetEnvironmentVariable("ASPNETCORE_ENVIRONMENT"), "Development", StringComparison.OrdinalIgnoreCase));

        if (isDev)
        {
            var devRoots = new List<string>();
            if (!string.IsNullOrEmpty(baseDir))
            {
                // Non-RID output: MediaTracker.Server/bin/{Config}/net10.0/
                devRoots.Add(Path.Combine(baseDir, "..", "..", "..", "..", "tsundoku-flutter"));
                // RID-qualified output (e.g. Windows win-x64): MediaTracker.Server/bin/{Config}/net10.0/win-x64/
                devRoots.Add(Path.Combine(baseDir, "..", "..", "..", "..", "..", "tsundoku-flutter"));
            }
            devRoots.Add(Path.Combine(Directory.GetCurrentDirectory(), "tsundoku-flutter"));
            devRoots.Add(Path.Combine(Directory.GetCurrentDirectory(), "..", "tsundoku-flutter"));

            foreach (var devRoot in devRoots)
            {
                if (OperatingSystem.IsWindows())
                {
                    var runner = Path.Combine(devRoot, "build", "windows", "x64", "runner");
                    candidates.Add(Path.Combine(runner, isDebugOutput ? "Debug" : "Release", binaryName));
                    candidates.Add(Path.Combine(runner, isDebugOutput ? "Release" : "Debug", binaryName));
                }
                else
                {
                    candidates.Add(Path.Combine(devRoot, "build", "linux", "x64", "release", "bundle", binaryName));
                    candidates.Add(Path.Combine(devRoot, "build", "linux", "x64", "debug", "bundle", binaryName));
                }
            }
        }

        foreach (var candidate in candidates)
        {
            try
            {
                var fullPath = Path.GetFullPath(candidate);
                if (File.Exists(fullPath))
                {
                    return fullPath;
                }
            }
            catch
            {
                // Ignore invalid paths
            }
        }

        return null;
    }

    private static bool TryLaunchFlutterUi(string flutterBinary, string url)
    {
        var startInfo = new ProcessStartInfo
        {
            FileName = flutterBinary,
            UseShellExecute = false,
            CreateNoWindow = false,
            WorkingDirectory = Path.GetDirectoryName(flutterBinary) ?? string.Empty,
        };
        startInfo.ArgumentList.Add("--url");
        startInfo.ArgumentList.Add(url);
        if (OperatingSystem.IsLinux())
        {
            startInfo.Environment["TSUNDOKU_MANAGED_WINDOW"] = "1";
        }

        try
        {
            var child = Process.Start(startInfo);
            if (child is null)
            {
                return false;
            }

            TrackWindow(child);

            Serilog.Log.Information("[Desktop] Opened native Flutter UI: {Binary} --url {Url} (PID {Pid})", flutterBinary, url, child.Id);
            return true;
        }
        catch (Exception error)
        {
            Serilog.Log.Warning(error, "[Desktop] Failed to launch native Flutter UI from {Binary}", flutterBinary);
            return false;
        }
    }

    private static void TrackWindow(Process process)
    {
        ActiveBrowserProcess = process;
        var started = Stopwatch.GetTimestamp();
        process.Exited += (_, _) => OnBrowserWindowClosed(process, started);
        process.EnableRaisingEvents = true;
    }

    /// <summary>Spawns the native UI window on a worker thread and returns at once.</summary>
    public static Task LaunchAsync(string url) => Task.Run(() => OpenUrl(url));

    internal enum LaunchTarget
    {
        NativeFlutterUi,
        HeadlessMissingUi,
        SystemBrowserLogs,
    }

    internal static LaunchTarget ResolveLaunchTarget(
        string url,
        Func<string?>? findFlutterUiBinary = null)
    {
        if (url.EndsWith("/api/logs/latest", StringComparison.OrdinalIgnoreCase)
            || url.EndsWith("/logs.html", StringComparison.OrdinalIgnoreCase))
        {
            return LaunchTarget.SystemBrowserLogs;
        }

        var flutterBinary = (findFlutterUiBinary ?? (() => FindFlutterUiBinary()))();
        return flutterBinary is not null
            ? LaunchTarget.NativeFlutterUi
            : LaunchTarget.HeadlessMissingUi;
    }

    public static void OpenUrl(string url)
    {
        try
        {
            var target = ResolveLaunchTarget(url);

            if (target == LaunchTarget.NativeFlutterUi)
            {
                lock (BrowserProcessLock)
                {
                    if (ActiveBrowserProcess is { HasExited: false } active)
                    {
                        if (OperatingSystem.IsWindows())
                        {
                            WindowsTray.FocusWindow(active.MainWindowHandle);
                        }
                        else if (OperatingSystem.IsLinux()
                            && Environment.GetEnvironmentVariable("XDG_RUNTIME_DIR") is { Length: > 0 } runtime)
                        {
                            var directory = Directory.CreateDirectory(Path.Combine(runtime, "tsundoku"));
                            using var request = File.Open(Path.Combine(directory.FullName, $"activate-{active.Id}"),
                                FileMode.OpenOrCreate, FileAccess.Write);
                        }
                        return;
                    }
                    var flutterBinary = FindFlutterUiBinary();
                    if (flutterBinary != null && TryLaunchFlutterUi(flutterBinary, url))
                    {
                        return;
                    }
                }

                Serilog.Log.Warning(
                    "[Desktop] Failed to launch native Flutter UI. Tsundoku continues running at {Url}",
                    url);
                return;
            }

            if (target == LaunchTarget.HeadlessMissingUi)
            {
                Serilog.Log.Information(
                    "[Desktop] Native Flutter UI binary not found (ui/ folder missing). Tsundoku continues running in headless mode at {Url}",
                    url);
                return;
            }

            // Logs endpoint: open in system default viewer/browser.
            OpenInSystemViewer(url);
        }
        catch (Exception error)
        {
            Serilog.Log.Warning(error, "Failed to open {Url}", url);
        }
    }

    internal static void OpenInSystemViewer(string target)
    {
        Process.Start(new ProcessStartInfo(target) { UseShellExecute = true })?.Dispose();
    }

    public static void OpenLogs(string logsDirectory)
    {
        var latest = new DirectoryInfo(logsDirectory).EnumerateFiles("session_*.log")
            .MaxBy(file => file.LastWriteTimeUtc);
        if (latest is null)
        {
            OpenInSystemViewer(logsDirectory);
            return;
        }

        if (OperatingSystem.IsWindows())
        {
            var terminal = new ProcessStartInfo("powershell.exe");
            terminal.Environment["TSUNDOKU_LOG_PATH"] = latest.FullName;
            terminal.ArgumentList.Add("-NoProfile");
            terminal.ArgumentList.Add("-NoExit");
            terminal.ArgumentList.Add("-Command");
            terminal.ArgumentList.Add("Get-Content -LiteralPath $env:TSUNDOKU_LOG_PATH -Tail 250 -Wait");
            Process.Start(terminal)?.Dispose();
            return;
        }

        if (OperatingSystem.IsLinux())
        {
            foreach (var (terminal, separator) in new[]
            {
                ("xdg-terminal-exec", "--"),
                ("x-terminal-emulator", "-e"),
                ("gnome-terminal", "--"),
                ("konsole", "-e"),
            })
            {
                try
                {
                    var start = new ProcessStartInfo(terminal);
                    foreach (var option in new[] { separator, "tail", "-n", "250", "-f", "--", latest.FullName })
                    {
                        start.ArgumentList.Add(option);
                    }
                    Process.Start(start)?.Dispose();
                    return;
                }
                catch (System.ComponentModel.Win32Exception)
                {
                    // This terminal is unavailable.
                }
            }
        }

        OpenInSystemViewer(latest.FullName);
    }

    /// <summary>User closed the UI window: honor the persisted close action.</summary>
    private static async void OnBrowserWindowClosed(Process process, long started)
    {
        try
        {
            lock (BrowserProcessLock)
            {
                if (ActiveBrowserProcess != process)
                {
                    return;
                }
                ActiveBrowserProcess = null;
                process.Dispose();
            }

            if (Stopwatch.GetElapsedTime(started) < TimeSpan.FromSeconds(3))
            {
                return;
            }

            var closeAction = CloseAction;
            IMemoryCache? cache = null;
            if (_services?.GetService(typeof(IServiceScopeFactory)) is IServiceScopeFactory scopeFactory)
            {
                using var scope = scopeFactory.CreateScope();
                var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
                closeAction = await AppSettingStore.ReadAsync(db, CloseActionKey) ?? closeAction;
                cache = scope.ServiceProvider.GetService<IMemoryCache>();
            }

            if (string.Equals(closeAction, "exit_all", StringComparison.OrdinalIgnoreCase))
            {
                lock (BrowserProcessLock)
                {
                    if (ActiveBrowserProcess is null)
                    {
                        _hostLifetime?.StopApplication();
                    }
                }
            }
            else
            {
                Serilog.Log.Information("[Desktop] App window closed. Tsundoku continues running in tray.");

                var before = MemoryOptimizer.TakeSnapshot();
                MemoryOptimizer.TrimMemory(cache);
                var after = MemoryOptimizer.TakeSnapshot();
                Serilog.Log.Information(
                    "[Memory] Trimmed after window close. Working set {BeforeMb} MB -> {AfterMb} MB.",
                    before.WorkingSetMb,
                    after.WorkingSetMb);
            }
        }
        catch (Exception error)
        {
            Serilog.Log.Warning(error, "Failed to handle the UI window exit");
        }
    }

    /// <summary>Closes the UI window opened by this server, if it is still running.</summary>
    public static void CloseBrowser()
    {
        Process? process;
        lock (BrowserProcessLock)
        {
            process = ActiveBrowserProcess;
            ActiveBrowserProcess = null;
        }
        if (process is null)
        {
            return;
        }

        try
        {
            if (!process.HasExited)
            {
                if (!process.CloseMainWindow())
                {
                    process.Kill(entireProcessTree: true);
                }
                else if (!process.WaitForExit(milliseconds: 1500))
                {
                    process.Kill(entireProcessTree: true);
                }

                if (!process.HasExited)
                {
                    process.Kill(entireProcessTree: true);
                }
                process.WaitForExit(milliseconds: 3000);
            }
        }
        catch (Exception error)
        {
            Serilog.Log.Warning(error, "Failed to close the UI window");
        }
        finally
        {
            process.Dispose();
        }
    }
}
