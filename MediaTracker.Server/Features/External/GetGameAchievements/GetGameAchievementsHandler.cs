using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Rawg;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.External.GetGameAchievements;

public sealed record GetGameAchievementsQuery(
    string? SteamAppId,
    string? RawgId,
    string? Title,
    string? ExternalSource,
    string? ExternalId);

public interface IGetGameAchievementsHandler
{
    Task<Result<GameAchievementsResponse>> HandleAsync(GetGameAchievementsQuery query, CancellationToken ct);
    Task<Result<MediaDetailDto>> SyncSteamAsync(Guid mediaId, CancellationToken ct);
}

/// <summary>
/// Live re-read of the provider's list; the creation pipeline already stores its own copy on the
/// row (see <see cref="Features.Jobs.MediaEnrichmentJob"/>), so this backs the explicit refresh.
/// </summary>
public sealed class GetGameAchievementsHandler(RawgGameService gameService, AppDbContext db) : IGetGameAchievementsHandler
{
    public async Task<Result<GameAchievementsResponse>> HandleAsync(GetGameAchievementsQuery query, CancellationToken ct)
    {
        var achievements = await gameService.GetAchievementsAsync(
            query.SteamAppId,
            query.RawgId,
            query.Title,
            query.ExternalSource,
            query.ExternalId,
            ct);

        return Result<GameAchievementsResponse>.Success(achievements);
    }

    public async Task<Result<MediaDetailDto>> SyncSteamAsync(Guid mediaId, CancellationToken ct)
    {
        var item = await db.LoadMediaItemAsync(mediaId, ct);
        if (item is null)
            return Result<MediaDetailDto>.Failure(Error.NotFound($"Media item '{mediaId}' was not found."));

        if (item is not VideoGame game || GameAchievementEnrichment.GetSteamAppId(game) is not { } appId)
            return Result<MediaDetailDto>.Failure(Error.Validation("Link this game to Steam to sync achievements."));

        var steamId = await AppSettingStore.ReadAsync(db, "Steam_SteamId64", ct);
        if (string.IsNullOrWhiteSpace(steamId))
            return Result<MediaDetailDto>.Failure(Error.Validation("Import your Steam library to link your Steam account."));

        using var budget = CancellationTokenSource.CreateLinkedTokenSource(ct);
        budget.CancelAfter(TimeSpan.FromSeconds(15));
        try
        {
            var schemaTask = gameService.GetAchievementsAsync(appId, null, game.Title, "steam", appId, budget.Token);
            var playerTask = gameService.TryGetPlayerAchievementsAsync(steamId, appId, budget.Token);
            await Task.WhenAll(schemaTask, playerTask);

            var schema = await schemaTask;
            if (await playerTask is not { } player)
                return Result<MediaDetailDto>.Failure(Error.Unavailable("Steam player achievements are unavailable. Check your Steam Web API key and game details privacy."));

            if (schema.Achievements.Count < Math.Max(schema.TotalCount, player.Total))
                return Result<MediaDetailDto>.Failure(Error.Unavailable("Steam did not return the full achievement list."));

            // Validate the completed fetch against the latest link, then require that binding in the write transaction.
            if (await db.LoadMediaItemAsync(mediaId, ct) is not VideoGame current
                || GameAchievementEnrichment.GetSteamAppId(current) != appId
                || !await db.StoreGameAchievementsAsync(current, GameAchievementEnrichment.SerializeSchema(schema, appId),
                    player.Unlocked, ct, requireUnchangedLinks: true))
                return Result<MediaDetailDto>.Failure(Error.Conflict("The game's Steam link changed while syncing achievements."));

            MediaListCache.Invalidate();
            return Result<MediaDetailDto>.Success(await MediaDetailProjection.ToDetailDtoAsync(db, current, ct));
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            return Result<MediaDetailDto>.Failure(Error.Unavailable("Steam achievements took too long to load."));
        }
    }
}
