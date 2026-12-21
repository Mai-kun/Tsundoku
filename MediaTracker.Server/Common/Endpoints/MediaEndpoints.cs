using MediaTracker.Server.Common.Http;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using MediaTracker.Server.Features.External.EnrichMetadata;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.External.RelinkMedia;
using MediaTracker.Server.Features.History.ClearHistory;
using MediaTracker.Server.Features.History.DeleteHistoryEvent;
using MediaTracker.Server.Features.History.GetHistoryEvents;
using MediaTracker.Server.Features.Media.CreateMedia;
using MediaTracker.Server.Features.Media.DeleteMedia;
using MediaTracker.Server.Features.Media.GetMediaDetail;
using MediaTracker.Server.Features.Media.GetCreatorSummary;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.GetRecommendations;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.LinkedSources;
using MediaTracker.Server.Features.Media.ManageAttachments;
using MediaTracker.Server.Features.Media.ManageCovers;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Media.PendingMatches;
using MediaTracker.Server.Features.Media.UpdateMedia;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Features.Media.UpdateProgress;
using MediaTracker.Server.Features.Media.UpdateStatus;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;

namespace MediaTracker.Server.Common.Endpoints;

public static class MediaEndpoints
{
    public static IEndpointRouteBuilder MapMediaEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/media");
        var imports = group.MapGroup("/import").RequireRateLimiting("imports");

        group.MapGet("/cycle-chronicle", (
            int? offset, int? limit, [FromServices] CycleChronicleService service, CancellationToken ct) =>
            service.ReadAsync(offset ?? 0, limit ?? 100, ct).ToOk())
            .WithTags("Медиатека / Media")
            .Produces<CycleChroniclePage>()
            .Produces<ApiErrorDetail>(StatusCodes.Status400BadRequest);

        group.MapGet("/cycle-stats", (
            int? year, int? month, [FromServices] CycleStatsService service, CancellationToken ct) =>
            service.ReadAsync(year, month, ct).ToOk())
            .WithTags("Медиатека / Media")
            .Produces<CycleStats>()
            .Produces<ApiErrorDetail>(StatusCodes.Status400BadRequest);

        group.MapGet("/{id:guid}/cycles", (
            Guid id, int? offset, int? limit, [FromServices] CycleService service, CancellationToken ct) =>
            service.ReadAsync(id, offset ?? 0, limit ?? 20, ct).ToOk())
            .WithTags("Медиатека / Media")
            .Produces<CyclePage>()
            .Produces<ApiErrorDetail>(StatusCodes.Status400BadRequest)
            .Produces<ApiErrorDetail>(StatusCodes.Status404NotFound)
            .Produces<ApiErrorDetail>(StatusCodes.Status409Conflict);

        group.MapPost("/{id:guid}/cycles", (
            Guid id, StartCycleRequest request, [FromServices] CycleService service, CancellationToken ct) =>
            service.StartAsync(id, request, ct).ToOk())
            .WithTags("Медиатека / Media")
            .Produces<CyclePage>()
            .Produces<ApiErrorDetail>(StatusCodes.Status400BadRequest)
            .Produces<ApiErrorDetail>(StatusCodes.Status404NotFound)
            .Produces<ApiErrorDetail>(StatusCodes.Status409Conflict);

        group.MapPatch("/{id:guid}/cycles/{cycleId:guid}", (
            Guid id, Guid cycleId, CorrectCycleRequest request, [FromServices] CycleService service, CancellationToken ct) =>
            service.CorrectAsync(id, cycleId, request, ct).ToOk())
            .WithTags("Медиатека / Media")
            .Produces<CyclePage>()
            .Produces<ApiErrorDetail>(StatusCodes.Status400BadRequest)
            .Produces<ApiErrorDetail>(StatusCodes.Status404NotFound)
            .Produces<ApiErrorDetail>(StatusCodes.Status409Conflict);

        group.MapPost("/{id:guid}/cycles/{cycleId:guid}/remove", (
            Guid id, Guid cycleId, RemoveCycleRequest request, [FromServices] CycleService service, CancellationToken ct) =>
            service.RemoveAsync(id, cycleId, request, ct).ToOk())
            .WithTags("Медиатека / Media")
            .Produces<CyclePage>()
            .Produces<ApiErrorDetail>(StatusCodes.Status400BadRequest)
            .Produces<ApiErrorDetail>(StatusCodes.Status404NotFound)
            .Produces<ApiErrorDetail>(StatusCodes.Status409Conflict);

        // Per-title external source bindings ("Внешние источники" panel).
        app.MapLinkedSourcesEndpoints();

        imports.MapPost("/preview", async (
            HttpRequest httpRequest,
            [FromServices] ImportMediaHandler handler,
            CancellationToken ct) =>
        {
            try
            {
                if (httpRequest.HasFormContentType)
                {
                    var form = await httpRequest.ReadFormAsync(ct);
                    var provider = CoverEndpointHelpers.ReadFormValue(form, "provider") ?? string.Empty;
                    var file = form.Files["file"] ?? form.Files.FirstOrDefault();

                    MediaStatus? parsedStatus = null;
                    var rawFolderStatus = CoverEndpointHelpers.ReadFormValue(form, "customFolderStatus");
                    if (!string.IsNullOrWhiteSpace(rawFolderStatus) &&
                        Enum.TryParse<MediaStatus>(rawFolderStatus, true, out var parsed))
                    {
                        parsedStatus = parsed;
                    }

                    var createCustomLists = string.Equals(
                        CoverEndpointHelpers.ReadFormValue(form, "createCustomLists"),
                        "true",
                        StringComparison.OrdinalIgnoreCase);

                    if (file is not null)
                    {
                        var filePreview = await handler.PreviewFileAsync(new ImportFileRequest(
                            file,
                            provider,
                            CreateCustomLists: createCustomLists,
                            CustomFolderStatus: parsedStatus,
                            CustomFolderConfigs: CoverEndpointHelpers.ReadFormValue(form, "customFolderConfigs"),
                            StatusIds: CoverEndpointHelpers.ReadFormValue(form, "statusIds")?
                                .Split(',', StringSplitOptions.RemoveEmptyEntries)
                                .Select(value => int.TryParse(value, out var code) ? code : 0)
                                .Where(code => code is >= 1 and <= 6)
                                .ToArray()), ct);
                        return filePreview.TryGetValue(out var fp)
                            ? Results.Ok(fp)
                            : Results.BadRequest(new ApiErrorDetail(filePreview.Error?.Message ?? "Preview failed."));
                    }

                    var formReq = new ImportPreviewRequest(
                        Provider: provider,
                        Username: CoverEndpointHelpers.ReadFormValue(form, "username"),
                        ProfileUrlOrId: CoverEndpointHelpers.ReadFormValue(form, "profileUrlOrId"),
                        BearerToken: CoverEndpointHelpers.ReadFormValue(form, "bearerToken"),
                        Category: CoverEndpointHelpers.ReadFormValue(form, "category"),
                        SteamId: CoverEndpointHelpers.ReadFormValue(form, "steamId"),
                        ProfileUrl: CoverEndpointHelpers.ReadFormValue(form, "profileUrl"),
                        SteamApiKey: CoverEndpointHelpers.ReadFormValue(form, "steamApiKey"),
                        CreateCustomLists: createCustomLists,
                        CustomFolderStatus: parsedStatus,
                        CustomFolderConfigs: CoverEndpointHelpers.ReadFormValue(form, "customFolderConfigs"),
                        Content: CoverEndpointHelpers.ReadFormValue(form, "content"),
                        FileName: CoverEndpointHelpers.ReadFormValue(form, "fileName"));
                    var formPreview = await handler.PreviewAsync(formReq, ct);
                    return formPreview.TryGetValue(out var formDto)
                        ? Results.Ok(formDto)
                        : Results.BadRequest(new ApiErrorDetail(formPreview.Error?.Message ?? "Preview failed."));
                }

                var body = await httpRequest.ReadFromJsonAsync(
                    AppJsonSerializerContext.Default.ImportPreviewRequest,
                    cancellationToken: ct);
                if (body is null || string.IsNullOrWhiteSpace(body.Provider))
                {
                    return Results.BadRequest(new ApiErrorDetail("Provider is required."));
                }

                var preview = await handler.PreviewAsync(body, ct);
                return preview.TryGetValue(out var dto)
                    ? Results.Ok(dto)
                    : Results.BadRequest(new ApiErrorDetail(preview.Error?.Message ?? "Preview failed."));
            }
            catch (FormatException error) { return Results.BadRequest(new ApiErrorDetail(error.Message)); }
            catch (HttpRequestException error) { return Results.BadRequest(new ApiErrorDetail($"Import preview request failed: {error.Message}")); }
            catch (TaskCanceledException) when (!ct.IsCancellationRequested) { return Results.BadRequest(new ApiErrorDetail("External provider request timed out. Please try again.")); }
        }).DisableAntiforgery()
        .WithTags("Импорт / Import")
        .Produces<ImportPreviewResponseDto>()
        .Produces<ApiErrorDetail>(StatusCodes.Status400BadRequest)
        .Produces(StatusCodes.Status429TooManyRequests)
        .DescribeTokenAccess("A token must have write permission.")
        .WithSummary("Предпросмотр импорта из любого источника (9 провайдеров)")
        .WithDescription("Парсит файл или профиль (AniList, MangaLib/SocialLib, MAL, Shikimori, Steam, Letterboxd, Goodreads, Anixart, Custom) без записи в БД, возвращает список с SourceListName и IsExistingInLibrary.");

        imports.MapPost("/commit", async (
            ImportCommitRequest request,
            [FromServices] ImportMediaHandler handler,
            CancellationToken ct) =>
        {
            try
            {
                return Results.Ok(await handler.CommitAsync(request, ct));
            }
            catch (FormatException error) { return Results.BadRequest(new ApiErrorDetail(error.Message)); }
        })
        .WithTags("Импорт / Import")
        .Produces<ImportResultDto>()
        .Produces<ApiErrorDetail>(StatusCodes.Status400BadRequest)
        .Produces(StatusCodes.Status429TooManyRequests)
        .DescribeTokenAccess("A token must have write permission.")
        .WithSummary("Подтверждение и сохранение выбранных элементов импорта")
        .WithDescription("Принимает отмеченные пользователем элементы предпросмотра и сохраняет их в библиотеку с фоновым обогащением.");

        imports.MapPost("/file", async (
            [FromForm] IFormFile file, [FromForm] string provider, [FromForm] bool? skipDuplicates,
            [FromForm] Guid? targetListId, [FromForm] string? newListName,
            [FromForm] bool? createCustomLists, [FromForm] string? customFolderStatus,
            [FromForm] string? customFolderConfigs,
            [FromServices] ImportMediaHandler handler, CancellationToken ct) =>
        {
            try
            {
                MediaStatus? parsedStatus = null;
                if (!string.IsNullOrWhiteSpace(customFolderStatus) &&
                    Enum.TryParse<MediaStatus>(customFolderStatus, true, out var parsed))
                {
                    parsedStatus = parsed;
                }

                return Results.Ok(await handler.ImportFileAsync(new ImportFileRequest(
                    file,
                    provider,
                    skipDuplicates ?? true,
                    targetListId,
                    newListName,
                    createCustomLists ?? false,
                    parsedStatus,
                    customFolderConfigs), ct));
            }
            catch (FormatException error) { return Results.BadRequest(new ApiErrorDetail(error.Message)); }
            catch (HttpRequestException error) { return Results.BadRequest(new ApiErrorDetail($"Steam request failed: {error.Message}")); }
        }).DisableAntiforgery()
        .WithTags("Импорт / Import")
        .Produces<ImportResultDto>()
        .Produces<ApiErrorDetail>(StatusCodes.Status400BadRequest)
        .Produces(StatusCodes.Status429TooManyRequests)
        .DescribeTokenAccess("A token must have write permission.")
        .WithSummary("Пакетный импорт из файла")
        .WithDescription("Поддерживает форматы MAL/Shikimori (XML/JSON), Letterboxd (CSV), Goodreads (CSV), Steam (JSON), MangaLib (JSON/CSV), Anixart (CSV) и Custom (JSON/CSV).");

        imports.MapPost("/steam", async (
            SteamImportRequest request, [FromServices] ImportMediaHandler handler, CancellationToken ct) =>
        {
            try { return Results.Ok(await handler.ImportSteamAsync(request, ct)); }
            catch (FormatException error) { return Results.BadRequest(new ApiErrorDetail(error.Message)); }
            catch (HttpRequestException error) { return Results.BadRequest(new ApiErrorDetail($"Steam request failed: {error.Message}")); }
        })
        .WithTags("Импорт / Import")
        .WithSummary("Импорт игр по профилю SteamID");

        imports.MapPost("/anilist-profile", async (
            AniListProfileRequest request, [FromServices] ImportMediaHandler handler, CancellationToken ct) =>
        {
            try
            {
                var result = await handler.ImportAniListProfileAsync(request, ct);
                return result.TryGetValue(out var imported)
                    ? Results.Ok(imported)
                    : Results.BadRequest(new ApiErrorDetail(result.Error?.Message ?? "Import failed."));
            }
            catch (FormatException error) { return Results.BadRequest(new ApiErrorDetail(error.Message)); }
            catch (HttpRequestException error) { return Results.BadRequest(new ApiErrorDetail($"AniList request failed: {error.Message}")); }
        })
        .WithTags("Импорт / Import")
        .WithSummary("Импорт аниме и манги по никнейму AniList");

        imports.MapPost("/mangalib-profile", async (
            MangaLibProfileRequest request, [FromServices] ImportMediaHandler handler, CancellationToken ct) =>
        {
            try
            {
                var result = await handler.ImportMangaLibProfileAsync(request, ct);
                return result.TryGetValue(out var imported)
                    ? Results.Ok(imported)
                    : Results.BadRequest(new ApiErrorDetail(result.Error?.Message ?? "Import failed."));
            }
            catch (FormatException error) { return Results.BadRequest(new ApiErrorDetail(error.Message)); }
            catch (HttpRequestException error) { return Results.BadRequest(new ApiErrorDetail($"SocialLib request failed: {error.Message}")); }
        })
        .WithTags("Импорт / Import")
        .WithSummary("Импорт закладок по профилю SocialLib (MangaLib / AnimeLib / RanobeLib и др.)");

        group.MapGet("/import/dump/{fileName}", (string fileName, [FromServices] AppPaths appPaths) =>
        {
            var file = SocialLibDumps.Find(appPaths.DataDirectory, fileName);
            if (file is null) return Results.NotFound();
            return Results.File(file.FullName, contentType: "application/json", fileDownloadName: file.Name);
        })
        .WithTags("Импорт / Import")
        .WithSummary("Скачать копию закладок (.json)");

        group.MapGet("/import/sociallib/latest-dump", ([FromServices] AppPaths appPaths) =>
        {
            var file = SocialLibDumps.Find(appPaths.DataDirectory);
            if (file is null) return Results.NotFound();
            return Results.File(file.FullName, contentType: "application/json", fileDownloadName: file.Name);
        })
        .WithTags("Импорт / Import")
        .WithSummary("Скачать последний дамп закладок SocialLib (.json)");


        group.MapGet("/", async (
                [FromServices] IGetMediaListHandler handler,
                [FromServices] INavigationCategoriesService navigationCategories,
                HttpContext httpContext,
                string? type,
                MediaStatus? status,
                bool? isAnime,
                string? search,
                string? sortBy,
                string? sortOrder,
                int? limit,
                int? offset,
                string? sub,
                bool? includeGroupMembers,
                string? source,
                bool? includeSearchFields,
                CancellationToken ct) =>
            {
                // Неизвестная вынесенная категория — честный 404, а не пустая выборка.
                if (!string.IsNullOrWhiteSpace(sub) && navigationCategories.Find(sub) is null)
                {
                    return Results.NotFound(new ApiErrorDetail($"Navigation subcategory '{sub}' is not configured."));
                }

                var (items, totalCount) = await handler.HandleWithCountAsync(
                    new GetMediaListQuery(type, status, isAnime, search, sortBy, sortOrder, limit, offset, sub,
                        includeGroupMembers, source, includeSearchFields == true),
                    ct);

                // True DB-side total behind the limit/offset window, so the UI can
                // show "Всего: N (показано M)" instead of a truncated list length.
                httpContext.Response.Headers["X-Total-Count"] = totalCount.ToString();

                return Results.Ok(items);
            })
            .WithTags("Медиатека / Media")
            .WithSummary("Список тайтлов медиатеки")
            .WithDescription("Возвращает плоский список медиа с фильтрами по типу, статусу, аниме-признаку, подкатегории (sub) и внешнему источнику (source), текстовым поиском и сортировкой.");

        group.MapGet("/stats", ([FromServices] IGetMediaStatsHandler handler, CancellationToken ct) =>
            handler.HandleAsync(ct).ToOk())
            .RequireRateLimiting("statistics")
            .WithTags("Аналитика / Stats")
            .WithSummary("Базовая статистика медиатеки");

        group.MapGet("/stats/advanced", (
                [FromQuery] string? scope,
                [FromServices] IGetMediaStatsHandler handler,
                CancellationToken ct) =>
            handler.HandleAdvancedAsync(scope, ct).ToOk())
            .RequireRateLimiting("statistics")
            .WithTags("Аналитика / Stats")
            .WithSummary("Продвинутая аналитика, стрик и тепловая карта");

        group.MapGet("/stats/taste-profile", (
                [FromQuery] string? scope,
                [FromServices] IGetMediaStatsHandler handler,
                CancellationToken ct) =>
            handler.HandleTasteProfileAsync(scope, ct).ToOk())
            .RequireRateLimiting("statistics")
            .WithTags("Аналитика / Stats")
            .WithSummary("Психологический профиль вкуса")
            .WithDescription("Возвращает культурный архетип, SVG-радар жанров, синдром потерянного времени, критический диссонанс и анатомию дропа.");

        group.MapGet("/creator-summary", (
                string name,
                string role,
                Guid? excludeId,
                [FromServices] IGetCreatorSummaryHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(name, role, excludeId, ct))
            .WithTags("Медиатека / Media")
            .WithSummary("Сводка по автору или создателю")
            .WithDescription("Возвращает список работ автора или создателя в медиатеке.");

        group.MapGet("/{id:guid}", (
                Guid id,
                [FromServices] IGetMediaDetailHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new GetMediaDetailQuery(id), ct).ToOk())
            .WithTags("Медиатека / Media")
            .WithSummary("Детальная карточка тайтла")
            .WithDescription("Возвращает полную карточку со всеми метаданными, синопсисом, сезонами, томами, ачивками и связями.");

        group.MapPost("/", async (
            CreateMediaRequest request,
            [FromServices] ICreateMediaHandler handler,
            CancellationToken ct) =>
        {
            var result = await handler.HandleAsync(new CreateMediaCommand(request), ct);

            if (!result.TryGetValue(out var created))
            {
                return HttpResultMapper.Problem(result.Error!);
            }

            return Results.Created($"/api/media/{created.Id}", created);
        })
        .WithTags("Медиатека / Media")
        .WithSummary("Создать тайтл вручную");

        group.MapPut("/{id:guid}", (
                Guid id,
                UpdateMediaRequest request,
                [FromServices] IUpdateMediaHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new UpdateMediaCommand(id, request), ct).ToOk())
            .WithTags("Медиатека / Media")
            .WithSummary("Обновить метаданные тайтла")
            .WithDescription("Обновляет поля тайтла (название, оценка, личные заметки, цитаты, платформа, детальный рейтинг).");

        group.MapPatch("/{id:guid}/cover-blur", async (
                Guid id, SetCoverBlurRequest request, [FromServices] AppDbContext db, CancellationToken ct) =>
            {
                if (!request.HasOverride)
                    return Results.BadRequest(new ApiErrorDetail("isCoverBlurred is required. Use null to inherit the source default."));

                var (updated, source) = await db.SetMediaCoverBlurAsync(id, request.IsCoverBlurred, ct);
                if (!updated)
                    return Results.NotFound(new ApiErrorDetail($"Media item '{id}' was not found."));

                MediaListCache.Invalidate();
                var effectiveBlur = request.IsCoverBlurred
                    ?? CoverBlurSettings.IsSourceBlurred(source, await CoverBlurSettings.ReadAsync(db, ct));
                return Results.Ok(new CoverBlurStateDto(effectiveBlur, request.IsCoverBlurred));
            })
            .Produces<CoverBlurStateDto>()
            .WithTags("Медиатека / Media")
            .WithSummary("Размытие обложки тайтла")
            .WithDescription("Значение null восстанавливает настройку источника.");

        group.MapPut("/{id:guid}/status", (
                Guid id,
                UpdateStatusRequest request,
                [FromServices] IUpdateStatusHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new UpdateStatusCommand(id, request.Status, request.DropReason, request.DropNotes, request.CycleToken), ct).ToNoContent())
            .WithTags("Медиатека / Media")
            .WithSummary("Сменить статус тайтла")
            .WithDescription("Меняет статус (0: Planned, 1: InProgress, 2: Completed, 3: OnHold, 4: Dropped). Поддерживает опциональные причину и заметку дропа.");

        group.MapPut("/{id:guid}/progress", (
                Guid id,
                UpdateProgressRequest request,
                [FromServices] IUpdateProgressHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new UpdateProgressCommand(id, request.CurrentProgress, request.BookUnit, request.CycleToken), ct).ToNoContent())
            .WithTags("Медиатека / Media")
            .WithSummary("Обновить прогресс (страницы, главы, часы)")
            .WithDescription("Принимает абсолютное число: текущую страницу книги, главу манги или наигранные часы игры. Фиксирует событие в истории.");

        // Safe-merge: the client sends fillMissing when the user picked "keep my edits" in the
        // refresh dialog, which turns the overwrite into a gap fill.
        group.MapPost("/{id:guid}/refresh", async (
                Guid id,
                [FromBody] RefreshMetadataRequest? request,
                [FromServices] IRefreshMetadataHandler handler,
                HttpResponse response,
                CancellationToken ct) =>
            {
                var command = new RefreshMetadataCommand(id, request?.FillMissing ?? false);
                var result = await handler.HandleAsync(command, ct).ToOk();
                if (command.EnqueuedJobId is { } jobId)
                    response.Headers["X-Job-Id"] = jobId.ToString("D");
                return result;
            })
            .WithTags("Медиатека / Media")
            .WithSummary("Обновить все метаданные из внешнего источника")
            .WithDescription("Запускает фоновую задачу обновления постера, дат, синопсиса, каста сэйю, трейлера и связей франшизы.");

        // Enrich metadata: same gap-fill rules, but the source is the one the user picked in the dialog
        // rather than whatever the row was originally matched on.
        group.MapPost("/{id:guid}/enrich", (
                Guid id,
                [FromBody] EnrichMetadataRequest? request,
                [FromServices] IEnrichMetadataHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(
                new EnrichMetadataCommand(id, request?.Source),
                ct).ToOk())
            .WithTags("Медиатека / Media")
            .WithSummary("Дополнить пустые поля тайтла")
            .WithDescription("Фоново заполняет только пустые поля из выбранного провайдера без перезаписи существующих данных.");

        // Re-link: point an existing row at another provider's entity (Kinopoisk -> TMDb).
        group.MapPost("/{id:guid}/relink", (
                Guid id,
                RelinkMediaRequest request,
                [FromServices] IRelinkMediaHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new RelinkMediaCommand(id, request), ct).ToOk())
            .WithTags("Медиатека / Media")
            .WithSummary("Сменить внешний источник (Re-link)")
            .WithDescription("Принудительно перепривязывает тайтл к другому провайдеру по указанному ExternalId.");

        // Ambiguous import matches: the enrichment job parked rows here (NeedsReview) for the user to
        // confirm, skip or resolve by hand. There is no {id:guid} to collide with, since that route
        // is guid-constrained and these literals are not.
        group.MapGet("/pending-matches", async (
                [FromServices] IGetPendingMatchesHandler handler,
                CancellationToken ct) =>
            Results.Ok(await handler.HandleAsync(ct)))
            .WithTags("Медиатека / Media")
            .WithSummary("Тайтлы, ожидающие подтверждения совпадения")
            .WithDescription("Все строки библиотеки в статусе NeedsReview: что импортировано и какие кандидаты нашлись.");

        // Duplicate guard for the add flow: run before createMedia so the same title coming from a
        // second provider (Shikimori after AniList) asks instead of silently forking the row.
        group.MapPost("/duplicates/check", async (
                [FromBody] Features.Media.FindDuplicates.FindDuplicatesQuery query,
                [FromServices] Features.Media.FindDuplicates.IFindDuplicatesHandler handler,
                CancellationToken ct) =>
            Results.Ok(await handler.HandleAsync(query, ct)))
            .WithTags("Медиатека / Media")
            .WithSummary("Найти возможные дубликаты тайтла в библиотеке")
            .WithDescription("Сравнивает все варианты названия и базовые корни с существующими строками; возвращает кандидатов с причиной совпадения.");

        group.MapPost("/{id:guid}/resolve-match", (
                Guid id,
                ResolveMatchRequest request,
                [FromServices] IResolveMatchHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new ResolveMatchCommand(id, request), ct).ToOk())
            .WithTags("Медиатека / Media")
            .WithSummary("Подтвердить совпадение из списка кандидатов")
            .WithDescription("Скачивает полные данные выбранного кандидата, применяет метаданные (прогресс и оценка не трогаются) и возвращает обновлённый тайтл.");

        group.MapPost("/resolve-all-by-priority", async (
                [FromServices] IResolveAllByPriorityHandler handler,
                CancellationToken ct) =>
            Results.Ok(await handler.HandleAsync(ct)))
            .WithTags("Медиатека / Media")
            .WithSummary("Выбрать первого кандидата во всех спорных тайтлах")
            .WithDescription("Для каждого NeedsReview тайтла берёт лучшего кандидата, ставит Syncing и запускает фоновое обогащение; возвращает число выбранных строк.");

        group.MapPost("/{id:guid}/dismiss-match", async (
                Guid id,
                [FromServices] IDismissMatchHandler handler,
                CancellationToken ct) =>
            await handler.HandleAsync(new DismissMatchCommand(id), ct)
                ? Results.NoContent()
                : Results.NotFound(new ApiErrorDetail($"Media item '{id}' was not found.")))
            .WithTags("Медиатека / Media")
            .WithSummary("Оставить тайтл без привязки")
            .WithDescription("Убирает спорных кандидатов и возвращает тайтл в статус Ready без изменения данных.");

        // Duplicate-conflict verdict "merge": the review row's sources, ratings and gaps join the
        // existing title and the duplicate row is deleted, so the library keeps one card.
        group.MapPost("/{existingId:guid}/merge-duplicate/{newId:guid}", (
                Guid existingId,
                Guid newId,
                [FromServices] IMergeDuplicateHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new MergeDuplicateCommand(existingId, newId), ct).ToOk())
            .WithTags("Медиатека / Media")
            .WithSummary("Объединить дубликат с существующим тайтлом")
            .WithDescription("Переносит внешние источники, рейтинги и недостающие данные дубликата в существующий тайтл и удаляет дубликат из библиотеки.");

        group.MapPost("/dismiss-all-matches", async (
                [FromServices] IDismissAllMatchesHandler handler,
                CancellationToken ct) =>
            Results.Ok(new DismissedCount(await handler.HandleAsync(ct))))
            .WithTags("Медиатека / Media")
            .WithSummary("Отклонить все спорные совпадения разом")
            .WithDescription("Переводит все NeedsReview тайтлы в Ready и очищает их списки кандидатов.");

        // Recommendations live on the row, so this one endpoint both fetches and replays: a call inside the
        // 30-day window is answered from SQLite without the provider being contacted at all.
        group.MapPost("/{id:guid}/recommendations", (
                Guid id,
                string? source,
                bool? forceRefresh,
                [FromServices] IGetRecommendationsHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(
                new GetRecommendationsCommand(id, source, forceRefresh ?? false),
                ct).ToOk())
            .WithTags("Медиатека / Media")
            .WithSummary("Получить персональные рекомендации для тайтла");

        group.MapDelete("/{id:guid}", (
                Guid id,
                [FromServices] IDeleteMediaHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new DeleteMediaCommand(id), ct).ToNoContent())
            .WithTags("Медиатека / Media")
            .WithSummary("Удалить тайтл и его ассеты");

        // Cover gallery: one POST accepts both a JSON body (add by URL) and a multipart form (upload
        // a file), because the modal's two input paths share the same "add a variant" verb.
        group.MapPost("/{id:guid}/covers", async (
                Guid id,
                HttpRequest httpRequest,
                [FromServices] ICoverManager coverManager,
                CancellationToken ct) =>
        {
            if (httpRequest.HasFormContentType)
            {
                var form = await httpRequest.ReadFormAsync(ct);
                var file = form.Files["file"] ?? form.Files.FirstOrDefault();
                if (file is null || file.Length == 0)
                {
                    return CoverEndpointHelpers.BadCoverRequest("The multipart form must contain a non-empty 'file'.");
                }

                var source = CoverEndpointHelpers.ReadFormValue(form, "source");
                var setAsActive = string.Equals(CoverEndpointHelpers.ReadFormValue(form, "setAsActive"), "true", StringComparison.OrdinalIgnoreCase);
                return await coverManager
                    .AddFromFileAsync(new AddCoverFileCommand(id, file.OpenReadStream(), source, setAsActive), ct)
                    .ToOk();
            }

            var body = await httpRequest.ReadFromJsonAsync<AddCoverRequest>(cancellationToken: ct);
            if (body is null || string.IsNullOrWhiteSpace(body.Url))
            {
                return CoverEndpointHelpers.BadCoverRequest("The request body must contain a 'url'.");
            }

            return await coverManager
                .AddByUrlAsync(new AddCoverByUrlCommand(id, body.Url, body.Source, body.SetAsActive), ct)
                .ToOk();
        })
        .DisableAntiforgery()
        .WithTags("Медиатека / Media")
        .WithSummary("Добавить обложку в галерею тайтла")
        .WithDescription("Принимает JSON { url, source?, setAsActive? } или multipart/form-data с полем 'file'. Скачивает и сохраняет обложку как новый вариант и возвращает обновлённый тайтл.");

        group.MapPut("/{id:guid}/covers/{coverId}/select", (
                Guid id,
                string coverId,
                [FromServices] ICoverManager coverManager,
                CancellationToken ct) =>
            coverManager.SelectAsync(new SelectCoverCommand(id, coverId), ct).ToOk())
            .WithTags("Медиатека / Media")
            .WithSummary("Сделать обложку активной")
            .WithDescription("Назначает выбранный вариант активным постером тайтла и возвращает обновлённый тайтл.");

        group.MapDelete("/{id:guid}/covers/{coverId}", (
                Guid id,
                string coverId,
                [FromServices] ICoverManager coverManager,
                CancellationToken ct) =>
            coverManager.DeleteAsync(new DeleteCoverCommand(id, coverId), ct).ToOk())
            .WithTags("Медиатека / Media")
            .WithSummary("Удалить обложку из галереи")
            .WithDescription("Удаляет вариант из списка и с диска. Если удаляли активную обложку, активной становится следующая оставшаяся.");

        group.MapPost("/{id:guid}/covers/fetch-volumes", (
                Guid id,
                [FromServices] ICoverManager coverManager,
                CancellationToken ct) =>
            coverManager.FetchVolumesAsync(id, ct).ToOk())
            .WithTags("Медиатека / Media")
            .WithSummary("Загрузить обложки томов MangaDex")
            .WithDescription("Для манги с подтверждённым MangaDex ID запрашивает официальные обложки томов и сохраняет их в галерею вариантов.");

        // --- Файлы тайтла (книги, архивы, сейвы): multipart upload, потоковое скачивание, удаление. ---
        group.MapPost("/{id:guid}/files", async (
                Guid id,
                [FromForm] IFormFile? file,
                [FromServices] IAttachmentManager attachmentManager,
                CancellationToken ct) =>
        {
            if (file is null || file.Length == 0)
            {
                return CoverEndpointHelpers.BadCoverRequest("The multipart form must contain a non-empty 'file'.");
            }

            var result = await attachmentManager.AddFileAsync(id, file, ct);
            return result.TryGetValue(out var attachments)
                ? Results.Ok(attachments)
                : HttpResultMapper.Problem(result.Error!);
        })
        .DisableAntiforgery()
        .WithTags("Медиатека / Media")
        .WithSummary("Прикрепить файл к тайтлу")
        .WithDescription("Принимает multipart/form-data с полем 'file' (книги, архивы, документы, сейвы; до 30 МБ) и возвращает обновлённый список файлов.");

        group.MapGet("/{id:guid}/files/{fileId}/download", async (
                Guid id,
                string fileId,
                [FromServices] IAttachmentManager attachmentManager,
                CancellationToken ct) =>
        {
            var result = await attachmentManager.ResolveDownloadAsync(id, fileId, ct);
            if (!result.TryGetValue(out var resolved))
            {
                return HttpResultMapper.Problem(result.Error!);
            }

            var (attachment, filePath) = resolved;
            return Results.File(
                filePath,
                contentType: "application/octet-stream",
                fileDownloadName: attachment.FileName);
        })
        .WithTags("Медиатека / Media")
        .WithSummary("Скачать прикреплённый файл");

        // Inline view: no download name means the browser renders the payload itself
        // (PDF, TXT, images) instead of saving it.
        group.MapGet("/{id:guid}/files/{fileId}/view", async (
                Guid id,
                string fileId,
                HttpContext httpContext,
                [FromServices] IAttachmentManager attachmentManager,
                CancellationToken ct) =>
        {
            var result = await attachmentManager.ResolveDownloadAsync(id, fileId, ct);
            if (!result.TryGetValue(out var resolved))
            {
                return HttpResultMapper.Problem(result.Error!);
            }

            var (attachment, filePath) = resolved;
            httpContext.Response.Headers["X-Content-Type-Options"] = "nosniff";
            httpContext.Response.Headers.ContentSecurityPolicy = "sandbox; default-src 'none'";
            var contentType = Path.GetExtension(filePath).ToLowerInvariant() switch
            {
                ".pdf" => "application/pdf",
                ".txt" => "text/plain",
                ".png" => "image/png",
                ".jpg" or ".jpeg" => "image/jpeg",
                ".gif" => "image/gif",
                ".webp" => "image/webp",
                ".bmp" => "image/bmp",
                ".avif" => "image/avif",
                _ => null,
            };
            return Results.File(
                filePath,
                contentType: contentType ?? "application/octet-stream",
                fileDownloadName: contentType is null ? attachment.FileName : null,
                enableRangeProcessing: true);
        })
        .WithTags("Медиатека / Media")
        .WithSummary("Открыть файл во вкладке браузера (inline)")
        .WithDescription("Отдаёт файл с Content-Disposition: inline — браузер рендерит его сам (PDF, TXT, изображения).");

        group.MapPost("/{id:guid}/files/{fileId}/open", async (
                Guid id,
                string fileId,
                [FromServices] IAttachmentManager attachmentManager,
                CancellationToken ct) =>
        {
            var result = await attachmentManager.OpenFileAsync(id, fileId, ct);
            return result.IsSuccess
                ? Results.NoContent()
                : HttpResultMapper.Problem(result.Error!);
        })
        .WithTags("Медиатека / Media")
        .WithSummary("Открыть файл в системной программе")
        .WithDescription("Запускает файл в приложении по умолчанию ОС: xdg-open на Linux, shell на Windows, open на macOS.");

        group.MapDelete("/{id:guid}/files/{fileId}", async (
                Guid id,
                string fileId,
                [FromServices] IAttachmentManager attachmentManager,
                CancellationToken ct) =>
        {
            var result = await attachmentManager.DeleteFileAsync(id, fileId, ct);
            return result.TryGetValue(out var attachments)
                ? Results.Ok(attachments)
                : HttpResultMapper.Problem(result.Error!);
        })
        .WithTags("Медиатека / Media")
        .WithSummary("Удалить прикреплённый файл")
        .WithDescription("Удаляет файл с диска и запись из списка вложений; возвращает обновлённый список.");

        // --- Галерея пользовательских скриншотов: multipart upload с WebP-рендициями, удаление. ---
        group.MapPost("/{id:guid}/gallery", async (
                Guid id,
                [FromForm] IFormFile? image,
                [FromServices] IAttachmentManager attachmentManager,
                CancellationToken ct) =>
        {
            if (image is null || image.Length == 0)
            {
                return CoverEndpointHelpers.BadCoverRequest("The multipart form must contain a non-empty 'image'.");
            }

            var result = await attachmentManager.AddGalleryImageAsync(id, image.OpenReadStream(), image.FileName, ct);
            return result.TryGetValue(out var entry)
                ? Results.Ok(entry)
                : HttpResultMapper.Problem(result.Error!);
        })
        .DisableAntiforgery()
        .WithTags("Медиатека / Media")
        .WithSummary("Добавить скриншот в галерею тайтла")
        .WithDescription("Принимает multipart/form-data с полем 'image'. Создаёт original.webp (макс. 1920px, q85) и thumb.webp (макс. 480px, q80) и возвращает созданную запись.");

        group.MapDelete("/{id:guid}/gallery/{imgId}", async (
                Guid id,
                string imgId,
                [FromServices] IAttachmentManager attachmentManager,
                CancellationToken ct) =>
        {
            var result = await attachmentManager.DeleteGalleryImageAsync(id, imgId, ct);
            return result.IsSuccess
                ? Results.NoContent()
                : HttpResultMapper.Problem(result.Error!);
        })
        .WithTags("Медиатека / Media")
        .WithSummary("Удалить скриншот из галереи")
        .WithDescription("Удаляет папку скриншота с диска и запись из базы.");

        group.MapPost("/{id:guid}/gallery/{imgId}/set-as-cover", async (
                Guid id,
                string imgId,
                [FromServices] IAttachmentManager attachmentManager,
                CancellationToken ct) =>
        {
            var result = await attachmentManager.SetGalleryImageAsCoverAsync(id, imgId, ct);
            return result.TryGetValue(out var detail)
                ? Results.Ok(detail)
                : HttpResultMapper.Problem(result.Error!);
        })
        .WithTags("Медиатека / Media")
        .WithSummary("Сделать скриншот обложкой тайтла")
        .WithDescription("Берёт original.webp из папки скриншота, прогоняет через стандартный конвейер обложек и назначает активным постером.");

        var historyGroup = app.MapGroup("/api/history");

        historyGroup.MapGet("/", (Guid? mediaId, DateOnly? date, DateTimeOffset? fromUtc, DateTimeOffset? toUtc,
            [FromServices] IGetHistoryEventsHandler handler, CancellationToken ct) =>
            handler.HandleAsync(new GetHistoryEventsQuery(mediaId, date, fromUtc, toUtc), ct).ToOk())
            .WithTags("История / History")
            .WithSummary("Журнал активности (с фильтрацией)")
            .WithDescription("Фильтры журнала по mediaId и интервалу от fromUtc включительно до toUtc исключительно. Без интервала date выбирает сутки по UTC.");

        historyGroup.MapDelete("/", ([FromServices] IClearHistoryHandler handler, CancellationToken ct) =>
            handler.HandleAsync(ct).ToNoContent())
            .WithTags("История / History")
            .WithSummary("Очистить весь журнал истории");

        historyGroup.MapDelete("/{id:guid}", (
                Guid id,
                [FromServices] IDeleteHistoryEventHandler handler,
                CancellationToken ct) =>
            handler.HandleAsync(new DeleteHistoryEventCommand(id), ct).ToNoContent())
            .WithTags("История / History")
            .WithSummary("Удалить одну запись из журнала");

        return app;
    }
}

public sealed record RefreshMetadataRequest(bool FillMissing = false);

public sealed record EnrichMetadataRequest(string? Source = null);

internal static class CoverEndpointHelpers
{
    internal static ProblemHttpResult BadCoverRequest(string message) =>
        TypedResults.Problem(HttpResultMapper.CreateProblem(
            MediaTracker.Server.Domain.Common.Error.Validation(message)));

    internal static string? ReadFormValue(IFormCollection form, string key)
    {
        var value = form[key].ToString();
        return string.IsNullOrWhiteSpace(value) ? null : value;
    }
}
