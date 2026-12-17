using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.Import.Parsers;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;
using MediaTracker.Server.Infrastructure.Jobs;

namespace MediaTracker.Server.Features.Media.Import;

/// <summary>
/// Acquires a SocialLib profile for both preview and direct import. The caller owns
/// the bounded HTTP client, credential lookup and persistence of the returned items.
/// </summary>
internal static class SocialLibAcquisition
{
    internal static async Task<Result<IReadOnlyList<ParsedMediaItemDto>>> FetchAsync(
        HttpClient client,
        MangaLibProfileRequest request,
        string[]? selectedLists,
        string? bearerToken,
        IJobManager? jobs,
        CancellationToken ct)
    {
        var rawInput = request.ProfileUrlOrId?.Trim();
        var userId = ExtractSocialLibUserId(rawInput);

        if (string.IsNullOrWhiteSpace(userId) && !string.IsNullOrWhiteSpace(bearerToken))
        {
            var resolvedId = await BrowserSessionDetector.ResolveSocialLibUserIdAsync(client, bearerToken, ct);
            if (resolvedId is > 0)
            {
                userId = resolvedId.Value.ToString(CultureInfo.InvariantCulture);
            }
        }

        if (string.IsNullOrWhiteSpace(userId))
        {
            var msg = string.IsNullOrWhiteSpace(rawInput) || rawInput == "0"
                ? "Укажите ссылку на профиль или числовой ID пользователя SocialLib."
                : "Не удалось определить ID пользователя из указанной ссылки.";
            return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation(msg));
        }

        var siteIds = request.SiteIds is { Length: > 0 } ? request.SiteIds.Distinct().ToArray() : [1, 5, 3, 2, 4];
        if (string.Equals(request.Category, "book", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(request.Category, "books", StringComparison.OrdinalIgnoreCase))
        {
            siteIds = siteIds.Where(id => id != 5).ToArray();
        }
        if (siteIds.Length == 0)
        {
            return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation("Выберите хотя бы один сайт SocialLib для импорта."));
        }

        var jobId = Guid.NewGuid();
        jobs?.ReportProgress(jobId, "Импорт SocialLib", 0, "Загрузка закладок SocialLib...", JobStatus.Running);

        try
        {
            var result = await FetchSocialLibSitesAsync(client, request, siteIds, selectedLists,
                bearerToken, userId, jobs, jobId, ct);
            if (result.TryGetValue(out var payload))
                jobs?.ReportProgress(jobId, "Импорт SocialLib", 100,
                    $"Загрузка закладок SocialLib... Загружено {payload.Count} тайтлов", JobStatus.Completed);
            else
                jobs?.ReportProgress(jobId, "Импорт SocialLib", 0, "Загрузка не выполнена", JobStatus.Failed);
            return result;
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            jobs?.ReportProgress(jobId, "Импорт SocialLib", 0, "Загрузка отменена", JobStatus.Cancelled);
            throw;
        }
        catch
        {
            jobs?.ReportProgress(jobId, "Импорт SocialLib", 0, "Ошибка загрузки", JobStatus.Failed);
            throw;
        }
    }

    private static async Task<Result<IReadOnlyList<ParsedMediaItemDto>>> FetchSocialLibSitesAsync(
        HttpClient client, MangaLibProfileRequest request, int[] siteIds, string[]? selectedLists,
        string? bearerToken, string userId, IJobManager? jobs, Guid jobId, CancellationToken ct)
    {
        var siteResults = new (List<ParsedMediaItemDto> Items, bool HadAuthError)[siteIds.Length];
        for (var i = 0; i < siteResults.Length; i++)
        {
            siteResults[i] = ([], false);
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
                var siteAuthErrors = 0;
                // All paginated folders for one site share one export allowance.
                var remainingBytes = ImportInput.MaximumInputBytes;

                try
                {
                    var fetchedFolders = await FetchSocialLibFoldersAsync(client, userId, siteId, bearerToken, token);
                    var folderTargets = ResolveSocialLibFolderTargets(
                        siteId,
                        fetchedFolders,
                        request.StatusIds,
                        selectedLists,
                        request.IncludeCustomFolders);

                    foreach (var folder in folderTargets)
                    {
                        jobs?.ReportProgress(
                            jobId,
                            "Импорт SocialLib",
                            folder.IsCustom ? 50 : 10,
                            $"Загрузка закладок SocialLib... Загружено {Volatile.Read(ref loadedCount)} тайтлов (папка {folder.Name})",
                            JobStatus.Running);

                        var page = 1;
                        var folderCount = 0;
                        var seenKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

                        while (page <= 200)
                        {
                            await Task.Delay(250, token);

                            var url = $"https://api.cdnlibs.org/api/bookmarks?user_id={Uri.EscapeDataString(userId)}&site_id={siteId}&status={folder.Id}&page={page}&fields[]=summary&fields[]=genres&fields[]=authors&fields[]=chap_count&fields[]=rate";
                            var (success, json, authErr, _) = await SendSocialLibBookmarksPageAsync(
                                client, url, siteId, bearerToken, token);

                            if (authErr) siteAuthErrors++;
                            if (!success || string.IsNullOrWhiteSpace(json))
                                break;

                            remainingBytes -= Encoding.UTF8.GetByteCount(json);
                            if (remainingBytes < 0) throw new FormatException("SocialLib site export exceeds 25 MB.");
                            IReadOnlyList<ParsedMediaItemDto> pageItems;
                            try
                            {
                                pageItems = MangalibParser.Parse(
                                    json,
                                    defaultSiteId: siteId,
                                    defaultStatusId: folder.Id,
                                    defaultFolderName: folder.Name,
                                    defaultIsCustomFolder: folder.IsCustom);
                            }
                            catch
                            {
                                break;
                            }

                            if (pageItems.Count == 0) break;

                            var addedOnPage = 0;
                            foreach (var rawItem in pageItems)
                            {
                                token.ThrowIfCancellationRequested();
                                // Strict status isolation: when the user selected specific lists (e.g. only "Прочитано"),
                                // never let titles with a mismatched status from another folder slip through.
                                if (folder.StrictExpectedStatus is { } expectedStatus && rawItem.Status != expectedStatus)
                                {
                                    continue;
                                }

                                var item = rawItem with
                                {
                                    SourceProvider = "mangalib",
                                    SourceSiteName = !string.IsNullOrWhiteSpace(rawItem.SourceSiteName)
                                        ? rawItem.SourceSiteName
                                        : rawItem.ExternalSource,
                                    SourceListName = folder.Name,
                                    FolderName = folder.IsCustom ? folder.Name : rawItem.FolderName,
                                    IsCustomFolder = folder.IsCustom,
                                };

                                var dedupKey = $"{item.Type}\u001f{item.ExternalId ?? item.Title}";
                                if (!seenKeys.Add(dedupKey))
                                    continue;

                                siteItems.Add(item);
                                addedOnPage++;
                                folderCount++;
                            }

                            var currentTotal = Interlocked.Add(ref loadedCount, addedOnPage);

                            jobs?.ReportProgress(
                                jobId,
                                "Импорт SocialLib",
                                folder.IsCustom ? 50 : 10,
                                $"Загрузка закладок SocialLib... Загружено {currentTotal} тайтлов (папка {folder.Name})",
                                JobStatus.Running);

                            if (addedOnPage == 0 || !HasMoreSocialLibPages(json))
                                break;
                            page++;
                        }

                        Console.WriteLine($"[SocialLib] site_id={siteId} папка {folder.Id}: загружено {folderCount} закладок (страниц: {page})");
                    }
                }
                catch (OperationCanceledException) when (token.IsCancellationRequested)
                {
                    throw;
                }
                catch (Exception ex) when (ex is not FormatException)
                {
                    // Isolate single-mirror failures so other SocialLib sites still complete.
                    Console.WriteLine($"[SocialLib] Ошибка при загрузке site_id={siteId}: {ex.GetType().Name}");
                }

                siteResults[siteIndex] = (siteItems, siteAuthErrors > 0 && siteItems.Count == 0);
            });

        var allItems = new List<ParsedMediaItemDto>();
        var totalSitesQueried = siteIds.Length;
        var authErrorCount = 0;

        foreach (var result in siteResults)
        {
            allItems.AddRange(result.Items);
            if (result.HadAuthError) authErrorCount++;
        }

        ct.ThrowIfCancellationRequested();
        if (allItems.Count == 0)
        {
            if (totalSitesQueried > 0 && authErrorCount == totalSitesQueried)
            {
                return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation(
                    "Соединение с SocialLib отклонено или профиль приватный. Подключите аккаунт либо загрузите файл с закладками."));
            }

            return Result<IReadOnlyList<ParsedMediaItemDto>>.Failure(Error.Validation($"У пользователя {userId} не найдено закладок на выбранных сайтах SocialLib."));
        }

        return Result<IReadOnlyList<ParsedMediaItemDto>>.Success(allItems);
    }

    private static async Task<(bool Success, string? Json, bool AuthError, bool Is422)> SendSocialLibBookmarksPageAsync(
        HttpClient client,
        string url,
        int siteId,
        string? bearerToken,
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
                    Serilog.Log.Warning("SocialLib rejected a bookmarks request (HTTP 422)");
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

    private sealed record SocialLibFolderInfo(int Id, string Name, int? Count);
    private sealed record SocialLibFolderTarget(int Id, string Name, bool IsCustom, MediaStatus? StrictExpectedStatus);

    private static string GetStandardStatusName(int statusId) => statusId switch
    {
        1 => "Читаю",
        2 => "В планах",
        3 => "Брошено",
        4 => "Прочитано",
        5 => "Любимое",
        6 => "Отложено",
        21 => "Смотрю",
        22 => "Запланировано",
        23 => "Брошено",
        24 => "Просмотрено",
        25 => "Любимые",
        26 => "Пересматриваю",
        27 => "Отложено",
        _ => $"Статус {statusId}"
    };

    private static int CanonicalSocialLibStatusId(int folderId) => folderId switch
    {
        21 or 26 => 1,
        22 => 2,
        23 => 3,
        24 => 4,
        25 => 5,
        27 => 6,
        _ => folderId
    };

    private static MediaStatus? CanonicalExpectedMediaStatus(int folderId) => CanonicalSocialLibStatusId(folderId) switch
    {
        1 => MediaStatus.InProgress,
        2 => MediaStatus.Planned,
        3 => MediaStatus.Dropped,
        4 or 5 => MediaStatus.Completed,
        6 => MediaStatus.OnHold,
        _ => null
    };

    internal static bool HasMoreSocialLibPages(string json)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object) return false;

            if (root.TryGetProperty("meta", out var meta) && meta.ValueKind == JsonValueKind.Object)
            {
                if (meta.TryGetProperty("next_page_url", out var npu))
                {
                    return npu.ValueKind switch
                    {
                        JsonValueKind.True => true,
                        JsonValueKind.False or JsonValueKind.Null => false,
                        JsonValueKind.String => !string.IsNullOrWhiteSpace(npu.GetString()),
                        _ => false
                    };
                }

                if (meta.TryGetProperty("current_page", out var cp) && cp.TryGetInt32(out var cur) &&
                    meta.TryGetProperty("last_page", out var lp) && lp.TryGetInt32(out var last))
                {
                    return cur < last;
                }
            }

            if (root.TryGetProperty("links", out var links) && links.ValueKind == JsonValueKind.Object &&
                links.TryGetProperty("next", out var nextLink))
            {
                return nextLink.ValueKind == JsonValueKind.String && !string.IsNullOrWhiteSpace(nextLink.GetString());
            }
        }
        catch
        {
            return false;
        }

        // Stub/minimal responses in tests lack meta/links: advance until an empty page is returned.
        return true;
    }

    private static IReadOnlyList<SocialLibFolderTarget> ResolveSocialLibFolderTargets(
        int siteId,
        IReadOnlyList<SocialLibFolderInfo> fetchedFolders,
        int[]? statusIds,
        string[]? selectedLists,
        bool includeCustomFolders)
    {
        var requestedStatusIds = statusIds is { Length: > 0 } ? new HashSet<int>(statusIds) : [];
        var requestedNames = selectedLists is { Length: > 0 }
            ? new HashSet<string>(selectedLists.Where(s => !string.IsNullOrWhiteSpace(s)).Select(s => s.Trim()), StringComparer.OrdinalIgnoreCase)
            : [];

        // Map list name aliases in selectedLists into canonical status IDs as well.
        foreach (var name in requestedNames)
        {
            var mappedId = name.Trim().ToLowerInvariant() switch
            {
                "читаю" or "смотрю" or "пересматриваю" or "reading" or "watching" => 1,
                "в планах" or "запланировано" or "planned" => 2,
                "брошено" or "dropped" => 3,
                "прочитано" or "просмотрено" or "completed" => 4,
                "любимые" or "любимое" or "favorites" => 5,
                "отложено" or "on_hold" or "hold" => 6,
                _ => 0
            };
            if (mappedId > 0) requestedStatusIds.Add(mappedId);
            else if (int.TryParse(name, NumberStyles.Integer, CultureInfo.InvariantCulture, out var numId) && numId > 0)
                requestedStatusIds.Add(numId);
        }

        var hasFilter = requestedStatusIds.Count > 0 || requestedNames.Count > 0;

        if (fetchedFolders.Count > 0)
        {
            var targets = new List<SocialLibFolderTarget>();
            foreach (var folder in fetchedFolders)
            {
                if (folder.Count is 0) continue;

                var isCustom = !MangalibParser.IsStandardFolderCode(folder.Id);
                if (!isCustom && !folder.Count.HasValue)
                {
                    // When API did not supply counts, avoid querying AnimeLib IDs on non-Anime sites and vice versa.
                    if (siteId == 5 && folder.Id is >= 1 and <= 6) continue;
                    if (siteId != 5 && folder.Id is >= 21 and <= 27) continue;
                }

                var canonicalId = CanonicalSocialLibStatusId(folder.Id);
                if (hasFilter)
                {
                    var matchesId = requestedStatusIds.Contains(folder.Id) || (!isCustom && requestedStatusIds.Contains(canonicalId));
                    var matchesName = requestedNames.Contains(folder.Name) || (!isCustom && requestedNames.Contains(GetStandardStatusName(canonicalId)));
                    var includeUnspecifiedCustomFolder = isCustom && includeCustomFolders && requestedNames.Count == 0;
                    if (!matchesId && !matchesName && !includeUnspecifiedCustomFolder) continue;
                }
                else if (isCustom && !includeCustomFolders)
                {
                    continue;
                }

                var strictStatus = hasFilter && !isCustom ? CanonicalExpectedMediaStatus(folder.Id) : null;
                targets.Add(new SocialLibFolderTarget(folder.Id, folder.Name, isCustom, strictStatus));
            }
            return targets;
        }

        // Fallback when folder discovery returned empty (e.g. unit test stubs or network fallback).
        var fallbackIds = siteId == 5
            ? new[] { 21, 22, 24, 23, 27, 25, 26 }
            : new[] { 1, 2, 4, 3, 6, 5 };

        var result = new List<SocialLibFolderTarget>();
        foreach (var id in fallbackIds)
        {
            var canonical = CanonicalSocialLibStatusId(id);
            if (hasFilter && !requestedStatusIds.Contains(id) && !requestedStatusIds.Contains(canonical)
                && !requestedNames.Contains(GetStandardStatusName(id))
                && !requestedNames.Contains(GetStandardStatusName(canonical)))
            {
                continue;
            }
            result.Add(new SocialLibFolderTarget(id, GetStandardStatusName(id), false, hasFilter ? CanonicalExpectedMediaStatus(id) : null));
        }

        return result;
    }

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
                            int? count = elem.TryGetProperty("count", out var countProp) && countProp.TryGetInt32(out var c) ? c : null;
                            list.Add(new SocialLibFolderInfo(id, !string.IsNullOrWhiteSpace(name) ? name : GetStandardStatusName(id), count));
                        }
                    }
                    if (list.Count > 0) return list;
                }
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch
        {
        }

        return [];
    }
}
