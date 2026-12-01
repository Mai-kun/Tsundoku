namespace MediaTracker.Server.Features.System.Updates;

public sealed record UpdateCheckResultDto(
    string CurrentVersion,
    string? LatestVersion,
    bool IsUpdateAvailable,
    bool CanSelfUpdate,
    string? ReleaseTitle,
    string? ReleaseNotes,
    string? PublishedAt,
    string? ReleaseUrl,
    string? DownloadUrl,
    long? AssetSizeBytes,
    string? SelfUpdateUnavailableReason = null);

public sealed record UpdateInstallProgressDto(
    string Stage,
    long BytesReceived,
    long? TotalBytes,
    int Percent,
    string? ErrorMessage = null);
