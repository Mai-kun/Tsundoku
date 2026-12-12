namespace MediaTracker.Server.Features.System.Updates;

public sealed record ReleaseEntryDto(
    string TagName,
    string? Title,
    string? Notes,
    string? PublishedAt,
    string? ReleaseUrl);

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
    string? SelfUpdateUnavailableReason = null,
    IReadOnlyList<ReleaseEntryDto>? Releases = null)
{
    internal ReleaseSignature? Signature { get; init; }
}

public sealed record UpdateInstallProgressDto(
    string Stage,
    long BytesReceived,
    long? TotalBytes,
    int Percent,
    string? ErrorMessage = null);
