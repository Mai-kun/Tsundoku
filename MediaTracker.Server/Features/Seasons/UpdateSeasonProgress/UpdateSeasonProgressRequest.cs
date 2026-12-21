namespace MediaTracker.Server.Features.Seasons.UpdateSeasonProgress;

public sealed record UpdateSeasonProgressRequest
{
    public string? CycleToken { get; init; }

    public required int CurrentEpisode { get; init; }
}
