using System.Net.Http.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.DeleteMedia;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.MangaDex;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;

namespace MediaTracker.Server.Features.Media.ManageCovers;

public sealed record AddCoverByUrlCommand(Guid MediaId, string Url, string? Source, bool SetAsActive);

public sealed record AddCoverFileCommand(Guid MediaId, Stream Content, string? Source, bool SetAsActive);

public sealed record SelectCoverCommand(Guid MediaId, string CoverId);

public sealed record DeleteCoverCommand(Guid MediaId, string CoverId);

public interface ICoverManager
{
    Task<Result<MediaDetailDto>> AddByUrlAsync(AddCoverByUrlCommand command, CancellationToken ct);

    Task<Result<MediaDetailDto>> AddFromFileAsync(AddCoverFileCommand command, CancellationToken ct);

    Task<Result<MediaDetailDto>> SelectAsync(SelectCoverCommand command, CancellationToken ct);

    Task<Result<MediaDetailDto>> DeleteAsync(DeleteCoverCommand command, CancellationToken ct);

    Task<Result<MediaDetailDto>> FetchVolumesAsync(Guid mediaId, CancellationToken ct);
}

/// <summary>
/// The cover gallery's write side: add a variant (by URL or upload), make one active, delete one.
/// Everything goes through <see cref="MediaCoverCollection"/>, so a row written before the gallery
/// existed gets its current poster registered as entry #1 the first time any of these runs.
/// </summary>
public sealed class CoverManager(
    AppDbContext db,
    IImageStorageService imageStorage,
    IHttpClientFactory httpClientFactory,
    ILogger<CoverManager>? logger = null) : ICoverManager
{
    public async Task<Result<MediaDetailDto>> AddByUrlAsync(AddCoverByUrlCommand command, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(command.Url))
        {
            return Result<MediaDetailDto>.Failure(Error.Validation("Cover URL must not be empty."));
        }

        return await AddVariantAsync(
            command.MediaId,
            () => imageStorage.SaveCoverVariantAsync(command.Url, command.MediaId, command.Source, ct),
            command.SetAsActive,
            ct);
    }

    public async Task<Result<MediaDetailDto>> AddFromFileAsync(AddCoverFileCommand command, CancellationToken ct) =>
        await AddVariantAsync(
            command.MediaId,
            () => imageStorage.SaveCoverVariantAsync(command.Content, command.MediaId, command.Source, ct),
            command.SetAsActive,
            ct);

    public async Task<Result<MediaDetailDto>> SelectAsync(SelectCoverCommand command, CancellationToken ct)
    {
        var item = await db.LoadMediaItemAsync(command.MediaId, ct);
        if (item is null)
        {
            return NotFound(command.MediaId);
        }

        var covers = MediaCoverCollection.Parse(item.CoversJson);
        var chosen = covers.Find(cover => cover.Id == command.CoverId);
        if (chosen is null)
        {
            return Result<MediaDetailDto>.Failure(
                Error.NotFound($"Cover variant '{command.CoverId}' was not found on media item '{command.MediaId}'."));
        }

        // Picking a gallery variant is a display choice, not a manual edit: a later metadata
        // refresh must not be treated as an overwrite confirm (covers are additive anyway — the
        // refresh appends a variant and leaves the active poster alone).
        item.CoverUrl = chosen.ThumbUrl;
        item.MarkUpdated();
        await db.UpdateMediaItemAsync(item, ct);
        MediaListCache.Invalidate();

        return Result<MediaDetailDto>.Success(await MediaDetailProjection.ToDetailDtoAsync(db, item, ct));
    }

    public async Task<Result<MediaDetailDto>> DeleteAsync(DeleteCoverCommand command, CancellationToken ct)
    {
        var item = await db.LoadMediaItemAsync(command.MediaId, ct);
        if (item is null)
        {
            return NotFound(command.MediaId);
        }

        var covers = MediaCoverCollection.Parse(item.CoversJson);
        var removed = covers.Find(cover => cover.Id == command.CoverId);
        if (removed is null)
        {
            return Result<MediaDetailDto>.Failure(
                Error.NotFound($"Cover variant '{command.CoverId}' was not found on media item '{command.MediaId}'."));
        }

        covers.Remove(removed);
        item.CoversJson = MediaCoverCollection.Serialize(covers);

        // The active poster must never dangle: fall through to the next variant, or to none at all
        // when the gallery just went empty.
        if (item.CoverUrl is { } active
            && (active.Split('?')[0].Equals(removed.ThumbUrl, StringComparison.OrdinalIgnoreCase)
                || covers.Count == 0))
        {
            item.CoverUrl = covers.Count > 0 ? covers[^1].ThumbUrl : null;
        }

        item.MarkUpdated();
        await db.UpdateMediaItemAsync(item, ct);
        MediaListCache.Invalidate();
        await DeleteCoverFilesAsync(item.Id, removed);

        return Result<MediaDetailDto>.Success(await MediaDetailProjection.ToDetailDtoAsync(db, item, ct));
    }

    public async Task<Result<MediaDetailDto>> FetchVolumesAsync(Guid mediaId, CancellationToken ct)
    {
        var item = await db.LoadMediaItemAsync(mediaId, ct);
        if (item is null)
        {
            return NotFound(mediaId);
        }

        if (item is not Manga manga)
        {
            return Result<MediaDetailDto>.Failure(Error.Validation("Только манга поддерживает загрузку обложек томов."));
        }

        string? mangaDexId = null;
        if (string.Equals(manga.ExternalSource, "MangaDex", StringComparison.OrdinalIgnoreCase)
            && Guid.TryParse(manga.ExternalId, out _))
        {
            mangaDexId = manga.ExternalId;
        }

        var client = httpClientFactory.CreateClient("mangadex");
        if (mangaDexId is null)
        {
            var title = manga.RomajiTitle ?? manga.OriginalTitle ?? manga.Title;
            mangaDexId = await MangaDexMetadataProvider.ResolveMangaIdAsync(client, manga.ExternalId, title, ct);
        }

        if (string.IsNullOrWhiteSpace(mangaDexId))
        {
            return Result<MediaDetailDto>.Failure(Error.NotFound("Подтверждённый MangaDex ID не найден для этого тайтла."));
        }

        var url = $"cover?manga[]={Uri.EscapeDataString(mangaDexId)}&limit=20&order[volume]=asc";
        MdCoverListResponse? response;
        try
        {
            response = await client.GetFromJsonAsync(url, AppJsonSerializerContext.Default.MdCoverListResponse, ct);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            return Result<MediaDetailDto>.Failure(Error.Unavailable($"Ошибка запроса к MangaDex API: {ex.Message}"));
        }

        if (response?.Data is null || response.Data.Count == 0)
        {
            return Result<MediaDetailDto>.Failure(Error.NotFound("Обложки томов не найдены на MangaDex."));
        }

        MediaCoverCollection.EnsureLegacyCoverRegistered(item);
        var covers = MediaCoverCollection.Parse(item.CoversJson);
        var addedAny = false;

        foreach (var coverData in response.Data)
        {
            var fileName = coverData.Attributes?.FileName;
            if (string.IsNullOrWhiteSpace(fileName)) continue;

            var volume = coverData.Attributes?.Volume;
            var label = !string.IsNullOrWhiteSpace(volume)
                ? $"MangaDex · Том {volume}"
                : "MangaDex · Обложка";

            if (covers.Any(c => c.Source == label)) continue;

            var coverUrl = $"https://uploads.mangadex.org/covers/{mangaDexId}/{fileName}.512.jpg";
            var variant = await imageStorage.SaveCoverVariantAsync(coverUrl, item.Id, label, ct);
            if (variant is not null)
            {
                covers.Add(variant);
                addedAny = true;
            }
        }

        if (addedAny)
        {
            item.CoversJson = MediaCoverCollection.Serialize(covers);
            item.MarkUpdated();
            await db.UpdateMediaItemAsync(item, ct);
            MediaListCache.Invalidate();
        }

        return Result<MediaDetailDto>.Success(await MediaDetailProjection.ToDetailDtoAsync(db, item, ct));
    }

    private async Task<Result<MediaDetailDto>> AddVariantAsync(
        Guid mediaId,
        Func<Task<MediaCoverItemDto?>> download,
        bool setAsActive,
        CancellationToken ct)
    {
        var item = await db.LoadMediaItemAsync(mediaId, ct);
        if (item is null)
        {
            return NotFound(mediaId);
        }

        MediaCoverCollection.EnsureLegacyCoverRegistered(item);

        var variant = await download();
        if (variant is null)
        {
            return Result<MediaDetailDto>.Failure(
                Error.Validation("The cover could not be downloaded or decoded. Check the URL and the image size (10 MB max)."));
        }

        var covers = MediaCoverCollection.Parse(item.CoversJson);
        covers.Add(variant);
        item.CoversJson = MediaCoverCollection.Serialize(covers);

        if (setAsActive)
        {
            // Same as SelectAsync: activating a variant is a display choice, not a manual edit.
            item.CoverUrl = variant.ThumbUrl;
        }

        item.MarkUpdated();
        await db.UpdateMediaItemAsync(item, ct);
        MediaListCache.Invalidate();

        return Result<MediaDetailDto>.Success(await MediaDetailProjection.ToDetailDtoAsync(db, item, ct));
    }

    private Task DeleteCoverFilesAsync(Guid mediaId, MediaCoverItemDto removed)
    {
        if (removed.Id != MediaCoverCollection.LegacyCoverId)
            return DeletedMediaAssets.CleanupImageAsync(db, $"/media-assets/{mediaId}/covers/{removed.Id}/",
                () => imageStorage.DeleteCoverVariant(mediaId, removed.Id), logger);

        // A legacy entry stores URLs rather than a variant ID. Only delete the owner's
        // own rendition pair or an unshared, flat legacy raster.
        var prefix = $"/media-assets/{mediaId}/cover/";
        var thumb = removed.ThumbUrl?.Split('?', '#')[0];
        var original = removed.OriginalUrl?.Split('?', '#')[0];
        if (thumb == prefix + "thumb.webp" && original == prefix + "original.webp")
        {
            return DeletedMediaAssets.CleanupImageAsync(db, prefix, () =>
            {
                imageStorage.DeleteCover(thumb);
                imageStorage.DeleteCover(original);
            }, logger);
        }

        if (thumb is not null && thumb == original && DeletedMediaAssets.IsFlatCover(thumb))
            return DeletedMediaAssets.CleanupImageAsync(db, thumb, () => imageStorage.DeleteCover(thumb), logger);

        return Task.CompletedTask;
    }

    private static Result<MediaDetailDto> NotFound(Guid mediaId) =>
        Result<MediaDetailDto>.Failure(Error.NotFound($"Media item '{mediaId}' was not found."));
}
