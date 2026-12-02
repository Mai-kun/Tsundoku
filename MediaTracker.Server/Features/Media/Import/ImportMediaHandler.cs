using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Xml;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Media.Import.Parsers;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Options;

using MediaTracker.Server.Common.Json;

using MediaTracker.Server.Common.Utilities;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.AniList;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Rawg;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;
using MediaTracker.Server.Features.Media.UpdateMedia;

namespace MediaTracker.Server.Features.Media.Import;

public sealed class ImportMediaHandler(
    AppDbContext db,
    IHttpClientFactory clients,
    IConfiguration configuration,
    IOptions<ExternalApiOptions> apiOptions,
    IEncryptionService? encryption = null,
    IJobManager? jobs = null,
    AppPaths? appPaths = null)
{
    public async Task<ImportResultDto> ImportFileAsync(ImportFileRequest request, CancellationToken ct)
    {
        if (request.File.Length == 0) throw new FormatException("The uploaded file is empty.");
        if (request.File.Length > 25 * 1024 * 1024) throw new FormatException("The file must be smaller than 25 MB.");
        using var reader = new StreamReader(request.File.OpenReadStream());
        var content = await reader.ReadToEndAsync(ct);
        var provider = request.Provider.Trim().ToLowerInvariant();
        IReadOnlyList<ParsedMediaItemDto> items;
        try
        {
            items = provider switch
            {
                "mal" => content.TrimStart().StartsWith('<')
                    ? MalXmlParser.Parse(content, request.File.FileName.Contains("manga", StringComparison.OrdinalIgnoreCase))
                        : MalJsonParser.Parse(content, request.File.FileName.Contains("manga", StringComparison.OrdinalIgnoreCase)),
                "shikimori" => content.TrimStart().StartsWith('<')
                    ? MalXmlParser.Parse(content, request.File.FileName.Contains("manga", StringComparison.OrdinalIgnoreCase))
                        .Select(item => item with { ExternalSource = "shikimori" }).ToArray()
                    : ShikimoriImportParser.Parse(content),
                "letterboxd" => LetterboxdCsvParser.Parse(content),
                "goodreads" => GoodreadsCsvParser.Parse(content),
                "steam" => SteamLibraryParser.Parse(content),
                "anilist" => AniListImportParser.Parse(content, request.File.FileName.Contains("manga", StringComparison.OrdinalIgnoreCase)),
                "mangalib" => MangalibParser.Parse(content),
                "anixart" => AnixartCsvParser.Parse(content, request.CustomFolderStatus, request.CreateCustomLists),
                "custom" => CustomImportParser.Parse(content),
                _ => throw new FormatException("Unsupported import provider.")
            };
        }
        catch (XmlException error) { throw new FormatException("The XML file is malformed.", error); }
        catch (JsonException error) { throw new FormatException("The JSON file is malformed.", error); }

        string? dumpUrl = null;
        string? dumpFileName = null;
        if (provider == "mangalib" && items.Count > 0)
        {
            try
            {
                var dataDir = appPaths?.DataDirectory ?? Path.Combine(AppPaths.GetAppDirectory(), "data");
                var importsDir = Path.Combine(dataDir, "imports");
                Directory.CreateDirectory(importsDir);
                dumpFileName = $"tsundoku-sociallib-{DateTime.UtcNow:yyyyMMdd-HHmmss}.json";
                var dumpPath = Path.Combine(importsDir, dumpFileName);
                await File.WriteAllTextAsync(dumpPath, content, ct);
                dumpUrl = $"/api/media/import/dump/{dumpFileName}";
                Console.WriteLine($"[SocialLib] Сохранён дамп закладок из файла: {dumpPath}");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[SocialLib] Ошибка при сохранении дампа: {ex.Message}");
            }
        }

        var result = await ImportAsync(
            items,
            request.SkipDuplicates,
            request.TargetListId,
            request.NewListName,
            ct,
            request.CreateCustomLists,
            provider == "anixart" ? null : request.CustomFolderStatus,
            request.CustomFolderConfigs);

        return result with { DumpUrl = dumpUrl, DumpFileName = dumpFileName };
    }

    public async Task<ImportResultDto> ImportSteamAsync(SteamImportRequest request, CancellationToken ct)
    {
        var steamId = request.SteamId?.Trim();
        if (string.IsNullOrWhiteSpace(steamId) && !string.IsNullOrWhiteSpace(request.ProfileUrl))
        {
            var uri = Uri.TryCreate(request.ProfileUrl, UriKind.Absolute, out var parsed) ? parsed : null;
            if (uri is null || !uri.Host.EndsWith("steamcommunity.com", StringComparison.OrdinalIgnoreCase))
                throw new FormatException("Enter a valid Steam profile URL or SteamID64.");
            var segments = uri.AbsolutePath.Split('/', StringSplitOptions.RemoveEmptyEntries);
            if (segments.Length >= 2 && segments[0].Equals("profiles", StringComparison.OrdinalIgnoreCase)) steamId = segments[1];
            else if (segments.Length >= 2 && segments[0].Equals("id", StringComparison.OrdinalIgnoreCase))
            {
                var response = await clients.CreateClient("steam").GetAsync($"https://steamcommunity.com/id/{Uri.EscapeDataString(segments[1])}/?xml=1", ct);
                response.EnsureSuccessStatusCode();
                var xml = await response.Content.ReadAsStringAsync(ct);
                var match = Regex.Match(xml, "<steamID64>(\\d+)</steamID64>");
                steamId = match.Success ? match.Groups[1].Value : null;
            }
        }
        if (string.IsNullOrWhiteSpace(steamId) || steamId.Length != 17 || !steamId.All(char.IsDigit)) throw new FormatException("Could not resolve this profile to a SteamID64.");
        var api = clients.CreateClient("steam");
        var key = !string.IsNullOrWhiteSpace(request.SteamApiKey)
            ? request.SteamApiKey
            : apiOptions.Value.GetKey("steam");
        key = string.IsNullOrWhiteSpace(key) ? configuration["Steam:ApiKey"] : key;
        var keyParameter = string.IsNullOrWhiteSpace(key) ? "" : $"&key={Uri.EscapeDataString(key)}";
        var result = await api.GetAsync($"https://api.steampowered.com/IPlayerService/GetOwnedGames/v1/?steamid={Uri.EscapeDataString(steamId)}&include_appinfo=true&include_played_free_games=true{keyParameter}", ct);
        result.EnsureSuccessStatusCode();
        var json = await result.Content.ReadAsStringAsync(ct);
        var minPlaytimeMinutes = request.MinPlaytimeMinutes is > 0 ? request.MinPlaytimeMinutes.Value : 0;
        var games = SteamLibraryParser.Parse(json, minPlaytimeMinutes);
        if (games.Count == 0) throw new FormatException("Steam returned no games. Check that the profile and game details are public.");
        var importResult = await ImportAsync(games, request.SkipDuplicates, request.TargetListId, request.NewListName, ct);

        // Remember whose library this is: the enrichment job later uses the stored SteamID64 to sync
        // per-game unlocked achievements without asking again.
        await AppSettingStore.SetAsync(db, "Steam_SteamId64", steamId, ct);

        if (request.SyncAchievements && !string.IsNullOrWhiteSpace(key))
        {
            await SyncSteamAchievementsAsync(steamId, key, ct);
        }

        return importResult;
    }

    /// <summary>
    /// Pulls the player's unlocked achievements for every imported Steam game and writes them onto
    /// the rows (merged with what the user already had), recording an
    /// <see cref="MediaEventType.AchievementUnlocked"/> event per newly unlocked name. A few games
    /// in flight at a time: the Web API tolerates it and a 200-game library settles in seconds, not
    /// minutes. Games whose stats Steam will not share (private profile) are skipped silently.
    /// </summary>
    private async Task SyncSteamAchievementsAsync(string steamId, string apiKey, CancellationToken ct)
    {
        var gameService = new RawgGameService(clients, apiOptions, Microsoft.Extensions.Logging.Abstractions.NullLogger<RawgGameService>.Instance);
        var library = await db.LoadAllMediaItemsAsync(ct);
        var steamGames = library
            .Where(item => item is VideoGame
                && string.Equals(item.ExternalSource, "Steam", StringComparison.OrdinalIgnoreCase)
                && !string.IsNullOrWhiteSpace(item.ExternalId))
            .ToList();
        if (steamGames.Count == 0) return;

        // Stage 1, parallel: the reads are the slow part and the Web API tolerates a few games in
        // flight, so a 200-game library settles in seconds rather than minutes.
        var fetched = new global::System.Collections.Concurrent.ConcurrentBag<(MediaItem Item, IReadOnlyList<string> Unlocked)>();
        await Parallel.ForEachAsync(
            steamGames,
            new ParallelOptions { MaxDegreeOfParallelism = 4, CancellationToken = ct },
            async (item, token) =>
            {
                var unlocked = await gameService.GetPlayerAchievementsAsync(
                    steamId, item.ExternalId!, token);
                if (unlocked.Count > 0)
                {
                    fetched.Add((item, unlocked));
                }
            });

        // Stage 2, sequential: one shared SQLite context is not for concurrent writers.
        var updated = 0;
        foreach (var entry in fetched)
        {
            var item = entry.Item;
            var unlocked = entry.Unlocked;
            {
                var merged = MediaAchievements.MergeUnlocked(item.UnlockedAchievements, unlocked);
                if (string.Equals(merged, item.UnlockedAchievements, StringComparison.Ordinal)) continue;

                foreach (var name in MediaAchievements.NewlyUnlocked(item.UnlockedAchievements, merged))
                {
                    await db.InsertMediaEventAsync(MediaEventRecorder.AchievementUnlocked(item, name), ct);
                }

                item.UnlockedAchievements = merged;
                item.MarkUpdated();
                await db.UpdateMediaItemAsync(item, ct);
                updated++;
            }
        }

        if (updated > 0)
        {
            Console.WriteLine($"[Steam] Synced unlocked achievements for {updated} games.");
        }
    }

    /// <summary>
    /// AniList's public GraphQL endpoint answers MediaListCollection without an API key, so the
    /// username flow reuses the file parser: one ANIME and one MANGA query, entries flattened into
    /// the same ParsedMediaItemDto pipeline.
    /// </summary>
    public async Task<Result<ImportResultDto>> ImportAniListProfileAsync(AniListProfileRequest request, CancellationToken ct)
    {
        var username = request.Username?.Trim();
        if (string.IsNullOrWhiteSpace(username))
            return Result<ImportResultDto>.Failure(Error.Validation("Enter an AniList username."));

        // Named so the external-call logger (AddHttpMessageHandler on "Import") sees the traffic.
        var client = clients.CreateClient("Import");
        var items = new List<ParsedMediaItemDto>();
        foreach (var type in new[] { "ANIME", "MANGA" })
        {
            var payload = JsonSerializer.Serialize(new AniListProfileGraphQlPayload(
                    "query ($userName: String, $type: MediaType) { MediaListCollection(userName: $userName, type: $type) { lists { entries { progress status score media { id type format title { romaji english native } description coverImage { extraLarge large } startDate { year month day } endDate { year month day } status averageScore genres chapters volumes episodes } } } } }",
                    new AniListProfileVariables(username, type)), AppJsonSerializerContext.Default.AniListProfileGraphQlPayload);
            using var content = new StringContent(payload, global::System.Text.Encoding.UTF8, "application/json");
            using var response = await client.PostAsync("https://graphql.anilist.co", content, ct);
            var json = await response.Content.ReadAsStringAsync(ct);

            if (!response.IsSuccessStatusCode)
            {
                var errMsg = AniListError(json) ?? $"AniList request failed ({(int)response.StatusCode}).";
                return Result<ImportResultDto>.Failure(Error.Validation($"AniList error: {errMsg}"));
            }

            try
            {
                using var document = JsonDocument.Parse(json);
                var root = document.RootElement;
                bool hasErrors = root.TryGetProperty("errors", out var errors) && errors.ValueKind == JsonValueKind.Array && errors.GetArrayLength() > 0;
                bool dataIsNull = !root.TryGetProperty("data", out var data) || data.ValueKind == JsonValueKind.Null;

                if (hasErrors && dataIsNull)
                {
                    string msg = "Unknown error";
                    if (errors[0].ValueKind == JsonValueKind.Object &&
                        errors[0].TryGetProperty("message", out var msgProp) &&
                        msgProp.ValueKind == JsonValueKind.String)
                    {
                        msg = msgProp.GetString() ?? "Unknown error";
                    }
                    return Result<ImportResultDto>.Failure(Error.Validation($"AniList error: {msg}"));
                }
            }
            catch (JsonException)
            {
                return Result<ImportResultDto>.Failure(Error.Validation("AniList returned a malformed response."));
            }

            try
            {
                items.AddRange(AniListImportParser.Parse(json, mangaFile: type == "MANGA"));
            }
            catch (FormatException ex)
            {
                return Result<ImportResultDto>.Failure(Error.Validation(ex.Message));
            }
            catch (JsonException)
            {
                return Result<ImportResultDto>.Failure(Error.Validation("AniList returned a malformed response."));
            }
        }

        if (items.Count == 0)
            return Result<ImportResultDto>.Failure(Error.Validation($"AniList has no public lists for '{username}'."));

        var importResult = await ImportAsync(items, request.SkipDuplicates, request.TargetListId, request.NewListName, ct);
        return Result<ImportResultDto>.Success(importResult);
    }

    private static string? AniListError(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            if (document.RootElement.TryGetProperty("errors", out var errors) &&
                errors.ValueKind == JsonValueKind.Array &&
                errors.GetArrayLength() > 0 &&
                errors[0].ValueKind == JsonValueKind.Object &&
                errors[0].TryGetProperty("message", out var message) &&
                message.ValueKind == JsonValueKind.String)
            {
                return message.GetString();
            }
        }
        catch (JsonException) { /* non-JSON error body: fall back to the status code */ }
        return null;
    }

    /// <summary>
    /// Direct SocialLib ecosystem import (MangaLib, AnimeLib, RanobeLib, SlashLib, HentaiLib).
    /// Queries https://api.cdnlibs.org/api/bookmarks for each selected site_id.
    /// </summary>
    public async Task<Result<ImportResultDto>> ImportMangaLibProfileAsync(MangaLibProfileRequest request, CancellationToken ct)
    {
        var client = clients.CreateClient("Import");
        // A token captured by the desktop auth flow is stored as the source key;
        // the request-level token (browser collector path) takes precedence.
        var bearerToken = await ResolveSocialLibBearerTokenAsync(request.BearerToken, ct);

        var rawInput = request.ProfileUrlOrId?.Trim();
        var userId = ExtractSocialLibUserId(rawInput);

        if (string.IsNullOrWhiteSpace(userId) && !string.IsNullOrWhiteSpace(bearerToken))
        {
            var jwtUserId = BrowserSessionDetector.TryExtractUserIdFromJwt(bearerToken);
            if (jwtUserId is > 0)
            {
                userId = jwtUserId.Value.ToString(CultureInfo.InvariantCulture);
            }
            else
            {
                userId = await FetchSocialLibCurrentUserIdAsync(client, bearerToken, ct);
            }
        }

        if (string.IsNullOrWhiteSpace(userId))
        {
            var msg = string.IsNullOrWhiteSpace(rawInput) || rawInput == "0"
                ? "Укажите ссылку на профиль или числовой ID пользователя SocialLib."
                : "Не удалось определить ID пользователя из указанной ссылки.";
            return Result<ImportResultDto>.Failure(Error.Validation(msg));
        }

        var siteIds = request.SiteIds is { Length: > 0 } ? request.SiteIds : [1, 5, 3, 2, 4];
        if (string.Equals(request.Category, "book", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(request.Category, "books", StringComparison.OrdinalIgnoreCase))
        {
            siteIds = siteIds.Where(id => id != 5).ToArray();
        }
        if (siteIds.Length == 0)
        {
            return Result<ImportResultDto>.Failure(Error.Validation("Выберите хотя бы один сайт SocialLib для импорта."));
        }

        var jobId = Guid.NewGuid();
        jobs?.ReportProgress(jobId, "Импорт SocialLib", 0, "Загрузка закладок SocialLib...", JobStatus.Running);

        var defaultFolderIds = new[] { 1, 2, 4, 3, 6, 5 };
        var standardFolderIds = new HashSet<int> { 1, 2, 3, 4, 5, 6 };
        var targetStatuses = request.StatusIds is { Length: > 0 }
            ? defaultFolderIds.Where(s => request.StatusIds.Contains(s)).ToList()
            : defaultFolderIds.ToList();

        var siteResults = new (List<ParsedMediaItemDto> Items, List<JsonElement> RawElements, bool HadAuthError)[siteIds.Length];
        for (var i = 0; i < siteResults.Length; i++)
        {
            siteResults[i] = ([], [], false);
        }
        var loadedCount = 0;

        await Parallel.ForEachAsync(
            Enumerable.Range(0, siteIds.Length),
            new ParallelOptions
            {
                MaxDegreeOfParallelism = Math.Min(siteIds.Length, 3),
                CancellationToken = ct,
            },
            async (siteIndex, token) =>
            {
                var siteId = siteIds[siteIndex];
                var siteItems = new List<ParsedMediaItemDto>();
                var siteRaw = new List<JsonElement>();
                var siteAuthErrors = 0;

                try
                {
                    var fetchedFolders = await FetchSocialLibFoldersAsync(client, userId, siteId, bearerToken, token);

                    // 1. Standard statuses: 1, 2, 4, 3, 6, 5 with &status={id}
                    foreach (var statusId in targetStatuses)
                    {
                        var folderName = GetStandardStatusName(statusId);
                        jobs?.ReportProgress(
                            jobId,
                            "Импорт SocialLib",
                            10,
                            $"Загрузка закладок SocialLib... Загружено {Volatile.Read(ref loadedCount)} тайтлов (папка {folderName})",
                            JobStatus.Running);

                        var page = 1;
                        var folderCount = 0;
                        while (page <= 50)
                        {
                            await Task.Delay(350, token);

                            var url = $"https://api.cdnlibs.org/api/bookmarks?user_id={Uri.EscapeDataString(userId)}&site_id={siteId}&status={statusId}&page={page}&per_page=60&fields[]=summary&fields[]=genres&fields[]=authors&fields[]=chap_count&fields[]=rate";
                            var (success, json, authErr, _) = await SendSocialLibBookmarksPageAsync(
                                client, url, siteId, bearerToken, $"status {statusId}", token);

                            if (authErr) siteAuthErrors++;
                            if (!success || string.IsNullOrWhiteSpace(json))
                                break;

                            IReadOnlyList<ParsedMediaItemDto> pageItems;
                            try
                            {
                                pageItems = MangalibParser.Parse(json, defaultSiteId: siteId, defaultStatusId: statusId);
                            }
                            catch
                            {
                                break;
                            }

                            if (pageItems.Count == 0) break;

                            TryCollectRawElements(json, siteRaw);
                            siteItems.AddRange(pageItems);
                            folderCount += pageItems.Count;
                            var currentTotal = Interlocked.Add(ref loadedCount, pageItems.Count);

                            jobs?.ReportProgress(
                                jobId,
                                "Импорт SocialLib",
                                10,
                                $"Загрузка закладок SocialLib... Загружено {currentTotal} тайтлов (папка {folderName})",
                                JobStatus.Running);

                            if (pageItems.Count < 60) break;
                            page++;
                        }

                        Console.WriteLine($"[SocialLib] site_id={siteId} статус {statusId} ({folderName}): успешно загружено {folderCount} закладок (страниц: {page})");
                    }

                    // 2. Custom folders with &folder_id={id}
                    if (request.IncludeCustomFolders)
                    {
                        var customFolders = fetchedFolders.Where(f => !standardFolderIds.Contains(f.Id)).ToList();
                        foreach (var folder in customFolders)
                        {
                            var folderName = folder.Name;
                            jobs?.ReportProgress(
                                jobId,
                                "Импорт SocialLib",
                                50,
                                $"Загрузка закладок SocialLib... Загружено {Volatile.Read(ref loadedCount)} тайтлов (папка {folderName})",
                                JobStatus.Running);

                            var page = 1;
                            var folderCount = 0;
                            while (page <= 50)
                            {
                                await Task.Delay(350, token);

                                var url = $"https://api.cdnlibs.org/api/bookmarks?user_id={Uri.EscapeDataString(userId)}&site_id={siteId}&folder_id={folder.Id}&page={page}&per_page=60&fields[]=summary&fields[]=genres&fields[]=authors&fields[]=chap_count&fields[]=rate";
                                var (success, json, authErr, is422) = await SendSocialLibBookmarksPageAsync(
                                    client, url, siteId, bearerToken, $"folder_id {folder.Id}", token);

                                if (authErr) siteAuthErrors++;

                                // Fallback endpoint if primary bookmarks query returned 422
                                if (is422 && !success)
                                {
                                    var altUrl = $"https://api.cdnlibs.org/api/bookmarks/folder/{folder.Id}?user_id={Uri.EscapeDataString(userId)}&site_id={siteId}&page={page}&per_page=60&fields[]=summary&fields[]=genres&fields[]=authors&fields[]=chap_count&fields[]=rate";
                                    var (_, altJson, altAuthErr, _) = await SendSocialLibBookmarksPageAsync(
                                        client, altUrl, siteId, bearerToken, $"folder_id {folder.Id} alt endpoint", token, maxAttempts: 1);
                                    if (altAuthErr) siteAuthErrors++;
                                    if (!string.IsNullOrWhiteSpace(altJson))
                                    {
                                        json = altJson;
                                        success = true;
                                    }
                                }

                                if (!success || string.IsNullOrWhiteSpace(json))
                                    break;

                                IReadOnlyList<ParsedMediaItemDto> pageItems;
                                try
                                {
                                    pageItems = MangalibParser.Parse(json, defaultSiteId: siteId, defaultStatusId: null);
                                }
                                catch
                                {
                                    break;
                                }

                                if (pageItems.Count == 0) break;

                                TryCollectRawElements(json, siteRaw);
                                siteItems.AddRange(pageItems);
                                folderCount += pageItems.Count;
                                var currentTotal = Interlocked.Add(ref loadedCount, pageItems.Count);

                                jobs?.ReportProgress(
                                    jobId,
                                    "Импорт SocialLib",
                                    50,
                                    $"Загрузка закладок SocialLib... Загружено {currentTotal} тайтлов (папка {folderName})",
                                    JobStatus.Running);

                                if (pageItems.Count < 60) break;
                                page++;
                            }

                            Console.WriteLine($"[SocialLib] site_id={siteId} папка {folder.Id} ({folderName}): успешно загружено {folderCount} закладок (страниц: {page})");
                        }
                    }
                }
                catch (OperationCanceledException) when (token.IsCancellationRequested)
                {
                    throw;
                }
                catch (Exception ex)
                {
                    // Isolate single-mirror failures so other SocialLib sites still complete.
                    Console.WriteLine($"[SocialLib] Ошибка при загрузке site_id={siteId}: {ex.Message}");
                }

                siteResults[siteIndex] = (siteItems, siteRaw, siteAuthErrors > 0 && siteItems.Count == 0);
            });

        var allItems = new List<ParsedMediaItemDto>();
        var rawElements = new List<JsonElement>();
        var totalSitesQueried = siteIds.Length;
        var authErrorCount = 0;

        foreach (var result in siteResults)
        {
            allItems.AddRange(result.Items);
            rawElements.AddRange(result.RawElements);
            if (result.HadAuthError) authErrorCount++;
        }

        jobs?.ReportProgress(
            jobId,
            "Импорт SocialLib",
            100,
            $"Загрузка закладок SocialLib... Загружено {allItems.Count} тайтлов",
            JobStatus.Completed);

        if (allItems.Count == 0)
        {
            if (totalSitesQueried > 0 && authErrorCount == totalSitesQueried)
            {
                return Result<ImportResultDto>.Failure(Error.Validation("API SocialLib закрыт защитой Cloudflare или профиль приватный. Воспользуйтесь встроенным быстрым скриптом-сборщиком ниже (работает за 1 секунду прямо из браузера)!"));
            }

            return Result<ImportResultDto>.Failure(Error.Validation($"У пользователя {userId} не найдено закладок на выбранных сайтах SocialLib."));
        }

        string? dumpUrl = null;
        string? dumpFileName = null;
        try
        {
            var dataDir = appPaths?.DataDirectory ?? Path.Combine(AppPaths.GetAppDirectory(), "data");
            var importsDir = Path.Combine(dataDir, "imports");
            Directory.CreateDirectory(importsDir);
            dumpFileName = $"tsundoku-sociallib-{DateTime.UtcNow:yyyyMMdd-HHmmss}.json";
            var dumpPath = Path.Combine(importsDir, dumpFileName);

            using (var stream = File.Create(dumpPath))
            using (var writer = new Utf8JsonWriter(stream, new JsonWriterOptions { Indented = true }))
            {
                writer.WriteStartArray();
                foreach (var elem in rawElements)
                {
                    elem.WriteTo(writer);
                }
                writer.WriteEndArray();
            }

            dumpUrl = $"/api/media/import/dump/{dumpFileName}";
            Console.WriteLine($"[SocialLib] Сохранён полный дамп закладок: {dumpPath}");
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[SocialLib] Ошибка при автосохранении дампа закладок: {ex.Message}");
        }

        var importResult = await ImportAsync(allItems, request.SkipDuplicates, request.TargetListId, request.NewListName, ct);
        return Result<ImportResultDto>.Success(importResult with { DumpUrl = dumpUrl, DumpFileName = dumpFileName });
    }

    private async Task<string?> ResolveSocialLibBearerTokenAsync(string? requestToken, CancellationToken ct)
    {
        if (!string.IsNullOrWhiteSpace(requestToken)) return requestToken;

        var fromOptions = apiOptions.Value.GetKey(ImportOnlyKeySources.MangaLib);
        if (!string.IsNullOrWhiteSpace(fromOptions)) return fromOptions;

        fromOptions = apiOptions.Value.GetKey("sociallib");
        if (!string.IsNullOrWhiteSpace(fromOptions)) return fromOptions;

        foreach (var settingKey in new[] { "ApiKey_mangalib", "ApiKey_sociallib" })
        {
            var stored = await db.GetSettingAsync(settingKey, ct);
            if (string.IsNullOrWhiteSpace(stored)) continue;
            try
            {
                var decrypted = encryption?.Decrypt(stored) ?? stored;
                if (!string.IsNullOrWhiteSpace(decrypted)) return decrypted;
            }
            catch
            {
                return stored;
            }
        }

        return null;
    }

    private static readonly string[] SocialLibAuthMeEndpoints =
    [
        "https://api.cdnlibs.org/api/auth/me",
        "https://api.mangalib.me/api/auth/me",
    ];

    private static async Task<string?> FetchSocialLibCurrentUserIdAsync(
        HttpClient client, string bearerToken, CancellationToken ct)
    {
        foreach (var endpoint in SocialLibAuthMeEndpoints)
        {
            try
            {
                using var msg = CreateSocialLibMessage(endpoint, 1, bearerToken);
                using var res = await client.SendAsync(msg, ct);
                if (!res.IsSuccessStatusCode) continue;

                var json = await res.Content.ReadAsStringAsync(ct);
                using var doc = JsonDocument.Parse(json);
                var root = doc.RootElement;
                if (root.ValueKind != JsonValueKind.Object) continue;

                long? id = null;
                if (root.TryGetProperty("data", out var dataEl) && dataEl.ValueKind == JsonValueKind.Object)
                {
                    id = BrowserSessionDetector.ExtractPositiveLong(dataEl, "id", "user_id", "userId");
                }
                if (id is not > 0 && root.TryGetProperty("user", out var userEl) && userEl.ValueKind == JsonValueKind.Object)
                {
                    id = BrowserSessionDetector.ExtractPositiveLong(userEl, "id", "user_id", "userId");
                }
                id ??= BrowserSessionDetector.ExtractPositiveLong(root, "id", "user_id", "userId");

                if (id is > 0) return id.Value.ToString(CultureInfo.InvariantCulture);
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch
            {
                // Try fallback auth/me mirror
            }
        }

        return null;
    }

    private static async Task<(bool Success, string? Json, bool AuthError, bool Is422)> SendSocialLibBookmarksPageAsync(
        HttpClient client,
        string url,
        int siteId,
        string? bearerToken,
        string logLabel,
        CancellationToken ct,
        int maxAttempts = 3)
    {
        for (var attempt = 1; attempt <= maxAttempts; attempt++)
        {
            HttpResponseMessage? response = null;
            try
            {
                using var msg = CreateSocialLibMessage(url, siteId, bearerToken);
                response = await client.SendAsync(msg, ct);

                if ((int)response.StatusCode is 401 or 403)
                {
                    return (false, null, true, false);
                }

                if ((int)response.StatusCode == 422)
                {
                    var errorBody = await response.Content.ReadAsStringAsync(ct);
                    Console.WriteLine($"[SocialLib] {logLabel} 422 error details: {errorBody}");
                    return (false, null, false, true);
                }

                if ((int)response.StatusCode == 429 || !response.IsSuccessStatusCode)
                {
                    if (attempt < maxAttempts)
                    {
                        await Task.Delay(2000, ct);
                        continue;
                    }
                    return (false, null, false, false);
                }

                var json = await response.Content.ReadAsStringAsync(ct);
                return (true, json, false, false);
            }
            catch (HttpRequestException) when (attempt < maxAttempts)
            {
                await Task.Delay(2000, ct);
            }
            catch (HttpRequestException)
            {
                return (false, null, false, false);
            }
            catch (TaskCanceledException) when (!ct.IsCancellationRequested && attempt < maxAttempts)
            {
                await Task.Delay(2000, ct);
            }
            catch (TaskCanceledException) when (!ct.IsCancellationRequested)
            {
                return (false, null, false, false);
            }
            finally
            {
                response?.Dispose();
            }
        }

        return (false, null, false, false);
    }

    private static void TryCollectRawElements(string json, List<JsonElement> target)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (root.ValueKind == JsonValueKind.Object)
            {
                foreach (var wrapper in new[] { "data", "items", "list", "entries" })
                {
                    if (root.TryGetProperty(wrapper, out var nested) && nested.ValueKind == JsonValueKind.Array)
                    {
                        root = nested;
                        break;
                    }
                }
            }

            if (root.ValueKind == JsonValueKind.Array)
            {
                foreach (var elem in root.EnumerateArray())
                {
                    if (elem.ValueKind != JsonValueKind.Object) continue;
                    var hasMedia = elem.TryGetProperty("media", out var media) && media.ValueKind == JsonValueKind.Object;
                    var hasTitleFields = elem.TryGetProperty("slug_url", out _)
                        || elem.TryGetProperty("chap_count", out _)
                        || elem.TryGetProperty("rus_name", out _)
                        || elem.TryGetProperty("eng_name", out _)
                        || elem.TryGetProperty("site_id", out _)
                        || elem.TryGetProperty("target_id", out _)
                        || elem.TryGetProperty("target_title_ru", out _);

                    if (hasMedia || hasTitleFields)
                    {
                        target.Add(elem.Clone());
                    }
                }
            }
        }
        catch
        {
        }
    }

    internal static string? ExtractSocialLibUserId(string? input)
    {
        if (string.IsNullOrWhiteSpace(input)) return null;
        var trimmed = input.Trim();

        static string? PositiveDigits(string candidate) =>
            long.TryParse(candidate, NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsed) && parsed > 0
                ? parsed.ToString(CultureInfo.InvariantCulture)
                : null;

        if (trimmed.All(char.IsDigit) && trimmed.Length > 0)
            return PositiveDigits(trimmed);

        foreach (var pattern in new[]
        {
            @"/(?:ru/)?user[s]?/(\d+)",
            @"\buser[s]?/(\d+)",
            @"[?&]user_id=(\d+)",
            @"@(\d+)",
            @"\b(\d{3,})\b"
        })
        {
            var match = Regex.Match(trimmed, pattern, RegexOptions.IgnoreCase);
            if (match.Success)
            {
                var valid = PositiveDigits(match.Groups[1].Value);
                if (valid is not null) return valid;
            }
        }

        return null;
    }

    private static HttpRequestMessage CreateSocialLibMessage(string url, int siteId, string? bearerToken)
    {
        var msg = new HttpRequestMessage(HttpMethod.Get, url);
        msg.Headers.TryAddWithoutValidation("Site-Id", siteId.ToString(CultureInfo.InvariantCulture));
        msg.Headers.TryAddWithoutValidation("Accept", "application/json");
        msg.Headers.TryAddWithoutValidation("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36");
        // Browser-like SEC headers: Cloudflare scores bare library HTTP clients lower than
        // same-shape browser traffic, which is what causes the 403 Forbidden walls.
        msg.Headers.TryAddWithoutValidation("Origin", "https://mangalib.me");
        msg.Headers.TryAddWithoutValidation("Referer", "https://mangalib.me/");
        msg.Headers.TryAddWithoutValidation("Sec-Ch-Ua", "\"Chromium\";v=\"124\", \"Not-A.Brand\";v=\"99\"");
        msg.Headers.TryAddWithoutValidation("Sec-Ch-Ua-Mobile", "?0");
        msg.Headers.TryAddWithoutValidation("Sec-Ch-Ua-Platform", "\"Linux\"");
        msg.Headers.TryAddWithoutValidation("Sec-Fetch-Dest", "empty");
        msg.Headers.TryAddWithoutValidation("Sec-Fetch-Mode", "cors");
        msg.Headers.TryAddWithoutValidation("Sec-Fetch-Site", "cross-site");

        if (!string.IsNullOrWhiteSpace(bearerToken))
        {
            var token = bearerToken.Trim();
            if (token.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase))
                token = token["Bearer ".Length..].Trim();
            msg.Headers.TryAddWithoutValidation("Authorization", $"Bearer {token}");
        }

        return msg;
    }

    private sealed record SocialLibFolderInfo(int Id, string Name);

    private static string GetStandardStatusName(int statusId) => statusId switch
    {
        1 => "Читаю",
        2 => "В планах",
        3 => "Брошено",
        4 => "Прочитано",
        5 => "Любимое",
        6 => "Отложено",
        _ => $"Статус {statusId}"
    };

    private static async Task<IReadOnlyList<SocialLibFolderInfo>> FetchSocialLibFoldersAsync(
        HttpClient client, string userId, int siteId, string? bearerToken, CancellationToken ct)
    {
        try
        {
            var url = $"https://api.cdnlibs.org/api/bookmarks/folder/{Uri.EscapeDataString(userId)}?site_id={siteId}";
            using var msg = CreateSocialLibMessage(url, siteId, bearerToken);
            using var res = await client.SendAsync(msg, ct);
            if (res.IsSuccessStatusCode)
            {
                var json = await res.Content.ReadAsStringAsync(ct);
                using var doc = JsonDocument.Parse(json);
                var root = doc.RootElement;
                if (root.ValueKind == JsonValueKind.Object && root.TryGetProperty("data", out var data))
                    root = data;
                if (root.ValueKind == JsonValueKind.Array)
                {
                    var list = new List<SocialLibFolderInfo>();
                    foreach (var elem in root.EnumerateArray())
                    {
                        if (elem.TryGetProperty("id", out var idProp) && idProp.TryGetInt32(out var id))
                        {
                            var name = elem.TryGetProperty("name", out var nameProp) ? nameProp.GetString() : null;
                            list.Add(new SocialLibFolderInfo(id, !string.IsNullOrWhiteSpace(name) ? name : $"Папка {id}"));
                        }
                    }
                    if (list.Count > 0) return list;
                }
            }
        }
        catch
        {
        }

        return [];
    }

    private async Task<ImportResultDto> ImportAsync(
        IReadOnlyList<ParsedMediaItemDto> parsed,
        bool skipDuplicates,
        Guid? targetListId,
        string? newListName,
        CancellationToken ct,
        bool createCustomLists = false,
        MediaStatus? customFolderStatus = null,
        string? customFolderConfigs = null)
    {
        CustomList? list = null;
        if (!string.IsNullOrWhiteSpace(newListName))
        {
            list = new CustomList { Name = newListName.Trim(), UpdatedAt = DateTime.UtcNow };
            await db.CreateCustomListAsync(list, ct);
        }
        else if (targetListId is { } id)
        {
            list = await db.GetCustomListAsync(id, ct)
                ?? throw new FormatException("The selected list does not exist.");
        }

        Dictionary<string, CustomFolderSetting>? folderConfigs = null;
        if (!string.IsNullOrWhiteSpace(customFolderConfigs))
        {
            try
            {
                folderConfigs = JsonSerializer.Deserialize(customFolderConfigs, AppJsonSerializerContext.Default.DictionaryStringCustomFolderSetting);
            }
            catch
            {
            }
        }

        var existing = await db.LoadAllMediaItemsAsync(ct);

        var byExternalKey = existing
            .Where(item => !string.IsNullOrWhiteSpace(item.ExternalId))
            .GroupBy(item => $"{item.ExternalSource}\u001f{item.ExternalId}", StringComparer.OrdinalIgnoreCase)
            .ToDictionary(g => g.Key, g => g.First(), StringComparer.OrdinalIgnoreCase);

        var byTitleKey = new Dictionary<string, MediaItem>(StringComparer.OrdinalIgnoreCase);
        foreach (var item in existing)
        {
            var type = GetType(item);
            byTitleKey.TryAdd($"{type}\u001f{item.Title.Trim()}", item);

            string? romaji = item switch
            {
                Manga m => m.RomajiTitle,
                Movie mov => mov.RomajiTitle,
                TvShow tv => tv.RomajiTitle,
                _ => null
            };
            if (!string.IsNullOrWhiteSpace(romaji))
            {
                byTitleKey.TryAdd($"{type}\u001f{romaji.Trim()}", item);
            }
        }
        var toAdd = new List<MediaItem>();
        var healedMatches = new List<MediaItem>();
        var duplicateCount = 0;
        var skippedTitles = new List<string>();
        var customFolderAssignments = new List<(string FolderName, MediaItem Item)>();

        foreach (var originalDto in parsed)
        {
            var dto = originalDto;
            CustomFolderSetting? folderSetting = null;
            if (dto.IsCustomFolder == true && !string.IsNullOrWhiteSpace(dto.FolderName) && folderConfigs != null)
            {
                folderConfigs.TryGetValue(dto.FolderName.Trim(), out folderSetting);
            }

            if (folderSetting is { Skip: true })
            {
                continue;
            }
            if (folderSetting?.Status != null &&
                (folderSetting.Status.Equals("skip", StringComparison.OrdinalIgnoreCase) ||
                 folderSetting.Status.Equals("ignore", StringComparison.OrdinalIgnoreCase)))
            {
                continue;
            }

            if (folderSetting?.Status != null &&
                Enum.TryParse<MediaStatus>(folderSetting.Status, true, out var customStatus))
            {
                dto = dto with { Status = customStatus };
            }
            else if (customFolderStatus.HasValue && dto.IsCustomFolder == true)
            {
                dto = dto with { Status = customFolderStatus.Value };
            }

            var shouldCreateList = folderSetting != null
                ? folderSetting.CreateList
                : createCustomLists;

            var externalKey = string.IsNullOrWhiteSpace(dto.ExternalId) ? null : $"{dto.ExternalSource}\u001f{dto.ExternalId}";
            var titleKey = $"{dto.Type}\u001f{dto.Title.Trim()}";

            MediaItem? match = null;
            if (externalKey is not null && byExternalKey.TryGetValue(externalKey, out match))
            {
            }
            else if (byTitleKey.TryGetValue(titleKey, out match))
            {
            }
            else if (!string.IsNullOrWhiteSpace(dto.RomajiTitle) && byTitleKey.TryGetValue($"{dto.Type}\u001f{dto.RomajiTitle.Trim()}", out match))
            {
            }

            if (match is not null)
            {
                HealExisting(match, dto);
                healedMatches.Add(match);
                if (folderSetting?.Status != null &&
                    Enum.TryParse<MediaStatus>(folderSetting.Status, true, out var customMatchStatus))
                {
                    match.Status = customMatchStatus;
                }
                else if (customFolderStatus.HasValue && dto.IsCustomFolder == true)
                {
                    match.Status = customFolderStatus.Value;
                }

                if (shouldCreateList && dto.IsCustomFolder == true && !string.IsNullOrWhiteSpace(dto.FolderName))
                {
                    customFolderAssignments.Add((dto.FolderName.Trim(), match));
                }

                if (skipDuplicates)
                {
                    duplicateCount++;
                    skippedTitles.Add(dto.Title);
                    continue;
                }
            }

            var item = CreateItem(dto);
            toAdd.Add(item);
            if (externalKey is not null) byExternalKey.TryAdd(externalKey, item);
            byTitleKey.TryAdd(titleKey, item);

            if (shouldCreateList && dto.IsCustomFolder == true && !string.IsNullOrWhiteSpace(dto.FolderName))
            {
                customFolderAssignments.Add((dto.FolderName.Trim(), item));
            }
        }

        foreach (var item in toAdd) await db.InsertMediaItemAsync(item, ct);
        // HealExisting mutates matched rows in place; without EF change tracking the writes are explicit.
        foreach (var healed in healedMatches.DistinctBy(m => m.Id)) await db.UpdateMediaItemAsync(healed, ct);
        if (list is not null)
        {
            var existingItems = await db.GetCustomListItemsAsync(list.Id, ct);
            var order = existingItems.Count > 0 ? existingItems.Max(i => i.Order) : -1;
            foreach (var item in toAdd)
            {
                await db.AddCustomListItemAsync(list.Id, item.Id, ct);
            }
            list.UpdatedAt = DateTime.UtcNow;
            await db.UpdateCustomListAsync(list, ct);
        }

        if (customFolderAssignments.Count > 0)
        {
            var uniqueFolderNames = customFolderAssignments
                .Select(x => x.FolderName)
                .Distinct(StringComparer.OrdinalIgnoreCase)
                .ToList();

            var existingLists = (await db.GetCustomListsAsync(ct))
                .Where(l => uniqueFolderNames.Contains(l.Name))
                .ToList();

            var listMap = existingLists.ToDictionary(l => l.Name, StringComparer.OrdinalIgnoreCase);

            foreach (var folderName in uniqueFolderNames)
            {
                if (!listMap.TryGetValue(folderName, out var customList))
                {
                    customList = new CustomList { Name = folderName, UpdatedAt = DateTime.UtcNow };
                    await db.CreateCustomListAsync(customList, ct);
                    listMap[folderName] = customList;
                }
            }

            foreach (var group in customFolderAssignments.GroupBy(x => x.FolderName, StringComparer.OrdinalIgnoreCase))
            {
                var customList = listMap[group.Key];
                var existingItemIds = new HashSet<Guid>(customList.Items.Select(ci => ci.MediaItemId));
                var maxOrder = customList.Items.Count > 0 ? customList.Items.Max(ci => ci.Order) : -1;

                var distinctItems = group.Select(x => x.Item).DistinctBy(x => x.Id).ToList();
                foreach (var mediaItem in distinctItems)
                {
                    if (existingItemIds.Contains(mediaItem.Id)) continue;

                    await db.AddCustomListItemAsync(customList.Id, mediaItem.Id, ct);
                    existingItemIds.Add(mediaItem.Id);
                }
                customList.UpdatedAt = DateTime.UtcNow;
            }
        }

        // Import parsers study hand-maintained lists, so new rows arrive with names and progress but
        // no poster, synopsis or genres. Mark those and hand the whole batch to one queued job: a
        // single throttled walk through the aggregator instead of N parallel providers calls. The
        // null check is just for the self-check harness, which builds the handler without the queue.
        var itemsToEnrich = jobs is not null ? toAdd.Where(NeedsEnrichment).ToList() : [];
        if (itemsToEnrich.Count > 0)
        {
            foreach (var item in itemsToEnrich)
            {
                item.SyncStatus = SyncStatus.Syncing;
            }
            jobs!.Enqueue(
                null,
                $"Обогащение импорта ({itemsToEnrich.Count} тайтлов)",
                (sp, token, progress) => BatchImportEnrichmentJob.RunAsync(sp, [.. itemsToEnrich.Select(item => item.Id)], token, progress));
        }

        return new ImportResultDto(parsed.Count, toAdd.Count, duplicateCount, list?.Id, list?.Name, skippedTitles);
    }

    /// <summary>
    /// Rows worth a background lookup: an AniList-profile import already carries cover, synopsis and
    /// genres, so queueing it would only burn a pass. MangaLib / Custom / MAL / Goodreads / Steam rows
    /// are missing at least one of those three, which is what the job is for.
    /// </summary>
    private static bool NeedsEnrichment(MediaItem item) =>
        string.IsNullOrWhiteSpace(item.CoverUrl)
        || MediaMetadataApplier.IsExternalUrl(item.CoverUrl)
        || string.IsNullOrWhiteSpace(item.Description)
        || string.IsNullOrWhiteSpace(item.Genres);

    private static void HealExisting(MediaItem existing, ParsedMediaItemDto parsed)
    {
        var modified = false;

        if (string.IsNullOrEmpty(existing.CoverUrl) && !string.IsNullOrWhiteSpace(parsed.CoverUrl))
        {
            existing.CoverUrl = parsed.CoverUrl;
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.Description) && !string.IsNullOrWhiteSpace(parsed.Description))
        {
            existing.Description = parsed.Description;
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.Genres))
        {
            var healedGenres = GenreNormalizer.NormalizeToCommaString(parsed.Genres);
            if (healedGenres is not null)
            {
                existing.Genres = healedGenres;
                modified = true;
            }
        }

        var releaseDate = ParseDate(parsed.ReleaseDate);
        if (existing.ReleaseDate is null && releaseDate is not null)
        {
            existing.SetReleaseDate(releaseDate, parsed.ReleaseYear ?? existing.ReleaseYear);
            modified = true;
        }
        else if (existing.ReleaseYear is null or <= 0 && parsed.ReleaseYear is > 0)
        {
            existing.SetReleaseDate(existing.ReleaseDate, parsed.ReleaseYear);
            modified = true;
        }

        var endDate = ParseDate(parsed.EndDate);
        if (existing.EndDate is null && endDate is not null)
        {
            existing.EndDate = endDate;
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.ReleaseStatus) && !string.IsNullOrWhiteSpace(parsed.ReleaseStatus))
        {
            existing.ReleaseStatus = parsed.ReleaseStatus;
            modified = true;
        }

        if (existing.ExternalRating is null && parsed.Rating is > 0)
        {
            existing.ExternalRating = parsed.Rating;
            existing.ExternalRatingVotes = parsed.RatingVotes ?? existing.ExternalRatingVotes;
            if (string.IsNullOrWhiteSpace(existing.ExternalRatingsJson))
            {
                existing.ExternalRatingsJson = SerializeExternalRating(parsed.ExternalSource, parsed.Rating.Value, parsed.RatingVotes);
            }
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.ExternalId) && !string.IsNullOrWhiteSpace(parsed.ExternalId))
        {
            existing.ExternalId = parsed.ExternalId;
            existing.ExternalSource ??= parsed.ExternalSource;
            modified = true;
        }

        if (string.IsNullOrWhiteSpace(existing.ImportSource) && !string.IsNullOrWhiteSpace(parsed.ExternalSource))
        {
            existing.ImportSource = parsed.ExternalSource;
            modified = true;
        }

        switch (existing)
        {
            case Book book:
                if (string.IsNullOrWhiteSpace(book.Author) && !string.IsNullOrWhiteSpace(parsed.Author))
                {
                    book.Author = parsed.Author;
                    modified = true;
                }
                if (book.TotalPages <= 0 && parsed.TotalCount is > 0)
                {
                    book.TotalPages = parsed.TotalCount.Value;
                    modified = true;
                }
                break;

            case Manga manga:
                if (string.IsNullOrWhiteSpace(manga.Author) && !string.IsNullOrWhiteSpace(parsed.Author))
                {
                    manga.Author = parsed.Author;
                    modified = true;
                }
                if (string.IsNullOrWhiteSpace(manga.RomajiTitle) && !string.IsNullOrWhiteSpace(parsed.RomajiTitle))
                {
                    manga.RomajiTitle = parsed.RomajiTitle;
                    modified = true;
                }
                if (manga.TotalChapters is not > 0 && parsed.TotalCount is > 0)
                {
                    manga.RecordTotalChapters(parsed.TotalCount.Value);
                    modified = true;
                }
                if (manga.TotalVolumes is not > 0 && parsed.TotalVolumes is > 0)
                {
                    manga.RecordTotalVolumes(parsed.TotalVolumes.Value);
                    modified = true;
                }
                break;

            case Movie movie:
                if (string.IsNullOrWhiteSpace(movie.Studio) && !string.IsNullOrWhiteSpace(parsed.Studio))
                {
                    movie.Studio = parsed.Studio;
                    modified = true;
                }
                if (string.IsNullOrWhiteSpace(movie.Director) && !string.IsNullOrWhiteSpace(parsed.Director))
                {
                    movie.Director = parsed.Director;
                    modified = true;
                }
                if (string.IsNullOrWhiteSpace(movie.RomajiTitle) && !string.IsNullOrWhiteSpace(parsed.RomajiTitle))
                {
                    movie.RomajiTitle = parsed.RomajiTitle;
                    modified = true;
                }
                if (movie.DurationMinutes <= 0 && parsed.DurationMinutes is > 0)
                {
                    movie.DurationMinutes = parsed.DurationMinutes.Value;
                    modified = true;
                }
                break;

            case TvShow show:
                if (string.IsNullOrWhiteSpace(show.Studio) && !string.IsNullOrWhiteSpace(parsed.Studio))
                {
                    show.Studio = parsed.Studio;
                    show.Network ??= parsed.Studio;
                    modified = true;
                }
                if (string.IsNullOrWhiteSpace(show.RomajiTitle) && !string.IsNullOrWhiteSpace(parsed.RomajiTitle))
                {
                    show.RomajiTitle = parsed.RomajiTitle;
                    modified = true;
                }
                if (show.Seasons.Count > 0 && parsed.TotalCount is > 0)
                {
                    var season = show.Seasons[0];
                    if (season.TotalEpisodes <= 0)
                    {
                        season.TotalEpisodes = parsed.TotalCount.Value;
                        modified = true;
                    }
                }
                break;

            case VideoGame game:
                if ((string.IsNullOrWhiteSpace(game.Platform) || game.Platform == "Steam") && !string.IsNullOrWhiteSpace(parsed.Platform))
                {
                    game.Platform = parsed.Platform;
                    modified = true;
                }
                if (string.IsNullOrWhiteSpace(game.Studio) && !string.IsNullOrWhiteSpace(parsed.Studio))
                {
                    game.Studio = parsed.Studio;
                    modified = true;
                }
                break;
        }

        if (modified)
        {
            existing.MarkUpdated();
        }
    }

    private static MediaItem CreateItem(ParsedMediaItemDto dto)
    {
        MediaItem item = dto.Type switch
        {
            "book" => new Book { Title = dto.Title, Author = dto.Author ?? "", TotalPages = Math.Max(0, dto.TotalCount ?? 0), CurrentPage = dto.Status == MediaStatus.Completed ? Math.Max(0, dto.TotalCount ?? 0) : 0 },
            "manga" => new Manga { Title = dto.Title, Author = dto.Author, RomajiTitle = dto.RomajiTitle ?? MediaTitleHelper.ExtractLatinFromTitle(dto.Title), TotalChapters = dto.TotalCount is > 0 ? dto.TotalCount : null, CurrentChapter = Math.Max(0, dto.CurrentProgress ?? 0), CurrentVolume = Math.Max(0, dto.CurrentVolumes ?? 0), TotalVolumes = dto.TotalVolumes is > 0 ? dto.TotalVolumes : null },
            "game" => new VideoGame { Title = dto.Title, Platform = dto.Platform ?? "PC", Studio = dto.Studio, HoursPlayed = Math.Max(0, dto.CurrentProgress ?? 0) },
            "anime" => CreateAnime(dto),
            "movie" => new Movie { Title = dto.Title, Studio = dto.Studio, Director = dto.Director, RomajiTitle = dto.RomajiTitle ?? MediaTitleHelper.ExtractLatinFromTitle(dto.Title), DurationMinutes = dto.DurationMinutes ?? 0 },
            "tvshow" => new TvShow { Title = dto.Title, Studio = dto.Studio, RomajiTitle = dto.RomajiTitle ?? MediaTitleHelper.ExtractLatinFromTitle(dto.Title), EpisodeDurationMinutes = dto.DurationMinutes is > 0 ? dto.DurationMinutes : null },
            _ => throw new FormatException($"Unsupported media type: {dto.Type}")
        };
        item.SetStatus(dto.Status);
        item.Score = dto.Score is >= 1 and <= 10 ? dto.Score : null;
        item.CoverUrl = dto.CoverUrl;
        item.Description = dto.Description;
        item.Genres = GenreNormalizer.NormalizeToCommaString(dto.Genres) ?? item.Genres;
        var parsedReleaseDate = ParseDate(dto.ReleaseDate);
        item.SetReleaseDate(parsedReleaseDate, dto.ReleaseYear ?? ParseYear(dto.ReleaseDate));
        item.EndDate = ParseDate(dto.EndDate);
        item.ReleaseStatus = !string.IsNullOrWhiteSpace(dto.ReleaseStatus)
            ? dto.ReleaseStatus
            : ReleaseStatusRules.FromDates(item.ReleaseDate, item.EndDate);
        item.ExternalId = dto.ExternalId;
        item.ExternalSource = dto.ExternalSource;
        item.ImportSource = dto.ExternalSource;
        item.OriginalTitle = dto.OriginalTitle ?? (!string.IsNullOrWhiteSpace(dto.RomajiTitle) && item is Book ? dto.RomajiTitle : null);
        item.Notes = dto.Notes;
        item.ExternalRating = dto.Rating;
        item.ExternalRatingVotes = dto.RatingVotes;
        if (dto.Rating is > 0)
        {
            item.ExternalRatingsJson = SerializeExternalRating(dto.ExternalSource, dto.Rating.Value, dto.RatingVotes);
        }
        if (!string.IsNullOrWhiteSpace(dto.RomajiTitle))
        {
            MediaMetadataApplier.UpdateAltTitles(item, dto.RomajiTitle);
        }
        item.SyncStatus = SyncStatus.Ready;
        if (dto.WatchedAt is { } watched) { item.StartedAt = watched; item.FinishedAt = watched; }
        if (item is Manga manga && dto.Status == MediaStatus.Completed && manga.TotalChapters is > 0) manga.CurrentChapter = manga.TotalChapters.Value;
        return item;
    }

    private static TvShow CreateAnime(ParsedMediaItemDto dto)
    {
        var show = new TvShow
        {
            Title = dto.Title,
            IsAnime = true,
            Studio = dto.Studio,
            RomajiTitle = dto.RomajiTitle ?? MediaTitleHelper.ExtractLatinFromTitle(dto.Title),
            EpisodeDurationMinutes = dto.DurationMinutes is > 0 ? dto.DurationMinutes : null
        };
        var season = TvSeason.CreateFirst(Math.Max(0, dto.TotalCount ?? 0), null, dto.Status, show.Id);
        season.SetEpisode(Math.Max(0, dto.CurrentProgress ?? 0));
        if (dto.Status == MediaStatus.Completed) season.MarkCompleted();
        else season.ApplyProgress(dto.Status, Math.Max(0, dto.CurrentProgress ?? 0));
        season.Score = dto.Score;
        show.Seasons.Add(season);
        return show;
    }

    private static string SerializeExternalRating(string? source, double score, int? votes = null)
    {
        var src = string.IsNullOrWhiteSpace(source) ? "Unknown" : source;
        return votes.HasValue
            ? JsonSerializer.Serialize(new List<MediaRatingSerializer.MediaRatingRow> { new(src, score, votes.Value) }, AppJsonSerializerContext.Default.ListMediaRatingRow)
            : JsonSerializer.Serialize(new List<MediaRatingSerializer.MediaRatingRow> { new(src, score, null) }, AppJsonSerializerContext.Default.ListMediaRatingRow);
    }

    private static DateTime? ParseDate(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return null;
        return DateTime.TryParse(value, CultureInfo.InvariantCulture, DateTimeStyles.None, out var date) && value.Trim().Length >= 8
            ? date
            : null;
    }

    private static int? ParseYear(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return null;
        if (DateTime.TryParse(value, CultureInfo.InvariantCulture, DateTimeStyles.None, out var date) && value.Trim().Length >= 8)
            return date.Year;
        return SpanParserExtensions.ParseYearFromDateString(value.AsSpan().Trim());
    }

    private static string GetType(MediaItem item) => item switch
    {
        Book => "book",
        Manga => "manga",
        VideoGame => "game",
        Movie movie when movie.IsAnime => "anime",
        TvShow show when show.IsAnime => "anime",
        Movie => "movie",
        TvShow => "tvshow",
        _ => ""
    };
}
