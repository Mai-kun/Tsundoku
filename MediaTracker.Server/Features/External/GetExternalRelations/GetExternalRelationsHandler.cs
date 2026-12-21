using System.Net;
using System.Text.Json;
using Dapper;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.AniList;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Kitsu;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.MangaDex;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.MangaUpdates;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Rawg;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Shikimori;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Tmdb;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.External.GetExternalRelations;

public sealed record GetExternalRelationsQuery(
    string? Type,
    string? ExternalId,
    string? Title,
    string? Source,
    string? Kind,
    Guid? MediaId = null,
    string? ExternalSource = null)
{
    public MediaItem? LibraryItem { get; init; }
    public bool ForceRefresh { get; init; }
    public bool IsBackgroundScan { get; init; }
}

public interface IGetExternalRelationsHandler
{
    Task<Result<IReadOnlyList<ExternalRelationDto>>> HandleAsync(
        GetExternalRelationsQuery query,
        CancellationToken ct);
}

public sealed class GetExternalRelationsHandler(
    RawgGameService gameService,
    TmdbRelationService tmdbRelations,
    IMetadataProviderResolver providerResolver,
    IMemoryCache cache,
    AppDbContext db) : IGetExternalRelationsHandler
{
    private static readonly TimeSpan CacheDuration = TimeSpan.FromMinutes(10);
    private sealed record CheckedRelations(IReadOnlyList<ExternalRelationDto> Items, DateTime CheckedAt);

    public async Task<Result<IReadOnlyList<ExternalRelationDto>>> HandleAsync(
        GetExternalRelationsQuery query,
        CancellationToken ct)
    {
        var source = NormalizeSource(query.Source);
        var type = NormalizeType(query.Type, source);
        var item = query.LibraryItem;
        if (item is null && query.MediaId is { } mediaId)
        {
            item = await db.LoadMediaItemAsync(mediaId, ct);
            if (item is null)
            {
                return Result<IReadOnlyList<ExternalRelationDto>>.Failure(Error.NotFound("Library item was not found."));
            }
        }

        item ??= await FindLegacyItemAsync(query, type, ct);
        if (item is not null)
        {
            type = AggregatorTypes.Resolve(item);
        }

        var kind = query.Kind?.Trim().ToLowerInvariant() ?? "related";
        source = source.Length == 0 ? DefaultSource(type) : source;
        if (source == "steam" && type == "game")
        {
            source = "rawg";
        }

        var externalId = ResolveExternalId(query, item, source);
        var title = item?.Title ?? query.Title;
        if (source == "rawg")
        {
            title = SteamTitleRules.CleanSteamTitle(title);
        }
        else if (source == "tmdb")
        {
            title = string.IsNullOrWhiteSpace(item?.OriginalTitle) ? title?.Trim() : item.OriginalTitle.Trim();
        }

        var releaseYear = item?.ReleaseYear;
        var save = !query.IsBackgroundScan && kind == "related" && item is not null;
        if (save && !query.ForceRefresh && item!.RelationsCheckedAt is not null &&
            NormalizeSource(item.RelatedSource) == source &&
            RelatedMediaCache.TryDeserialize(item.RelatedMediaJson, item.RelatedSource, out var stored))
        {
            return Result<IReadOnlyList<ExternalRelationDto>>.Success(stored);
        }

        var cacheKey = ("external-relations", kind, type, source, externalId, title, releaseYear);
        try
        {
            if (query.ForceRefresh || !cache.TryGetValue(cacheKey, out CheckedRelations? checkedRelations) ||
                checkedRelations is null)
            {
                var checkedAt = DateTime.UtcNow;
                var related = await FetchAsync(type, source, externalId, title, releaseYear, kind, ct);
                if (related is null)
                {
                    return Unconfirmed(query, source);
                }

                checkedRelations = new CheckedRelations(related, checkedAt);
                cache.Set(cacheKey, checkedRelations, CacheDuration);
            }

            if (save)
            {
                await SaveCheckedAsync(item!, source, checkedRelations, ct);
            }
            return Result<IReadOnlyList<ExternalRelationDto>>.Success(checkedRelations.Items);
        }
        catch (HttpRequestException ex) when (ex.StatusCode == HttpStatusCode.NotFound)
        {
            return Unconfirmed(query, source);
        }
        catch (Exception ex) when (ex is HttpRequestException or JsonException or SourceUnavailableException
            || ex is OperationCanceledException && !ct.IsCancellationRequested)
        {
            var detail = ex is HttpRequestException { StatusCode: { } status }
                ? $" (HTTP {(int)status})"
                : string.Empty;
            return Result<IReadOnlyList<ExternalRelationDto>>.Failure(
                Error.Unavailable($"Could not load relations from {source}{detail}."));
        }
    }

    private static Result<IReadOnlyList<ExternalRelationDto>> Unconfirmed(GetExternalRelationsQuery query, string source) =>
        query.IsBackgroundScan || query.ForceRefresh ||
            string.Equals(query.Kind, "recommendations", StringComparison.OrdinalIgnoreCase)
            ? Result<IReadOnlyList<ExternalRelationDto>>.Failure(Error.NotFound($"No matching title could be checked in {source}."))
            : Result<IReadOnlyList<ExternalRelationDto>>.Success([]);

    private async Task SaveCheckedAsync(MediaItem item, string source, CheckedRelations checkedRelations, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        await db.Connection.ExecuteAsync(
            """
            UPDATE MediaItems
            SET RelatedMediaJson = @json, RelatedSource = @source, RelationsCheckedAt = @checkedAt
            WHERE Id = @id AND ExternalSource IS @externalSource AND ExternalId IS @externalId
                AND LinkedSourcesJson IS @linkedSources AND Title = @title AND OriginalTitle IS @originalTitle
                AND ReleaseYear IS @releaseYear
                AND (RelationsCheckedAt IS NULL OR RelationsCheckedAt <= @checkedAt);
            """,
            new
            {
                id = item.Id.ToString().ToUpperInvariant(),
                json = RelatedMediaCache.Serialize(checkedRelations.Items),
                source,
                checkedAt = checkedRelations.CheckedAt.ToString("O"),
                externalSource = item.ExternalSource,
                externalId = item.ExternalId,
                linkedSources = item.LinkedSourcesJson,
                title = item.Title,
                originalTitle = item.OriginalTitle,
                releaseYear = item.ReleaseYear,
            });
    }

    private static string? ResolveExternalId(GetExternalRelationsQuery query, MediaItem? item, string source)
    {
        if (item is not null)
        {
            var linked = LinkedSourceCatalog.GetFor(item).FirstOrDefault(candidate =>
                candidate.ExternalId.Length > 0 && NormalizeSource(candidate.Source) == source);
            if (linked is not null)
            {
                return linked.ExternalId;
            }

            return NormalizeSource(item.ExternalSource) == source
                ? LinkedSourceCatalog.NormalizeExternalId(source, item.ExternalId)
                : null;
        }

        return NormalizeSource(query.ExternalSource) == source
            ? LinkedSourceCatalog.NormalizeExternalId(source, query.ExternalId)
            : null;
    }

    /// <summary>Older detail clients send the card's title and primary ID without identifying its source.</summary>
    private async Task<MediaItem?> FindLegacyItemAsync(GetExternalRelationsQuery query, string type, CancellationToken ct)
    {
        if (query.MediaId is not null || string.IsNullOrWhiteSpace(query.Title))
        {
            return null;
        }

        var conn = await db.OpenConnectionAsync(ct);

        var matches = (await conn.QueryAsync<string>("""
            SELECT Id FROM MediaItems
            WHERE (CASE WHEN Movie_IsAnime = 1 OR TvShow_IsAnime = 1 THEN 'anime' ELSE lower(MediaType) END) = @type
              AND (@externalId IS NULL OR ExternalId = @externalId)
              AND (@title = Title COLLATE NOCASE OR @title = OriginalTitle COLLATE NOCASE
                   OR @title = Manga_RomajiTitle COLLATE NOCASE OR @title = Movie_RomajiTitle COLLATE NOCASE
                   OR @title = TvShow_RomajiTitle COLLATE NOCASE)
            LIMIT 2;
            """, new
        {
            externalId = string.IsNullOrWhiteSpace(query.ExternalId) ? null : query.ExternalId,
            title = query.Title.Trim(),
            type,
        })).ToList();

        return matches is [var match] && Guid.TryParse(match, out var id)
            ? await db.LoadMediaItemAsync(id, ct)
            : null;
    }

    private async Task<IReadOnlyList<ExternalRelationDto>?> FetchAsync(
        string type, string source, string? externalId, string? title, int? releaseYear, string kind, CancellationToken ct)
    {
        var wantsRecommendations = kind == "recommendations";
        if (source == "rawg" && type == "game")
        {
            var games = wantsRecommendations
                ? await gameService.GetRecommendationsAsync(
                    externalId, title, null, null, ct, requireConfirmed: true, releaseYear)
                : await gameService.GetRelatedAsync(externalId, title, null, null, ct, releaseYear);
            if (games is null)
            {
                return null;
            }

            return [.. games.Select(game => new ExternalRelationDto(
                wantsRecommendations ? "OTHER" : RelatedMediaCache.GameSeries,
                new ExternalMediaDto
                {
                    ExternalId = game.Id,
                    Title = game.Title,
                    CoverUrl = game.CoverUrl,
                    ReleaseDate = game.ReleaseDate,
                    Rating = game.Score,
                    Type = "game",
                    ExternalSource = "rawg",
                }))];
        }

        if (source == "tmdb" && type is "movie" or "tvshow")
        {
            return await tmdbRelations.GetRelatedAsync(externalId, title, type == "tvshow" ? "tv" : type,
                wantsRecommendations, kind == "series", releaseYear, ct);
        }

        if (string.IsNullOrWhiteSpace(externalId))
        {
            return null;
        }

        var provider = providerResolver.Resolve(type, source);
        if (provider is AniListMetadataProvider aniList && source == "anilist")
        {
            if (wantsRecommendations)
            {
                var recommendations = await aniList.GetRecommendationsAsync(externalId, false, null, ct);
                return [.. recommendations.Select(recommendation => new ExternalRelationDto(
                    "OTHER",
                    new ExternalMediaDto
                    {
                        ExternalId = recommendation.Id,
                        Title = recommendation.Title,
                        CoverUrl = recommendation.CoverUrl,
                        Rating = recommendation.Rating,
                        Type = type,
                        ExternalSource = recommendation.Source,
                    }))];
            }

            return await aniList.GetRelationsAsync(externalId, false, null, ct);
        }

        if (wantsRecommendations)
        {
            return null;
        }

        return (source, provider) switch
        {
            ("mangadex", MangaDexMetadataProvider mangaDex) => await mangaDex.GetRelationsAsync(externalId, ct),
            ("kitsu", KitsuMetadataProvider kitsu) => await kitsu.GetRelationsAsync(externalId, ct),
            ("shikimori", ShikimoriMetadataProvider shikimori) => await shikimori.GetRelationsAsync(externalId, type, ct),
            ("mangaupdates", MangaUpdatesMetadataProvider mangaUpdates) => await mangaUpdates.GetRelationsAsync(externalId, ct),
            _ => null,
        };
    }

    private static string NormalizeSource(string? source) =>
        string.IsNullOrWhiteSpace(source) ? string.Empty : MediaMerger.NormalizeSourceKey(source);

    private static string NormalizeType(string? type, string source) => type?.Trim().ToLowerInvariant() switch
    {
        "games" => "game",
        "movies" => "movie",
        "tvseries" or "tv" => "tvshow",
        "books" or "lightnovel" or "ranobe" => "book",
        null or "" => source switch
        {
            "rawg" or "steam" => "game",
            "mangadex" or "mangaupdates" => "manga",
            "tmdb" => "movie",
            _ => "anime",
        },
        var value => value,
    };

    internal static string DefaultSource(string type) => type switch
    {
        "anime" or "manga" => "anilist",
        "movie" or "tvshow" => "tmdb",
        "game" => "rawg",
        _ => string.Empty,
    };
}
