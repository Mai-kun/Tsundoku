using System.Diagnostics;
using System.Globalization;
using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Xml.Linq;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using Microsoft.Extensions.Options;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Providers.Rawg;

public sealed record GameAchievementItem(
    string Name,
    string? Description,
    string? IconUrl,
    string? LockedIconUrl = null,
    double? GlobalPercent = null);

public sealed record GameAchievementsResponse(
    int TotalCount,
    IReadOnlyList<GameAchievementItem> Achievements
);

public sealed record GameRelatedItem(
    string Id,
    string Title,
    string? CoverUrl,
    string? ReleaseDate,
    double? Score
);

/// <summary>
/// Talks to Steam and RAWG for the game-only panels (achievements, series, recommendations).
/// The endpoints stay thin and the "which RAWG id do we mean?" rule lives in one place.
/// </summary>
public sealed partial class RawgGameService(
    IHttpClientFactory httpClientFactory,
    IOptions<ExternalApiOptions> options,
    ILogger<RawgGameService> logger
)
{
    private const string SteamStoreUrl = "https://store.steampowered.com/api";
    private const string SteamWebApiUrl = "https://api.steampowered.com";
    private const string RawgApiUrl = "https://api.rawg.io/api";

    /// <summary>RAWG's largest accepted page size for this endpoint.</summary>
    private const int AchievementPageSize = 40;

    /// <summary>50 pages x 40 = 2000 achievements, above the largest known title (Payday, ~1300).</summary>
    private const int MaxAchievementPages = 50;

    /// <summary>
    /// Strict provider choice: a game is only ever asked of the source it was added with, so a Steam
    /// row can never carry RAWG's definitions and vice versa. Within Steam the official Web API
    /// schema comes first when a key is configured (100% of achievements with localized names,
    /// descriptions and the locked-icon variant the community page never carries), the community
    /// list follows as the keyless full-coverage fallback, and the store API's ~10 highlighted
    /// entries stay last.
    /// </summary>
    public async Task<GameAchievementsResponse> GetAchievementsAsync(
        string? steamAppId,
        string? rawgId,
        string? title,
        string? externalSource,
        string? externalId,
        CancellationToken ct,
        string? steamApiKey = null
    )
    {
        var sw = Stopwatch.StartNew();

        var fromSteam =
            string.Equals(externalSource, "steam", StringComparison.OrdinalIgnoreCase)
            || (!string.IsNullOrWhiteSpace(steamAppId)
                && !string.Equals(externalSource, "rawg", StringComparison.OrdinalIgnoreCase));

        if (fromSteam)
        {
            var appId = steamAppId ?? externalId;

            var webApi = await TryGetSteamWebApiAchievementsAsync(appId, steamApiKey ?? SteamApiKey, ct);
            if (webApi is not null)
            {
                ExternalApiLog.Returned(logger, "Steam Web API", webApi.Achievements.Count, sw.ElapsedMilliseconds);
                return webApi;
            }

            var community = await TryGetSteamCommunityAchievementsAsync(appId, ct);
            if (community is not null)
            {
                ExternalApiLog.Returned(logger, "Steam", community.Achievements.Count, sw.ElapsedMilliseconds);
                return community;
            }

            var store = await TryGetSteamStoreAchievementsAsync(appId, ct);
            if (store is not null)
            {
                ExternalApiLog.Returned(logger, "Steam", store.Achievements.Count, sw.ElapsedMilliseconds);
                return store;
            }

            logger.LogInformation(
                "[Storage] Steam answered no achievements for app '{AppId}' after {ElapsedMs}ms",
                appId,
                sw.ElapsedMilliseconds);
            return new GameAchievementsResponse(0, []);
        }

        var rawg = await TryGetRawgAchievementsAsync(rawgId, title, externalSource, externalId, ct);
        if (rawg is not null)
        {
            ExternalApiLog.Returned(logger, "RAWG", rawg.Achievements.Count, sw.ElapsedMilliseconds);
            return rawg;
        }

        logger.LogInformation(
            "[Storage] No achievement source answered for '{Title}' after {ElapsedMs}ms",
            title,
            sw.ElapsedMilliseconds);
        return new GameAchievementsResponse(0, []);
    }

    public async Task<IReadOnlyList<GameRelatedItem>?> GetRelatedAsync(
        string? rawgId,
        string? title,
        string? externalSource,
        string? externalId,
        CancellationToken ct,
        int? releaseYear = null
    )
    {
        if (string.IsNullOrWhiteSpace(options.Value.RawgApiKey))
        {
            return null;
        }

        var rawgGameId = await ResolveRawgIdAsync(
            rawgId, title, externalSource, externalId, ct, requireExactTitle: true, releaseYear);
        if (rawgGameId is null)
        {
            return null;
        }

        var series = await GetAsync<RawgSeriesRoot>(
            $"{RawgApiUrl}/games/{Uri.EscapeDataString(rawgGameId)}/game-series?page_size=20", ct);
        return series?.Results is { } rows ? Deduplicate(rows, title, rawgGameId) : null;
    }

    public async Task<IReadOnlyList<GameRelatedItem>> GetRecommendationsAsync(
        string? rawgId,
        string? title,
        string? externalSource,
        string? externalId,
        CancellationToken ct,
        bool requireConfirmed = false,
        int? releaseYear = null
    )
    {
        if (string.IsNullOrWhiteSpace(options.Value.RawgApiKey))
        {
            if (requireConfirmed)
            {
                throw new SourceUnavailableException("rawg", "No key configured.");
            }
            return [];
        }

        try
        {
            var rawgGameId = await ResolveRawgIdAsync(
                rawgId,
                title,
                externalSource,
                externalId,
                ct,
                requireExactTitle: requireConfirmed,
                releaseYear
            );
            if (rawgGameId is null)
            {
                if (requireConfirmed)
                {
                    throw new SourceUnavailableException("rawg", "No matching game.");
                }
                logger.LogWarning(
                    "RAWG recommendations: could not resolve a game id for '{Title}'",
                    title
                );
                return [];
            }

            // ponytail: genre-based similarity, not real ML recommendations.
            // Ceiling: same-genre, popularity-ordered.
            // Note: RAWG /games/{id}/suggested (their CV-based "similar games") answers 401 on the
            // free plan — it is a paid Business feature. Revisit if the account is upgraded.
            var detail = await GetAsync<RawgDetailRoot>($"{RawgApiUrl}/games/{Uri.EscapeDataString(rawgGameId)}", ct);
            if (requireConfirmed && detail?.Genres is null)
            {
                throw new SourceUnavailableException("rawg", "Invalid game response.");
            }
            var genreIds = detail?.Genres?.Select(g => g.Id).Where(id => id > 0).ToList() ?? [];
            if (genreIds.Count == 0)
            {
                logger.LogWarning("RAWG recommendations: game {Id} has no genres", rawgGameId);
                return [];
            }

            var genresParam = Uri.EscapeDataString(string.Join(',', genreIds));
            var url =
                $"{RawgApiUrl}/games?genres={genresParam}&exclude={Uri.EscapeDataString(rawgGameId)}&ordering=-rating&page_size=12";
            var similar = await GetAsync<RawgSearchRoot>(url, ct);
            if (requireConfirmed && similar?.Results is null)
            {
                throw new SourceUnavailableException("rawg", "Invalid recommendations response.");
            }

            return similar?.Results is { Count: > 0 } matches
                ? [.. matches.Where(g => !string.IsNullOrWhiteSpace(g.Name)).Select(ToRelatedItem)]
                : [];
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex) when (!requireConfirmed)
        {
            logger.LogWarning(ex, "RAWG recommendations failed for '{Title}'", title);
            return [];
        }
    }

    /// <summary>
    /// The caller may hold a RAWG id, an id from another provider, or nothing but a title. Resolve
    /// all three cases: an id from a different source means nothing to the RAWG API.
    /// </summary>
    private async Task<string?> ResolveRawgIdAsync(
        string? rawgId,
        string? title,
        string? externalSource,
        string? externalId,
        CancellationToken ct,
        bool requireExactTitle = false,
        int? releaseYear = null
    )
    {
        if (!string.IsNullOrWhiteSpace(rawgId))
        {
            return rawgId.Trim();
        }

        if (
            string.Equals(externalSource, "rawg", StringComparison.OrdinalIgnoreCase)
            && !string.IsNullOrWhiteSpace(externalId)
        )
        {
            return externalId.Trim();
        }

        if (string.IsNullOrWhiteSpace(title))
        {
            return null;
        }

        var cleaned = title.Trim();
        var search = await GetAsync<RawgSearchRoot>(
            $"{RawgApiUrl}/games?search={Uri.EscapeDataString(cleaned)}&page_size={(requireExactTitle ? 10 : 1)}", ct);
        if (!requireExactTitle)
        {
            return search?.Results?.FirstOrDefault()?.Id.ToString(CultureInfo.InvariantCulture);
        }

        var ids = (search?.Results ?? [])
            .Where(candidate => string.Equals(candidate.Name?.Trim(), cleaned, StringComparison.OrdinalIgnoreCase))
            .Where(candidate => releaseYear is not > 0
                || DateOnly.TryParseExact(candidate.Released, "yyyy-MM-dd", CultureInfo.InvariantCulture,
                    DateTimeStyles.None, out var date) && date.Year == releaseYear)
            .Select(candidate => candidate.Id)
            .Distinct()
            .Take(2)
            .ToArray();
        return ids is [var match] ? match.ToString(CultureInfo.InvariantCulture) : null;
    }

    /// <summary>Loads the official definition list and joins global rates by API name.</summary>
    private async Task<GameAchievementsResponse?> TryGetSteamWebApiAchievementsAsync(
        string? steamAppId,
        string apiKey,
        CancellationToken ct
    )
    {
        if (string.IsNullOrWhiteSpace(steamAppId) || string.IsNullOrWhiteSpace(apiKey))
        {
            return null;
        }

        try
        {
            var url =
                $"{SteamWebApiUrl}/ISteamUserStats/GetSchemaForGame/v2/?key={Uri.EscapeDataString(apiKey)}"
                + $"&appid={Uri.EscapeDataString(steamAppId)}&l=russian";
            var schema = await httpClientFactory.CreateClient().GetFromJsonAsync(
                url, AppJsonSerializerContext.Default.SteamWebApiSchemaRoot, ct);

            var achievements = schema?.Game?.AvailableGameStats?.Achievements;
            if (achievements is not { Count: > 0 })
            {
                return null;
            }

            var percentages = await GetSteamGlobalPercentagesAsync(steamAppId, ct);
            var items = achievements
                .Where(a => !string.IsNullOrWhiteSpace(a.DisplayName) || !string.IsNullOrWhiteSpace(a.Name))
                .Select(a => new GameAchievementItem(
                    a.DisplayName ?? a.Name ?? "Achievement",
                    string.IsNullOrWhiteSpace(a.Description) ? null : a.Description,
                    a.Icon,
                    string.IsNullOrWhiteSpace(a.IconGray) ? null : a.IconGray,
                    percentages.GetValueOrDefault(a.Name ?? string.Empty)))
                .ToList();
            return new GameAchievementsResponse(items.Count, items);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            logger.LogDebug(
                ex,
                "Steam Web API schema lookup failed for app '{SteamAppId}'",
                steamAppId
            );
            return null;
        }
    }

    private async Task<Dictionary<string, double?>> GetSteamGlobalPercentagesAsync(string appId, CancellationToken ct)
    {
        var percentages = new Dictionary<string, double?>(StringComparer.Ordinal);
        using var requestTimeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
        requestTimeout.CancelAfter(TimeSpan.FromSeconds(4));
        try
        {
            var url = $"{SteamWebApiUrl}/ISteamUserStats/GetGlobalAchievementPercentagesForApp/v2/?gameid={Uri.EscapeDataString(appId)}";
            var result = await httpClientFactory.CreateClient().GetFromJsonAsync(
                url, AppJsonSerializerContext.Default.SteamGlobalAchievements, requestTimeout.Token);
            foreach (var achievement in result?.Data?.Achievements ?? [])
            {
                if (!string.IsNullOrWhiteSpace(achievement.Name) && achievement.Percent is >= 0 and <= 100)
                {
                    percentages[achievement.Name] = achievement.Percent;
                }
            }
        }
        catch (Exception ex) when (ex is HttpRequestException or JsonException || ex is OperationCanceledException && !ct.IsCancellationRequested)
        {
            logger.LogDebug(ex, "Steam global achievement percentages unavailable for app '{AppId}'", appId);
        }
        return percentages;
    }

    /// <summary>
    /// The achievements the player actually unlocked, straight from
    /// <c>ISteamUserStats/GetPlayerAchievements</c> (localized with <c>l=russian</c>, so the names
    /// match the schema list the panel renders). An empty list is a valid answer — a game with zero
    /// progress — and is only reported when Steam confirms the stats (<c>success</c>).
    /// </summary>
    public async Task<IReadOnlyList<string>> GetPlayerAchievementsAsync(
        string steamId64,
        string appId,
        CancellationToken ct,
        string? steamApiKey = null
    ) => (await TryGetPlayerAchievementsAsync(steamId64, appId, ct, steamApiKey))?.Unlocked ?? [];

    /// <summary>A missing result distinguishes an unavailable player profile from zero unlocks.</summary>
    public async Task<(IReadOnlyList<string> Unlocked, int Total)?> TryGetPlayerAchievementsAsync(
        string steamId64,
        string appId,
        CancellationToken ct,
        string? steamApiKey = null
    )
    {
        var apiKey = steamApiKey ?? SteamApiKey;
        if (string.IsNullOrWhiteSpace(apiKey)
            || string.IsNullOrWhiteSpace(steamId64)
            || string.IsNullOrWhiteSpace(appId))
        {
            return null;
        }

        try
        {
            var url =
                $"{SteamWebApiUrl}/ISteamUserStats/GetPlayerAchievements/v1/?key={Uri.EscapeDataString(apiKey)}"
                + $"&steamid={Uri.EscapeDataString(steamId64)}&appid={Uri.EscapeDataString(appId)}&l=russian";
            var payload = await httpClientFactory.CreateClient().GetFromJsonAsync(
                url, AppJsonSerializerContext.Default.SteamPlayerAchievementsRoot, ct);

            if (payload?.Playerstats is not { Success: true } stats)
            {
                return null;
            }

            var achievements = stats.Achievements ?? [];
            var unlocked = achievements
                .Where(a => a.Achieved == 1)
                .Select(a => !string.IsNullOrWhiteSpace(a.Name) ? a.Name : a.Apiname)
                .Where(n => !string.IsNullOrWhiteSpace(n))
                .Select(n => n!)
                .ToList();
            return (unlocked, achievements.Count);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            logger.LogDebug(
                ex,
                "Steam player achievements lookup failed for '{SteamId64}' app '{AppId}'",
                steamId64,
                appId
            );
            return null;
        }
    }

    /// <summary>The Steam Web API key from the settings screen; empty means the keyless fallbacks run.</summary>
    private string SteamApiKey => options.Value.GetKey("steam") ?? string.Empty;

    /// <summary>Store API: only the ~10 highlighted achievements, kept as a backup for when the
    /// community list cannot be reached.</summary>
    private async Task<GameAchievementsResponse?> TryGetSteamStoreAchievementsAsync(
        string? steamAppId,
        CancellationToken ct
    )
    {
        if (string.IsNullOrWhiteSpace(steamAppId))
        {
            return null;
        }

        try
        {
            var url =
                $"{SteamStoreUrl}/appdetails?appids={Uri.EscapeDataString(steamAppId)}&l=english";
            var details = await httpClientFactory.CreateClient().GetFromJsonAsync(
                url, AppJsonSerializerContext.GetTypeInfo<Dictionary<string, SteamAppDetailsRoot>>(), ct);

            if (
                details is not null
                && details.TryGetValue(steamAppId, out var wrapper)
                && wrapper.Data?.Achievements is { Total: > 0 } achievements
            )
            {
                var items = (achievements.Highlighted ?? [])
                    .Select(h => new GameAchievementItem(
                        h.LocalizedName ?? h.Name ?? "Achievement",
                        null,
                        h.Path
                    ))
                    .ToList();
                return new GameAchievementsResponse(achievements.Total, items);
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            logger.LogDebug(
                ex,
                "Steam store achievements lookup failed for '{SteamAppId}'",
                steamAppId
            );
        }

        return null;
    }

    /// <summary>
    /// The full community list from <c>steamcommunity.com/stats/{appId}/achievements/?xml=1</c>:
    /// completely open, no key, and it carries every achievement with icon and description even for
    /// 1000+ titles (Payday 2: 1342 rows) — which the store API's highlighted ten never could.
    /// Steam answers the ?xml=1 URL with HTML these days, so both payload shapes are parsed.
    /// </summary>
    private async Task<GameAchievementsResponse?> TryGetSteamCommunityAchievementsAsync(
        string? appId,
        CancellationToken ct
    )
    {
        if (string.IsNullOrWhiteSpace(appId))
        {
            return null;
        }

        try
        {
            var url =
                $"https://steamcommunity.com/stats/{Uri.EscapeDataString(appId)}/achievements/?xml=1&l=russian";
            var payload = await httpClientFactory.CreateClient().GetStringAsync(url, ct);
            var communitySchema = ParseSteamCommunitySchema(payload);
            if (communitySchema.Count > 0)
            {
                var percentages = await GetSteamGlobalPercentagesAsync(appId, ct);
                var iconBase = $"https://cdn.fastly.steamstatic.com/steamcommunity/public/images/apps/{Uri.EscapeDataString(appId)}/";
                var definitions = communitySchema.Select(a => new GameAchievementItem(
                    a.Name ?? a.ApiName!,
                    a.Description,
                    string.IsNullOrWhiteSpace(a.Icon) ? null : iconBase + Uri.EscapeDataString(a.Icon),
                    string.IsNullOrWhiteSpace(a.LockedIcon) ? null : iconBase + Uri.EscapeDataString(a.LockedIcon),
                    percentages.GetValueOrDefault(a.ApiName ?? string.Empty))).ToList();
                return new GameAchievementsResponse(definitions.Count, definitions);
            }

            var items = ParseSteamCommunityAchievements(payload);
            return items.Count > 0 ? new GameAchievementsResponse(items.Count, items) : null;
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            logger.LogDebug(
                ex,
                "Steam community achievements lookup failed for app '{AppId}'",
                appId
            );
            return null;
        }
    }

    private static List<SteamCommunityAchievement> ParseSteamCommunitySchema(string payload)
    {
        var script = SteamCommunityDataRegex().Match(payload);
        if (!script.Success) return [];

        try
        {
            using var page = JsonDocument.Parse(script.Groups["json"].Value);
            var queryData = page.RootElement.GetProperty("renderContext").GetProperty("queryData").GetString();
            if (string.IsNullOrEmpty(queryData)) return [];

            using var data = JsonDocument.Parse(queryData);
            foreach (var query in data.RootElement.GetProperty("queries").EnumerateArray())
            {
                if (!query.GetProperty("state").TryGetProperty("data", out var schema)
                    || schema.ValueKind != JsonValueKind.Object
                    || !schema.TryGetProperty("groups", out var groups)) continue;

                var achievements = new List<SteamCommunityAchievement>();
                foreach (var group in groups.EnumerateArray())
                {
                    var entries = group.GetProperty("achievements").Deserialize(AppJsonSerializerContext.Default.ListSteamCommunityAchievement);
                    achievements.AddRange((entries ?? []).Where(a =>
                        !a.Archived && (!string.IsNullOrWhiteSpace(a.Name) || !string.IsNullOrWhiteSpace(a.ApiName))));
                }
                return achievements;
            }
        }
        catch (Exception ex) when (ex is JsonException or KeyNotFoundException or InvalidOperationException)
        {
            // Older community markup can still provide the definitions.
        }

        return [];
    }

    [GeneratedRegex("""<script\b[^>]*\bid="valve-ssr-data"[^>]*>(?<json>.*?)</script>""", RegexOptions.Singleline, 1000)]
    private static partial Regex SteamCommunityDataRegex();

    private static List<GameAchievementItem> ParseSteamCommunityAchievements(string payload)
    {
        if (string.IsNullOrWhiteSpace(payload))
        {
            return [];
        }

        if (payload.Contains("achieveRow", StringComparison.OrdinalIgnoreCase))
        {
            var items = new List<GameAchievementItem>();
            foreach (Match row in AchieveRowRegex().Matches(payload))
            {
                var name = CleanAchievementText(row.Groups["name"].Value);
                if (name.Length == 0)
                {
                    continue;
                }

                var description = CleanAchievementText(row.Groups["desc"].Value);
                items.Add(new GameAchievementItem(
                    name,
                    description.Length > 0 ? description : null,
                    row.Groups["icon"].Value));
            }

            return items;
        }

        try
        {
            return ParseSteamCommunityXml(payload);
        }
        catch (System.Xml.XmlException)
        {
            return [];
        }
    }

    private static List<GameAchievementItem> ParseSteamCommunityXml(string payload)
    {
        static string? Field(XElement node, string name) =>
            node.Elements(name).FirstOrDefault()?.Value;

        var items = new List<GameAchievementItem>();
        foreach (var achievement in XDocument.Parse(payload).Descendants("achievement"))
        {
            var name = Field(achievement, "name");
            if (string.IsNullOrWhiteSpace(name))
            {
                continue;
            }

            items.Add(new GameAchievementItem(
                CleanAchievementText(name),
                CleanAchievementText(Field(achievement, "description") ?? string.Empty),
                Field(achievement, "iconOpen") ?? Field(achievement, "icon")));
        }

        return items;
    }

    private static string CleanAchievementText(string value) =>
        WebUtility.HtmlDecode(value ?? string.Empty).Trim();

    /// <summary>One <c>achieveRow</c> block: icon, heading and description of a single achievement.</summary>
    [GeneratedRegex(
        """<div class="achieveRow[^"]*">.*?<img src="(?<icon>[^"]+)".*?<h3>(?<name>.*?)</h3>(?:\s*<h5>(?<desc>.*?)</h5>)?""",
        RegexOptions.Singleline,
        10000)]
    private static partial Regex AchieveRowRegex();

    private async Task<GameAchievementsResponse?> TryGetRawgAchievementsAsync(
        string? rawgId,
        string? title,
        string? externalSource,
        string? externalId,
        CancellationToken ct
    )
    {
        if (string.IsNullOrWhiteSpace(options.Value.RawgApiKey))
        {
            return null;
        }

        try
        {
            var rawgGameId = await ResolveRawgIdAsync(
                rawgId,
                title,
                externalSource,
                externalId,
                ct
            );
            if (rawgGameId is null)
            {
                return null;
            }

            // The list is paginated: a single page_size=20 request truncated titles like Payday
            // (1000+ achievements) to a couple of dozen, so the pages are walked until the reported
            // total is covered. MaxAchievementPages caps a pathological game at a few hundred calls.
            var items = new List<GameAchievementItem>();
            var total = 0;

            for (var page = 1; page <= MaxAchievementPages; page++)
            {
                var achievements = await GetAsync<RawgAchievementsRoot>(
                    $"{RawgApiUrl}/games/{rawgGameId}/achievements?page_size={AchievementPageSize}&page={page}",
                    ct
                );

                if (achievements is null)
                {
                    break;
                }

                total = Math.Max(total, achievements.Count);

                var batch = achievements.Results ?? [];
                if (batch.Count == 0)
                {
                    break;
                }

                items.AddRange(
                    batch.Select(r => new GameAchievementItem(
                        r.Name ?? "Achievement",
                        r.Description,
                        r.Image
                    ))
                );

                if (items.Count >= total || batch.Count < AchievementPageSize)
                {
                    break;
                }
            }

            if (items.Count == 0)
            {
                return null;
            }

            return new GameAchievementsResponse(total, items);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            logger.LogDebug(ex, "RAWG achievements lookup failed for '{Title}'", title);
            return null;
        }
    }

    private Task<T?> GetAsync<T>(string url, CancellationToken ct) =>
        httpClientFactory.CreateClient(RawgMetadataProvider.Source.Id)
            .GetFromJsonAsync(WithApiKey(url), AppJsonSerializerContext.GetTypeInfo<T>(), ct);

    private string WithApiKey(string url)
    {
        var key = Uri.EscapeDataString(options.Value.RawgApiKey);
        return url.Contains('?') ? $"{url}&key={key}" : $"{url}?key={key}";
    }

    private static IReadOnlyList<GameRelatedItem> Deduplicate(
        IReadOnlyList<RawgSeriesItem> list,
        string? title,
        string? rawgGameId
    )
    {
        var seenNames = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            title?.Trim() ?? string.Empty,
        };
        var seenIds = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            rawgGameId?.Trim() ?? string.Empty,
        };
        var results = new List<GameRelatedItem>();

        foreach (var game in list)
        {
            var id = game.Id.ToString();
            var name = (game.Name ?? string.Empty).Trim();
            if (string.IsNullOrWhiteSpace(name) || !seenIds.Add(id) || !seenNames.Add(name))
            {
                continue;
            }

            results.Add(
                new GameRelatedItem(
                    id,
                    name,
                    game.BackgroundImage,
                    game.Released,
                    ToScore(game.Rating)
                )
            );
        }

        return results;
    }

    private static GameRelatedItem ToRelatedItem(RawgSearchResultItem game) =>
        new(
            game.Id.ToString(),
            game.Name!,
            game.BackgroundImage,
            game.Released,
            ToScore(game.Rating)
        );

    /// <summary>RAWG scores are 0-10, the UI shows 0-20.</summary>
    private static double? ToScore(double? rating) =>
        rating is > 0 ? Math.Round(rating.Value * 2.0, 1) : null;
}
