using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Media.Cycles;

public sealed record CycleChroniclePage(CycleChronicleRow[] Rows, bool HasMore, int Version);

public sealed record CycleChronicleRow(
    Guid Id, string Type, string Title, int? Score, bool IsAnime, string? CoverUrl, bool IsCoverBlurred,
    DateTime CreatedAt, Guid CycleId, int CycleOrdinal, bool IsCurrent, int Status,
    DateTime? StartedAt, DateTime? FinishedAt);

/// <summary>One card per observed completion, plus dated current starts for the optional filter.
/// Never hydrate the archive snapshot, children or detail blobs for a timeline page.</summary>
public sealed class CycleChronicleService(AppDbContext db)
{
    public async Task<Result<CycleChroniclePage>> ReadAsync(int offset, int limit, CancellationToken ct)
    {
        if (offset < 0 || limit is < 1 or > 200)
            return Result<CycleChroniclePage>.Failure(Error.Validation("Invalid timeline page."));

        var version = MediaListCache.Version;
        var blurred = await CoverBlurSettings.ReadAsync(db, ct);
        var connection = await db.OpenConnectionAsync(ct);
        using var cmd = connection.CreateCommand();
        cmd.CommandText = $"""
            WITH attempts AS (
                SELECT m.Id AS MediaId, COALESCE(m.CycleId, m.Id) AS CycleId, m.CycleOrdinal AS Ordinal,
                    1 AS IsCurrent, m.Status, m.StartedAt, m.FinishedAt,
                    CASE WHEN m.Status = 1 THEN m.StartedAt ELSE m.FinishedAt END AS SortDate
                FROM MediaItems m
                WHERE (m.Status = 2 OR (m.Status = 1 AND m.StartedAt IS NOT NULL)) AND {AppDbContext.VisibleMediaPredicate}
                UNION ALL
                SELECT c.MediaId, c.Id, c.Ordinal, 0, c.Status, c.StartedAt, c.FinishedAt, c.FinishedAt
                FROM ConsumptionCycles c JOIN MediaItems m ON m.Id = c.MediaId
                WHERE c.Status = 2 AND {AppDbContext.VisibleMediaPredicate}
            ), page AS (
                SELECT * FROM attempts
                ORDER BY substr(SortDate,1,10) DESC, MediaId, Ordinal DESC LIMIT @fetch OFFSET @offset
            )
            SELECT m.Id, lower(m.MediaType), m.Title, m.Score, COALESCE(m.Movie_IsAnime, m.TvShow_IsAnime, 0),
                m.CoverUrl, m.IsCoverBlurred, m.ExternalSource, m.UpdatedAt, m.CreatedAt,
                p.CycleId, p.Ordinal, p.IsCurrent, p.Status, p.StartedAt, p.FinishedAt
            FROM page p JOIN MediaItems m ON p.MediaId = m.Id
            ORDER BY substr(p.SortDate,1,10) DESC, p.MediaId, p.Ordinal DESC
            """;
        cmd.Parameters.AddWithValue("@needsReview", (int)SyncStatus.NeedsReview);
        cmd.Parameters.AddWithValue("@offset", offset);
        cmd.Parameters.AddWithValue("@fetch", limit + 1);
        using var r = await cmd.ExecuteReaderAsync(ct);
        var rows = new List<CycleChronicleRow>(limit);
        while (rows.Count < limit && await r.ReadAsync(ct))
        {
            var cover = r.IsDBNull(5) ? null : r.GetString(5);
            var isBlurred = r.IsDBNull(6)
                ? CoverBlurSettings.IsSourceBlurred(r.IsDBNull(7) ? null : r.GetString(7), blurred)
                : r.GetBoolean(6);
            rows.Add(new(r.GetGuid(0), r.GetString(1), r.GetString(2), r.IsDBNull(3) ? null : r.GetInt32(3),
                r.GetBoolean(4), cover?.StartsWith('/') == true ? $"{cover}?v={r.GetDateTime(8).Ticks}" : null,
                isBlurred, r.GetDateTime(9), r.GetGuid(10), r.GetInt32(11), r.GetBoolean(12), r.GetInt32(13),
                r.IsDBNull(14) ? null : r.GetDateTime(14), r.IsDBNull(15) ? null : r.GetDateTime(15)));
        }
        var more = rows.Count == limit && await r.ReadAsync(ct);
        return Result<CycleChroniclePage>.Success(new([.. rows], more, version));
    }
}
