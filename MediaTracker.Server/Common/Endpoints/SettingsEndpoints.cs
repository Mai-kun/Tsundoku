using System.Diagnostics;
using System.Globalization;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Serialization.Metadata;
using MediaTracker.Server.Common.Http;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.Storage;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Features.Settings.ApiTokens;
using MediaTracker.Server.Features.Settings.GetCategoryOrder;
using MediaTracker.Server.Features.Settings.GenreQuarantine;
using MediaTracker.Server.Features.Settings.GetSourceKeyStatus;
using MediaTracker.Server.Features.Settings.GetSourcePriority;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using MediaTracker.Server.Features.Settings.SaveCategoryOrder;
using MediaTracker.Server.Features.Settings.SaveSourceKey;
using MediaTracker.Server.Features.Settings.SaveSourcePriority;
using MediaTracker.Server.Features.Settings.ProxySettings;
using MediaTracker.Server.Features.Settings.ReadingSettings;
using MediaTracker.Server.Features.Settings.ResetData;
using MediaTracker.Server.Features.Settings.TestSource;
using MediaTracker.Server.Features.Settings.ToggleSource;
using MediaTracker.Server.Features.Settings.UnifiedConfig;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.System.GetSources;
using MediaTracker.Server.Features.System.Updates;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Infrastructure.Desktop;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Offline;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;
using MediaTracker.Server.Infrastructure.Jobs;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Common.Endpoints;

public static class SettingsEndpoints
{
    public static IEndpointRouteBuilder MapSettingsEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/settings");

        static async Task<FranchiseCountingSettingsDto> ReadPreferencesAsync(AppDbContext db, CancellationToken ct)
        {
            var values = await AppSettingStore.ReadManyAsync(db, ct, FranchiseCountingSettings.Key, CoverBlurSettings.Key);
            return new FranchiseCountingSettingsDto(
                FranchiseCountingSettings.Normalize(values.GetValueOrDefault(FranchiseCountingSettings.Key)),
                CoverBlurSettings.Parse(values.GetValueOrDefault(CoverBlurSettings.Key)));
        }

        group.MapGet("/", async ([FromServices] AppDbContext db, CancellationToken ct) =>
            Results.Ok(await ReadPreferencesAsync(db, ct)))
            .WithTags("Настройки / Settings")
            .WithSummary("Режим подсчёта франшиз и размытие обложек по источникам");

        group.MapPut("/", async (
            FranchiseCountingSettingsDto request, [FromServices] AppDbContext db, CancellationToken ct) =>
        {
            if (request is { FranchiseCountingMode: null, BlurredCoverSources: null })
                return Results.BadRequest(new ApiErrorDetail("Specify franchiseCountingMode or blurredCoverSources."));

            if (request.FranchiseCountingMode is { } mode && !FranchiseCountingSettings.IsValid(mode))
            {
                return Results.BadRequest(new ApiErrorDetail(
                    "franchiseCountingMode must be 'GroupAsOne' or 'CountMembers'."));
            }

            var sources = request.BlurredCoverSources is { } supplied ? CoverBlurSettings.Normalize(supplied) : null;
            if (request.BlurredCoverSources is not null && sources is null)
                return Results.BadRequest(new ApiErrorDetail("blurredCoverSources must contain known source IDs."));

            var updates = new Dictionary<string, string>();
            if (request.FranchiseCountingMode is not null)
                updates[FranchiseCountingSettings.Key] = request.FranchiseCountingMode;
            if (sources is not null) updates[CoverBlurSettings.Key] = CoverBlurSettings.Serialize(sources);
            await AppSettingStore.SetManyAsync(db, updates, ct);
            if (sources is not null) MediaListCache.Invalidate();
            return Results.Ok(await ReadPreferencesAsync(db, ct));
        })
            .WithTags("Настройки / Settings")
            .WithSummary("Сохранить режим подсчёта франшиз и размытие обложек по источникам");

        group.MapPost("/reset", (
                ResetDataRequest request,
                [FromServices] IResetDataHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(request, ct).ToNoContent())
            .WithTags("Настройки / Settings")
            .WithSummary("Сброс данных медиатеки")
            .WithDescription("Удаляет медиатеку или выбранную категорию.");

        group.MapGet("/reset/categories", (
                [FromServices] IResetDataHandler handler, CancellationToken ct) =>
            handler.GetCategoryCountsAsync(ct))
            .WithTags("Настройки / Settings")
            .WithSummary("Количество тайтлов для сброса категорий");

        // Keep writes outside the existing counts-only API token scope.
        group.MapPost("/reset/selected-categories", (
                Dictionary<string, int> expectedCounts,
                [FromServices] IResetDataHandler handler, CancellationToken ct) =>
            handler.ResetCategoriesAsync(expectedCounts, ct).ToNoContent())
            .WithTags("Настройки / Settings")
            .WithSummary("Сброс выбранных категорий медиатеки")
            .WithDescription("Принимает ожидаемое количество тайтлов для каждой выбранной категории и удаляет их в одной транзакции.");

        group.MapGet("/sources", ([FromServices] IGetSourcesHandler handler, CancellationToken ct) =>
            handler.HandleAsync(ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Список внешних источников метаданных");

        static async Task<AppSettingsDto> ReadAppSettingsAsync(AppDbContext db, CancellationToken ct)
        {
            var values = await AppSettingStore.ReadManyAsync(db, ct,
                BrowserLauncher.LaunchModeKey, BrowserLauncher.CloseActionKey, FranchiseCountingSettings.Key);
            return new AppSettingsDto(
                values.GetValueOrDefault(BrowserLauncher.LaunchModeKey, BrowserLauncher.DefaultLaunchMode),
                values.GetValueOrDefault(BrowserLauncher.CloseActionKey, BrowserLauncher.DefaultCloseAction),
                FranchiseCountingSettings.Normalize(values.GetValueOrDefault(FranchiseCountingSettings.Key)));
        }

        group.MapGet("/app", async ([FromServices] AppDbContext db, CancellationToken ct) =>
            Results.Ok(await ReadAppSettingsAsync(db, ct)))
            .WithTags("Настройки / Settings")
            .WithSummary("Режим запуска интерфейса и действие при закрытии окна");

        group.MapPut("/app", async (
                AppSettingsDto request,
                [FromServices] AppDbContext db,
                [FromServices] IUnifiedSettingsService settings,
                CancellationToken ct) =>
            {
                if (request.LaunchMode is not ("app_window" or "browser_tab"))
                {
                    return Results.BadRequest(new ApiErrorDetail(
                        "launchMode must be 'app_window' or 'browser_tab'."));
                }

                if (request.CloseAction is not ("minimize_to_tray" or "exit_all"))
                {
                    return Results.BadRequest(new ApiErrorDetail(
                        "closeAction must be 'minimize_to_tray' or 'exit_all'."));
                }

                if (request.FranchiseCountingMode is { } mode && !FranchiseCountingSettings.IsValid(mode))
                {
                    return Results.BadRequest(new ApiErrorDetail(
                        "franchiseCountingMode must be 'GroupAsOne' or 'CountMembers'."));
                }

                var saved = await settings.MutateAsync(config =>
                {
                    config.Window.CloseBehavior = request.CloseAction == "exit_all" ? "exit" : "tray";
                    return null;
                }, ct, new LegacySettingsWrite
                {
                    LaunchMode = request.LaunchMode,
                    FranchiseMode = request.FranchiseCountingMode,
                });
                if (saved.IsFailure) return Results.BadRequest(new ApiErrorDetail(saved.Error!.Message));
                return Results.Ok(await ReadAppSettingsAsync(db, ct));
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Сохранить режим запуска интерфейса и действие при закрытии окна");

        group.MapPut("/sources/{id}/key", (
                string id,
                UpdateKeyRequest request,
                [FromServices] ISaveSourceKeyHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new SaveSourceKeyCommand(id, request.ApiKey), ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Сохранить API-ключ источника");

        group.MapGet("/sources/{id}/key", (
                string id,
                [FromServices] IGetSourceKeyStatusHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new GetSourceKeyStatusQuery(id), ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Статус ключа источника (без раскрытия секрета)");

        group.MapGet("/proxy", async ([FromServices] IGetProxySettingsHandler handler, CancellationToken ct) =>
            {
                var result = await handler.HandleAsync(ct);
                return result.IsSuccess ? Results.Ok(result.Value) : Results.BadRequest(new ApiErrorDetail(result.Error!.Message));
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Настройки выборочного проксирования внешних источников");

        group.MapPut("/proxy", async (
                Features.Settings.ProxySettings.SaveProxySettingsCommand request,
                [FromServices] ISaveProxySettingsHandler handler,
                CancellationToken ct) =>
            {
                var result = await handler.HandleAsync(
                    new Features.Settings.ProxySettings.SaveProxySettingsCommand(
                        request.Enabled, request.ProxyUrl, request.Username, request.Password, request.ProxiedSources), ct);
                return result.IsSuccess ? Results.Ok(result.Value) : Results.BadRequest(new ApiErrorDetail(result.Error!.Message));
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Сохранить настройки прокси (пароль шифруется, снимок обновляется сразу)");

        group.MapPost("/proxy/test", async (
                Features.Settings.ProxySettings.TestProxyCommand request,
                [FromServices] ITestProxyHandler handler,
                CancellationToken ct) =>
            {
                var result = await handler.HandleAsync(request, ct);
                return result.IsSuccess ? Results.Ok(result.Value) : Results.BadRequest(new ApiErrorDetail(result.Error!.Message));
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Проверить прокси лёгким тестовым запросом (latency / статус)");

        group.MapPost("/proxy/sources/{id}/toggle", async (
                string id,
                Features.Settings.ProxySettings.ToggleSourceProxyRequest request,
                [FromServices] IToggleSourceProxyHandler handler,
                CancellationToken ct) =>
            {
                var result = await handler.HandleAsync(
                    new Features.Settings.ProxySettings.ToggleSourceProxyCommand(id, request.Proxied), ct);
                return result.IsSuccess ? Results.Ok(result.Value) : Results.BadRequest(new ApiErrorDetail(result.Error!.Message));
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Пустить конкретный источник через прокси одним кликом");

        group.MapPut("/sources/{id}/toggle", (
                string id,
                ToggleSourceRequest request,
                [FromServices] IToggleSourceHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new ToggleSourceCommand(id, request.Enabled), ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Включить или отключить источник");

        group.MapPost("/sources/{id}/test", (
                string id,
                [FromServices] ITestSourceHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new TestSourceQuery(id), ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Проверить доступность источника и валидность ключа");

        // MangaLib / SocialLib browser-session pickup: the token never leaves this machine — the detector
        // reads the user's own browser localStorage and persists it through the encrypted
        // source-key storage, exactly like the isolated Chromium profile the launcher keeps.
        group.MapPost("/sources/mangalib/detect-token", DetectSocialLibSessionAsync)
            .WithTags("Настройки / Settings")
            .WithSummary("Подхватить авторизацию MangaLib из браузера (Zen / Firefox / Chromium)")
            .WithDescription("Ищет localStorage-сессию SocialLib в профилях браузеров пользователя и сохраняет токен в зашифрованном хранилище.");

        group.MapPost("/sources/sociallib/detect-token", DetectSocialLibSessionAsync)
            .WithTags("Настройки / Settings")
            .WithSummary("Подхватить авторизацию SocialLib из браузера (Zen / Firefox / Chromium)")
            .WithDescription("Ищет localStorage-сессию SocialLib в профилях браузеров пользователя и сохраняет токен в зашифрованном хранилище.");

        group.MapPost("/sources/simkl/detect-token", DetectSimklSessionAsync)
            .WithTags("Настройки / Settings")
            .WithSummary("Подхватить авторизацию Simkl из браузера (Zen / Firefox / Chromium)")
            .WithDescription("Ищет localStorage-сессию Simkl в профилях браузеров пользователя и сохраняет токен в зашифрованном хранилище (отдельно от client_id).");

        group.MapPost("/sources/mangalib/open-login", () =>
            {
                try
                {
                    // Single SocialLib auth center; mangalib.me/ru/login answers 404.
                    Process.Start(new ProcessStartInfo("https://auth.lib.social/auth/login")
                    {
                        UseShellExecute = true,
                    });
                    return Results.NoContent();
                }
                catch (Exception error)
                {
                    return Results.BadRequest(new ApiErrorDetail(
                        $"Не удалось открыть браузер: {error.Message}"));
                }
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Открыть страницу входа MangaLib в системном браузере");

        group.MapGet("/category-order", ([FromServices] IGetCategoryOrderHandler handler, CancellationToken ct) =>
            handler.HandleAsync(ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Получить порядок отображения категорий");

        group.MapPut("/category-order", (
                string[] order,
                [FromServices] ISaveCategoryOrderHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new SaveCategoryOrderCommand(order), ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Сохранить порядок отображения категорий");

        group.MapGet("/navigation-categories", ([FromServices] IGetNavigationCategoriesHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Активные вынесенные категории навигации (подкатегории в сайдбаре)");

        group.MapPut("/navigation-categories", (
                SaveNavigationCategoriesCommand command,
                [FromServices] ISaveNavigationCategoriesHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(command, ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Сохранить вынесенные категории навигации (применяется без рестарта)");

        group.MapGet("/source-priority", ([FromServices] IGetSourcePriorityHandler handler, CancellationToken ct) =>
            handler.HandleAsync(ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Получить приоритеты источников для типов медиа");

        group.MapPut("/source-priority", (
                Dictionary<string, string[]> priority,
                [FromServices] ISaveSourcePriorityHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new SaveSourcePriorityCommand(priority), ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Сохранить приоритеты источников для типов медиа");

        group.MapGet("/reading", ([FromServices] IGetReadingSettingsHandler handler, CancellationToken ct) =>
            handler.HandleAsync(ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Получить настройки читалки и трекинга");

        group.MapPut("/reading", (
                ReadingSettingsDto request,
                [FromServices] ISaveReadingSettingsHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(request, ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Сохранить настройки читалки и трекинга");

        group.MapGet("/api-tokens", ([FromServices] IGetApiTokensHandler handler, CancellationToken ct) =>
            handler.HandleWithPolicyAsync(ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Список API-токенов, их права и политика авторизации");

        group.MapPost("/api-tokens", (
                CreateApiTokenRequest request,
                [FromServices] ICreateApiTokenHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(request, ct).ToCreated("/api/settings/api-tokens"))
            .WithTags("Настройки / Settings")
            .WithSummary("Создать API-токен с гранулярными правами");

        group.MapPut("/api-tokens/{id:guid}", (
                Guid id,
                UpdateApiTokenRequest request,
                [FromServices] IUpdateApiTokenHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(id, request, ct).ToOk())
            .WithTags("Настройки / Settings")
            .WithSummary("Обновить имя и права существующего API-токена");

        group.MapDelete("/api-tokens/{id:guid}", (
                Guid id,
                [FromServices] IRevokeApiTokenHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(id, ct).ToNoContent())
            .WithTags("Настройки / Settings")
            .WithSummary("Отозвать API-токен");

        group.MapGet("/auth-policy", ([FromServices] IUnifiedSettingsService store) =>
            {
                var mode = MediaTracker.Server.Infrastructure.Security.AuthRequirementModes.NormalizeOrDefault(
                    store.Current.Network.AuthRequirementMode);
                return Results.Ok(new AuthPolicyDto(mode));
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Получить режим требования API-токена по IP");

        group.MapPut("/auth-policy", async (
                AuthPolicyDto request,
                [FromServices] IUnifiedSettingsService store,
                CancellationToken ct) =>
            {
                if (!MediaTracker.Server.Infrastructure.Security.AuthRequirementModes.IsValid(request.AuthRequirementMode))
                {
                    return Results.BadRequest(new ApiErrorDetail(
                        $"authRequirementMode must be one of: {string.Join(", ", MediaTracker.Server.Infrastructure.Security.AuthRequirementModes.All)}."));
                }

                var mode = MediaTracker.Server.Infrastructure.Security.AuthRequirementModes.NormalizeOrDefault(
                    request.AuthRequirementMode);
                using var patch = JsonDocument.Parse($$$"""{"network":{"authRequirementMode":"{{{mode}}}"}}""");
                var result = await store.PatchAsync(patch.RootElement, merge: true, ct);
                return result.TryGetValue(out var saved)
                    ? Results.Ok(new AuthPolicyDto(saved.Network.AuthRequirementMode))
                    : Results.BadRequest(new ApiErrorDetail(result.Error!.Message));
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Сохранить режим требования API-токена по IP (синхронизируется с settings.jsonc)");

        // Legacy aliases kept for existing Flutter client compatibility until UI migration.
        group.MapGet("/tokens", ([FromServices] IGetApiTokensHandler handler, CancellationToken ct) =>
            handler.HandleAsync(ct).ToOk())
            .ExcludeFromDescription();

        group.MapPost("/tokens", (
                CreateApiTokenRequest request,
                [FromServices] ICreateApiTokenHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(request, ct).ToCreated("/api/settings/tokens"))
            .ExcludeFromDescription();

        group.MapDelete("/tokens/{id:guid}", (
                Guid id,
                [FromServices] IRevokeApiTokenHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(id, ct).ToNoContent())
            .ExcludeFromDescription();

        group.MapGet("/backup/export", async (
            [FromServices] MediaTracker.Server.Infrastructure.Storage.IBackupService backupService,
            CancellationToken ct) =>
        {
            var result = await backupService.CreateBackupArchiveAsync(ct);
            if (result.IsFailure || result.Value is null)
            {
                return result.Problem();
            }

            var fileName = $"tsundoku-backup-{DateTime.UtcNow:yyyyMMdd-HHmmss}.zip";
            return Results.File(
                result.Value,
                contentType: "application/zip",
                fileDownloadName: fileName);
        })
        .WithTags("Настройки / Settings")
        .RequireRateLimiting("backups")
        .WithSummary("Экспорт резервной копии (ZIP-архив)")
        .WithDescription("Создает и выгружает полный ZIP-архив с базой данных SQLite и обложками тайтлов.");

        group.MapPost("/backup/restore", async (
            IFormFile backupFile,
            [FromServices] MediaTracker.Server.Infrastructure.Storage.IBackupService backupService,
            CancellationToken ct) =>
        {
            if (backupFile is null || backupFile.Length == 0)
            {
                return Results.BadRequest(HttpResultMapper.CreateProblem(
                    MediaTracker.Server.Domain.Common.Error.Validation("Файл бэкапа не предоставлен.")));
            }

            await using var stream = backupFile.OpenReadStream();
            var result = await backupService.RestoreBackupArchiveAsync(stream, ct);
            return result.IsSuccess ? Results.Accepted() : result.ToHttpResult();
        }).DisableAntiforgery()
        .RequireRateLimiting("backups")
        .WithMetadata(new RequestSizeLimitAttribute(MediaTracker.Server.Infrastructure.Storage.BackupArchive.MaxArchiveBytes + 1024 * 1024),
            new RequestFormLimitsAttribute { MultipartBodyLengthLimit = MediaTracker.Server.Infrastructure.Storage.BackupArchive.MaxArchiveBytes })
        .WithTags("Настройки / Settings")
        .WithSummary("Восстановление из резервной копии")
        .WithDescription("Проверяет ZIP-архив и применяет восстановление при следующем запуске сервера.");

        group.MapGet("/export/json", async (
            [FromServices] AppDbContext db,
            CancellationToken ct) =>
        {
            var items = await db.LoadAllMediaItemsAsync(ct);
            var export = items.Select(LibraryExportMapper.ToExportDto).ToList();

            var options = new JsonSerializerOptions(AppJsonSerializerContext.Default.Options)
            {
                WriteIndented = true,
                Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
            };
            var typeInfo = (JsonTypeInfo<List<LibraryExportItemDto>>)options.GetTypeInfo(typeof(List<LibraryExportItemDto>));
            var json = JsonSerializer.Serialize(export, typeInfo);

            return Results.Bytes(
                Encoding.UTF8.GetBytes(json),
                contentType: "application/json; charset=utf-8",
                fileDownloadName: $"tsundoku-library-{DateTime.UtcNow:yyyyMMdd}.json");
        })
        .WithTags("Настройки / Settings")
        .WithSummary("Экспорт библиотеки в JSON")
        .WithDescription("Выгружает все тайтлы в человекочитаемом JSON, совместимом с импортом (Custom Import).");

        group.MapGet("/export/csv", async (
            [FromServices] AppDbContext db,
            CancellationToken ct) =>
        {
            var items = await db.LoadAllMediaItemsAsync(ct);
            var csv = LibraryExportMapper.ToCsv(items.Select(LibraryExportMapper.ToExportDto).ToList());

            return Results.Bytes(
                Encoding.UTF8.GetBytes(csv),
                contentType: "text/csv; charset=utf-8",
                fileDownloadName: $"tsundoku-library-{DateTime.UtcNow:yyyyMMdd}.csv");
        })
        .WithTags("Настройки / Settings")
        .WithSummary("Экспорт библиотеки в CSV")
        .WithDescription("Выгружает все тайтлы в RFC 4180 CSV с UTF-8 BOM (корректно открывается в Excel), совместим с импортом (Custom Import).");

        group.MapGet("/update/check", async (
            [FromServices] IUpdateService updateService,
            CancellationToken ct) => Results.Ok(await updateService.CheckForUpdatesAsync(ct)))
            .WithTags("Настройки / Settings")
            .WithSummary("Проверка обновлений");

        group.MapGet("/storage", ([FromServices] AppPaths appPaths, [FromServices] IUnifiedSettingsService settings) =>
        {
            var config = appPaths.GetOrRecreateStorageConfig();
            var defaultDir = AppPaths.GetSystemDataRoot();
            var portableDir = appPaths.IsDevSandboxEnabled
                ? AppPaths.GetDevSandboxRoot()
                : AppPaths.GetPortableDataRoot();
            var currentPaths = appPaths.ToStoragePathsDto();
            var defaultPaths = AppPaths.ResolveLayout(defaultDir, appPaths.IsDevelopment, "default").ToDto();
            var portablePaths = AppPaths.ResolveLayout(portableDir, appPaths.IsDevelopment, "portable", appPaths.IsDevSandboxEnabled).ToDto();
            var customPaths = !string.IsNullOrWhiteSpace(config.CustomPath)
                ? AppPaths.ResolveLayout(config.CustomPath, appPaths.IsDevelopment, "custom", appPaths.IsDevSandboxEnabled).ToDto()
                : null;

            return Results.Ok(new StorageInfoResponse(
                config.Mode ?? "default",
                appPaths.DataDirectory,
                portableDir,
                defaultDir,
                config.CustomPath,
                appPaths.IsFirstRunSetupRequired,
                currentPaths,
                defaultPaths,
                portablePaths,
                customPaths,
                appPaths.IsDevSandboxEnabled,
                settings.SettingsFilePath,
                AppPaths.GetStorageConfigPath(appPaths.IsDevSandboxEnabled)));
        }).WithTags("Настройки / Settings").WithSummary("Получить настройки хранилища");

        group.MapPost("/storage", async (
            [FromBody] StorageRequest request,
            [FromServices] AppPaths currentPaths,
            [FromServices] IUnifiedSettingsService settings,
            [FromServices] AppDbContext dbContext,
            [FromServices] IHostApplicationLifetime hostLifetime, CancellationToken ct) =>
            {
                var mode = request.Mode?.ToLowerInvariant();
                if (mode is not ("custom" or "default" or "portable"))
                    return Results.BadRequest(new ApiErrorDetail("Укажите режим хранения данных."));

                if (mode == "custom" && string.IsNullOrWhiteSpace(request.CustomPath)) return InvalidStoragePath();
                if (currentPaths.IsDevSandboxEnabled &&
                    (mode == "default" || (mode == "custom" && !AppPaths.IsAllowedDevSandboxPath(request.CustomPath ?? ""))))
                {
                    return Results.BadRequest(new ApiErrorDetail(
                        "В режиме Dev Sandbox запись в системную папку пользователя заблокирована (разрешены только data-dev или временная папка)."));
                }

                string targetDataDir;
                try
                {
                    targetDataDir = mode switch
                    {
                        "portable" => currentPaths.IsDevSandboxEnabled
                            ? AppPaths.GetDevSandboxRoot()
                            : AppPaths.GetPortableDataRoot(),
                        "custom" => Path.GetFullPath(request.CustomPath ?? ""),
                        _ => AppPaths.GetSystemDataRoot()
                    };
                }
                catch (Exception ex) when (ex is ArgumentException or IOException or NotSupportedException)
                {
                    return InvalidStoragePath();
                }

                var targetLayout = AppPaths.ResolveLayout(
                    targetDataDir,
                    currentPaths.IsDevelopment,
                    mode,
                    currentPaths.IsDevSandboxEnabled);

                using var media = await currentPaths.LockMediaAsync(ct);
                if (new BackupRestoreTransaction(currentPaths).HasPending)
                {
                    return Results.Conflict(new ApiErrorDetail("Перезапустите сервер, чтобы завершить восстановление перед переносом данных."));
                }

                var needsRestart = !BackupService.IsManagedPath(
                    Path.TrimEndingDirectorySeparator(targetDataDir),
                    Path.TrimEndingDirectorySeparator(currentPaths.DataDirectory));
                var moving = request.MigrateExistingData && needsRestart;
                using var destinationLock = needsRestart ? new FileLockGuard(targetLayout.RootDirectory) : null;
                if (moving && (destinationLock?.HasDataLock != true || HasMigrationData(currentPaths, targetLayout)))
                {
                    return Results.Conflict(new ApiErrorDetail(
                        "Каталог назначения занят или уже содержит данные Tsundoku. Выберите пустой каталог."));
                }

                if (destinationLock is { HasDataLock: false } || !TryPrepareStorage(targetLayout, isCurrentRoot: !needsRestart))
                    return InvalidStoragePath();

                if (moving)
                {
                    using (await settings.LockSnapshotAsync(ct))
                    {
                        if (File.Exists(currentPaths.DatabaseFilePath))
                        {
                            if (!BackupService.IsManagedPath(dbContext.Connection.DataSource, currentPaths.DatabaseFilePath))
                            {
                                return Results.Conflict(new ApiErrorDetail("Текущая база данных находится вне каталога данных."));
                            }
                            await BackupDatabase.SnapshotAsync(dbContext.Connection, targetLayout.DatabaseFilePath, ct);
                            await BackupDatabase.ValidateAsync(targetLayout.DatabaseFilePath, files: null, migrate: false,
                                expectedVersion: null, ct);
                        }
                        foreach (var name in new[] { ".secret.key", "settings.jsonc", "settings.schema.json" })
                        {
                            var source = Path.Combine(currentPaths.DataDirectory, name);
                            if (!File.Exists(source)) continue;
                            BackupArchive.EnsureRegular(source);
                            var target = Path.Combine(targetDataDir, name);
                            File.Copy(source, target);
                            if (name == ".secret.key" && !OperatingSystem.IsWindows())
                            {
                                File.SetUnixFileMode(target, UnixFileMode.UserRead | UnixFileMode.UserWrite);
                            }
                        }
                    }
                    if (File.Exists(currentPaths.SearchCacheDbPath))
                    {
                        using var cacheConnection = new SqliteConnection(new SqliteConnectionStringBuilder
                        {
                            DataSource = currentPaths.SearchCacheDbPath,
                            Mode = SqliteOpenMode.ReadOnly,
                            Pooling = false,
                        }.ToString());
                        await BackupDatabase.SnapshotAsync(cacheConnection,
                            Path.Combine(targetDataDir, Path.GetFileName(currentPaths.SearchCacheDbPath)), ct);
                    }

                    CopyDirectory(currentPaths.MediaDirectory, targetLayout.MediaDirectory);
                    CopyDirectory(currentPaths.CoversDirectory, targetLayout.CoversDirectory);
                    CopyDirectory(currentPaths.LogsDirectory, targetLayout.LogsDirectory);
                    CopyDirectory(currentPaths.SearchImageCacheDirectory,
                        Path.Combine(targetDataDir, Path.GetFileName(currentPaths.SearchImageCacheDirectory)));
                }

                ct.ThrowIfCancellationRequested();
                var configPath = AppPaths.GetWritableStorageConfigPath(mode, currentPaths.IsDevSandboxEnabled);
                var config = new StorageConfig { Mode = mode, CustomPath = mode == "custom" ? targetDataDir : request.CustomPath };
                currentPaths.SaveStorageConfig(configPath, config);

                if (needsRestart)
                {
                    currentPaths.StorageChangePending = true;
                    _ = Task.Run(async () =>
                    {
                        await Task.Delay(300);
                        // Окно Chromium не закрывается (Program.cs пропускает CloseBrowser при
                        // запланированном перезапуске): оно показывает спиннер и само перезагрузится,
                        // когда новый бэкенд начнёт отвечать. Новый процесс стартует свернутым и
                        // усыновляет живое окно по PID.
                        AppRestartService.ScheduleRestartKeepingWindow();
                        hostLifetime.StopApplication();
                    });
                }

                // Тело сообщает, будет ли перезапуск: фронтенд в этом случае ждёт «лёг → поднялся»
                // и только потом перезагружает страницу (иначе гонка с умирающим старым сервером).
                return Results.Accepted(value: new StorageRestartResponse(needsRestart));
            }).WithTags("Настройки / Settings").WithSummary("Сохранить настройки хранилища");

        group.MapPost("/update/apply", async (
            [FromServices] IUpdateService updateService,
            CancellationToken ct) =>
            {
                await updateService.StartUpdateAsync(ct);
                return Results.Accepted();
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Применить обновление");

        group.MapGet("/offline-databases", async (
            [FromServices] OfflineDatabaseManager dbManager,
            CancellationToken ct) => Results.Ok(await dbManager.GetSummaryAsync(ct)))
            .WithTags("Настройки / Settings")
            .WithSummary("Получить статус офлайн-баз данных");

        group.MapPost("/offline-databases/reindex", (
            [FromServices] OfflineDatabaseManager dbManager,
            [FromServices] IJobManager jobManager) =>
        {
            dbManager.EnqueuePendingImports(jobManager, force: true);
            return Results.Accepted();
        })
            .WithTags("Настройки / Settings")
            .WithSummary("Переиндексировать офлайн-дампы");

        group.MapPost("/franchises/reindex", async (
            [FromServices] FranchiseGroupingService franchiseService,
            CancellationToken ct) => TypedResults.Ok(await franchiseService.ScanAsync(ct)))
            .WithTags("Настройки / Settings")
            .WithSummary("Найти циклы по данным в библиотеке");

        group.MapGet("/franchises/relations", async ([FromServices] FranchiseRelationScan scan, CancellationToken ct) =>
            TypedResults.Ok(new FranchiseRelationCount(await scan.CountUncheckedAsync(ct))))
            .WithTags("Настройки / Settings")
            .WithSummary("Посчитать тайтлы для фоновой проверки связей");

        group.MapPost("/franchises/relations", async (
            [FromServices] FranchiseRelationScan scan, [FromServices] JobManager jobs, CancellationToken ct) =>
        {
            var count = await scan.CountUncheckedAsync(ct);
            var id = count == 0 ? (Guid?)null : jobs.EnqueueUnique(
                FranchiseRelationScan.JobKind, FranchiseRelationScan.JobTitle, count,
                (sp, token, progress) => sp.GetRequiredService<FranchiseRelationScan>().RunAsync(progress, token));
            return TypedResults.Accepted((string?)null, new FranchiseRelationJob(id, count));
        })
            .WithTags("Настройки / Settings")
            .WithSummary("Догрузить связи из API в фоне");

        group.MapDelete("/offline-databases/dumps/{fileName}", (
            string fileName,
            [FromServices] OfflineDatabaseManager dbManager) =>
        {
            // Only dumps discoverable in the offline directories are accepted; anything else is a
            // rejection rather than a guess, so the endpoint never deletes an arbitrary file.
            if (!dbManager.DeleteSourceDump(fileName))
            {
                return Results.NotFound(new ApiErrorMessage($"Source dump not found for '{fileName}'"));
            }

            return Results.NoContent();
        })
            .WithTags("Настройки / Settings")
            .WithSummary("Удалить исходный дамп офлайн-базы (освободить место)");

        group.MapGet("/offline-mode", async (
            [FromServices] AppDbContext db,
            [FromServices] OfflineDatabaseManager dbManager,
            CancellationToken ct) =>
        {
            var val = await AppSettingStore.ReadAsync(db, AppSettingStore.OfflineModeKey, ct);
            var offlineMode = string.Equals(val, "true", StringComparison.OrdinalIgnoreCase);
            var hasDatabases = dbManager.HasAnyDatabase;
            return Results.Ok(new OfflineModeResponse(offlineMode, hasDatabases));
        })
            .WithTags("Настройки / Settings")
            .WithSummary("Получить статус офлайн-режима");

        group.MapPut("/offline-mode", async (
            UpdateOfflineModeRequest request,
            [FromServices] AppDbContext db,
            [FromServices] ISourcePriorityService priorityService,
            CancellationToken ct) =>
        {
            await AppSettingStore.SetAsync(db, AppSettingStore.OfflineModeKey, request.OfflineMode ? "true" : "false", ct);
            priorityService.InvalidateCache();
            return Results.Ok(new UpdateOfflineModeRequest(request.OfflineMode));
        })
            .WithTags("Настройки / Settings")
            .WithSummary("Сохранить статус офлайн-режима");

        // Persistent external-search cache (data/search_cache.db): read-only stats for the Storage
        // panel plus a manual reset. The cache lives in its own file, so clearing it never touches
        // tracker.db or the user's backups.
        group.MapGet("/search-cache", async (
            [FromServices] SearchCacheService searchCache,
            CancellationToken ct) => Results.Ok(await searchCache.GetInfoAsync(ct)))
            .WithTags("Настройки / Settings")
            .WithSummary("Статистика кэша поисковых запросов");

        group.MapDelete("/search-cache", async (
            [FromServices] SearchCacheService searchCache,
            CancellationToken ct) =>
        {
            await searchCache.ClearAsync(ct);
            return Results.NoContent();
        })
            .WithTags("Настройки / Settings")
            .WithSummary("Очистить кэш поисковых запросов");

        // Карантин жанров: нераспознанные теги, отфильтрованные резолвером при парсинге
        // (они не попадают в Genres тайтлов). Таблица наполняется лениво, только в момент
        // парсинга — без фоновых таймеров, так что Idle Sleep не нарушается.
        group.MapGet("/genres/quarantine", async (
                [FromServices] UnknownGenreTagStore store,
                CancellationToken ct) =>
            Results.Ok(await store.GetTopAsync(UnknownGenreTagStore.DefaultTopLimit, ct)))
            .WithTags("Настройки / Settings")
            .WithSummary("Топ нераспознанных жанровых тегов (карантин)");

        group.MapDelete("/genres/quarantine", async (
            [FromServices] UnknownGenreTagStore store,
            CancellationToken ct) =>
        {
            await store.ClearAsync(ct);
            return Results.NoContent();
        })
            .WithTags("Настройки / Settings")
            .WithSummary("Очистить карантин жанровых тегов");

        // Единый портативный файл настроек settings.jsonc в каталоге данных: типизированный
        // снимок, атомарная запись с восстановлением комментариев и перенос между устройствами.
        group.MapGet("/unified", ([FromServices] IUnifiedSettingsService store) =>
            Results.Ok(store.Current))
            .WithTags("Настройки / Settings")
            .WithSummary("Полный снимок настроек из settings.jsonc");

        group.MapPut("/unified", async (
                TsundokuSettingsConfig request,
                [FromServices] IUnifiedSettingsService store,
                CancellationToken ct) =>
            {
                var result = await store.SaveAsync(request, ct);
                return result.TryGetValue(out var saved)
                    ? Results.Ok(saved)
                    : Results.BadRequest(new ApiErrorDetail(result.Error!.Message));
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Заменить весь файл настроек (валидация + атомарная запись settings.jsonc)");

        group.MapPatch("/unified", async (
                JsonElement request,
                HttpRequest httpRequest,
                [FromServices] IUnifiedSettingsService store,
                CancellationToken ct) =>
            {
                var mediaType = httpRequest.ContentType?.Split(';', 2)[0].Trim();
                var merge = string.Equals(mediaType, "application/merge-patch+json", StringComparison.OrdinalIgnoreCase);
                var result = await store.PatchAsync(request, merge, ct);
                return result.TryGetValue(out var saved)
                    ? Results.Ok(saved)
                    : Results.BadRequest(new ApiErrorDetail(result.Error!.Message));
            })
            .WithTags("Настройки / Settings")
            .Accepts<JsonElement>("application/json", "application/merge-patch+json")
            .WithSummary("Обновить секции настроек или отдельные поля через application/merge-patch+json");

        group.MapGet("/unified/raw", ([FromServices] IUnifiedSettingsService store) =>
            Results.Text(store.ReadRawText(), contentType: "application/json; charset=utf-8"))
            .WithTags("Настройки / Settings")
            .WithSummary("Выгрузить сам файл settings.jsonc (с комментариями) для переноса между устройствами");

        group.MapPost("/unified/import", async (
                HttpRequest request,
                [FromServices] IUnifiedSettingsService store,
                CancellationToken ct) =>
            {
                request.EnableBuffering();
                using var reader = new StreamReader(request.Body, Encoding.UTF8);
                var raw = await reader.ReadToEndAsync(ct);
                if (string.IsNullOrWhiteSpace(raw))
                {
                    return Results.BadRequest(new ApiErrorDetail("Тело запроса пустое: жду содержимое settings.jsonc."));
                }

                var result = await store.SaveRawAsync(raw, ct);
                return result.TryGetValue(out var saved)
                    ? Results.Ok(saved)
                    : Results.BadRequest(new ApiErrorDetail(result.Error!.Message));
            })
            .WithTags("Настройки / Settings")
            .WithSummary("Импортировать содержимое settings.jsonc (перенос настроек с другого устройства)");

        return app;
    }

    private static IResult InvalidStoragePath() => Results.ValidationProblem(new Dictionary<string, string[]>
    {
        ["customPath"] = ["Проверьте путь и права на запись. Убедитесь, что папку не использует другой сервер."]
    });

    internal static bool TryPrepareStorage(AppPaths.ResolvedStorageLayout target, bool isCurrentRoot = false)
    {
        // Recovery uses the absence of media and cover directories to detect interrupted moves.
        var journal = Path.Combine(target.RootDirectory, ".restore-" + Path.GetFileName(target.DatabaseFilePath));
        if (Path.Exists(Path.Combine(journal, "pending"))) return false;

        try
        {
            if (!CanUseDatabase(target.DatabaseFilePath, isCurrentRoot)) return false;
            foreach (var directory in new[] { target.RootDirectory, target.MediaDirectory, target.CoversDirectory, target.LogsDirectory })
            {
                Directory.CreateDirectory(directory);
                var probe = Path.Combine(directory, ".storage-probe-" + Guid.NewGuid().ToString("N"));
                using var stream = new FileStream(probe, FileMode.CreateNew, FileAccess.Write, FileShare.None, 1, FileOptions.DeleteOnClose);
                stream.WriteByte(0);
            }
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException)
        {
            return false;
        }
    }

    private static bool CanUseDatabase(string path, bool isCurrentRoot)
    {
        FileAttributes attributes;
        try
        {
            attributes = File.GetAttributes(path);
        }
        catch (Exception ex) when (ex is FileNotFoundException or DirectoryNotFoundException)
        {
            // A new library only needs the directory write probes.
            return true;
        }

        const FileAttributes unsupported = FileAttributes.Directory | FileAttributes.Device |
            FileAttributes.ReparsePoint | FileAttributes.ReadOnly;
        if ((attributes & unsupported) != 0) return false;

        // Check Windows ACLs without writing bytes or opening an active SQLite file.
        // On Unix, closing another descriptor can release process-wide SQLite locks.
        if (OperatingSystem.IsWindows() && !isCurrentRoot)
        {
            using var handle = File.OpenHandle(path, FileMode.Open, FileAccess.ReadWrite, FileShare.ReadWrite | FileShare.Delete);
        }
        return true;
    }

    private static bool HasMigrationData(AppPaths source, AppPaths.ResolvedStorageLayout target)
    {
        foreach (var db in new[] { target.DatabaseFilePath, Path.Combine(target.RootDirectory, Path.GetFileName(source.SearchCacheDbPath)) })
        {
            if (new[] { "", "-wal", "-shm", "-journal" }.Any(suffix => Path.Exists(db + suffix))) return true;
        }

        return new[] { ".secret.key", "settings.jsonc", "settings.schema.json", ".restore-" + Path.GetFileName(target.DatabaseFilePath) }
                .Any(name => Path.Exists(Path.Combine(target.RootDirectory, name)))
            || new[] { target.MediaDirectory, target.CoversDirectory, target.LogsDirectory,
                       Path.Combine(target.RootDirectory, Path.GetFileName(source.SearchImageCacheDirectory)) }
                .Any(path => Path.Exists(path) && (!Directory.Exists(path) ||
                    (File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0 ||
                    Directory.EnumerateFileSystemEntries(path).Any()));
    }

    private static void CopyDirectory(string source, string destination)
    {
        if (!Directory.Exists(source)) return;
        foreach (var (name, path) in BackupArchive.EnumerateAssets(source, "copy"))
        {
            var target = Path.Combine(destination, name["copy/".Length..]);
            Directory.CreateDirectory(Path.GetDirectoryName(target)!);
            using var input = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            using var output = new FileStream(target, FileMode.CreateNew, FileAccess.Write, FileShare.None);
            input.CopyTo(output);
            output.Flush(flushToDisk: true);
        }
    }

    private static async Task<IResult> DetectSocialLibSessionAsync(
        [FromServices] ISaveSourceKeyHandler saveKey,
        [FromServices] IHttpClientFactory httpClientFactory,
        CancellationToken ct)
    {
        var session = await BrowserSessionDetector.TryDetectSessionAsync(ct);
        if (session is null)
        {
            return Results.NotFound(new MangalibSessionResponse(
                Success: false,
                UserId: null,
                Username: null,
                Source: null,
                Message: "Сессия SocialLib в браузерах не найдена. Войдите на lib.social в браузере и повторите попытку."));
        }

        await saveKey.HandleAsync(
            new SaveSourceKeyCommand("sociallib", session.Token), ct);
        var saved = await saveKey.HandleAsync(
            new SaveSourceKeyCommand(ImportOnlyKeySources.MangaLib, session.Token), ct);
        if (!saved.TryGetValue(out var savedValue))
        {
            return Results.BadRequest(new ApiErrorDetail(
                saved.Error?.Message ?? "Не удалось сохранить токен."));
        }

        var resolvedUserId = session.UserId > 0
            ? session.UserId
            : savedValue.UserId is > 0
                ? savedValue.UserId
                : await BrowserSessionDetector.ResolveSocialLibUserIdAsync(
                    httpClientFactory.CreateClient("Import"), session.Token, ct);

        return Results.Ok(new MangalibSessionResponse(
            Success: savedValue.Success,
            UserId: resolvedUserId is > 0 ? resolvedUserId : null,
            Username: session.Username,
            Source: "browser",
            Message: null));
    }

    /// <summary>
    /// Simkl's browser-session pickup. The token is bound to <see cref="ImportOnlyKeySources.SimklSession"/>,
    /// not to the provider's own key slot: that slot holds the public client_id, which Simkl Auth V2
    /// requires on every request even when the Bearer is present.
    /// </summary>
    private static async Task<IResult> DetectSimklSessionAsync(
        [FromServices] ISaveSourceKeyHandler saveKey,
        CancellationToken ct)
    {
        var session = await BrowserSessionDetector.TryDetectSimklSessionAsync(ct);
        if (session is null)
        {
            return Results.NotFound(new MangalibSessionResponse(
                Success: false,
                UserId: null,
                Username: null,
                Source: null,
                Message: "Сессия Simkl в браузерах не найдена. Войдите на simkl.com в браузере и повторите попытку."));
        }

        var saved = await saveKey.HandleAsync(
            new SaveSourceKeyCommand(ImportOnlyKeySources.SimklSession, session.Token), ct);
        if (!saved.TryGetValue(out var savedValue))
        {
            return Results.BadRequest(new ApiErrorDetail(
                saved.Error?.Message ?? "Не удалось сохранить токен."));
        }

        return Results.Ok(new MangalibSessionResponse(
            Success: savedValue.Success,
            UserId: session.UserId > 0 ? session.UserId : null,
            Username: session.Username,
            Source: "browser",
            Message: null));
    }
}

public sealed record OfflineModeResponse(bool OfflineMode, bool HasDatabases);
public sealed record UpdateOfflineModeRequest(bool OfflineMode);
public sealed record StorageRequest(string Mode, string? CustomPath, bool MigrateExistingData);
public sealed record AppSettingsDto(string LaunchMode, string CloseAction, string? FranchiseCountingMode = null);
public sealed record ToggleSourceRequest(bool Enabled);
public sealed record UpdateKeyRequest(string? ApiKey);

/// <summary>AOT-safe response for the franchise rescan: anonymous types have no source-gen JSON
/// metadata, so the first click on "Пересканировать франшизы" died in the serializer under
/// NativeAOT before this record replaced it.</summary>

/// <summary>
/// One flat library row in the privacy-first export. The column names are exactly the aliases
/// CustomImportParser matches case-insensitively, so a downloaded file re-imports without edits.
/// </summary>
public sealed record LibraryExportItemDto(
    string Title,
    string? OriginalTitle,
    string? RomajiTitle,
    string Type,
    string Status,
    int? Score,
    int? Progress,
    int? TotalCount,
    string? Author,
    string? Studio,
    int? ReleaseYear,
    string? ReleaseDate,
    string? Genres,
    string? Notes,
    string? ExternalSource,
    string? ExternalId);

/// <summary>Projects typed media entities onto the flat import-compatible export rows.</summary>
public static class LibraryExportMapper
{
    public static LibraryExportItemDto ToExportDto(MediaItem item) => new(
        Title: item.Title,
        OriginalTitle: item.OriginalTitle,
        RomajiTitle: item switch
        {
            Manga manga => manga.RomajiTitle,
            TvShow show => show.RomajiTitle,
            Movie movie => movie.RomajiTitle,
            _ => null,
        },
        Type: ToTypeName(item),
        Status: ToStatusName(item.Status),
        Score: item.Score,
        Progress: item switch
        {
            Manga manga => manga.CurrentChapter,
            Book book => book.CurrentPage,
            TvShow show => show.TotalEpisodesWatched,
            VideoGame game => game.HoursPlayed,
            _ => null,
        },
        TotalCount: item switch
        {
            Manga manga => manga.TotalChapters,
            Book book => book.TotalPages > 0 ? book.TotalPages : null,
            TvShow show => show.TotalEpisodesCount > 0 ? show.TotalEpisodesCount : null,
            _ => null,
        },
        Author: item switch
        {
            Manga manga => manga.Author,
            Book book => string.IsNullOrWhiteSpace(book.Author) ? null : book.Author,
            _ => null,
        },
        Studio: item switch
        {
            TvShow show => show.Studio,
            Movie movie => movie.Studio,
            VideoGame game => game.Studio,
            _ => null,
        },
        ReleaseYear: item.ReleaseYear,
        ReleaseDate: item.ReleaseDate?.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
        Genres: item.Genres,
        Notes: item.Notes,
        ExternalSource: item.ExternalSource,
        ExternalId: item.ExternalId);

    private static string ToTypeName(MediaItem item) => item switch
    {
        VideoGame => "game",
        Book => "book",
        Manga => "manga",
        Movie => "movie",
        // "anime" is not a stored media type: it round-trips through the import parser back to
        // a TvShow carrying the IsAnime flag, so it must not collapse into "tvshow".
        TvShow { IsAnime: true } => "anime",
        TvShow => "tvshow",
        _ => throw new InvalidOperationException($"Unsupported media item '{item.GetType().Name}'."),
    };

    private static string ToStatusName(MediaStatus status) => status switch
    {
        MediaStatus.InProgress => "in_progress",
        MediaStatus.Completed => "completed",
        MediaStatus.OnHold => "on_hold",
        MediaStatus.Dropped => "dropped",
        _ => "planned",
    };

    /// <summary>Serialises rows as RFC 4180 CSV: CRLF line breaks, quote-doubling, UTF-8 BOM.</summary>
    public static string ToCsv(List<LibraryExportItemDto> items)
    {
        var sb = new StringBuilder();
        sb.Append('\uFEFF');
        sb.Append(
            "title,originalTitle,romajiTitle,type,status,score,progress,totalCount,author,studio," +
            "releaseYear,releaseDate,genres,notes,externalSource,externalId\r\n");
        foreach (var item in items)
        {
            sb.Append(EscapeCsvField(item.Title)).Append(',')
                .Append(EscapeCsvField(item.OriginalTitle)).Append(',')
                .Append(EscapeCsvField(item.RomajiTitle)).Append(',')
                .Append(EscapeCsvField(item.Type)).Append(',')
                .Append(EscapeCsvField(item.Status)).Append(',')
                .Append(EscapeCsvField(item.Score)).Append(',')
                .Append(EscapeCsvField(item.Progress)).Append(',')
                .Append(EscapeCsvField(item.TotalCount)).Append(',')
                .Append(EscapeCsvField(item.Author)).Append(',')
                .Append(EscapeCsvField(item.Studio)).Append(',')
                .Append(EscapeCsvField(item.ReleaseYear)).Append(',')
                .Append(EscapeCsvField(item.ReleaseDate)).Append(',')
                .Append(EscapeCsvField(item.Genres)).Append(',')
                .Append(EscapeCsvField(item.Notes)).Append(',')
                .Append(EscapeCsvField(item.ExternalSource)).Append(',')
                .Append(EscapeCsvField(item.ExternalId))
                .Append("\r\n");
        }

        return sb.ToString();
    }

    private static string EscapeCsvField(object? value)
    {
        var text = value?.ToString() ?? "";
        var mustQuote = text.Contains(',') || text.Contains('"') || text.Contains('\r') || text.Contains('\n');
        if (!mustQuote)
        {
            return text;
        }

        return $"\"{text.Replace("\"", "\"\"")}\"";
    }
}
