using System.Diagnostics;
using System.Runtime.InteropServices;
using MediaTracker.Server.Common.Http;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Features.System.Updates;
using MediaTracker.Server.Infrastructure.Desktop;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Common.Endpoints;

/// <summary>
/// Desktop-shell control endpoints: the second-instance handshake, the log console and
/// the "Выход" action (tray and UI both route through them). Loopback callers are
/// already trusted by ApiKeyAuthMiddleware, so the tray needs no API key.
/// </summary>
public static class SystemEndpoints
{
    public static IEndpointRouteBuilder MapSystemEndpoints(
        this IEndpointRouteBuilder app, DesktopLinks links, AppPaths appPaths)
    {
        app.MapGet("/api/system/sources", (
                [FromServices] MediaTracker.Server.Features.System.GetSources.IGetSourcesHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(ct).ToOk())
            .WithTags("Система / System")
            .WithSummary("Проверка доступности сервера и источников")
            .ExcludeFromDescription();

        app.MapPost("/api/system/open-ui", () =>
            {
                BrowserLauncher.OpenUrl(links.UiUrl);
                return Results.NoContent();
            })
            .WithTags("Система / System")
            .WithSummary("Открыть окно приложения")
            .ExcludeFromDescription();

        app.MapPost("/api/system/open-logs", () =>
            {
                BrowserLauncher.OpenLogs(appPaths.LogsDirectory);
                return Results.NoContent();
            })
            .WithTags("Система / System")
            .WithSummary("Открыть консоль логов")
            .ExcludeFromDescription();

        app.MapPost("/api/system/shutdown", (
                [FromServices] IHostApplicationLifetime lifetime) =>
            {
                // Stop after the 204 response has been flushed so the caller sees success.
                _ = Task.Run(async () =>
                {
                    BrowserLauncher.CloseBrowser();
                    await Task.Delay(500);
                    lifetime.StopApplication();
                });
                return Results.NoContent();
            })
            .WithTags("Система / System")
            .WithSummary("Корректно завершить работу Tsundoku");

        app.MapGet("/api/system/rate-limits", ([FromServices] RateLimitTracker rateLimitTracker) =>
            Results.Ok(rateLimitTracker.GetAll()))
            .WithTags("Система / System")
            .WithSummary("Получить список активных лимитов внешних API");

        app.MapPost("/api/system/trim-memory", ([FromServices] IMemoryCache cache, [FromServices] AppPaths appPaths) =>
        {
            var before = MemoryOptimizer.TakeSnapshot();
            MemoryOptimizer.TrimMemory(cache, $"Data Source={appPaths.DatabaseFilePath}");
            var after = MemoryOptimizer.TakeSnapshot();
            return Results.Ok<MemoryOptimizer.TrimMemoryResponse>(new(
                before,
                after,
                Math.Round((before.WorkingSetMb - after.WorkingSetMb) * 10) / 10,
                Math.Round((before.GcHeapMb - after.GcHeapMb) * 10) / 10));
        })
        .WithTags("Система / System")
        .WithSummary("Сжать память: сбросить кэши, собрать мусор и вернуть страницы ОС");

        app.MapPost("/api/system/reveal-in-explorer", ([FromBody] RevealInExplorerRequest? request, [FromServices] AppPaths appPaths) =>
        {
            var rawPath = request?.Path?.Trim();
            if (string.IsNullOrWhiteSpace(rawPath))
            {
                return Results.BadRequest(new ApiErrorMessage("Path is required"));
            }

            // Relative paths resolve against the data directory, so the UI can name
            // "media/{id}/covers/..." without knowing where the server stores its files.
            var fullPath = StoragePathGuard.ResolveExisting(appPaths.DataDirectory, rawPath);
            if (fullPath is null)
            {
                return Results.NotFound(new ApiErrorMessage("Application data path not found."));
            }

            if (RevealInFileManager(fullPath))
            {
                return Results.NoContent();
            }

            return Results.StatusCode(StatusCodes.Status500InternalServerError);
        })
        .WithTags("Система / System")
        .WithSummary("Показать файл или папку в системном проводнике");

        app.MapPost("/api/system/open-data-dir", ([FromServices] AppPaths appPaths) =>
        {
            if (OpenInFileManager(appPaths.DataDirectory))
            {
                return Results.NoContent();
            }

            return Results.StatusCode(StatusCodes.Status500InternalServerError);
        })
        .WithTags("Система / System")
        .WithSummary("Открыть папку данных приложения в системном проводнике");

        app.MapGet("/api/system/updates/progress", ([FromServices] UpdateProgressTracker progressTracker) =>
            Results.Ok(progressTracker.GetSnapshot()))
            .WithTags("Система / System")
            .Produces<UpdateInstallProgressDto>()
            .DescribeTokenAccess("A token must have read permission.")
            .WithSummary("Получить текущий прогресс скачивания и установки обновления");

        app.MapPost("/api/system/updates/apply", async (
            [FromServices] IUpdateService updateService,
            CancellationToken ct) =>
        {
            await updateService.StartUpdateAsync(ct);
            return Results.Accepted();
        })
        .WithTags("Система / System")
        .Produces(StatusCodes.Status202Accepted)
        .DescribeTokenAccess("Outside a local desktop connection, an unrestricted administrator token is required. Any supplied token must be an unrestricted administrator token.")
        .WithSummary("Запустить скачивание и установку обновления в фоне");

        return app;
    }

    public record RevealInExplorerRequest(string? Path);

    /// <summary>
    /// Selects <paramref name="path"/> in the platform file manager. For a directory most managers
    /// just open it; the "select" behavior only makes sense for files.
    /// </summary>
    private static bool RevealInFileManager(string path)
    {
        if (Directory.Exists(path))
        {
            return OpenInFileManager(path);
        }

        if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
        {
            return TryStart(() => Process.Start(
                new ProcessStartInfo("explorer.exe", $"/select,\"{path}\"") { UseShellExecute = true }));
        }

        if (RuntimeInformation.IsOSPlatform(OSPlatform.OSX))
        {
            return TryStart(() => Process.Start("open", $"-R \"{path}\""));
        }

        // Linux: file managers have no universal "select" verb, so the parent folder opens instead.
        return OpenInFileManager(Path.GetDirectoryName(path) ?? "/");
    }

    /// <summary>Opens <paramref name="path"/> (a directory) in the platform file manager.</summary>
    private static bool OpenInFileManager(string path)
    {
        if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
        {
            return TryStart(() => Process.Start(
                new ProcessStartInfo("explorer.exe", $"\"{path}\"") { UseShellExecute = true }));
        }

        if (RuntimeInformation.IsOSPlatform(OSPlatform.OSX))
        {
            return TryStart(() => Process.Start("open", $"\"{path}\""));
        }

        return TryStart(() => Process.Start(
            new ProcessStartInfo("xdg-open", path) { UseShellExecute = true }));
    }

    private static bool TryStart(Func<Process?> start)
    {
        try
        {
            return start() is not null;
        }
        catch (Exception ex)
        {
            // Headless servers have no file manager to launch; the caller answers 500 and the UI
            // surfaces a toast rather than dying silently.
            Console.Error.WriteLine($"[System] Failed to open file manager: {ex.Message}");
            return false;
        }
    }
}
