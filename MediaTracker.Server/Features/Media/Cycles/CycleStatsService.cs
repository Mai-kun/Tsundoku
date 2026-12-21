using System.Globalization;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Media.Cycles;

/// <summary>Completion counts use the selected period. Activity counters have no reliable
/// date breakdown, so they always cover all recorded attempts, including ongoing ones.</summary>
public sealed record CycleStats(
    long CompletedWorks, long CompletedCycles, long RepeatedCompletions, long DroppedCycles,
    long UndatedCompletions, long? LifetimePages, long? LifetimeChapters, long? LifetimeVolumes,
    long? LifetimeEpisodes, long? EstimatedViewingMinutes, long? ManualGameHours, long? SteamHours);

public sealed class CycleStatsService(AppDbContext db)
{
    public async Task<Result<CycleStats>> ReadAsync(int? year, int? month, CancellationToken ct)
    {
        if (year is < 1 or > 9999 || month is < 1 or > 12 || (month.HasValue && !year.HasValue))
            return Result<CycleStats>.Failure(Error.Validation("Select a valid year and optional month."));

        var period = year?.ToString("D4", CultureInfo.InvariantCulture) ?? "";
        if (month.HasValue) period += "-" + month.Value.ToString("D2", CultureInfo.InvariantCulture);

        // A single statement reads one SQLite snapshot. Archived counters come from the
        // edition at that time. The live attempt is represented only by the media row.
        // Compare civil date prefixes, never UTC conversions or an UpdatedAt fallback.
        var connection = await db.OpenConnectionAsync(ct);
        using var cmd = connection.CreateCommand();
        cmd.CommandText = $"""
            WITH attempts AS (
                SELECT m.Id AS Work, m.CycleOrdinal AS Ordinal, m.Status, m.FinishedAt,
                    CASE WHEN m.MediaType = 'Book' THEN m.CurrentPage ELSE v.Pages END AS Pages,
                    CASE WHEN m.MediaType = 'Manga' THEN MAX(COALESCE(m.CurrentChapter, 0), COALESCE(v.Chapters, 0))
                         WHEN m.MediaType = 'Book' THEN m.CurrentChapter END AS Chapters,
                    m.CurrentVolume AS Volumes, s.Episodes,
                    CASE WHEN m.MediaType = 'Movie' AND m.Status = 2 AND m.DurationMinutes > 0 THEN m.DurationMinutes
                         WHEN m.TvShow_EpisodeDurationMinutes > 0 THEN s.Episodes * m.TvShow_EpisodeDurationMinutes END AS Minutes,
                    CASE WHEN m.MediaType = 'Game' THEN m.HoursPlayed END AS Hours,
                    CASE WHEN m.MediaType = 'Game' THEN
                        m.SteamLastPlayedAt IS NOT NULL OR LOWER(TRIM(COALESCE(m.ImportSource,''))) = 'steam'
                        OR matches_media_source(m.ExternalSource, m.LinkedSourcesJson, 'steam') ELSE 0 END AS Cumulative
                FROM MediaItems m
                LEFT JOIN (SELECT TvShowId, SUM(CurrentEpisode) AS Episodes
                           FROM TvSeasons GROUP BY TvShowId) s ON s.TvShowId = m.Id
                LEFT JOIN (SELECT MangaId, SUM(CurrentPage) AS Pages, SUM(CurrentChapter) AS Chapters
                           FROM MangaVolumes GROUP BY MangaId) v ON v.MangaId = m.Id
                WHERE {AppDbContext.VisibleMediaPredicate}
                UNION ALL
                SELECT a.MediaId, a.Ordinal, a.Status, a.FinishedAt,
                    CASE WHEN json_extract(SnapshotJson, '$.mediaType') = 'Book'
                         THEN json_extract(SnapshotJson, '$.currentPage')
                         ELSE (SELECT SUM(json_extract(value, '$.currentPage')) FROM json_each(SnapshotJson, '$.volumes')) END,
                    CASE WHEN json_extract(SnapshotJson, '$.mediaType') = 'Manga'
                         THEN MAX(COALESCE(json_extract(SnapshotJson, '$.currentChapter'), 0),
                             COALESCE((SELECT SUM(json_extract(value, '$.currentChapter')) FROM json_each(SnapshotJson, '$.volumes')), 0))
                         ELSE json_extract(SnapshotJson, '$.currentChapter') END,
                    json_extract(SnapshotJson, '$.currentVolume'),
                    (SELECT SUM(json_extract(value, '$.currentEpisode')) FROM json_each(SnapshotJson, '$.seasons')),
                    CASE WHEN a.Status = 2 AND json_extract(SnapshotJson, '$.mediaType') = 'Movie'
                              AND json_extract(SnapshotJson, '$.durationMinutes') > 0
                         THEN json_extract(SnapshotJson, '$.durationMinutes')
                         WHEN json_extract(SnapshotJson, '$.episodeDurationMinutes') > 0
                         THEN json_extract(SnapshotJson, '$.episodeDurationMinutes') *
                             (SELECT SUM(json_extract(value, '$.currentEpisode')) FROM json_each(SnapshotJson, '$.seasons')) END,
                    CASE WHEN NOT json_extract(SnapshotJson, '$.cumulativeHours') THEN json_extract(SnapshotJson, '$.hoursPlayed') END,
                    0
                FROM ConsumptionCycles a JOIN MediaItems m ON m.Id = a.MediaId
                WHERE {AppDbContext.VisibleMediaPredicate}
            ), bucket AS (
                SELECT *, (@period = '' OR substr(FinishedAt, 1, length(@period)) = @period) AS Selected
                FROM attempts
            )
            SELECT COUNT(DISTINCT Work) FILTER (WHERE Status = 2 AND Selected),
                   COUNT(*) FILTER (WHERE Status = 2 AND Selected),
                   COUNT(*) FILTER (WHERE Status = 2 AND Selected AND Ordinal > 1 AND EXISTS (
                       SELECT 1 FROM ConsumptionCycles earlier
                       WHERE earlier.MediaId = bucket.Work AND earlier.Ordinal < bucket.Ordinal AND earlier.Status = 2)),
                   COUNT(*) FILTER (WHERE Status = 4 AND Selected),
                   COUNT(*) FILTER (WHERE Status = 2 AND FinishedAt IS NULL),
                   SUM(Pages), SUM(Chapters), SUM(Volumes), SUM(Episodes), SUM(Minutes),
                   SUM(Hours) FILTER (WHERE NOT Cumulative), SUM(Hours) FILTER (WHERE Cumulative)
            FROM bucket;
            """;
        cmd.Parameters.AddWithValue("@needsReview", (int)SyncStatus.NeedsReview);
        cmd.Parameters.AddWithValue("@period", period);
        using var row = await cmd.ExecuteReaderAsync(ct);
        await row.ReadAsync(ct);
        return Result<CycleStats>.Success(new(
            row.GetInt64(0), row.GetInt64(1), row.GetInt64(2), row.GetInt64(3), row.GetInt64(4),
            Counter(5), Counter(6), Counter(7), Counter(8), Counter(9), Counter(10), Counter(11)));

        long? Counter(int index) => row.IsDBNull(index) ? null : row.GetInt64(index);
    }
}
