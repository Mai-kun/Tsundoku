using Dapper;
using FluentValidation;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Features.Lists;

public sealed record CustomListSummaryDto(
    Guid Id, string Name, string? Description, string? Icon, string? Color,
    int ItemsCount, DateTime UpdatedAt, IReadOnlyList<string?> PreviewCovers,
    bool IsSmart, string? SmartQueryJson);

public sealed record CustomListDetailDto(
    Guid Id, string Name, string? Description, string? Icon, string? Color,
    DateTime CreatedAt, DateTime UpdatedAt, IReadOnlyList<MediaListDto> Items,
    bool IsSmart, string? SmartQueryJson);

public sealed record CreateListRequest(string Name, string? Description, string? Icon, string? Color, string? SmartQueryJson);
public sealed record UpdateListRequest(string Name, string? Description, string? Icon, string? Color, string? SmartQueryJson);
public sealed record AddMediaToListRequest(Guid MediaId);
public sealed record SmartListPreviewDto(int ItemsCount, IReadOnlyList<string?> PreviewCovers);

public sealed class CreateListRequestValidator : AbstractValidator<CreateListRequest>
{
    public CreateListRequestValidator()
    {
        RuleFor(request => request.Name).Must(name => !string.IsNullOrWhiteSpace(name)).WithMessage("Name is required.").MaximumLength(100);
        RuleFor(request => request.Description).MaximumLength(500);
    }
}

public sealed class UpdateListRequestValidator : AbstractValidator<UpdateListRequest>
{
    public UpdateListRequestValidator()
    {
        RuleFor(request => request.Name).Must(name => !string.IsNullOrWhiteSpace(name)).WithMessage("Name is required.").MaximumLength(100);
        RuleFor(request => request.Description).MaximumLength(500);
    }
}

public sealed class ListsService(AppDbContext db)
{
    public async Task<SmartListPreviewDto?> PreviewAsync(SmartListQueryDto query, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        if (!SmartListEvaluator.IsValidPreview(query)) return null;

        var blurredSources = await CoverBlurSettings.ReadAsync(db, ct);
        var limit = query.Limit ?? int.MaxValue;
        var size = Math.Min(4, limit);
        var first = new List<MediaItem>(size * 2);
        var count = 0;
        await foreach (var batch in db.ReadSmartPreviewBatchesAsync(query.MaxEpisodes.HasValue, ct))
        {
            var matches = SmartListEvaluator.Evaluate(batch, query);
            // Capping each batch at the global limit preserves the capped sum
            // and every candidate for the first four positions.
            count = Math.Min(limit, count + matches.Count);
            for (var i = 0; i < Math.Min(size, matches.Count); i++) first.Add(matches[i]);
            SmartListEvaluator.Sort(first, query);
            if (first.Count > size) first.RemoveRange(size, first.Count - size);
        }
        return new(count, first.Select(item => PreviewCover(item, blurredSources)).ToArray());
    }

    public async Task<IReadOnlyList<CustomListSummaryDto>> GetListsAsync(CancellationToken ct)
    {
        var conn = await db.OpenConnectionAsync(ct);

        var lists = await db.GetCustomListsAsync(ct);
        if (lists.Count == 0) return [];
        var blurredSources = await CoverBlurSettings.ReadAsync(db, ct);

        // Load all media once only when a smart list exists; manual lists load just their preview IDs.
        List<MediaItem>? allMedia = null;
        Dictionary<Guid, MediaItem>? mediaById = null;
        if (lists.Any(list => list.SmartQueryJson != null))
        {
            allMedia = await db.LoadAllMediaItemsAsync(ct, includeDetailBlobs: false);
            mediaById = new Dictionary<Guid, MediaItem>(allMedia.Count);
            foreach (var m in allMedia) mediaById[m.Id] = m;
        }

        // First collect manual list items so preview cover IDs can be fetched in a single batch if needed.
        var manualItemsByList = new Dictionary<Guid, List<CustomListItem>>();
        HashSet<Guid>? neededPreviewIds = mediaById is null ? [] : null;
        foreach (var list in lists)
        {
            if (list.SmartQueryJson is { } json && SmartListEvaluator.ParseQuery(json) is not null)
            {
                continue;
            }
            var items = await db.GetCustomListItemsAsync(list.Id, ct);
            manualItemsByList[list.Id] = items;
            if (neededPreviewIds is not null)
            {
                var previewCount = Math.Min(4, items.Count);
                for (var i = 0; i < previewCount; i++) neededPreviewIds.Add(items[i].MediaItemId);
            }
        }

        mediaById ??= neededPreviewIds is { Count: > 0 }
            ? await db.LoadMediaItemsByIdsAsync(neededPreviewIds, ct)
            : [];

        var summaries = new List<CustomListSummaryDto>(lists.Count);
        foreach (var list in lists)
        {
            if (list.SmartQueryJson is { } json && SmartListEvaluator.ParseQuery(json) is { } query)
            {
                var matched = SmartListEvaluator.Evaluate(allMedia!, query);
                var previewCount = Math.Min(4, matched.Count);
                var previews = new string?[previewCount];
                for (var i = 0; i < previewCount; i++)
                    previews[i] = PreviewCover(matched[i], blurredSources);
                summaries.Add(new CustomListSummaryDto(
                    list.Id, list.Name, list.Description, list.Icon, list.Color,
                    matched.Count, list.UpdatedAt,
                    previews,
                    IsSmart: true, SmartQueryJson: list.SmartQueryJson));
                continue;
            }

            var items = manualItemsByList[list.Id];
            var manualPreviewCount = Math.Min(4, items.Count);
            var manualPreviews = new string?[manualPreviewCount];
            for (var i = 0; i < manualPreviewCount; i++)
            {
                manualPreviews[i] = mediaById.TryGetValue(items[i].MediaItemId, out var media)
                    ? PreviewCover(media, blurredSources) : null;
            }
            summaries.Add(new CustomListSummaryDto(
                list.Id, list.Name, list.Description, list.Icon, list.Color,
                items.Count, list.UpdatedAt,
                manualPreviews,
                IsSmart: false, SmartQueryJson: null));
        }
        return summaries;
    }

    private static string? PreviewCover(MediaItem item, IReadOnlyList<string> blurredSources) =>
        CoverBlurSettings.IsBlurred(item, blurredSources) ? null : item.CoverUrl;

    public async Task<CustomListDetailDto?> GetListDetailAsync(Guid id, CancellationToken ct)
    {
        var conn = await db.OpenConnectionAsync(ct);

        var list = await db.GetCustomListAsync(id, ct);
        if (list is null) return null;
        var blurredSources = await CoverBlurSettings.ReadAsync(db, ct);

        if (list.SmartQueryJson is { } json && SmartListEvaluator.ParseQuery(json) is { } query)
        {
            var allMedia = await db.LoadAllMediaItemsAsync(ct, includeDetailBlobs: false);
            var matched = SmartListEvaluator.Evaluate(allMedia, query);
            return new CustomListDetailDto(
                list.Id, list.Name, list.Description, list.Icon, list.Color,
                list.CreatedAt, list.UpdatedAt,
                matched.Select(item => MediaResponseMapper.ToListDto(item, blurredSources)).ToArray(),
                IsSmart: true, SmartQueryJson: list.SmartQueryJson);
        }

        var items = await db.GetCustomListItemsAsync(id, ct);
        var ids = items.Select(static item => item.MediaItemId).ToArray();
        var mediaById = await db.LoadMediaItemsByIdsAsync(ids, ct);
        var dtos = new List<MediaListDto>(items.Count);
        foreach (var item in items)
        {
            if (mediaById.TryGetValue(item.MediaItemId, out var media))
            {
                dtos.Add(MediaResponseMapper.ToListDto(media, blurredSources));
            }
        }
        return new CustomListDetailDto(
            list.Id, list.Name, list.Description, list.Icon, list.Color,
            list.CreatedAt, list.UpdatedAt,
            dtos,
            IsSmart: false, SmartQueryJson: null);
    }

    public async Task<Guid> CreateAsync(CreateListRequest request, CancellationToken ct)
    {
        var now = DateTime.UtcNow;
        var list = new CustomList
        {
            Name = request.Name.Trim(),
            Description = request.Description?.Trim(),
            Icon = string.IsNullOrWhiteSpace(request.Icon) ? "list" : request.Icon,
            Color = request.Color,
            SmartQueryJson = string.IsNullOrWhiteSpace(request.SmartQueryJson) ? null : request.SmartQueryJson,
            CreatedAt = now,
            UpdatedAt = now,
        };
        await db.CreateCustomListAsync(list, ct);
        return list.Id;
    }

    public async Task<bool> UpdateAsync(Guid id, UpdateListRequest request, CancellationToken ct)
    {
        var list = await db.GetCustomListAsync(id, ct);
        if (list is null) return false;
        list.Name = request.Name.Trim();
        list.Description = request.Description?.Trim();
        list.Icon = string.IsNullOrWhiteSpace(request.Icon) ? "list" : request.Icon;
        list.Color = request.Color;
        list.SmartQueryJson = string.IsNullOrWhiteSpace(request.SmartQueryJson) ? null : request.SmartQueryJson;
        list.UpdatedAt = DateTime.UtcNow;
        return await db.UpdateCustomListAsync(list, ct);
    }

    public async Task<bool> DeleteAsync(Guid id, CancellationToken ct)
    {
        return await db.DeleteCustomListAsync(id, ct);
    }

    public async Task<bool> AddMediaAsync(Guid listId, Guid mediaId, CancellationToken ct)
    {
        return await db.AddCustomListItemAsync(listId, mediaId, ct);
    }

    public async Task<bool> RemoveMediaAsync(Guid listId, Guid mediaId, CancellationToken ct)
    {
        return await db.RemoveCustomListItemAsync(listId, mediaId, ct);
    }

    public Task<List<Guid>> GetListsForMediaAsync(Guid mediaId, CancellationToken ct) =>
        db.GetCustomListIdsForMediaAsync(mediaId, ct);
}
