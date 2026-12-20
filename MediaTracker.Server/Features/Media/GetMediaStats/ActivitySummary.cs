using System.Globalization;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.GetMediaStats;

/// <summary>UTC calendar days. Completion stamps fill days with no history events.</summary>
internal sealed class ActivitySummary
{
    private readonly Dictionary<DateOnly, int> _finishes = [];
    private readonly DateOnly _today;
    private DateOnly _cursor;

    public ActivitySummary(IReadOnlyCollection<MediaItem> items, DateTime now)
    {
        _today = _cursor = DateOnly.FromDateTime(now);
        foreach (var item in items)
        {
            if (item.Status != MediaStatus.Completed || item.FinishedAt is not { } finished) continue;
            var day = DateOnly.FromDateTime(finished);
            _finishes[day] = _finishes.GetValueOrDefault(day) + 1;
        }
    }

    public Dictionary<string, int> DailyActivity { get; } = [];
    public int CurrentStreakDays { get; private set; }

    // Consume consecutive windows newest first. Only the heatmap window needs daily counts.
    // Return true when the streak reaches the oldest day and could continue further back.
    public bool AddWindow(DateOnly first, Dictionary<DateOnly, int> events)
    {
        if (_cursor == _today)
        {
            for (var i = 0; i < 365; i++)
            {
                var day = _today.AddDays(-i);
                var count = events.GetValueOrDefault(day, _finishes.GetValueOrDefault(day));
                if (count > 0) DailyActivity.Add(day.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), count);
            }

            // Give the user until the end of today to continue yesterday's streak.
            if (!IsActive(_today)) _cursor = _today.AddDays(-1);
        }

        while (_cursor >= first)
        {
            if (!IsActive(_cursor)) return false;
            CurrentStreakDays++;
            if (_cursor == DateOnly.MinValue) return false;
            _cursor = _cursor.AddDays(-1);
        }
        return true;

        bool IsActive(DateOnly date) => events.ContainsKey(date) || _finishes.ContainsKey(date);
    }
}
