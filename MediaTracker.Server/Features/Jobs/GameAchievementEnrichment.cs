using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Rawg;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Jobs;

public sealed record SteamImportAchievements(string? SteamId64, string? ApiKey, bool SyncPlayer = true);

internal static class GameAchievementEnrichment
{
    public static string? GetSteamAppId(MediaItem item) =>
        string.Equals(item.ExternalSource, "steam", StringComparison.OrdinalIgnoreCase) && !string.IsNullOrWhiteSpace(item.ExternalId)
            ? item.ExternalId
            : LinkedSourceCatalog.GetFor(item).FirstOrDefault(source =>
                source.Source.Equals("steam", StringComparison.OrdinalIgnoreCase)
                && !string.IsNullOrWhiteSpace(source.ExternalId))?.ExternalId;

    public static async Task SyncAsync(
        IServiceProvider services, AppDbContext db, MediaItem item, CancellationToken ct,
        string? discoveredSteamAppId = null, bool includeRawg = false, SteamImportAchievements? import = null)
    {
        if (item is not VideoGame game || services.GetService<RawgGameService>() is not { } gameService) return;

        var steamAppId = GetSteamAppId(game) ?? discoveredSteamAppId;
        var isRawg = includeRawg && string.Equals(game.ExternalSource, "rawg", StringComparison.OrdinalIgnoreCase);
        if (string.IsNullOrWhiteSpace(steamAppId) && !isRawg) return;

        using var budget = CancellationTokenSource.CreateLinkedTokenSource(ct);
        budget.CancelAfter(TimeSpan.FromSeconds(15));
        var token = budget.Token;
        string? schema = null;
        IReadOnlyList<string> unlocked = [];
        try
        {
            if (!HasCachedSchema(game.AchievementsJson, steamAppId))
            {
                var result = await gameService.GetAchievementsAsync(
                    steamAppId,
                    isRawg ? game.ExternalId : null,
                    game.Title,
                    steamAppId is null ? game.ExternalSource : "steam",
                    steamAppId ?? game.ExternalId,
                    token,
                    import?.ApiKey);
                if (result.Achievements.Count > 0)
                {
                    schema = SerializeSchema(result, steamAppId);
                }
            }

            if (steamAppId is not null && import?.SyncPlayer != false)
            {
                var steamId = import?.SteamId64 ?? await AppSettingStore.ReadAsync(db, "Steam_SteamId64", token);
                if (!string.IsNullOrWhiteSpace(steamId))
                {
                    unlocked = await gameService.GetPlayerAchievementsAsync(steamId, steamAppId, token, import?.ApiKey);
                }
            }
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            // Save any schema obtained before the provider budget expired.
        }

        if (schema is not null || unlocked.Count > 0)
        {
            await db.StoreGameAchievementsAsync(game, schema, unlocked, ct);
        }
    }

    internal static string SerializeSchema(GameAchievementsResponse result, string? steamAppId) =>
        JsonSerializer.Serialize(
            new CachedAchievementsPayload(result.TotalCount, result.Achievements, steamAppId),
            AppJsonSerializerContext.Default.CachedAchievementsPayload);

    private static bool HasCachedSchema(string? json, string? steamAppId)
    {
        if (string.IsNullOrWhiteSpace(json)) return false;
        if (steamAppId is null) return true;

        try
        {
            var schema = JsonSerializer.Deserialize(json, AppJsonSerializerContext.Default.CachedAchievementsPayload);
            return schema?.SteamAppId == steamAppId && schema.Items is { Count: > 0 }
                && schema.Items.Count >= schema.Total && schema.Items.Any(item => item.GlobalPercent.HasValue);
        }
        catch (JsonException)
        {
            return false;
        }
    }
}

public sealed record CachedAchievementsPayload(int Total, IReadOnlyList<GameAchievementItem> Items, string? SteamAppId = null);
