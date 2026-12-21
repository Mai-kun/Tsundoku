using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Cycles;

internal static class CycleProgressRules
{
    internal static CycleProgress Reset(CycleProgress old) => old with
    {
        CurrentPage = old.CurrentPage.HasValue ? 0 : null,
        CurrentChapter = old.CurrentChapter.HasValue ? 0 : null,
        CurrentVolume = old.CurrentVolume.HasValue ? 0 : null,
        HoursPlayed = old.CumulativeHours || !old.HoursPlayed.HasValue ? old.HoursPlayed : 0,
        WatchedOn = null,
        DropReason = null,
        DropNotes = null,
        LastActivityAt = DateTime.UtcNow,
        Seasons = [.. old.Seasons.Select(s => s with { CurrentEpisode = 0, Status = (int)MediaStatus.Planned })],
        Volumes = [.. old.Volumes.Select(v => v with { CurrentPage = 0, CurrentChapter = 0, Status = (int)MediaStatus.Planned })],
    };

    // Restoring counters against a different edition, a replaced season or a
    // newly linked lifetime counter requires an explicit reconciliation first.
    internal static bool Compatible(CycleProgress old, CycleProgress other)
    {
        if (other is null || other.Seasons is null || other.Volumes is null ||
            old.MediaType != other.MediaType || old.Format != other.Format ||
            old.CumulativeHours != other.CumulativeHours ||
            old.TotalPages != other.TotalPages || old.TotalChapters != other.TotalChapters ||
            old.TotalVolumes != other.TotalVolumes ||
            old.Seasons.Length != other.Seasons.Length || old.Volumes.Length != other.Volumes.Length)
        {
            return false;
        }

        for (var i = 0; i < old.Seasons.Length; i++)
        {
            var a = old.Seasons[i];
            var b = other.Seasons[i];
            if (b is null || a.Id != b.Id || a.Number != b.Number || a.TotalEpisodes != b.TotalEpisodes)
                return false;
        }

        for (var i = 0; i < old.Volumes.Length; i++)
        {
            var a = old.Volumes[i];
            var b = other.Volumes[i];
            if (b is null || a.Id != b.Id || a.Number != b.Number ||
                a.TotalPages != b.TotalPages || a.TotalChapters != b.TotalChapters)
                return false;
        }
        return true;
    }

    // Only the counters are editable. A PATCH cannot swap child identities,
    // lifetime observations, activity timestamps, duration estimates or totals.
    internal static CycleProgress? Correct(CycleProgress old, CycleProgress next)
    {
        if (!Compatible(old, next) ||
            !Valid(old.CurrentPage, next.CurrentPage, old.TotalPages) ||
            !Valid(old.CurrentChapter, next.CurrentChapter, old.TotalChapters) ||
            !Valid(old.CurrentVolume, next.CurrentVolume, old.TotalVolumes) ||
            !Valid(old.HoursPlayed, next.HoursPlayed, null) ||
            (old.CumulativeHours && old.HoursPlayed != next.HoursPlayed))
        {
            return null;
        }

        var seasons = new CycleSeason[old.Seasons.Length];
        for (var i = 0; i < seasons.Length; i++)
        {
            var season = old.Seasons[i];
            var episode = next.Seasons[i].CurrentEpisode;
            if (!Valid(season.CurrentEpisode, episode, season.TotalEpisodes)) return null;
            seasons[i] = episode == season.CurrentEpisode ? season : season with
            {
                CurrentEpisode = episode,
                Status = (int)TvSeason.ResolveStatus(episode, season.TotalEpisodes),
            };
        }

        var volumes = new CycleVolume[old.Volumes.Length];
        for (var i = 0; i < volumes.Length; i++)
        {
            var volume = old.Volumes[i];
            var page = next.Volumes[i].CurrentPage;
            var chapter = next.Volumes[i].CurrentChapter;
            if (!Valid(volume.CurrentPage, page, volume.TotalPages) ||
                !Valid(volume.CurrentChapter, chapter, volume.TotalChapters)) return null;
            volumes[i] = page == volume.CurrentPage && chapter == volume.CurrentChapter ? volume : volume with
            {
                CurrentPage = page,
                CurrentChapter = chapter,
                Status = (int)MangaVolume.ResolveStatus(page, volume.TotalPages, chapter, volume.TotalChapters),
            };
        }

        return old with
        {
            CurrentPage = next.CurrentPage,
            CurrentChapter = next.CurrentChapter,
            CurrentVolume = next.CurrentVolume,
            HoursPlayed = next.HoursPlayed,
            Seasons = seasons,
            Volumes = volumes,
        };
    }

    // Allow an untouched legacy value outside a currently known bound. A
    // historical date correction must neither erase nor clamp that observation.
    private static bool Valid(int? old, int? value, int? total) =>
        old == value || (old.HasValue && value is >= 0 && (total is not > 0 || value <= total));
}
