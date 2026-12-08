using MediaTracker.Server.Common.Cli;
using MediaTracker.Server.Infrastructure.Storage;

namespace MediaTracker.Server.Infrastructure.Desktop;

/// <summary>Links the tray menu and the launcher need; resolved once at startup.</summary>
public sealed class DesktopLinks(string uiUrl)
{
    public string UiUrl { get; set; } = uiUrl;
}

/// <summary>
/// Cross-platform system tray (Linux: GTK + AppIndicator via P/Invoke, Windows:
/// Shell_NotifyIconW on a hidden message window). When the desktop integration is
/// unavailable — headless flags, containers, servers without GTK — the service
/// degrades to a no-op and the web server keeps running.
/// </summary>
public interface ITrayService
{
    bool IsAvailable { get; }
}

public sealed class TrayBackgroundService(
    IHostApplicationLifetime lifetime,
    DesktopLinks links,
    CommandLineOptions options,
    AppPaths appPaths) : BackgroundService, ITrayService
{
    public bool IsAvailable { get; private set; }

    protected override Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (options.IsHeadless || CommandLineOptions.IsRunningInContainer)
        {
            Serilog.Log.Information("Headless mode: tray icon disabled");
            return Task.CompletedTask;
        }

        void OpenUi() => BrowserLauncher.OpenUrl(links.UiUrl);
        void OpenLogs()
        {
            try
            {
                BrowserLauncher.OpenLogs(appPaths.LogsDirectory);
            }
            catch (Exception error)
            {
                Serilog.Log.Warning(error, "Failed to open the server log");
            }
        }
        void Exit()
        {
            Serilog.Log.Information("Tray: exit requested");
            // Close the app window first (kills the spawned Chromium tree), then remove the
            // Windows tray icon instead of leaving it until the next hover.
            if (OperatingSystem.IsWindows())
            {
                WindowsTray.Shutdown();
            }
            BrowserLauncher.CloseBrowser();
            AppPaths.RemoveServerInstance(Environment.ProcessId, [appPaths.ServerInstanceFilePath]);
            lifetime.StopApplication(); // releases the ports and disposes the data lock
            // Graceful shutdown can stall on in-flight requests (SSE, background jobs):
            // force process exit shortly after, so "Выход" is always instant.
            _ = Task.Run(async () =>
            {
                try
                {
                    await Task.Delay(150);
                }
                finally
                {
                    Environment.Exit(0);
                }
            });
        }

        try
        {
            if (OperatingSystem.IsLinux())
            {
                IsAvailable = LinuxTray.TryStart(OpenUi, OpenLogs, Exit);
            }
            else if (OperatingSystem.IsWindows())
            {
                IsAvailable = WindowsTray.TryStart(OpenUi, OpenLogs, Exit);
            }
        }
        catch (Exception error)
        {
            Serilog.Log.Warning(error, "Tray initialization failed; continuing without a tray icon");
        }

        if (!IsAvailable)
        {
            Serilog.Log.Information("Tray icon unavailable on this system; continuing headless");
        }

        return Task.CompletedTask;
    }

    public override Task StopAsync(CancellationToken cancellationToken)
    {
        if (OperatingSystem.IsWindows())
        {
            WindowsTray.Shutdown();
        }

        return base.StopAsync(cancellationToken);
    }
}
