using System.Text.Json;
using System.Text.Json.Serialization;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;

namespace MediaTracker.Server.Features.Media.MediaContract;

/// <summary>
/// One saved cover variant of a title. <see cref="ThumbUrl"/> is what the grid renders and what the
/// active row's <c>CoverUrl</c> points at; <see cref="OriginalUrl"/> is the same folder's full-size
/// rendition, so the detail page rewrites the filename instead of re-downloading.
/// </summary>
public sealed record MediaCoverItemDto(
    string Id,
    string ThumbUrl,
    string OriginalUrl,
    string? Source,
    DateTime AddedAt,
    string? SourceUrl = null);

/// <summary>Body of POST /api/media/{id}/covers when the cover is added by URL.</summary>
public sealed record AddCoverRequest(string Url, string? Source = null, bool SetAsActive = false);

public sealed class SetCoverBlurRequest
{
    [JsonIgnore(Condition = JsonIgnoreCondition.Never)]
    public bool? IsCoverBlurred { get; set { field = value; HasOverride = true; } }

    internal bool HasOverride { get; private set; }
}

public sealed record CoverBlurStateDto(
    bool IsCoverBlurred,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.Never)] bool? CoverBlurOverride);

/// <summary>
/// Reads and writes the <c>CoversJson</c> gallery column. Lives next to
/// <see cref="MediaJsonCache"/> because a cover added by one slice must survive whatever writes the
/// row next, and the stored shape is exactly the serialised DTO list.
/// </summary>
public static class MediaCoverCollection
{
    /// <summary>Stable identifier for the pre-gallery cover that still lives in the "cover" folder.</summary>
    public const string LegacyCoverId = "legacy-cover";

    public static List<MediaCoverItemDto> Parse(string? coversJson) =>
        [.. MediaJsonCache.Deserialize<MediaCoverItemDto>(coversJson)];

    public static string? Serialize(IReadOnlyList<MediaCoverItemDto> covers) =>
        covers.Count == 0
            ? null
            : JsonSerializer.Serialize(covers, AppJsonSerializerContext.Default.IReadOnlyListMediaCoverItemDto);

    /// <summary>
    /// An entry is a duplicate when it came from the same provider or still holds the exact URL we
    /// are about to download. A blank source never matches: the legacy entry has none.
    /// </summary>
    public static MediaCoverItemDto? FindExisting(
        IReadOnlyList<MediaCoverItemDto> covers,
        string? source,
        string? url) =>
        covers.FirstOrDefault(cover =>
            (!string.IsNullOrWhiteSpace(source)
                && string.Equals(cover.Source, source, StringComparison.OrdinalIgnoreCase))
            || SameRemote(cover, url));

    /// <summary>
    /// The remote URL a variant was downloaded from. It is stored separately from the local
    /// ThumbUrl, which is what the refresh loop used to compare against the remote URL and never
    /// matched, so every refresh downloaded the same poster again.
    /// </summary>
    public static bool SameRemote(MediaCoverItemDto cover, string? url) =>
        !string.IsNullOrWhiteSpace(url)
        && (string.Equals(cover.SourceUrl, url, StringComparison.OrdinalIgnoreCase)
            || string.Equals(cover.ThumbUrl, url, StringComparison.OrdinalIgnoreCase)
            || string.Equals(cover.OriginalUrl, url, StringComparison.OrdinalIgnoreCase));

    /// <summary>
    /// A title that got its cover before the gallery existed has the files on disk but an empty
    /// <c>CoversJson</c>. Registers that legacy cover as the first gallery entry so switching to a
    /// newer variant (or deleting it) cannot orphan the only poster the row has.
    /// </summary>
    public static List<MediaCoverItemDto> EnsureLegacyCoverRegistered(MediaItem item)
    {
        var covers = Parse(item.CoversJson);

        if (covers.Count > 0 || item.CoverUrl is not { } coverUrl || MediaMetadataApplier.IsExternalUrl(coverUrl))
        {
            return covers;
        }

        // Only the current per-title layout has a sibling original.webp; anything else (an external
        // URL kept after a failed download, or a pre-gallery /covers/{id}.webp row) has no pair.
        var thumb = coverUrl.Split('?')[0];
        if (!thumb.StartsWith($"/media-assets/{item.Id}/cover/", StringComparison.Ordinal)
            || !thumb.EndsWith("thumb.webp", StringComparison.Ordinal))
        {
            return covers;
        }

        covers.Insert(0, new MediaCoverItemDto(
            LegacyCoverId,
            thumb,
            thumb.Replace("thumb.webp", "original.webp", StringComparison.Ordinal),
            null,
            item.UpdatedAt));

        item.CoversJson = Serialize(covers);
        return covers;
    }
}
