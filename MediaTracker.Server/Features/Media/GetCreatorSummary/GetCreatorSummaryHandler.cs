using System.Data;
using Dapper;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Media.GetCreatorSummary;

public sealed record CreatorSummaryDto(
    string Name,
    string Role,
    int TotalCount,
    int CompletedCount,
    double? AverageScore,
    IReadOnlyList<MediaListDto> OtherItems);

public interface IGetCreatorSummaryHandler
{
    Task<CreatorSummaryDto> HandleAsync(string name, string role, Guid? excludeId, CancellationToken ct);
}

public sealed class GetCreatorSummaryHandler(AppDbContext db) : IGetCreatorSummaryHandler
{
    /// <summary>
    /// Imported rows carry placeholder names when a source answered no author ("Неизвестный
    /// автор", "unknown", "n/a", "-"). Matching such a name would group every unlabeled book or
    /// manga in the library into one fake "author's works" collection, so a placeholder answers
    /// an empty summary instead of a query.
    /// </summary>
    internal static bool IsPlaceholderName(string? name)
    {
        var normalized = name?.Trim().ToLowerInvariant();
        if (string.IsNullOrEmpty(normalized)) return true;

        return normalized is "-" or "--" or "—"
            || normalized.Equals("n/a", StringComparison.Ordinal)
            || normalized.Equals("unknown", StringComparison.Ordinal)
            || normalized.Equals("unknown author", StringComparison.Ordinal)
            || normalized.Equals("неизвестный автор", StringComparison.Ordinal);
    }

    public async Task<CreatorSummaryDto> HandleAsync(
        string name,
        string role,
        Guid? excludeId,
        CancellationToken ct)
    {
        if (IsPlaceholderName(name))
        {
            return new CreatorSummaryDto(name, role, 0, 0, null, []);
        }

        var conn = db.Connection;
        if (conn.State != global::System.Data.ConnectionState.Open) await conn.OpenAsync(ct);

        IEnumerable<MediaItemRow> rows = role switch
        {
            "director" => await conn.QueryAsync<MediaItemRow>(
                "SELECT * FROM MediaItems WHERE Movie_Director = @name", new { name }),
            "author" => await conn.QueryAsync<MediaItemRow>(
                "SELECT * FROM MediaItems WHERE (MediaType = 'Book' AND Author = @name) OR (MediaType = 'Manga' AND Manga_Author = @name)", new { name }),
            "studio" => await conn.QueryAsync<MediaItemRow>(
                "SELECT * FROM MediaItems WHERE (MediaType = 'Movie' AND Movie_Studio = @name) OR (MediaType = 'TvShow' AND (TvShow_Studio = @name OR TvShow_RomajiTitle = @name OR Network = @name)) OR (MediaType = 'Game' AND Studio = @name)", new { name }),
            _ => []
        };

        var totalCount = 0;
        var completedCount = 0;
        var scoreSum = 0.0;
        var scoreCount = 0;
        var candidates = new List<MediaItem>();

        foreach (var row in rows)
        {
            var item = row.ToEntity();
            totalCount++;
            if (item.Status == MediaStatus.Completed) completedCount++;
            if (item.Score is { } s)
            {
                scoreSum += s;
                scoreCount++;
            }
            if (item.Id != excludeId)
            {
                candidates.Add(item);
            }
        }

        candidates.Sort(static (a, b) =>
        {
            var hasCompare = b.Score.HasValue.CompareTo(a.Score.HasValue);
            if (hasCompare != 0) return hasCompare;
            var scoreCompare = Nullable.Compare(b.Score, a.Score);
            return scoreCompare != 0 ? scoreCompare : string.Compare(a.Title, b.Title, StringComparison.Ordinal);
        });

        var take = Math.Min(8, candidates.Count);
        var others = new MediaListDto[take];
        for (var i = 0; i < take; i++)
        {
            others[i] = MediaResponseMapper.ToListDto(candidates[i]);
        }

        return new CreatorSummaryDto(
            name,
            role,
            totalCount,
            completedCount,
            scoreCount > 0 ? Math.Round(scoreSum / scoreCount, 1) : null,
            others);
    }
}
