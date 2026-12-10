using System.Text.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Steam;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

public static class SteamLibraryParser
{
    /// <summary>
    /// Parses a Steam library (GetOwnedGames answer or the same shape saved to a file).
    /// <paramref name="minPlaytimeMinutes"/> drops sub-<paramref name="minPlaytimeMinutes"/> entries —
    /// random launches and refund-bait whose only content is noise in the library list.
    /// </summary>
    public static IReadOnlyList<ParsedMediaItemDto> Parse(
        string json,
        int minPlaytimeMinutes = 0,
        IReadOnlyDictionary<string, string>? collectionsByAppId = null,
        IReadOnlyDictionary<string, SteamLocalAppInfo>? localAppStats = null,
        IReadOnlyDictionary<string, string>? resolvedNamesByAppId = null,
        bool includeMissingCollectionApps = false)
    {
        var gamesArray = ResolveGamesArray(json);
        var items = new List<ParsedMediaItemDto>();
        var seenAppIds = new HashSet<string>(StringComparer.Ordinal);

        foreach (var game in gamesArray.EnumerateArray())
        {
            var appId = (String(game, "appid") ?? String(game, "appId") ?? String(game, "id"))?.Trim();
            if (!string.IsNullOrWhiteSpace(appId))
            {
                seenAppIds.Add(appId);
            }

            var name = String(game, "name") ?? String(game, "title") ?? "";
            if (string.IsNullOrWhiteSpace(name) &&
                !string.IsNullOrWhiteSpace(appId) &&
                resolvedNamesByAppId is not null &&
                resolvedNamesByAppId.TryGetValue(appId, out var resolvedName))
            {
                name = resolvedName;
            }
            if (string.IsNullOrWhiteSpace(name)) continue;

            var localInfo = !string.IsNullOrWhiteSpace(appId) &&
                            localAppStats is not null &&
                            localAppStats.TryGetValue(appId, out var foundLocal)
                ? foundLocal
                : null;

            var minutes = Number(game, "playtime_forever") ?? Number(game, "playtimeForever") ?? Number(game, "minutesPlayed") ?? 0;
            if (minutes <= 0 && localInfo is { PlaytimeMinutes: > 0 })
            {
                minutes = localInfo.PlaytimeMinutes;
            }

            if (minutes < minPlaytimeMinutes) continue;

            var minutes2Weeks = Number(game, "playtime_2weeks") ?? Number(game, "playtime2Weeks") ?? localInfo?.Playtime2WeeksMinutes ?? 0;
            var lastPlayedUnix = Long(game, "rtime_last_played") ?? Long(game, "rtimeLastPlayed");
            var lastPlayedUtc = lastPlayedUnix is > 0 && lastPlayedUnix <= DateTimeOffset.MaxValue.ToUnixTimeSeconds()
                ? DateTimeOffset.FromUnixTimeSeconds(lastPlayedUnix.Value).UtcDateTime
                : localInfo?.LastPlayedUtc;

            string? collectionName = null;
            if (!string.IsNullOrWhiteSpace(appId) &&
                collectionsByAppId is not null &&
                collectionsByAppId.TryGetValue(appId, out var matchedCollection))
            {
                collectionName = matchedCollection;
            }

            items.Add(BuildItem(appId, name, minutes, minutes2Weeks, collectionName, lastPlayedUtc));
        }

        // Games played via Friend's Pass, Demo, or Steam Family Sharing are omitted by GetOwnedGames,
        // yet appear in the user's explicit custom collections (cloud-storage-namespace-1.json).
        if (includeMissingCollectionApps && collectionsByAppId is not null)
        {
            foreach (var (appId, collectionName) in collectionsByAppId)
            {
                if (string.IsNullOrWhiteSpace(appId) || !seenAppIds.Add(appId)) continue;

                var localInfo = localAppStats is not null && localAppStats.TryGetValue(appId, out var foundLocal)
                    ? foundLocal
                    : null;

                var minutes = localInfo?.PlaytimeMinutes ?? 0;
                if (minutes < minPlaytimeMinutes) continue;

                var minutes2Weeks = localInfo?.Playtime2WeeksMinutes ?? 0;
                var name = resolvedNamesByAppId is not null &&
                           resolvedNamesByAppId.TryGetValue(appId, out var resolvedName) &&
                           !string.IsNullOrWhiteSpace(resolvedName)
                    ? resolvedName.Trim()
                    : $"Steam App {appId}";

                items.Add(BuildItem(appId, name, minutes, minutes2Weeks, collectionName, localInfo?.LastPlayedUtc));
            }
        }

        return items.ToArray();
    }

    public static HashSet<string> ExtractOwnedAppIds(string json)
    {
        var ids = new HashSet<string>(StringComparer.Ordinal);
        var gamesArray = ResolveGamesArray(json);
        foreach (var game in gamesArray.EnumerateArray())
        {
            var appId = (String(game, "appid") ?? String(game, "appId") ?? String(game, "id"))?.Trim();
            if (!string.IsNullOrWhiteSpace(appId))
            {
                ids.Add(appId);
            }
        }
        return ids;
    }

    private static JsonElement ResolveGamesArray(string json)
    {
        using var document = JsonDocument.Parse(json);
        var root = document.RootElement;
        if (root.TryGetProperty("response", out var response) && response.TryGetProperty("games", out var responseGames))
        {
            root = responseGames;
        }
        else if (root.TryGetProperty("games", out var games))
        {
            root = games;
        }
        if (root.ValueKind != JsonValueKind.Array)
        {
            throw new FormatException("Steam JSON must contain a games array.");
        }
        return root.Clone();
    }

    private static ParsedMediaItemDto BuildItem(
        string? appId,
        string name,
        int minutes,
        int minutes2Weeks,
        string? collectionName,
        DateTime? lastPlayedUtc)
    {
        var coverUrl = !string.IsNullOrWhiteSpace(appId)
            ? SteamCoverArt.LibraryUrl(appId)
            : null;
        var status = ResolveStatus(collectionName, minutes);
        var cleanTitle = SteamTitleRules.CleanSteamTitle(name);

        var sourceListName = !string.IsNullOrWhiteSpace(collectionName)
            ? collectionName
            : minutes2Weeks > 0
                ? "Недавно запускались"
                : minutes > 0
                    ? "Играл"
                    : "Не запускались (0 ч.)";

        return new ParsedMediaItemDto(
            Title: name,
            Type: "game",
            Status: status,
            CurrentProgress: (int)Math.Min((int)Math.Round(minutes / 60.0), int.MaxValue),
            ExternalId: appId,
            ExternalSource: "Steam",
            CoverUrl: coverUrl,
            AlternativeTitles: cleanTitle.Length > 0 && cleanTitle != name.Trim() ? [cleanTitle] : null,
            Platform: "PC",
            FolderName: collectionName,
            IsCustomFolder: !string.IsNullOrWhiteSpace(collectionName) ? true : null,
            SourceProvider: "steam",
            SourceSiteName: "Steam",
            SourceListName: sourceListName,
            ExternalUrl: !string.IsNullOrWhiteSpace(appId) ? $"https://store.steampowered.com/app/{appId}" : null,
            UpdatedAt: lastPlayedUtc,
            PlaytimeMinutes: minutes,
            SteamLastPlayedAt: lastPlayedUtc);
    }

    private static MediaStatus ResolveStatus(string? collectionName, int minutes)
    {
        if (!string.IsNullOrWhiteSpace(collectionName))
        {
            switch (collectionName.Trim().ToLowerInvariant())
            {
                case "пройдено" or "completed":
                    return MediaStatus.Completed;
                case "играю" or "играл" or "недавно запускались" or "in progress" or "playing":
                    return MediaStatus.InProgress;
                case "в планах" or "запланировано" or "пройти dlc" or "не запускались (0 ч.)" or "planned":
                    return MediaStatus.Planned;
                case "отложено" or "жду" or "on hold":
                    return MediaStatus.OnHold;
                case "брошено" or "удалено" or "dropped":
                    return MediaStatus.Dropped;
            }
        }
        return minutes > 0 ? MediaStatus.InProgress : MediaStatus.Planned;
    }

    private static string? String(JsonElement el, string name) => el.TryGetProperty(name, out var v) ? v.ToString() : null;
    private static int? Number(JsonElement el, string name) => el.TryGetProperty(name, out var v) && v.TryGetInt32(out var n) ? n : null;
    private static long? Long(JsonElement el, string name) =>
        el.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Number && v.TryGetInt64(out var n) ? n : null;
}
