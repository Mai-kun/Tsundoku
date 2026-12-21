using System.Text.Json.Serialization;

namespace MediaTracker.Server.Features.Media.Cycles;

public sealed record CyclePage(
    CycleDto Current,
    CycleDto[] History,
    int Total,
    int CompletedCount,
    long Revision,
    string? Token);

public sealed record CycleDto(
    Guid Id,
    int Ordinal,
    int Status,
    DateTime? StartedAt,
    DateTime? FinishedAt,
    CycleProgress Progress);

/// <summary>
/// Snapshot of the units and their denominators at consumption time.
/// A provider can subsequently change season lengths or replace a volume.
/// </summary>
public sealed record CycleProgress
{
    public required string MediaType { get; init; }
    public string? Format { get; init; }
    public int? CurrentPage { get; init; }
    public int? TotalPages { get; init; }
    public int? CurrentChapter { get; init; }
    public int? TotalChapters { get; init; }
    public int? CurrentVolume { get; init; }
    public int? TotalVolumes { get; init; }
    public int? HoursPlayed { get; init; }
    public bool CumulativeHours { get; init; }
    public int? DurationMinutes { get; init; }
    public int? EpisodeDurationMinutes { get; init; }
    public string? WatchedOn { get; init; }
    public string? DropReason { get; init; }
    public string? DropNotes { get; init; }
    public DateTime? LastActivityAt { get; init; }
    public CycleSeason[] Seasons { get; init; } = [];
    public CycleVolume[] Volumes { get; init; } = [];
}

public sealed record CycleSeason(
    Guid Id, int Number, int Status, [property: JsonRequired] int CurrentEpisode, int TotalEpisodes);

public sealed record CycleVolume(
    Guid Id, int Number, int Status, [property: JsonRequired] int CurrentPage, int TotalPages,
    [property: JsonRequired] int CurrentChapter, int TotalChapters);

public sealed record StartCycleRequest(
    Guid CurrentId, [property: JsonRequired] long Revision, DateTime StartedAt, bool Complete = false);

public sealed record RemoveCycleRequest(Guid CurrentId, [property: JsonRequired] long Revision);

public sealed record CorrectCycleRequest(
    Guid CurrentId,
    [property: JsonRequired] long Revision,
    int Status,
    [property: JsonRequired] DateTime? StartedAt,
    [property: JsonRequired] DateTime? FinishedAt,
    CycleProgress Progress);
