using MediaTracker.Server.Domain.Enums;

namespace MediaTracker.Server.Domain.Entities;

public abstract class MediaItem
{
    public Guid Id { get; set; } = Guid.NewGuid();

    public string? CycleToken { get; internal set; }
    public int CycleOrdinal { get; internal set; } = 1;

    public required string Title { get; set; }

    public MediaStatus Status { get; internal set; } = MediaStatus.Planned;

    public int? Score { get; set; }

    public string? DetailedScoreJson { get; set; }

    public DateTime? StartedAt { get; set; }

    public DateTime? FinishedAt { get; set; }

    public DateTime? LastActivityAt { get; set; }

    public string? Notes { get; set; }

    public string? DropReason { get; set; }

    public string? DropNotes { get; set; }

    public string? QuotesJson { get; set; }

    public string? Description { get; set; }

    /// <summary>YouTube video identifier for the title's trailer, when a provider exposes one.</summary>
    public string? TrailerVideoId { get; set; }

    public string? CoverUrl { get; set; }

    /// <summary>Null uses the external source's cover blur setting.</summary>
    public bool? IsCoverBlurred { get; set; }

    /// <summary>
    /// The title's cover gallery, serialised as a list of <see cref="MediaTracker.Server.Features.Media.MediaContract.MediaCoverItemDto"/>
    /// (one entry per downloaded variant). The active poster is still <see cref="CoverUrl"/>, so rows
    /// written before the gallery existed keep working; the list only grows and is what the cover
    /// manager renders.
    /// </summary>
    public string? CoversJson { get; set; }

    /// <summary>
    /// The title's attached files (books, archives, saves), serialised as a list of
    /// <see cref="MediaTracker.Server.Features.Media.MediaContract.MediaAttachmentDto"/>. The blobs
    /// live on disk under <c>media/{id}/files/</c>; the row only carries the index.
    /// </summary>
    public string? AttachmentsJson { get; set; }

    /// <summary>
    /// The user's screenshot gallery, serialised as a list of
    /// <see cref="MediaTracker.Server.Features.Media.MediaContract.MediaGalleryItemDto"/>. Renditions
    /// live on disk under <c>media/{id}/gallery/</c>; the row only carries the index.
    /// </summary>
    public string? GalleryJson { get; set; }

    /// <summary>
    /// Local path to the director's photo or the studio's logo, when a provider had one. Null is the
    /// normal case, and the UI falls back to a role icon rather than reserving space for nothing.
    /// </summary>
    public string? CreatorImageUrl { get; set; }

    /// <summary>Set to <see cref="SyncStatus.Syncing"/> the moment the row is created, so the card
    /// and the detail screen can render immediately while the job queue fills in the rest.</summary>
    public SyncStatus SyncStatus { get; set; } = SyncStatus.Ready;

    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

    public Guid? FranchiseId { get; set; }

    public Franchise? Franchise { get; set; }

    public int? FranchiseOrder { get; set; }

    public string? ExternalId { get; set; }

    public string? ExternalSource { get; set; }

    /// <summary>Original source of the imported title (e.g. MangaLib, Letterboxd, MAL).</summary>
    public string? ImportSource { get; set; }

    public double? ExternalRating { get; set; }

    public int? ExternalRatingVotes { get; set; }

    public string? ExternalRatingsJson { get; set; }

    /// <summary>Scheduled date of the next background content check; null when none is planned.</summary>
    public DateTime? NextAutoRefreshAt { get; set; }

    /// <summary>Effective interval between background checks, in days.</summary>
    public int AutoRefreshIntervalDays { get; set; } = 7;

    /// <summary>Null uses adaptive scheduling, zero disables checks, positive values fix the cadence.</summary>
    public int? AutoRefreshOverrideDays { get; set; }

    public DateTime? LastAutoRefreshedAt { get; set; }

    public DateTime? ReleaseDate { get; set; }

    /// <summary>Year kept separately: sources that only know the year must not fabricate Jan 1.</summary>
    public int? ReleaseYear { get; set; }

    public DateTime? EndDate { get; set; }

    /// <summary>Where the user consumed it (streaming service, cinema, ...). Free text or a known site.</summary>
    public string? WatchedOn { get; set; }

    public string? ReleaseStatus { get; set; }

    public string? OriginalLanguage { get; set; }

    public string? CountryOfOrigin { get; set; }

    /// <summary>Native or romanized original title the source reported; rendered under the main one.</summary>
    public string? OriginalTitle { get; set; }

    /// <summary>
    /// JSON array of alternative titles (English, Romaji, Native, localized) collected from
    /// every metadata source; kept separate from <see cref="Title"/> so a localized display
    /// title is never overwritten and every variant stays searchable.
    /// </summary>
    public string? AltTitles { get; set; }

    public string? CastJson { get; set; }

    /// <summary>Serialised key staff (director, script, art...), stored once per refresh like CastJson.</summary>
    public string? StaffJson { get; set; }

    public string? TranslatedSynopsis { get; set; }

    public string? TranslationLanguage { get; set; }

    public string? Genres { get; set; }

    public string? Tags { get; set; }

    public string? UnlockedAchievements { get; set; }

    public string? UserPlatform { get; set; }

    /// <summary>
    /// The related titles the user loaded from an external API, serialised once. Without this the
    /// Related tab was empty after every F5 and the user had to name a source again to get the list
    /// back; the payload is per-item and only the detail screen reads it.
    /// </summary>
    public string? RelatedMediaJson { get; set; }

    /// <summary>UTC time of the last successful relation check, including a confirmed empty result.</summary>
    public DateTime? RelationsCheckedAt { get; set; }

    /// <summary>
    /// JSON array of every external source bound to this title
    /// (see LinkedSourceCatalog for the shape); null until the first binding.
    /// </summary>
    public string? LinkedSourcesJson { get; set; }

    /// <summary>
    /// Serialised list of ambiguous candidate matches the enrichment job could not pick between;
    /// non-null only while <see cref="SyncStatus"/> is NeedsReview.
    /// </summary>
    public string? PendingMatchesJson { get; set; }

    /// <summary>Which source produced <see cref="RelatedMediaJson"/>; null while nothing is cached.</summary>
    public string? RelatedSource { get; set; }

    /// <summary>
    /// The achievement list the provider reported, serialised once. Re-reading RAWG on every open was
    /// both slow and pointless: achievements only change when the game itself is patched, and the
    /// panel had to re-render 1000+ nodes each time. Same trade-off as
    /// <see cref="RelatedMediaJson"/>.
    /// </summary>
    public string? AchievementsJson { get; set; }

    /// <summary>Recommendations the user loaded, cached for the same reason as the achievements.</summary>
    public string? RecommendationsJson { get; set; }

    /// <summary>When <see cref="RecommendationsJson"/> was last written; drives the cache window.</summary>
    public DateTime? RecommendationsUpdatedAt { get; set; }

    /// <summary>
    /// How long a fetched recommendation list stays authoritative. The provider is not called again
    /// inside this window, so re-opening the tab — or reloading the page — costs no network at all.
    /// </summary>
    public static readonly TimeSpan RecommendationLifetime = TimeSpan.FromDays(30);

    /// <summary>
    /// Whether the stored list can be replayed without asking the provider again. Both halves matter:
    /// a payload without a timestamp was written before this rule existed and must be refetched.
    /// </summary>
    public bool HasFreshRecommendations(DateTime now) =>
        RecommendationsJson is not null
        && RecommendationsUpdatedAt is { } writtenAt
        && now - writtenAt < RecommendationLifetime;

    public void CacheRecommendations(string json, DateTime now)
    {
        RecommendationsJson = json;
        RecommendationsUpdatedAt = now;
    }

    /// <summary>
    /// The user typed into this row themselves, so a refresh must not silently throw it away. Set by
    /// the updater the moment a manual edit actually changes a stored value, and only cleared by an
    /// explicit full overwrite — which is exactly what the safe-merge choice in the refresh dialog
    /// preserves it for.
    /// </summary>
    public bool IsCustomEdited { get; set; }

    /// <summary>
    /// Moves the item to <paramref name="status"/>. Exactly one automatic progress rule applies
    /// (rule 2): leaving <see cref="MediaStatus.Completed"/> resets the counters; every other
    /// status change keeps the progress exactly as it is. The status setter is private so a caller
    /// cannot change the status without this rule running.
    /// </summary>
    public void ChangeStatus(MediaStatus status, DateTime? now = null)
    {
        var stamp = now ?? DateTime.UtcNow;
        var previous = Status;
        Status = status;

        if (status != MediaStatus.Dropped)
        {
            DropReason = null;
            DropNotes = null;
        }

        if (previous == MediaStatus.Completed && status != MediaStatus.Completed)
        {
            ResetProgress();
        }

        switch (status)
        {
            case MediaStatus.Completed:
                FinishedAt ??= stamp;
                break;
            case MediaStatus.InProgress:
                StartedAt ??= stamp;
                FinishedAt = null;
                LastActivityAt = stamp;
                break;
            case MediaStatus.Planned:
                StartedAt = null;
                FinishedAt = null;
                break;
            case MediaStatus.OnHold:
                FinishedAt = null;
                break;
            case MediaStatus.Dropped:
                FinishedAt ??= stamp;
                break;
        }
    }

    /// <summary>
    /// Sets the status without touching timestamps or counters. Only for the cases where the caller
    /// already owns those fields, such as an explicit field-by-field update.
    /// </summary>
    public void SetStatus(MediaStatus status) => Status = status;

    /// <summary>Stamps the row as changed so the cover cache-buster moves with the payload.</summary>
    public void MarkUpdated(DateTime? now = null) => UpdatedAt = now ?? DateTime.UtcNow;

    /// <summary>
    /// Stores the release date and keeps the raw year alongside it. A source that only knows the year
    /// leaves the date unset so the UI never renders a fabricated 1 January.
    /// </summary>
    public void SetReleaseDate(DateTime? releaseDate, int? releaseYear)
    {
        ReleaseDate = releaseDate;

        if (releaseYear is > 0)
        {
            ReleaseYear = releaseYear;
        }
        else if (releaseDate is { } derived)
        {
            ReleaseYear = derived.Year;
        }
    }

    public void RecordExternalRating(double rating, int? votes, string? ratingsJson)
    {
        ExternalRating = rating;
        ExternalRatingVotes = votes;
        ExternalRatingsJson = ratingsJson;
    }

    /// <summary>
    /// Rule 2's counter reset, fired only when a "Completed" title moves to another status — so a
    /// planned show never keeps watched seasons and a planned book never keeps its pages. Nothing
    /// else may clear counters implicitly: other status changes leave the progress untouched.
    /// </summary>
    public virtual void ResetProgress()
    {
    }
}
