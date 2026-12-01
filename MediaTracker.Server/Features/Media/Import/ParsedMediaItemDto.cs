using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Import;

public sealed record ParsedMediaItemDto(
    string Title,
    string Type,
    MediaStatus Status,
    int? Score = null,
    int? CurrentProgress = null,
    int? TotalCount = null,
    string? Author = null,
    int? ReleaseYear = null,
    DateTime? WatchedAt = null,
    string? ExternalId = null,
    string? ExternalSource = null,
    string? CoverUrl = null,
    string? Description = null,
    string? Genres = null,
    string? ReleaseDate = null,
    string? EndDate = null,
    string? ReleaseStatus = null,
    string? RomajiTitle = null,
    string? OriginalTitle = null,
    double? Rating = null,
    int? RatingVotes = null,
    string? Studio = null,
    string? Director = null,
    int? DurationMinutes = null,
    string? Platform = null,
    int? CurrentVolumes = null,
    int? TotalVolumes = null,
    string? FolderName = null,
    bool? IsCustomFolder = null,
    string? Notes = null);

public sealed record ImportResultDto(
    int TotalFound,
    int ImportedCount,
    int SkippedDuplicates,
    Guid? TargetListId,
    string? TargetListName,
    IReadOnlyList<string>? SkippedTitles = null,
    string? DumpUrl = null,
    string? DumpFileName = null);

public sealed record SteamImportRequest(
    string? SteamId = null,
    string? ProfileUrl = null,
    bool SkipDuplicates = true,
    Guid? TargetListId = null,
    string? NewListName = null,
    string? SteamApiKey = null,
    /// <summary>Games under this many played minutes are dropped (random launches, refund-bait).</summary>
    int? MinPlaytimeMinutes = null,
    /// <summary>Pull the player's unlocked achievements per game (needs the Steam Web API key).</summary>
    bool SyncAchievements = false);

public sealed record CustomFolderSetting(
    string? Status = null,
    bool CreateList = true,
    bool Skip = false);

public sealed record ImportFileRequest(
    IFormFile File,
    string Provider,
    bool SkipDuplicates = true,
    Guid? TargetListId = null,
    string? NewListName = null,
    bool CreateCustomLists = false,
    MediaStatus? CustomFolderStatus = null,
    string? CustomFolderConfigs = null);

public sealed record AniListProfileRequest(string Username, bool SkipDuplicates = true, Guid? TargetListId = null, string? NewListName = null);

public sealed record MangaLibProfileRequest(
    string? ProfileUrlOrId = null,
    int[]? SiteIds = null,
    string? BearerToken = null,
    int[]? StatusIds = null,
    bool IncludeCustomFolders = true,
    bool SkipDuplicates = true,
    Guid? TargetListId = null,
    string? NewListName = null,
    string? Category = null);
