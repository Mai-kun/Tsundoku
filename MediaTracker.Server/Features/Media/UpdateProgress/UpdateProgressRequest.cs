namespace MediaTracker.Server.Features.Media.UpdateProgress;

public sealed record UpdateProgressRequest
{
    public string? CycleToken { get; init; }

    public required int CurrentProgress { get; init; }

    public string? BookUnit { get; init; }
}
