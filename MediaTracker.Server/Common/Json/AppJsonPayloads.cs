namespace MediaTracker.Server.Common.Json;

/// <summary>Typed replacements for the anonymous objects the endpoints used to serialize.</summary>

/// <summary><c>{"detail": "..."}</c> — the shape Results.BadRequest/NotFound carried for every client-facing error.</summary>
public sealed record ApiErrorDetail(string Detail);
public sealed record ApiErrorMessage(string Error);

/// <summary><c>{"id": "..."}</c> — the 201-Created body of POST /api/lists.</summary>
public sealed record CreatedEntityId(Guid Id);

/// <summary><c>{"dismissed": N}</c> — the count of rows POST /api/media/dismiss-all-matches reset.</summary>
public sealed record DismissedCount(int Dismissed);

/// <summary>Resolved filesystem paths for a storage mode.</summary>
public sealed record StoragePathsDto(
    string RootDirectory,
    string DatabaseFilePath,
    string MediaDirectory,
    string CoversDirectory,
    string LogsDirectory);

/// <summary>GET /api/settings/storage response.</summary>
public sealed record StorageInfoResponse(
    string Mode,
    string DataDirectory,
    string PortableDirectory,
    string DefaultDirectory,
    string? CustomPath,
    bool IsFirstRunSetupRequired,
    StoragePathsDto? CurrentPaths = null,
    StoragePathsDto? DefaultPaths = null,
    StoragePathsDto? PortablePaths = null,
    StoragePathsDto? CustomPaths = null,
    bool IsDevSandbox = false,
    string? SettingsFilePath = null,
    string? StorageConfigFilePath = null);

/// <summary>POST /api/settings/storage response: whether the backend scheduled a restart.</summary>
public sealed record StorageRestartResponse(bool RestartScheduled);

public sealed record OfflineDatabaseStatusDto(
    string Name,
    string FileName,
    string Type,
    int TotalTitles,
    long FileSizeBytes,
    DateTime LastModified,
    bool IsActive,
    string? SourceDumpFileName = null);

public sealed record OfflineDatabasesSummaryDto(
    IReadOnlyList<OfflineDatabaseStatusDto> Databases,
    int TotalIndexedTitles,
    string OfflineDirectoryPath,
    IReadOnlyList<string> PendingDumps);
