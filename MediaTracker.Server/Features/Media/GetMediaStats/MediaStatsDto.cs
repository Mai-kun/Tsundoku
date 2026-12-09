namespace MediaTracker.Server.Features.Media.GetMediaStats;

public sealed record MediaStatsDto
{
    public long TotalItems { get; init; }

    public int CompletedItems { get; init; }

    public int InProgressItems { get; init; }

    public int PlannedItems { get; init; }

    public int OnHoldItems { get; init; }

    public int DroppedItems { get; init; }

    public int TotalHoursPlayed { get; init; }

    public int TotalPagesRead { get; init; }

    public int TotalChaptersRead { get; init; }

    public int TotalEpisodesWatched { get; init; }

    public int CompletedGamesCount { get; init; }

    public int CompletedBooksCount { get; init; }

    public int CompletedMoviesCount { get; init; }
}
