using System.Text.Json;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Lists;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Goals;

/// <summary>Wire shape of <c>GET /api/goals</c> rows: goal plus its live progress.</summary>
public sealed record GoalDto(
    Guid Id,
    string Title,
    string? Description,
    string Icon,
    int Year,
    int TargetCount,
    int CurrentCount,
    bool IsCompleted,
    string? Category,
    string? SmartQueryJson,
    IReadOnlyList<MediaListDto> CompletedItems);

/// <summary>Full goal definition for POST and PUT. Identity comes from the route.</summary>
public sealed record CreateGoalRequest(
    string Title,
    string? Description,
    string? Icon,
    int Year,
    int TargetCount,
    string? Category,
    string? SmartQueryJson);

public interface IGoalsHandler
{
    Task<Result<IReadOnlyList<GoalDto>>> GetGoalsAsync(int year, CancellationToken ct);

    Task<Result<GoalDto>> CreateAsync(CreateGoalRequest request, CancellationToken ct);

    Task<Result<GoalDto>> PreviewAsync(CreateGoalRequest request, CancellationToken ct);

    Task<Result<GoalDto>> UpdateAsync(Guid id, CreateGoalRequest request, CancellationToken ct);

    Task<Result> DeleteAsync(Guid id, CancellationToken ct);
}

/// <summary>
/// Goals are stored without progress: every read recomputes it from the completed media, so a
/// title finished moments ago immediately lands in the matching goal (no cache to invalidate).
/// </summary>
public sealed class GoalsHandler(AppDbContext db) : IGoalsHandler
{
    /// <summary>Cover-strip size under each goal's progress bar.</summary>
    private const int PreviewCount = 6;

    public async Task<Result<IReadOnlyList<GoalDto>>> GetGoalsAsync(int year, CancellationToken ct)
    {
        if (year is < 1900 or > 2200)
        {
            return Result<IReadOnlyList<GoalDto>>.Failure(
                Error.Validation($"Year '{year}' is out of range."));
        }

        await db.EnsureDefaultGoalsAsync(year, ct);
        var goals = await db.GetGoalsByYearAsync(year, ct);
        if (goals.Count == 0)
        {
            return Result<IReadOnlyList<GoalDto>>.Success([]);
        }

        return Result<IReadOnlyList<GoalDto>>.Success(await EvaluateAsync(goals, ct));
    }

    public Task<Result<GoalDto>> PreviewAsync(CreateGoalRequest request, CancellationToken ct) =>
        SaveAsync(null, request, ct, preview: true);

    public Task<Result<GoalDto>> CreateAsync(CreateGoalRequest request, CancellationToken ct) =>
        SaveAsync(null, request, ct);

    public Task<Result<GoalDto>> UpdateAsync(Guid id, CreateGoalRequest request, CancellationToken ct) =>
        SaveAsync(id, request, ct);

    private async Task<Result<GoalDto>> SaveAsync(Guid? id, CreateGoalRequest request, CancellationToken ct, bool preview = false)
    {
        if (string.IsNullOrWhiteSpace(request.Title))
        {
            return Result<GoalDto>.Failure(Error.Validation("Goal title is required."));
        }
        if (request.TargetCount is < 1 or > 100_000)
        {
            return Result<GoalDto>.Failure(Error.Validation("TargetCount must be between 1 and 100000."));
        }
        if (request.Year is < 1900 or > 2200)
        {
            return Result<GoalDto>.Failure(Error.Validation($"Year '{request.Year}' is out of range."));
        }

        var query = SmartListEvaluator.ParseQuery(request.SmartQueryJson);
        if (query is { ReleaseYearFrom: int fromYear, ReleaseYearTo: int toYear } && fromYear > toYear)
        {
            return Result<GoalDto>.Failure(Error.Validation("ReleaseYearFrom cannot exceed ReleaseYearTo."));
        }
        var mode = CountMode(request.SmartQueryJson);
        if (mode is not null && (mode is not ("uniqueWorks" or "allCompletions")
            || query is null || !SmartListEvaluator.IsValidPreview(query)))
        {
            return Result<GoalDto>.Failure(Error.Validation("Invalid annual completion metric or conditions."));
        }

        var goal = new Goal
        {
            Title = request.Title.Trim(),
            Description = string.IsNullOrWhiteSpace(request.Description) ? null : request.Description.Trim(),
            Icon = string.IsNullOrWhiteSpace(request.Icon) ? "🎯" : request.Icon.Trim(),
            Year = request.Year,
            TargetCount = request.TargetCount,
            Category = string.IsNullOrWhiteSpace(request.Category) ? "all" : request.Category.Trim().ToLowerInvariant(),
            SmartQueryJson = string.IsNullOrWhiteSpace(request.SmartQueryJson) ? null : request.SmartQueryJson,
        };

        if (preview)
        {
            goal.Id = Guid.Empty;
        }
        else if (id is Guid existingId)
        {
            goal.Id = existingId;
            if (await db.UpdateGoalAsync(goal, ct) == 0)
            {
                return Result<GoalDto>.Failure(Error.NotFound($"Goal '{existingId}' was not found."));
            }
        }
        else
        {
            await db.CreateGoalAsync(goal, ct);
        }

        // Recompute progress using the saved definition, including a changed completion year.
        return Result<GoalDto>.Success((await EvaluateAsync([goal], ct))[0]);
    }

    public async Task<Result> DeleteAsync(Guid id, CancellationToken ct)
    {
        var deleted = await db.DeleteGoalAsync(id, ct);
        return deleted > 0
            ? Result.Success()
            : Result.Failure(Error.NotFound($"Goal '{id}' was not found."));
    }

    // Goal-only metadata in the existing query envelope. Preserve opaque legacy conditions verbatim.
    private static string? CountMode(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return null;
        try
        {
            using var doc = JsonDocument.Parse(json);
            if (doc.RootElement.ValueKind != JsonValueKind.Object) return null;
            string? mode = null;
            foreach (var property in doc.RootElement.EnumerateObject())
            {
                if (!property.Name.Equals("goalCountMode", StringComparison.OrdinalIgnoreCase)) continue;
                if (mode != null || property.Value.ValueKind != JsonValueKind.String) return string.Empty;
                mode = property.Value.GetString();
            }
            return mode;
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private async Task<List<GoalDto>> EvaluateAsync(IReadOnlyList<Goal> goals, CancellationToken ct)
    {
        var blurredSources = await CoverBlurSettings.ReadAsync(db, ct);
        var dated = new Dictionary<Guid, DatedGoal>();
        foreach (var goal in goals)
        {
            var mode = CountMode(goal.SmartQueryJson);
            if (mode is ("uniqueWorks" or "allCompletions") && SmartListEvaluator.ParseQuery(goal.SmartQueryJson) is { } query)
            {
                dated[goal.Id] = new DatedGoal(goal, mode == "allCompletions", query);
            }
        }
        if (dated.Count > 0) await CountDatedAsync(goals[0].Year, dated.Values, ct);

        List<MediaItem> completed = dated.Count == goals.Count ? [] : await LoadCompletedAsync(ct);
        var results = new List<GoalDto>(goals.Count);
        foreach (var goal in goals)
        {
            if (dated.TryGetValue(goal.Id, out var metric))
            {
                results.Add(ToDto(goal, metric.Preview, blurredSources, metric.Count));
            }
            else
            {
                var matched = MatchGoal(goal, completed);
                results.Add(ToDto(goal, matched
                    .OrderByDescending(item => item.FinishedAt ?? item.UpdatedAt)
                    .Take(PreviewCount), blurredSources, matched.Count));
            }
        }
        return results;
    }

    // One annual aggregation for all opt-in goals. Filter the recorded civil date itself
    // rather than falling back to UpdatedAt or shifting dates across New Year.
    private async Task CountDatedAsync(int year, IReadOnlyCollection<DatedGoal> goals, CancellationToken ct)
    {
        var connection = await db.OpenConnectionAsync(ct);
        using var command = connection.CreateCommand();
        command.CommandText = $"""
            WITH completions AS (
                SELECT Id AS MediaId, FinishedAt FROM MediaItems
                WHERE Status = @done AND FinishedAt >= @first AND FinishedAt < @next
                UNION ALL
                SELECT MediaId, FinishedAt FROM ConsumptionCycles
                WHERE Status = @done AND FinishedAt >= @first AND FinishedAt < @next
            )
            SELECT m.Id, COUNT(*), MAX(c.FinishedAt)
            FROM completions c JOIN MediaItems m ON m.Id = c.MediaId
            WHERE {AppDbContext.VisibleMediaPredicate}
            GROUP BY m.Id
            """;
        command.Parameters.AddWithValue("@needsReview", (int)SyncStatus.NeedsReview);
        command.Parameters.AddWithValue("@done", (int)MediaStatus.Completed);
        command.Parameters.AddWithValue("@first", FormattableString.Invariant($"{year}-01-01"));
        command.Parameters.AddWithValue("@next", FormattableString.Invariant($"{year + 1}-01-01"));

        const int pageSize = 256;
        using var rows = await command.ExecuteReaderAsync(ct);
        var credits = new Dictionary<Guid, (int Count, DateTime Latest)>(pageSize);
        while (await rows.ReadAsync(ct))
        {
            credits.Add(rows.GetGuid(0), (rows.GetInt32(1), rows.GetDateTime(2)));
            if (credits.Count == pageSize) await FlushAsync();
        }
        if (credits.Count > 0) await FlushAsync();

        async Task FlushAsync()
        {
            var works = await db.LoadMediaItemsByIdsAsync(credits.Keys, ct);
            foreach (var goal in goals) goal.Include(works.Values, credits);
            credits.Clear();
        }
    }

    // Predicates and limits apply once per work. Only the credit differs between modes.
    // Keep at most the explicit smart limit, otherwise just the six most recent covers.
    private sealed class DatedGoal(Goal goal, bool allCompletions, SmartListQueryDto query)
    {
        private readonly List<MediaItem> _candidates = [];
        private readonly Dictionary<Guid, (int Count, DateTime Latest)> _retained = [];
        private int _count;

        public int Count => query.Limit > 0 ? _retained.Values.Sum(v => v.Count) : _count;
        public IEnumerable<MediaItem> Preview => _candidates
            .OrderByDescending(item => _retained[item.Id].Latest)
            .ThenBy(item => item.Id)
            .Take(PreviewCount);

        public void Include(IEnumerable<MediaItem> works, Dictionary<Guid, (int Count, DateTime Latest)> credits)
        {
            // A qualifying attempt is completed even if the current work is being reread.
            if (query.Statuses is { Count: > 0 } statuses && !statuses.Contains(MediaStatus.Completed)) return;
            if (goal.Category is { Length: > 0 } category && category != "all")
                works = works.Where(item => MatchesCategory(item, category));

            var matches = SmartListEvaluator.Evaluate(works, query with { Statuses = null });
            foreach (var work in matches)
            {
                var (count, latest) = credits[work.Id];
                var points = allCompletions ? count : 1;
                _count += points;
                _retained.Add(work.Id, (points, latest));
                _candidates.Add(work);
            }
            int keep;
            if (query.Limit is > 0 and var limit)
            {
                keep = limit;
                SmartListEvaluator.Sort(_candidates, query);
            }
            else
            {
                keep = PreviewCount;
                _candidates.Sort((a, b) =>
                {
                    var comparison = _retained[b.Id].Latest.CompareTo(_retained[a.Id].Latest);
                    return comparison == 0 ? a.Id.CompareTo(b.Id) : comparison;
                });
            }
            while (_candidates.Count > keep)
            {
                _retained.Remove(_candidates[^1].Id);
                _candidates.RemoveAt(_candidates.Count - 1);
            }
        }
    }

    /// <summary>Paged read of every completed item — the count must be exact, never a 500-row page.</summary>
    private async Task<List<MediaItem>> LoadCompletedAsync(CancellationToken ct)
    {
        var all = new List<MediaItem>();
        const int pageSize = 2000;
        while (true)
        {
            var page = await db.LoadMediaItemsAsync(
                null, MediaStatus.Completed, null, null, null, null, ct, pageSize, all.Count);
            all.AddRange(page);
            if (page.Count < pageSize)
            {
                return all;
            }
        }
    }

    private static List<MediaItem> MatchGoal(Goal goal, List<MediaItem> completed)
    {
        var matched = new List<MediaItem>();
        foreach (var item in completed)
        {
            var finishedYear = item.FinishedAt?.Year
                               ?? (item.Status == MediaStatus.Completed ? item.UpdatedAt.Year : (int?)null);
            if (finishedYear != goal.Year) continue;

            // Category always applies — a smart query narrows the category further, never widens it.
            var category = goal.Category;
            if (!string.IsNullOrEmpty(category) && category != "all" && !MatchesCategory(item, category))
            {
                continue;
            }

            matched.Add(item);
        }

        if (goal.SmartQueryJson is not null)
        {
            var query = SmartListEvaluator.ParseQuery(goal.SmartQueryJson);
            if (query is not null)
            {
                return SmartListEvaluator.Evaluate(matched, query).ToList();
            }
        }

        return matched;
    }

    /// <summary>Goal categories map intuitively: "movie"/"tvshow" match the type regardless of
    /// the anime flag, "anime" matches the flag — unlike smart-list categories, where
    /// "movie" excludes anime movies.</summary>
    private static bool MatchesCategory(MediaItem item, string category) => category.ToLowerInvariant() switch
    {
        "anime" => item is TvShow { IsAnime: true } or Movie { IsAnime: true },
        "tvshow" => item is TvShow,
        "movie" => item is Movie,
        "game" => item is VideoGame,
        "manga" => item is Manga,
        "book" => item is Book,
        _ => true,
    };

    private static GoalDto ToDto(Goal goal, IEnumerable<MediaItem> covers, IReadOnlyList<string> blurredSources, int count)
    {
        var previews = covers
            .Select(item => MediaResponseMapper.ToListDto(item, blurredSources))
            .ToList();

        return new GoalDto(
            goal.Id,
            goal.Title,
            goal.Description,
            string.IsNullOrWhiteSpace(goal.Icon) ? "🎯" : goal.Icon,
            goal.Year,
            goal.TargetCount,
            count,
            count >= goal.TargetCount,
            goal.Category,
            goal.SmartQueryJson,
            previews);
    }
}
