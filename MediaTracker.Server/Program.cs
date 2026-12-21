using System.Net;
using Microsoft.AspNetCore.RateLimiting;
using System.Runtime.InteropServices;
using System.Text.Json.Serialization;
using MediaTracker.Server.Common.Cli;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Common.Endpoints;
using MediaTracker.Server.Common.Extensions;
using MediaTracker.Server.Common.Middleware;
using MediaTracker.Server.Common.Utilities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Features.Media.Calendar;
using MediaTracker.Server.Features.System.Updates;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.Desktop;
using MediaTracker.Server.Infrastructure.Logging;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;
using MediaTracker.Server.Infrastructure.Storage;
using MediaTracker.Server.SelfChecks;
using Dapper;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using Microsoft.AspNetCore.ResponseCompression;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.Data.Sqlite;

using Microsoft.Extensions.FileProviders;
using Serilog;
using Serilog.Events;
using OpenApiUi;
using Microsoft.OpenApi;

// glibc allocator caps must land before the first thread spins up: mallopt is the only path that
// actually works from inside the process (MALLOC_* env vars are read by libc at its own startup,
// so setting them here is a no-op — the AppRun/AppImage wrapper exports them for the same reason).
MemoryOptimizer.ConfigureGlibcAllocators();

try
{
    if (await PackageUpdateTransaction.RunInternalCommandAsync(args) is { } updateExit)
        return updateExit;
}
catch (Exception error)
{
    ConsoleOutput.Attach();
    Console.Error.WriteLine($"Package update: {error.Message}");
    return 2;
}

var options = CommandLineOptions.Parse(args);

if (options.ShowHelp)
{
    ConsoleOutput.Attach();
    Console.WriteLine(CommandLineOptions.HelpText);
    return 0;
}

if (options.Error is { } cliError)
{
    ConsoleOutput.Attach();
    Console.Error.WriteLine($"Tsundoku: {cliError}");
    Console.Error.WriteLine("Run Tsundoku.exe --help to see the available options.");
    return 2;
}

// Self-check runs before any host/DB setup so it stays a pure, fast logic check.
if (options.RunSelfCheck)
{
    ConsoleOutput.Attach();
    return await RefactorSelfCheck.Run() == 0 ? 0 : 1;
}

if (options.NoUi || options.IsHeadless)
{
    ConsoleOutput.Attach();
}

// Экспорт OpenAPI-схемы (--export-openapi): изолированный CLI-режим. Данные перенаправляются
// во временную папку ещё до любых локов и создания каталогов, чтобы генерация схемы не
// создавала и не открывала файлы реального профиля пользователя.
var exportMode = options.ExportOpenApiPath is not null;
if (exportMode)
{
    ConsoleOutput.Attach();
    options.UseDataDirectory(Path.Combine(Path.GetTempPath(), "tsundoku-openapi-export"));
}

PackageTrial? packageStartup = null;
try
{
    if (!exportMode && (OperatingSystem.IsWindows() || OperatingSystem.IsLinux()))
    {
        if (OperatingSystem.IsLinux() && Environment.GetEnvironmentVariable("APPIMAGE") is { Length: > 0 } appImage)
        {
            var transaction = PackageUpdateTransaction.ForAppImage(appImage);
            packageStartup = transaction.EnterStartup(out var restored);
            if (restored)
            {
                // This process still has files from the uncommitted AppImage mapped or extracted.
                transaction.RestartRecoveredAppImage(args);
                return 0;
            }
        }
        else
        {
            var transaction = new PackageUpdateTransaction(AppPaths.GetAppDirectory());
            if (OperatingSystem.IsWindows() && transaction.TryStartWindowsStartupRecovery(args)) return 0;
            packageStartup = transaction.EnterStartup(out _);
        }
    }
}
catch (Exception error) when (error is IOException or InvalidDataException or UnauthorizedAccessException or System.Text.Json.JsonException)
{
    ConsoleOutput.Attach();
    Console.Error.WriteLine($"Package update recovery: {error.Message}");
    return 2;
}
using var packageTrial = packageStartup;

if (!exportMode)
{
    SingleInstanceService.EnsureSingleInstance(options);
}

var isContainer = CommandLineOptions.IsRunningInContainer;
var listenUrl = exportMode
    ? "http://127.0.0.1:0"
    : options.GetListenUrls(isContainer, Environment.GetEnvironmentVariable("ASPNETCORE_URLS"));
var localServerUrl = CommandLineOptions.GetClientUrl(listenUrl);

var builder = WebApplication.CreateSlimBuilder(args);
// Forwarding is configured below with an explicit proxy allowlist.
builder.Configuration["ForwardedHeaders_Enabled"] = "false";
var isDevelopment = builder.Environment.IsDevelopment() || options.IsDevMode;
if (options.IsDevMode)
{
    builder.Environment.EnvironmentName = Environments.Development;
}

using var appPaths = CreateAppPaths(options, isDevelopment);

if (options.ImportOfflineDb)
{
    ConsoleOutput.Attach();
    var dumpPath = options.OfflineDbDumpPath;
    if (string.IsNullOrEmpty(dumpPath))
    {
        var jsonl = Path.Combine(appPaths.OfflineDirectory, "anime-offline-database.jsonl");
        var json = Path.Combine(appPaths.OfflineDirectory, "anime-offline-database.json");
        var appJsonl = Path.Combine(AppPaths.GetAppDirectory(), "data", "offline", "anime-offline-database.jsonl");
        var appJson = Path.Combine(AppPaths.GetAppDirectory(), "data", "offline", "anime-offline-database.json");

        if (File.Exists(jsonl)) dumpPath = jsonl;
        else if (File.Exists(json)) dumpPath = json;
        else if (File.Exists(appJsonl)) dumpPath = appJsonl;
        else if (File.Exists(appJson)) dumpPath = appJson;
        else dumpPath = jsonl;
    }

    if (!File.Exists(dumpPath))
    {
        Console.Error.WriteLine($"Tsundoku: Offline anime dump file not found at '{dumpPath}'.");
        Console.Error.WriteLine("Please place 'anime-offline-database.jsonl' in data/offline/ or specify --offline-dump <path>.");
        return 1;
    }

    Console.WriteLine($"Tsundoku: Importing offline anime database from '{dumpPath}'...");
    var importer = new MediaTracker.Server.Infrastructure.ExternalApis.Offline.AnimeOfflineDatabaseImporter();
    var count = await importer.ImportDumpAsync(dumpPath, appPaths.OfflineDatabasePath);
    Console.WriteLine($"Tsundoku: Successfully imported {count:N0} anime titles into '{appPaths.OfflineDatabasePath}'.");
    return 0;
}

using var fileLockGuard = new FileLockGuard(appPaths);
appPaths.LockGuard = fileLockGuard;
if (!exportMode) UpdateTransferWorkspace.CleanInterruptedTransfer(appPaths.DataDirectory);

// Links for the tray menu, the launcher and /api/system/* endpoints.
var links = new DesktopLinks(localServerUrl);

// Desktop shell: tray icon + automatic browser window, unless running as a service.
var enableDesktopShell = !options.IsHeadless && !isContainer && !exportMode;
if (enableDesktopShell)
{
    builder.Services.AddSingleton(options);
    builder.Services.AddSingleton(links);
    builder.Services.AddHostedService<TrayBackgroundService>();
}

// Idle sleep: request heartbeats + a periodic trim once the shell goes quiet.
builder.Services.AddSingleton<IdleState>();
builder.Services.AddHostedService<IdleDetectionService>();

if (exportMode)
{
    // Изолированный CLI-режим: предупреждения только в консоль — без session-логов
    // во временной папке данных и без мусора в выводе сборки.
    Log.Logger = new LoggerConfiguration()
        .MinimumLevel.Warning()
        .WriteTo.Console(outputTemplate: "[{Timestamp:HH:mm:ss} {Level:u3}] {Message:lj}{NewLine}{Exception}")
        .CreateLogger();
}
else
{
    ConfigureLogging(appPaths.LogsDirectory);
}

// Last-resort crash logging: a TypeInitializationException or any other fatal escape used to kill
// the process silently (no window, no log line) and looked like "the backend just vanished".
// The handler cannot save the process, but the log keeps the stack trace for diagnosis.
AppDomain.CurrentDomain.UnhandledException += (_, eventArgs) =>
{
    if (eventArgs.ExceptionObject is Exception ex)
    {
        Log.Fatal(ex, "Unhandled exception. IsTerminating: {IsTerminating}", eventArgs.IsTerminating);
    }
    else
    {
        Log.Fatal("Unhandled non-exception failure. IsTerminating: {IsTerminating}", eventArgs.IsTerminating);
    }
    Log.CloseAndFlush();
};
TaskScheduler.UnobservedTaskException += (_, eventArgs) =>
{
    Log.Warning(eventArgs.Exception, "Unobserved task exception");

    // Mark observed so the task stays swallowed; default .NET behavior keeps the process alive either way.
    eventArgs.SetObserved();
};

Log.Information("Database path: {DatabasePath}", appPaths.DatabaseFilePath);

try
{
    builder.Services.ConfigureHttpClientDefaults(client => client
        .RemoveAllLoggers()
        .ConfigurePrimaryHttpMessageHandler(sp => new PublicHttpTransport(sp.GetRequiredService<IProxySettingsService>())));
    builder.Services.AddHttpClient("steam", client => client.Timeout = TimeSpan.FromSeconds(30))
        .ConfigurePrimaryHttpMessageHandler(sp => new PublicHttpTransport(sp.GetRequiredService<IProxySettingsService>(), "steam"))
        .AddHttpMessageHandler<ExternalHttpLoggingHandler>();

    builder.Host.UseSerilog();

    builder.WebHost.UseUrls(listenUrl);
    builder.WebHost.UseKestrelHttpsConfiguration();

    // Localhost-only UI: HTTP/1.1 is all the desktop shell speaks, so HTTP/2 and HTTP/3
    // negotiation only added handshake paths (and binary size) nobody could use.
    builder.WebHost.ConfigureKestrel(serverOptions =>
    {
        // Стриппинг заголовка Server из ответов: маркетинговая строка для сканеров, лишние
        // байты в каждом ответе десктопного приложения.
        serverOptions.AddServerHeader = false;
        serverOptions.ConfigureEndpointDefaults(listenOptions =>
        {
            listenOptions.Protocols = Microsoft.AspNetCore.Server.Kestrel.Core.HttpProtocols.Http1;
        });
    });

    // Storage-mode changes and tray exit must restart/quit in 1-2 seconds: long-lived SSE
    // connections and background workers should not hold the port during graceful shutdown.
    builder.Services.Configure<HostOptions>(o => o.ShutdownTimeout = TimeSpan.FromSeconds(1.5));

    builder.Services.AddHttpClient("GitHubUpdater", client =>
    {
        client.Timeout = TimeSpan.FromSeconds(6);
        client.DefaultRequestHeaders.UserAgent.ParseAdd("Tsundoku-Updater");
    })
    .ConfigurePrimaryHttpMessageHandler(sp => new PublicHttpTransport(sp.GetRequiredService<IProxySettingsService>()));
    builder.Services.AddHttpClient("GitHubDownloader", client =>
    {
        client.Timeout = TimeSpan.FromMinutes(10);
        client.DefaultRequestHeaders.UserAgent.ParseAdd("Tsundoku-Updater");
    })
    .ConfigurePrimaryHttpMessageHandler(sp => new PublicHttpTransport(sp.GetRequiredService<IProxySettingsService>(), responseLimit: null));

    builder.Services.AddSingleton(appPaths);
    builder.Services.AddSingleton(fileLockGuard);
    builder.Services.AddSingleton<UpdateProgressTracker>();
    builder.Services.AddScoped<UpdateService>();
    builder.Services.AddScoped<IUpdateService>(sp => sp.GetRequiredService<UpdateService>());

    var connectionString = isContainer
        ? builder.Configuration.GetConnectionString("DefaultConnection")
            ?? new SqliteConnectionStringBuilder { DataSource = appPaths.DatabaseFilePath }.ToString()
        : new SqliteConnectionStringBuilder { DataSource = appPaths.DatabaseFilePath }.ToString();
    var restore = new BackupRestoreTransaction(appPaths);
    var managedDatabase = BackupService.IsManagedPath(new SqliteConnectionStringBuilder(connectionString).DataSource,
        appPaths.DatabaseFilePath);
    if ((managedDatabase || restore.HasPending) && !fileLockGuard.HasDataLock)
    {
        Log.Error("Unable to lock the data directory. Close the other server before opening this library.");
        return packageTrial is { IsConfirmed: false } ? 2 : 1;
    }
    if (restore.HasPending && packageTrial is { IsConfirmed: false })
    {
        Log.Error("Finish the pending restore with the installed version before trying an update.");
        return 2;
    }
    if (restore.HasPending && !managedDatabase)
    {
        throw new IOException("A restore is pending for the data directory. Start with its managed SQLite database to continue.");
    }
    var installedBackup = !exportMode && await restore.InstallPendingAsync(
        new Serilog.Extensions.Logging.SerilogLoggerFactory(Log.Logger).CreateLogger("BackupRestore"));
    appPaths.EnsureMediaDirectories();

    var seedCandidates = new[]
    {
        Path.Combine(AppContext.BaseDirectory, "seed.db"),
        Path.Combine(AppContext.BaseDirectory, "tracker.seed.db"),
        Path.Combine(AppContext.BaseDirectory, "tracker.release.db"),
        "/usr/share/tsundoku/seed.db"
    };
    var seedPath = seedCandidates.FirstOrDefault(File.Exists);
    if (!File.Exists(appPaths.DatabaseFilePath) && seedPath != null)
    {
        Log.Information("Initializing database from seed: {SeedPath} -> {TargetPath}", seedPath, appPaths.DatabaseFilePath);
        File.Copy(seedPath, appPaths.DatabaseFilePath, overwrite: false);
    }

    builder.Services.AddTsundoku(connectionString);

    builder.Services.ConfigureHttpJsonOptions(options =>
    {
        options.SerializerOptions.ReferenceHandler = ReferenceHandler.IgnoreCycles;
        // Reflection-free metadata first; the reflection resolver stays as a fallback.
        options.SerializerOptions.TypeInfoResolverChain.Insert(0, AppJsonSerializerContext.Default);
    });

    // OpenAPI-схемы нужны только при разработке, диагностике API и CLI-экспорте (--export-openapi):
    // в релизном десктопном запуске дерево схем генератора съедало ~3-5 МБ RAM впустую, поэтому там
    // сервисы OpenAPI не регистрируются и триммер выкидывает генератор из NativeAOT-бинарника.
    if (isDevelopment || exportMode)
    {
        builder.Services.AddOpenApi(options =>
        {
            options.AddDocumentTransformer((document, context, cancellationToken) =>
            {
                document.Info ??= new OpenApiInfo();
                document.Info.Title = "Tsundoku API";
                document.Info.Version = AppVersion.Current;
                document.Info.Description = "Персональный автономный REST API для управления медиатекой (книги, манга, аниме, фильмы, сериалы, игры), интеграций с Home Assistant, ботами и скриптами автоматизации. Поддерживает Bearer/X-Api-Key авторизацию.";

                document.Components ??= new OpenApiComponents();
                document.Components.SecuritySchemes ??= new Dictionary<string, IOpenApiSecurityScheme>();

                var bearerScheme = new OpenApiSecurityScheme
                {
                    Type = SecuritySchemeType.Http,
                    Scheme = "bearer",
                    BearerFormat = "Token",
                    Description = "Enter your API token (tsk_live_...)"
                };

                var apiKeyScheme = new OpenApiSecurityScheme
                {
                    Type = SecuritySchemeType.ApiKey,
                    Name = "X-Api-Key",
                    In = ParameterLocation.Header,
                    Description = "Enter your API token in the X-Api-Key header"
                };

                document.Components.SecuritySchemes["Bearer"] = bearerScheme;
                document.Components.SecuritySchemes["ApiKey"] = apiKeyScheme;

                return Task.CompletedTask;
            });
        });
    }

    builder.Services.AddProblemDetails();
    builder.Services.AddExceptionHandler<GlobalExceptionHandler>();
    builder.Services.AddRateLimiter(limits =>
    {
        limits.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
        limits.AddConcurrencyLimiter("imports", options => options.PermitLimit = 2);
        limits.AddConcurrencyLimiter("statistics", options => options.PermitLimit = 2);
        limits.AddConcurrencyLimiter("backups", options => options.PermitLimit = 1);
    });

    var remoteHost = Environment.GetEnvironmentVariable("TSUNDOKU_REMOTE_HTTPS_HOST");
    var remoteIngress = string.IsNullOrWhiteSpace(remoteHost) ? null : new RemoteIngressPolicy(remoteHost);
    if (remoteIngress is not null) builder.Services.AddSingleton(remoteIngress);

    builder.Services.AddResponseCompression(options =>
    {
        // JSON lists dominate the payload on a phone over Wi-Fi; Brotli/Gzip cuts them roughly 5-8x.
        options.EnableForHttps = true;
        options.MimeTypes = ResponseCompressionDefaults.MimeTypes.Concat([
            "application/json",
            "application/problem+json",
            "image/svg+xml",
        ]);
    });

    var allowedOrigins = (Environment.GetEnvironmentVariable("TSUNDOKU_ALLOWED_ORIGINS") ?? "")
        .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
    if (allowedOrigins.Length > 0)
    {
        builder.Services.AddCors(cors => cors.AddDefaultPolicy(policy =>
            policy.WithOrigins(allowedOrigins).AllowAnyHeader().AllowAnyMethod()));
    }

    var trustedProxyAddresses = (Environment.GetEnvironmentVariable("TSUNDOKU_TRUSTED_PROXIES") ?? "")
        .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
        .Select(IPAddress.Parse)
        .ToArray();

    builder.Services.AddMemoryCache();

    if (exportMode)
    {
        // Изолированный режим не должен стартовать фоновые сервисы (JobWorkerService,
        // AutoRefreshWorker, IdleDetectionService, TrayBackgroundService): снимаем все
        // IHostedService-регистрации до Build() — ExecuteAsync воркеров не запустится.
        for (var i = builder.Services.Count - 1; i >= 0; i--)
        {
            if (builder.Services[i].ServiceType == typeof(IHostedService))
            {
                builder.Services.RemoveAt(i);
            }
        }
    }

    await using var app = builder.Build();

    if (exportMode)
    {
        // Схема собирается по живому конвейеру: DI-источник эндпоинтов наполняется только при
        // построении пайплайна, поэтому нужен StartAsync. Миграции (InitializeDatabaseAsync),
        // BrowserLauncher.InitializeAsync, статические файлы и UI-мидлвари остаются за пределами
        // ветки; hosted-сервисов нет, порт — эфемерный loopback, закрывается сразу после экспорта.
        MapAllEndpoints(app, links, appPaths);
        await app.StartAsync();
        try
        {
            return await OpenApiExporter.WriteAsync(app, options.ExportOpenApiPath!, appPaths.DataDirectory);
        }
        finally
        {
            await app.StopAsync();
        }
    }

    app.UseSerilogRequestLogging(options =>
    {
        options.GetLevel = (httpContext, elapsed, ex) =>
        {
            if (ex != null || httpContext.Response.StatusCode >= 500)
                return Serilog.Events.LogEventLevel.Error;

            var path = httpContext.Request.Path.Value ?? string.Empty;
            if (path.StartsWith("/api/logs", StringComparison.OrdinalIgnoreCase) ||
                path.StartsWith("/api/jobs/stream", StringComparison.OrdinalIgnoreCase))
            {
                return Serilog.Events.LogEventLevel.Verbose; // Filtered out because min level is Information
            }

            return Serilog.Events.LogEventLevel.Information;
        };
    });

    app.UseResponseCompression();

    await InitializeDatabaseAsync(app, installedBackup, installedBackup && restore.NeedsLegacySettings,
        packageTrial is { IsConfirmed: false });
    if (installedBackup)
    {
        Log.Information("Backup restore committed. Previous library retained in {Path}", restore.Commit());
    }
    await BrowserLauncher.InitializeAsync(app.Services, app.Lifetime);
    // Окно Chromium, пережившее внутренний перезапуск (execv сохраняет child-процессы, но не
    // managed-состояние): усыновляем, чтобы закрытие окна и финальный выход работали как раньше.
    BrowserLauncher.AdoptSurvivingWindow(options.BrowserPidToAdopt);

    if (enableDesktopShell)
    {
        // The window's taskbar icon must match the tray even when no installer ran (dev runs,
        // portable folders): register the colored icon idempotently.
        var trayIcon = Path.Combine(AppContext.BaseDirectory, "icon.png");
        if (!File.Exists(trayIcon))
        {
            var devIcon = Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "..", "tsundoku-flutter", "web", "icons", "default.png");
            if (File.Exists(devIcon)) trayIcon = Path.GetFullPath(devIcon);
        }

        LinuxTray.EnsureDesktopIconRegistered(trayIcon);
    }

    if (options.MigrateOnly)
    {
        Log.Information("Database migrations applied. Exiting because of --migrate-only.");
        return 0;
    }

    // The window does not wait for Kestrel: Chromium needs roughly a second to spawn its helpers
    // and bring up the Wayland surface, while the remaining host wiring plus socket bind take tens
    // of milliseconds, so the server is listening long before the window sends its first request.
    // A port of 0 has no address to point at yet, so those runs fall back to the sequential launch
    // right after StartAsync below.
    var deferredWindow = enableDesktopShell && !options.StartMinimized && options.EffectivePort == 0;
    var linuxDesktopReadyPath = OperatingSystem.IsLinux() && packageTrial is not null &&
        enableDesktopShell && !options.StartMinimized && BrowserLauncher.FindFlutterUiBinary() is not null
        ? packageTrial.NewDesktopReadyPath()
        : null;
    var windowLaunch = enableDesktopShell && !options.StartMinimized && !deferredWindow
        ? BrowserLauncher.LaunchAsync(links.UiUrl, linuxDesktopReadyPath)
        : Task.CompletedTask;

    app.UseExceptionHandler();

    if (trustedProxyAddresses.Length > 0)
    {
        var forwarded = new ForwardedHeadersOptions
        {
            ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto,
            ForwardLimit = trustedProxyAddresses.Length,
        };
        forwarded.KnownProxies.Clear();
        forwarded.KnownIPNetworks.Clear();
        foreach (var address in trustedProxyAddresses)
        {
            forwarded.KnownProxies.Add(address);
        }
        app.UseForwardedHeaders(forwarded);
    }

    if (remoteIngress is not null)
    {
        app.Use(async (context, next) =>
        {
            if (remoteIngress.Allows(context))
            {
                await next(context);
                return;
            }
            context.Response.StatusCode = StatusCodes.Status403Forbidden;
        });
    }

    if (allowedOrigins.Length > 0)
    {
        app.UseCors();
    }
    app.Use(async (context, next) =>
    {
        var origin = context.Request.Headers.Origin.ToString();
        if (origin.Length > 0 && context.Request.Path.StartsWithSegments("/api")
            && !string.Equals(origin, $"{context.Request.Scheme}://{context.Request.Host}", StringComparison.OrdinalIgnoreCase)
            && !allowedOrigins.Contains(origin, StringComparer.OrdinalIgnoreCase))
        {
            context.Response.StatusCode = StatusCodes.Status403Forbidden;
            return;
        }
        await next(context);
    });

    var bundledOpenApi = new[]
    {
        Path.Combine(AppContext.BaseDirectory, "openapi.json"),
        Path.Combine(AppContext.BaseDirectory, "..", "openapi.json"),
        Path.Combine(AppPaths.GetAppDirectory(), "openapi.json"),
    }.Select(Path.GetFullPath).FirstOrDefault(File.Exists);
    if (isDevelopment || bundledOpenApi is not null)
    {
        if (isDevelopment)
        {
            app.MapOpenApi();
        }
        else
        {
            app.MapGet("/openapi/v1.json", () => Results.File(bundledOpenApi!, "application/json"))
                .ExcludeFromDescription();
        }
        app.UseOpenApiUi(config => config.OpenApiSpecPath = "/openapi/v1.json");
        app.MapGet("/api/docs", () => Results.Redirect("/openapi-ui")).ExcludeFromDescription();
    }

    app.UseMiddleware<ApiKeyAuthMiddleware>();
    app.UseRateLimiter();

    app.Use(async (context, next) =>
    {
        string? root = null;
        if (context.Request.Path.StartsWithSegments("/media-assets", out var asset))
        {
            root = appPaths.MediaDirectory;
        }
        else if (context.Request.Path.StartsWithSegments("/covers", out asset))
        {
            root = appPaths.CoversDirectory;
        }
        if (root is not null)
        {
            var relative = (asset.Value ?? "").TrimStart('/');
            if (!StoragePathGuard.IsRasterImage(relative) ||
                StoragePathGuard.ResolveExisting(root, relative) is null)
            {
                context.Response.StatusCode = StatusCodes.Status404NotFound;
                return;
            }
            context.Response.Headers["X-Content-Type-Options"] = "nosniff";
        }
        await next(context);
    });

    // Per-title assets: data/media/{mediaId}/cover/{original,thumb}.webp. Legacy /covers stays mounted
    // below so rows saved before this layout keep resolving their stored URL.
    app.UseStaticFiles(
        new StaticFileOptions
        {
            FileProvider = new PhysicalFileProvider(appPaths.MediaDirectory),
            RequestPath = "/media-assets",
            OnPrepareResponse = context =>
                context.Context.Response.Headers.CacheControl =
                    "private, max-age=31536000, immutable",
        }
    );

    app.UseStaticFiles(
        new StaticFileOptions
        {
            FileProvider = new PhysicalFileProvider(appPaths.CoversDirectory),
            RequestPath = "/covers",
            OnPrepareResponse = context =>
                context.Context.Response.Headers.CacheControl =
                    "private, max-age=31536000, immutable",
        }
    );

    // Heartbeats only from requests that survived auth, so stray scanners cannot keep the
    // desktop backend awake forever.
    app.UseMiddleware<IdleDetectionMiddleware>();

    MapAllEndpoints(app, links, appPaths);
    app.MapGet("/healthz", () => Results.NoContent()).ExcludeFromDescription();

    Log.Information(
        "Tsundoku starting. .NET Version: {DotNetVersion}, OS: {OSDescription}, Server Address: {ServerAddress}, Shell: {ShellMode}",
        Environment.Version.ToString(),
        RuntimeInformation.OSDescription,
        listenUrl,
        enableDesktopShell ? "desktop (tray + native ui)" : "headless");

    // Headless Kestrel service: kick off the backfill concurrently instead of blocking startup.
    StartBackgroundOfflineDatabaseImports(app);

    // Reclaim startup allocations without evicting live library pages or clearing
    // SQLite pools. Home may already be loading when the timer fires.
    app.Lifetime.ApplicationStarted.Register(() =>
    {
        _ = Task.Run(async () =>
        {
            try
            {
                await Task.Delay(3000);
                MemoryOptimizer.CompactManagedHeap();
                Log.Information("[Memory] Post-startup baseline trim complete.");
            }
            catch (Exception ex)
            {
                Log.Warning(ex, "[Memory] Post-startup baseline trim failed");
            }
        });
    });

    app.Lifetime.ApplicationStopping.Register(() =>
    {
        AppPaths.RemoveServerInstance(Environment.ProcessId, [appPaths.ServerInstanceFilePath]);
    });
    // The app window must never outlive the server: a kill/crash would otherwise leave an
    // orphaned window pointing at a dead port.
    app.Lifetime.ApplicationStopping.Register(() =>
    {
        if (!AppRestartService.IsRestartScheduled)
        {
            BrowserLauncher.CloseBrowser();
        }
    });

    try
    {
        await app.StartAsync();
        var boundAddress = app.Urls.FirstOrDefault() ?? listenUrl;
        links.UiUrl = CommandLineOptions.GetClientUrl(boundAddress);
        AppPaths.WriteServerInstance(links.UiUrl, paths: [appPaths.ServerInstanceFilePath]);
        if (enableDesktopShell && options.EffectivePort > 0)
        {
            _ = SingleInstanceService.ListenForActivationAsync(
                options.EffectivePort, () => BrowserLauncher.OpenUrl(links.UiUrl), app.Lifetime.ApplicationStopping);
        }
        Console.WriteLine($"Tsundoku API server listening at {boundAddress} ({links.UiUrl})");
        Log.Information("Tsundoku API server listening at {Address} ({ClientUrl})", boundAddress, links.UiUrl);

        await windowLaunch;

        if (deferredWindow)
        {
            // --port 0: the bound port is only known now, so this run launches sequentially.
            BrowserLauncher.OpenUrl(links.UiUrl, linuxDesktopReadyPath);
        }

        if (packageTrial is not null)
        {
            // A packaged desktop launch must pass the window handoff as well as the API bind.
            if (linuxDesktopReadyPath is not null)
                await BrowserLauncher.WaitForLinuxDesktopReadyAsync(linuxDesktopReadyPath, app.Lifetime.ApplicationStopping);
            else if (OperatingSystem.IsWindows() && enableDesktopShell && !options.StartMinimized &&
                     BrowserLauncher.FindFlutterUiBinary() is not null)
                await BrowserLauncher.WaitForWindowsWindowAsync(app.Lifetime.ApplicationStopping);
            await packageTrial.ConfirmStartedAsync();
        }

        await app.WaitForShutdownAsync();
    }
    catch
    {
        // A failed bind must not leave a speculative window pointing at a dead port: let the spawn
        // finish first so there is a process for CloseBrowser to track.
        await windowLaunch;
        BrowserLauncher.CloseBrowser();
        throw;
    }
}
catch (Exception error) when (packageTrial is { IsConfirmed: false })
{
    // Let the supervisor observe a failed trial without an unhandled-exception dialog.
    Log.Error(error, "Desktop update trial failed during startup");
    BrowserLauncher.CloseBrowser();
    return 2;
}
catch (UnsupportedSqliteSchemaVersionException error)
{
    Log.Error("Cannot open the library. {Reason}", error.Message);
    return 1;
}
finally
{
    AppPaths.RemoveServerInstance(Environment.ProcessId, [appPaths.ServerInstanceFilePath]);
    fileLockGuard.Dispose();
    Log.CloseAndFlush();
    SingleInstanceService.ReleaseLock();
}

if (AppRestartService.IsRestartScheduled)
{
    AppRestartService.ExecuteRestart();
}

return 0;

static void ConfigureLogging(string logsDirectory)
{
    Directory.CreateDirectory(logsDirectory);

    // Fast count check before materializing FileInfo for every log file on disk.
    var logFiles = Directory.GetFiles(logsDirectory, "session_*.log");
    if (logFiles.Length >= 5)
    {
        var filesToDelete = logFiles
            .Select(f => new FileInfo(f))
            .OrderByDescending(f => f.CreationTimeUtc)
            .Skip(4);

        foreach (var file in filesToDelete)
        {
            try
            {
                file.Delete();
            }
            catch
            {
                // ignored
            }
        }
    }

    var currentSessionLogFile = Path.Combine(
        logsDirectory,
        $"session_{DateTime.UtcNow:yyyy-MM-dd_HH-mm-ss}.log"
    );

    const string outputTemplate =
        "[{Timestamp:yyyy-MM-dd HH:mm:ss.fff}] [{Level:u3}] [{SourceContext}] {Message:lj}{NewLine}{Exception}";

    Log.Logger = new LoggerConfiguration()
        .MinimumLevel.Information()
        .MinimumLevel.Override("Microsoft", LogEventLevel.Warning)
        .MinimumLevel.Override("System", LogEventLevel.Warning)
        .Enrich.FromLogContext()
        .WriteTo.Console(outputTemplate: outputTemplate)
        .WriteTo.File(path: currentSessionLogFile, outputTemplate: outputTemplate, shared: true,
            fileSizeLimitBytes: 10 * 1024 * 1024, rollOnFileSizeLimit: true, retainedFileCountLimit: 5)
        .CreateLogger();
}

static AppPaths CreateAppPaths(CommandLineOptions options, bool isDevelopment)
{
    return AppPaths.Create(options, isDevelopment);
}

/// <summary>
/// Единая точка регистрации всех групп API-эндпоинтов: общий пайплайн и экспорт OpenAPI
/// (--export-openapi) описывают одну и ту же поверхность API, поэтому расхождений между
/// работающим сервером и спецификацией не возникает.
/// </summary>
static void MapAllEndpoints(WebApplication app, DesktopLinks links, AppPaths appPaths)
{
    app.MapMediaEndpoints();
    app.MapFranchiseEndpoints();
    app.MapListEndpoints();
    app.MapSeasonEndpoints();
    app.MapExternalMediaEndpoints();
    app.MapLogEndpoints();
    app.MapSettingsEndpoints();
    app.MapJobEndpoints();
    app.MapCalendarEndpoints();
    app.MapGoalEndpoints();
    app.MapSystemEndpoints(links, appPaths);
}

static async Task InitializeDatabaseAsync(WebApplication app, bool installedBackup, bool restoreLegacySettings, bool packageTrial)
{
    using var scope = app.Services.CreateScope();
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    var appPaths = app.Services.GetRequiredService<AppPaths>();

    // Initialize the schema using Dapper-based initializer (no EF Core migrations).
    Log.Information("Checking and initializing database schema...");
    await db.EnsureSchemaAsync(packageTrial: packageTrial);

    await scope.ServiceProvider.GetRequiredService<StoredSettingsLoader>().LoadAsync();

    // Единый файл настроек settings.jsonc: миграция из SQLite + storage.json при первом старте,
    // иначе чтение файла (и запуск горячей перечитки с проталкиванием изменений в хендлеры).
    var settings = scope.ServiceProvider.GetRequiredService<MediaTracker.Server.Features.Settings.UnifiedConfig.IUnifiedSettingsService>();
    await settings.InitializeAsync(requireReadableFile: installedBackup && !restoreLegacySettings,
        restoreLegacySettings: restoreLegacySettings);

    // Self-heal at startup: rows parked in Syncing by a cancelled or crashed session (an in-memory
    // job queue does not survive a restart) would show a forever-spinning "синхронизация" badge.
    // Rows awaiting user clarification keep NeedsReview; everything else returns to Ready.
    var conn = db.Connection;
    if (conn.State != global::System.Data.ConnectionState.Open) await conn.OpenAsync();
    await conn.ExecuteAsync(
        """
        UPDATE MediaItems
        SET SyncStatus = @needsReview, UpdatedAt = @now
        WHERE SyncStatus = @syncing
          AND PendingMatchesJson IS NOT NULL
          AND trim(PendingMatchesJson) != '';
        UPDATE MediaItems
        SET SyncStatus = @ready, UpdatedAt = @now
        WHERE SyncStatus = @syncing;
        """,
        new { ready = (int)SyncStatus.Ready, needsReview = (int)SyncStatus.NeedsReview, syncing = (int)SyncStatus.Syncing, now = DateTime.UtcNow });

    // External cover URLs are kept as the fallback until ImageStorageService successfully downloads
    // and saves a local WebP variant. Nullifying them on startup would wipe covers that can never be
    // restored (offline restart, in-progress import), so this is intentionally not done here.
}

static void StartBackgroundOfflineDatabaseImports(WebApplication app)
{
    var jobManager = app.Services.GetRequiredService<IJobManager>();
    var dbManager = app.Services.GetRequiredService<MediaTracker.Server.Infrastructure.ExternalApis.Offline.OfflineDatabaseManager>();
    dbManager.EnqueuePendingImports(jobManager, app.Logger);
}
