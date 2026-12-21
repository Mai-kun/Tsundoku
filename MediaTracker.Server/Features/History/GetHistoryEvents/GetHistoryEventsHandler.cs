using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Features.History.GetHistoryEvents;

public sealed record HistoryEventDto(
    Guid Id,
    Guid MediaId,
    string Type,
    string? OldValue,
    string? NewValue,
    DateTime CreatedAt,
    string? Title,
    Guid? CycleId = null);

public sealed record GetHistoryEventsQuery(
    Guid? MediaId = null,
    DateOnly? Date = null,
    DateTimeOffset? FromUtc = null,
    DateTimeOffset? ToUtc = null);

public interface IGetHistoryEventsHandler
{
    Task<Result<IReadOnlyList<HistoryEventDto>>> HandleAsync(GetHistoryEventsQuery query, CancellationToken ct);
}

/// <summary>The activity log behind the history screen: newest first, title joined in.</summary>
public sealed class GetHistoryEventsHandler(AppDbContext db) : IGetHistoryEventsHandler
{
    private const int MaxEvents = 500;

    public async Task<Result<IReadOnlyList<HistoryEventDto>>> HandleAsync(GetHistoryEventsQuery query, CancellationToken ct)
    {
        if (query.FromUtc.HasValue != query.ToUtc.HasValue || query.FromUtc >= query.ToUtc)
        {
            return Result<IReadOnlyList<HistoryEventDto>>.Failure(
                Error.Validation("Provide both fromUtc and toUtc with fromUtc earlier than toUtc."));
        }

        var conn = await db.OpenConnectionAsync(ct);

        using var cmd = conn.CreateCommand();
        var sb = new global::System.Text.StringBuilder("""
            SELECT e.Id, e.MediaId, e.Type, e.OldValue, e.NewValue, e.CreatedAt, m.Title, e.CycleId
            FROM Events e
            LEFT JOIN MediaItems m ON e.MediaId = m.Id
            WHERE 1=1
            """);
        if (query.MediaId is { } mediaId)
        {
            sb.Append(" AND e.MediaId = @mediaId");
            cmd.Parameters.Add(new SqliteParameter("@mediaId", mediaId.ToString().ToUpperInvariant()));
        }

        // Events.CreatedAt is stored as round-trip UTC text. Explicit instants
        // override the compatibility date, including on 23- and 25-hour days.
        if (query.FromUtc is { } from && query.ToUtc is { } to)
        {
            sb.Append(" AND e.CreatedAt >= @start AND e.CreatedAt < @end");
            cmd.Parameters.Add(new SqliteParameter("@start", from.UtcDateTime.ToString("o")));
            cmd.Parameters.Add(new SqliteParameter("@end", to.UtcDateTime.ToString("o")));
        }
        else if (query.Date is { } date)
        {
            var start = date.ToDateTime(TimeOnly.MinValue, DateTimeKind.Utc);
            var end = date.ToDateTime(TimeOnly.MaxValue, DateTimeKind.Utc);
            sb.Append(" AND e.CreatedAt >= @start AND e.CreatedAt <= @end");
            cmd.Parameters.Add(new SqliteParameter("@start", start.ToString("o")));
            cmd.Parameters.Add(new SqliteParameter("@end", end.ToString("o")));
        }

        sb.Append(" ORDER BY e.CreatedAt DESC LIMIT @limit");
        cmd.Parameters.Add(new SqliteParameter("@limit", MaxEvents));
        cmd.CommandText = sb.ToString();

        using var reader = await cmd.ExecuteReaderAsync(ct);
        var idOrd = reader.GetOrdinal("Id");
        var mediaIdOrd = reader.GetOrdinal("MediaId");
        var typeOrd = reader.GetOrdinal("Type");
        var oldOrd = reader.GetOrdinal("OldValue");
        var newOrd = reader.GetOrdinal("NewValue");
        var createdOrd = reader.GetOrdinal("CreatedAt");
        var titleOrd = reader.GetOrdinal("Title");
        var cycleOrd = reader.GetOrdinal("CycleId");

        var events = new List<HistoryEventDto>();
        while (await reader.ReadAsync(ct))
        {
            events.Add(new HistoryEventDto(
                Guid.Parse(reader.GetString(idOrd)),
                Guid.Parse(reader.GetString(mediaIdOrd)),
                ((MediaEventType)reader.GetInt32(typeOrd)).ToString(),
                reader.IsDBNull(oldOrd) ? null : reader.GetString(oldOrd),
                reader.IsDBNull(newOrd) ? null : reader.GetString(newOrd),
                reader.GetDateTime(createdOrd),
                reader.IsDBNull(titleOrd) ? null : reader.GetString(titleOrd),
                reader.IsDBNull(cycleOrd) ? null : reader.GetGuid(cycleOrd)));
        }

        return Result<IReadOnlyList<HistoryEventDto>>.Success(events);
    }
}
