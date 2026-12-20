using System.Data;
using System.Globalization;
using System.IO;
using Microsoft.Data.Sqlite;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.GetMediaDetail;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using MediaTracker.Server.Features.Settings.ReadingSettings;
using System.Runtime.CompilerServices;
using System.Threading.Channels;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.Media.GetMediaStats;

public interface IGetMediaStatsHandler
{
    Task<Result<MediaStatsDto>> HandleAsync(CancellationToken ct);
    Task<Result<AdvancedStatsDto>> HandleAdvancedAsync(string? scope = "completed", CancellationToken ct = default);
    Task<Result<TasteProfileDto>> HandleTasteProfileAsync(string? scope = "completed", CancellationToken ct = default);
}

public sealed class GetMediaStatsHandler(
    AppDbContext db,
    IMemoryCache cache,
    INavigationCategoriesService? navigationCategories = null)
    : IGetMediaStatsHandler
{
    public async Task<Result<MediaStatsDto>> HandleAsync(CancellationToken ct)
    {
        var conn = await db.OpenConnectionAsync(ct);

        // Взаимное исключение: книги, попавшие в активные вынесенные подкатегории (комиксы,
        // ранобэ), не считаются «прочитанными книгами» родительской категории — ровно как они
        // исчезают из списка «Книг». Читательский объём (страницы) остаётся полным: страницы
        // комиксов — тоже прочитанные страницы.
        var bookSubcategories = navigationCategories?.ActiveForParent("Book")
            ?? Array.Empty<PromotedSubcategory>();
        var groupAsOne = await FranchiseCountingSettings.ReadAsync(db, ct) == FranchiseCountingSettings.GroupAsOne;
        var totals = await ReadTotalsAsync(conn, bookSubcategories, groupAsOne, ct);

        var stats = new MediaStatsDto
        {
            TotalItems = totals?.Total ?? 0L,
            CompletedItems = totals?.Completed ?? 0,
            InProgressItems = totals?.InProgress ?? 0,
            PlannedItems = totals?.Planned ?? 0,
            OnHoldItems = totals?.OnHold ?? 0,
            DroppedItems = totals?.Dropped ?? 0,
            CompletedGamesCount = totals?.CompletedGames ?? 0,
            CompletedBooksCount = totals?.CompletedBooks ?? 0,
            CompletedMoviesCount = totals?.CompletedMovies ?? 0,
            TotalHoursPlayed = totals?.TotalHoursPlayed is { } h ? (int)h : 0,
            TotalPagesRead = totals?.TotalPagesRead ?? 0,
            TotalChaptersRead = totals?.TotalChaptersRead ?? 0,
            TotalEpisodesWatched = totals?.TotalEpisodesWatched ?? 0,
        };

        return Result<MediaStatsDto>.Success(stats);
    }

    private static async Task<MediaStatsRow?> ReadTotalsAsync(
        SqliteConnection connection, IReadOnlyList<PromotedSubcategory> bookSubcategories,
        bool groupAsOne, CancellationToken ct)
    {
        using var transaction = connection.BeginTransaction(deferred: true);
        var grouped = groupAsOne && await AppDbContext.HasConfirmedFranchisesAsync(connection, transaction, ct);
        var bookExclusion = PromotedSubcategorySql.ExclusionClause(bookSubcategories, grouped ? "m." : "");
        var completedBookFilter = grouped ? " AND VisibleBook" : bookExclusion;
        var counts = $"""
            COUNT(*) as Total,
            SUM(CASE WHEN Status = 2 THEN 1 ELSE 0 END) as Completed,
            SUM(CASE WHEN Status = 1 THEN 1 ELSE 0 END) as InProgress,
            SUM(CASE WHEN Status = 0 THEN 1 ELSE 0 END) as Planned,
            SUM(CASE WHEN Status = 3 THEN 1 ELSE 0 END) as OnHold,
            SUM(CASE WHEN Status = 4 THEN 1 ELSE 0 END) as Dropped,
            SUM(CASE WHEN Status = 2 AND MediaType = 'Game' THEN 1 ELSE 0 END) as CompletedGames,
            SUM(CASE WHEN Status = 2 AND MediaType = 'Book'{completedBookFilter} THEN 1 ELSE 0 END) as CompletedBooks,
            SUM(CASE WHEN Status = 2 AND MediaType = 'Movie' THEN 1 ELSE 0 END) as CompletedMovies
            """;
        const string progress = """
            SUM(CASE WHEN MediaType = 'Game' THEN COALESCE(HoursPlayed, 0) ELSE 0 END) as TotalHoursPlayed,
            SUM(CASE WHEN MediaType = 'Book' THEN COALESCE(CurrentPage, 0) ELSE 0 END) as TotalPagesRead,
            SUM(CASE WHEN MediaType IN ('Manga', 'Book') THEN COALESCE(CurrentChapter, 0) ELSE 0 END) as TotalChaptersRead,
            (SELECT SUM(CurrentEpisode) FROM TvSeasons) as TotalEpisodesWatched
            """;

        // The promoted categories determine the parameter names at runtime. Dapper.AOT
        // cannot intercept DynamicParameters, so bind and read this aggregate directly.
        using var command = connection.CreateCommand();
        command.Transaction = transaction;
        if (grouped)
        {
            // FranchiseStatistics.ProjectTitles takes the first member in library order
            // for the title's type, but *any* non-promoted book makes that group eligible.
            // Raw progress continues to include every member, including hidden review rows.
            var eligible = bookExclusion.Length == 0 ? "1" : $"m.MediaType = 'Book'{bookExclusion}";
            command.Parameters.AddWithValue("@needsReview", (int)SyncStatus.NeedsReview);
            command.CommandText = $"""
                WITH visible AS (
                    SELECT m.Id, m.CreatedAt, m.Status, m.MediaType, f.Id AS GroupId, ({eligible}) AS VisibleBook
                    FROM MediaItems m
                    LEFT JOIN Franchises f ON f.Id = m.FranchiseId AND f.IsUserConfirmed = 1
                    WHERE {AppDbContext.VisibleMediaPredicate}
                ), ranked AS (
                    SELECT *, ROW_NUMBER() OVER (PARTITION BY GroupId ORDER BY CreatedAt DESC, Id) AS Position
                    FROM visible WHERE GroupId IS NOT NULL
                ), titles(Status, MediaType, VisibleBook) AS (
                    SELECT Status, MediaType, VisibleBook FROM visible WHERE GroupId IS NULL
                    UNION ALL
                    SELECT {AppDbContext.GroupStatusSql}, MAX(CASE WHEN Position = 1 THEN MediaType END),
                           MAX(VisibleBook)
                    FROM ranked m GROUP BY GroupId
                )
                SELECT * FROM (SELECT {counts} FROM (
                    SELECT Status, CASE WHEN Status = 2 THEN media_type(MediaType) END AS MediaType, VisibleBook
                    FROM titles
                ))
                CROSS JOIN (SELECT {progress} FROM MediaItems)
                """;
        }
        else
        {
            command.CommandText = $"SELECT {counts}, {progress} FROM MediaItems";
        }
        PromotedSubcategorySql.BindParameters(command, bookSubcategories);
        using var reader = await command.ExecuteReaderAsync(CommandBehavior.SingleRow, ct);
        if (!await reader.ReadAsync(ct)) return null;

        int? ReadIntSum(string name)
        {
            var ordinal = reader.GetOrdinal(name);
            return reader.IsDBNull(ordinal) ? null : checked((int)reader.GetInt64(ordinal));
        }

        var hours = reader.GetOrdinal(nameof(MediaStatsRow.TotalHoursPlayed));
        return new MediaStatsRow
        {
            Total = reader.GetInt64(reader.GetOrdinal(nameof(MediaStatsRow.Total))),
            Completed = ReadIntSum(nameof(MediaStatsRow.Completed)),
            InProgress = ReadIntSum(nameof(MediaStatsRow.InProgress)),
            Planned = ReadIntSum(nameof(MediaStatsRow.Planned)),
            OnHold = ReadIntSum(nameof(MediaStatsRow.OnHold)),
            Dropped = ReadIntSum(nameof(MediaStatsRow.Dropped)),
            CompletedGames = ReadIntSum(nameof(MediaStatsRow.CompletedGames)),
            CompletedBooks = ReadIntSum(nameof(MediaStatsRow.CompletedBooks)),
            CompletedMovies = ReadIntSum(nameof(MediaStatsRow.CompletedMovies)),
            TotalHoursPlayed = reader.IsDBNull(hours) ? null : reader.GetDouble(hours),
            TotalPagesRead = ReadIntSum(nameof(MediaStatsRow.TotalPagesRead)),
            TotalChaptersRead = ReadIntSum(nameof(MediaStatsRow.TotalChaptersRead)),
            TotalEpisodesWatched = ReadIntSum(nameof(MediaStatsRow.TotalEpisodesWatched)),
        };
    }

    private sealed class ScopeGates
    {
        public readonly Channel<bool> Completed = CreateGate();
        public readonly Channel<bool> All = CreateGate();
        public long Version;

        private static Channel<bool> CreateGate()
        {
            // Each cache scope has one permit shared by all request handlers.
            var gate = Channel.CreateBounded<bool>(1);
            gate.Writer.TryWrite(true);
            return gate;
        }
    }

    private static readonly ConditionalWeakTable<IMemoryCache, ScopeGates> _gatesByCache = new();

    // Both projections are computed together. A mutation can evict their entries while
    // that computation is in flight. Tag the values, keeping the same fixed set of keys.
    internal static void InvalidateInFlight(IMemoryCache cache)
    {
        if (_gatesByCache.TryGetValue(cache, out var gates))
            Interlocked.Increment(ref gates.Version);
    }

    private T? ReadProjection<T>(string key, long version) where T : class =>
        cache.TryGetValue(key, out (long Version, T Value) entry) && entry.Version == version
            ? entry.Value
            : null;

    public async Task<Result<AdvancedStatsDto>> HandleAdvancedAsync(string? scope = "completed", CancellationToken ct = default)
    {
        var onlyCompleted = !string.Equals(scope, "all", StringComparison.OrdinalIgnoreCase);
        var (stats, _) = await LoadOrComputeScopeAsync(onlyCompleted, needTasteProfile: false, ct);
        return Result<AdvancedStatsDto>.Success(stats);
    }

    public async Task<Result<TasteProfileDto>> HandleTasteProfileAsync(string? scope = "completed", CancellationToken ct = default)
    {
        var onlyCompleted = !string.Equals(scope, "all", StringComparison.OrdinalIgnoreCase);
        var (_, profile) = await LoadOrComputeScopeAsync(onlyCompleted, needTasteProfile: true, ct);
        return Result<TasteProfileDto>.Success(profile!);
    }

    private async Task<(AdvancedStatsDto Stats, TasteProfileDto? Profile)> LoadOrComputeScopeAsync(
        bool onlyCompleted,
        bool needTasteProfile,
        CancellationToken ct)
    {
        var groupAsOne = await FranchiseCountingSettings.ReadAsync(db, ct) == FranchiseCountingSettings.GroupAsOne;
        var advKey = onlyCompleted ? AdvancedStatsCalculator.CacheKeyCompleted : AdvancedStatsCalculator.CacheKeyAll;
        var tpKey = onlyCompleted ? TasteProfileCalculator.CacheKeyCompleted : TasteProfileCalculator.CacheKeyAll;
        if (!groupAsOne)
        {
            advKey += ":members";
            tpKey += ":members";
        }

        var gates = _gatesByCache.GetOrCreateValue(cache);
        var version = Volatile.Read(ref gates.Version);
        var cachedStats = ReadProjection<AdvancedStatsDto>(advKey, version);
        if (cachedStats is not null)
        {
            if (!needTasteProfile) return (cachedStats, null);
            if (ReadProjection<TasteProfileDto>(tpKey, version) is { } cachedProfile)
            {
                return (cachedStats, cachedProfile);
            }
        }

        var gate = onlyCompleted ? gates.Completed : gates.All;
        await gate.Reader.ReadAsync(ct);
        try
        {
            version = Volatile.Read(ref gates.Version);
            cachedStats = ReadProjection<AdvancedStatsDto>(advKey, version);
            var cachedProfile = ReadProjection<TasteProfileDto>(tpKey, version);
            if (cachedStats is not null && (!needTasteProfile || cachedProfile is not null))
            {
                return (cachedStats, needTasteProfile ? cachedProfile : null);
            }

            // Compute both AdvancedStats and TasteProfile from a single 5000+ item DB load so
            // simultaneous StatsView requests or tab switches never reload all MediaItems twice.
            var items = await db.LoadAllMediaItemsAsync(ct, includeDetailBlobs: false);
            var counted = groupAsOne
                ? FranchiseStatistics.ProjectTitles(items, await db.GetAllFranchisesAsync(ct, confirmedOnly: true))
                : items;
            var (bookMinutes, mangaMinutes) = await ReadReadingMinutesAsync(db, ct);

            if (cachedStats is null)
            {
                var now = DateTime.UtcNow;
                var activity = await LoadActivityAsync(db, items, now, ct);
                cachedStats = AdvancedStatsCalculator.CalculateWithActivity(
                    items, now, activity, bookMinutes, mangaMinutes, onlyCompleted, counted);
                cache.Set(advKey, (version, cachedStats), TimeSpan.FromMinutes(5));
            }

            if (cachedProfile is null)
            {
                cachedProfile = TasteProfileCalculator.Calculate(
                    items,
                    cachedStats,
                    bookMinutes,
                    mangaMinutes,
                    onlyCompleted: onlyCompleted,
                    countedTitles: counted);
                cache.Set(tpKey, (version, cachedProfile), TimeSpan.FromMinutes(5));
            }

            return (cachedStats, needTasteProfile ? cachedProfile : null);
        }
        finally
        {
            gate.Writer.TryWrite(true);
        }
    }

    private static async Task<ActivitySummary> LoadActivityAsync(
        AppDbContext db, IReadOnlyCollection<MediaItem> items, DateTime now, CancellationToken ct)
    {
        var activity = new ActivitySummary(items, now);
        var conn = await db.OpenConnectionAsync(ct);
        using var cmd = conn.CreateCommand();
        // Keep the range indexable. The first day includes midnight, even late in the day.
        cmd.CommandText = """
            SELECT substr(CreatedAt, 1, 10), COUNT(*) FROM Events
            WHERE CreatedAt >= @start AND CreatedAt < @end
            GROUP BY substr(CreatedAt, 1, 10)
            """;
        var start = cmd.Parameters.Add("@start", SqliteType.Text);
        var end = cmd.Parameters.Add("@end", SqliteType.Text);
        var until = DateOnly.FromDateTime(now).AddDays(1);
        var events = new Dictionary<DateOnly, int>();
        while (true)
        {
            ct.ThrowIfCancellationRequested();
            var first = until.AddDays(-Math.Min(365, until.DayNumber));
            start.Value = first.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
            end.Value = until.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
            events.Clear();
            using var reader = await cmd.ExecuteReaderAsync(ct);
            while (await reader.ReadAsync(ct))
            {
                var day = DateOnly.ParseExact(reader.GetString(0), "yyyy-MM-dd", CultureInfo.InvariantCulture);
                events.Add(day, reader.GetInt32(1));
            }
            if (!activity.AddWindow(first, events)) return activity;
            until = first;
        }
    }

    private static async Task<(double BookMinutes, double MangaMinutes)> ReadReadingMinutesAsync(AppDbContext db, CancellationToken ct)
    {
        var conn = await db.OpenConnectionAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT Key, Value FROM Settings WHERE Key IN (@bookKey, @mangaKey)";
        cmd.Parameters.Add(new SqliteParameter("@bookKey", GetReadingSettingsHandler.BookPageMinutesKey));
        cmd.Parameters.Add(new SqliteParameter("@mangaKey", GetReadingSettingsHandler.MangaChapterMinutesKey));

        string? bookVal = null;
        string? mangaVal = null;
        using var reader = await cmd.ExecuteReaderAsync(ct);
        while (await reader.ReadAsync(ct))
        {
            var key = reader.GetString(0);
            var val = reader.IsDBNull(1) ? null : reader.GetString(1);
            if (key == GetReadingSettingsHandler.BookPageMinutesKey) bookVal = val;
            else if (key == GetReadingSettingsHandler.MangaChapterMinutesKey) mangaVal = val;
        }

        var bookMinutes = double.TryParse(bookVal, CultureInfo.InvariantCulture, out var b) && b >= 0.2 && b <= 10.0
            ? b
            : GetReadingSettingsHandler.DefaultBookPageMinutes;

        var mangaMinutes = double.TryParse(mangaVal, CultureInfo.InvariantCulture, out var m) && m >= 0.5 && m <= 30.0
            ? m
            : GetReadingSettingsHandler.DefaultMangaChapterMinutes;

        return (bookMinutes, mangaMinutes);
    }
}

/// <summary>Aggregated stats row from MediaItems.</summary>
public sealed class MediaStatsRow
{
    public long Total { get; set; }
    public int? Completed { get; set; }
    public int? InProgress { get; set; }
    public int? Planned { get; set; }
    public int? OnHold { get; set; }
    public int? Dropped { get; set; }
    public int? CompletedGames { get; set; }
    public int? CompletedBooks { get; set; }
    public int? CompletedMovies { get; set; }
    public double? TotalHoursPlayed { get; set; }
    public int? TotalPagesRead { get; set; }
    public int? TotalChaptersRead { get; set; }
    public int? TotalEpisodesWatched { get; set; }
}
