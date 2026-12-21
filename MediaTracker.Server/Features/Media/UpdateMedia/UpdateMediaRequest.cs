using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.UpdateMedia;

public sealed record UpdateMediaRequest
{
    internal bool ChangesTracking => Status is not null || StartedAt is not null || FinishedAt is not null
        || ClearStartedAt || ClearFinishedAt || LastActivityAt is not null || CurrentPage is not null
        || CurrentChapter is not null || CurrentVolume is not null || HoursPlayed is not null || ClearHoursPlayed
        || WatchedOn is not null || ClearWatchedOn || DropReason is not null || DropNotes is not null
        || ClearDropReason || Format is not null || TotalPages is not null || TotalChapters is not null
        || TotalVolumes is not null || ClearTotalChapters || ClearTotalVolumes;

    public string? CycleToken { get; init; }

    public string? Title { get; init; }

    public int? Score { get; init; }

    public bool ClearScore { get; init; }

    public string? DetailedScoreJson { get; init; }

    public bool ClearDetailedScore { get; init; }

    public MediaStatus? Status { get; init; }

    public string? Notes { get; init; }

    public string? QuotesJson { get; init; }

    public string? CoverUrl { get; init; }

    public DateTime? StartedAt { get; init; }

    public DateTime? FinishedAt { get; init; }

    public bool ClearStartedAt { get; init; }

    public bool ClearFinishedAt { get; init; }

    public DateTime? LastActivityAt { get; init; }

    public Guid? FranchiseId { get; init; }

    public string? FranchiseName { get; init; }

    public int? FranchiseOrder { get; init; }

    public string? Author { get; init; }

    public string? Isbn { get; init; }

    public string? RomajiTitle { get; init; }

    /// <summary>Replaces the stored alternative titles when supplied.</summary>
    public List<string>? AltTitles { get; init; }

    public int? TotalVolumes { get; init; }

    public bool ClearTotalVolumes { get; init; }

    public string? Format { get; init; }

    public int? CurrentVolume { get; init; }

    public int? TotalChapters { get; init; }

    public bool ClearTotalChapters { get; init; }

    public int? CurrentChapter { get; init; }

    public int? TotalPages { get; init; }

    public int? CurrentPage { get; init; }

    public string? TranslatedSynopsis { get; init; }

    public string? TranslationLanguage { get; init; }

    public string? Genres { get; init; }

    public string? Tags { get; init; }

    public string? UnlockedAchievements { get; init; }

    public string? UserPlatform { get; init; }

    public int? HoursPlayed { get; init; }

    public bool ClearHoursPlayed { get; init; }

    public int? DurationMinutes { get; init; }

    public string? Studio { get; init; }

    public string? Network { get; init; }

    public bool? IsAnime { get; init; }

    public string? Platform { get; init; }

    /// <summary>Where the user watched it. Free text or one of the known sites.</summary>
    public string? WatchedOn { get; init; }

    /// <summary>Explicit null clears the value: every other field treats null as "not supplied".</summary>
    public bool ClearWatchedOn { get; init; }

    /// <summary>Explicit null clears the value: every other field treats null as "not supplied".</summary>
    public bool ClearUserPlatform { get; init; }

    /// <summary>
    /// Cached payload for the Related tab. Written by the client after a successful external
    /// relations call so a reload does not have to ask the provider for the same list again.
    /// </summary>
    public string? RelatedMediaJson { get; init; }

    public string? LinkedSourcesJson { get; init; }

    public string? RelatedSource { get; init; }

    /// <summary>
    /// Cached achievement / recommendation payloads. Both are external data that only changes when
    /// the provider updates, so they are stored on the row and replayed on F5 instead of costing
    /// another provider round trip per open.
    /// </summary>
    public string? AchievementsJson { get; init; }

    public string? RecommendationsJson { get; init; }

    public string? DropReason { get; init; }

    public string? DropNotes { get; init; }

    public bool ClearDropReason { get; init; }
}
