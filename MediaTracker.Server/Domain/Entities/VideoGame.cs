namespace MediaTracker.Server.Domain.Entities;

public class VideoGame : MediaItem
{
    public required string Platform { get; set; }

    public int? HoursPlayed { get; set; }

    /// <summary>The last-played timestamp reported by Steam, when available.</summary>
    public DateTime? SteamLastPlayedAt { get; set; }

    /// <summary>Developer (Steam calls them developers; RAWG reports the same list). Null when no
    /// source has ever told us who made the game. Drives the overview's "Разработчик" card.</summary>
    public string? Studio { get; set; }

    public void SetHoursPlayed(int hours) => HoursPlayed = Math.Max(hours, 0);

    public override void ResetProgress()
    {
        // Steam reports lifetime hours. A status change on a replay cannot reset them.
        if (CycleToken is not null && (SteamLastPlayedAt.HasValue || IsSteam(ImportSource)
            || IsSteam(ExternalSource) || Rules.LinkedSourceCatalog.Parse(LinkedSourcesJson).Any(s => IsSteam(s?.Source))))
            return;

        HoursPlayed = 0;

        static bool IsSteam(string? value) => string.Equals(value?.Trim(), "steam", StringComparison.OrdinalIgnoreCase);
    }
}
