using System.Data;
using Dapper;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Settings;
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

        var conn = await db.OpenConnectionAsync(ct);

        IEnumerable<MediaItemRow> rows = role switch
        {
            "director" => await conn.QueryAsync<MediaItemRow>(
                "SELECT * FROM MediaItems WHERE MediaType = 'Movie' AND Director = @name", new { name }),
            "author" => await conn.QueryAsync<MediaItemRow>(
                "SELECT * FROM MediaItems WHERE (MediaType = 'Book' AND Author = @name) OR (MediaType = 'Manga' AND Manga_Author = @name)", new { name }),
            "studio" => await conn.QueryAsync<MediaItemRow>(
                "SELECT * FROM MediaItems WHERE (MediaType = 'Movie' AND Movie_Studio = @name) OR (MediaType = 'TvShow' AND (TvShow_Studio = @name OR TvShow_RomajiTitle = @name OR Network = @name)) OR (MediaType = 'Game' AND Studio = @name)", new { name }),
            _ => []
        };

        var matches = rows.Select(row => row.ToEntity()).ToArray();
        IReadOnlyCollection<MediaItem> counted = matches;
        if (matches.Any(item => item.FranchiseId.HasValue))
        {
            var confirmed = (await db.GetAllFranchisesAsync(ct, confirmedOnly: true)).ToDictionary(group => group.Id);
            var knownIds = new HashSet<Guid>();
            foreach (var item in matches)
            {
                if (item.FranchiseId is not { } id) continue;
                if (confirmed.ContainsKey(id)) knownIds.Add(id);
                else
                {
                    item.FranchiseId = null;
                    item.FranchiseOrder = null;
                }
            }

            if (role == "author" && knownIds.Count > 0
                && await FranchiseCountingSettings.ReadAsync(db, ct) == FranchiseCountingSettings.GroupAsOne)
            {
                var allMembers = await db.LoadAllMediaItemsAsync(ct, includeDetailBlobs: false);
                var relevant = allMembers.Where(item => item.FranchiseId is { } id && knownIds.Contains(id))
                    .Concat(matches.Where(item => item.FranchiseId is null)).ToArray();
                counted = FranchiseStatistics.ProjectTitles(relevant, knownIds.Select(id => confirmed[id]).ToArray());
            }
        }

        var completedCount = 0;
        var scoreSum = 0.0;
        var scoreCount = 0;

        foreach (var item in counted)
        {
            if (item.Status == MediaStatus.Completed) completedCount++;
            if (item.Score is { } s)
            {
                scoreSum += s;
                scoreCount++;
            }
        }

        var candidates = matches.Where(item => item.Id != excludeId).ToList();
        candidates.Sort(static (a, b) =>
        {
            var hasCompare = b.Score.HasValue.CompareTo(a.Score.HasValue);
            if (hasCompare != 0) return hasCompare;
            var scoreCompare = Nullable.Compare(b.Score, a.Score);
            return scoreCompare != 0 ? scoreCompare : string.Compare(a.Title, b.Title, StringComparison.Ordinal);
        });

        var take = Math.Min(8, candidates.Count);
        var others = new MediaListDto[take];
        var blurredSources = await CoverBlurSettings.ReadAsync(db, ct);
        for (var i = 0; i < take; i++)
        {
            others[i] = MediaResponseMapper.ToListDto(candidates[i], blurredSources);
        }

        return new CreatorSummaryDto(
            name,
            role,
            counted.Count,
            completedCount,
            scoreCount > 0 ? Math.Round(scoreSum / scoreCount, 1) : null,
            others);
    }
}
