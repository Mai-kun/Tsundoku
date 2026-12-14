using System.Globalization;
using System.Text;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Infrastructure.Persistence;

public sealed partial class AppDbContext
{
    // Mirrors FranchiseAggregation.CompletionStatus, including mixed completed and dropped members.
    internal const string GroupStatusSql = """
        CASE
            WHEN MAX(m.Status = 1) OR (MAX(m.Status = 2) AND MAX(m.Status = 0)) THEN 1
            WHEN MIN(m.Status) = 0 AND MAX(m.Status) = 0 THEN 0
            WHEN MIN(m.Status) = 4 AND MAX(m.Status) = 4 THEN 4
            WHEN MAX(m.Status = 2) AND NOT MAX(m.Status = 3) THEN 2
            ELSE 3
        END
        """;

    internal static async Task<bool> HasConfirmedFranchisesAsync(
        SqliteConnection connection, SqliteTransaction? transaction, CancellationToken ct)
    {
        using var command = connection.CreateCommand();
        command.Transaction = transaction;
        command.CommandText = "SELECT EXISTS(SELECT 1 FROM Franchises WHERE IsUserConfirmed = 1)";
        return (long)(await command.ExecuteScalarAsync(ct))! != 0;
    }

    internal readonly record struct CardKey(string Id, bool IsGroup);

    internal sealed record CardPage(
        IReadOnlyList<CardKey> Keys, int Total, List<MediaItem> Items, Dictionary<string, Franchise> Franchises);

    internal async Task<CardPage?> LoadCardPageAsync(
        GetMediaListQuery query, string? type, PromotedSubcategory? include, IReadOnlyList<PromotedSubcategory>? exclude,
        CancellationToken ct)
    {
        var connection = await OpenConnectionAsync(ct);
        // Keep key selection, count and member/season hydration on the same WAL snapshot.
        using var transaction = connection.BeginTransaction(deferred: true);
        if (!await HasConfirmedFranchisesAsync(connection, transaction, ct)) return null;
        var (keys, total) = await SelectCardKeysAsync(connection, transaction, query, type, include, exclude, ct);
        var page = await HydrateCardsAsync(connection, transaction, query, keys, total, ct);
        transaction.Commit();
        return page;
    }

    private static async Task<(List<CardKey> Keys, int Total)> SelectCardKeysAsync(
        SqliteConnection connection, SqliteTransaction transaction, GetMediaListQuery query,
        string? type, PromotedSubcategory? include, IReadOnlyList<PromotedSubcategory>? exclude, CancellationToken ct)
    {
        // Use the reader's invariant DateTime interpretation for mixed SQLite and round-trip date strings.
        connection.CreateFunction("media_ticks", (string? value) =>
            value is null ? (long?)null : DateTime.Parse(value, CultureInfo.InvariantCulture).Ticks, isDeterministic: true);
        connection.CreateFunction("group_title", (string? custom, string name) =>
            string.IsNullOrWhiteSpace(custom) ? name : custom.Trim(), isDeterministic: true);
        connection.CreateFunction("media_exact", (string title, string search) =>
            string.Equals(title, search, StringComparison.OrdinalIgnoreCase), isDeterministic: true);
        connection.CreateCollation("media_title", StringComparer.CurrentCulture.Compare);
        connection.CreateCollation("media_ordinal", StringComparer.Ordinal.Compare);

        using var command = connection.CreateCommand();
        command.Transaction = transaction;
        command.Parameters.AddWithValue("@needsReview", (int)SyncStatus.NeedsReview);
        var filters = new StringBuilder();
        AppendCandidateFilters(filters, command, type, null, query.IsAnime, query.Search, include, exclude, query.Source);
        var selected = filters.Length == 0 ? "" : $" AND MAX(1 = 1{filters})";
        var singleStatus = "";
        var groupStatus = "";
        if (query.Status is { } status)
        {
            command.Parameters.AddWithValue("@status", (int)status);
            singleStatus = " AND m.Status = @status";
            groupStatus = $" AND ({GroupStatusSql}) = @status";
        }
        var (single, group, order) = CardSort(query);

        // A category, alias or provider match selects a group. Its key and status still consider
        // every visible member, including other categories. Never limit the member rows first.
        var cards = $"""
            WITH cards(Id, IsGroup, Title, SortKey) AS (
                SELECT m.Id, 0, m.Title, {single}
                FROM MediaItems m LEFT{ConfirmedFranchiseJoin}
                WHERE f.Id IS NULL AND {VisibleMediaPredicate}{filters}{singleStatus}
                UNION ALL
                SELECT f.Id, 1, group_title(f.CustomTitle, f.Name), {group}
                FROM MediaItems m{ConfirmedFranchiseJoin}
                WHERE m.FranchiseId IS NOT NULL AND {VisibleMediaPredicate}
                GROUP BY m.FranchiseId
                HAVING 1 = 1{selected}{groupStatus}
            )
            """;
        var limit = query.Limit is > 0 ? Math.Min(query.Limit.Value, 2000) : 500;
        var offset = Math.Max(0, query.Offset ?? 0);
        command.Parameters.AddWithValue("@limit", limit);
        command.Parameters.AddWithValue("@offset", offset);
        command.CommandText = $"""
            {cards}
            SELECT Id, IsGroup, COUNT(*) OVER () FROM cards
            ORDER BY {order} LIMIT @limit OFFSET @offset
            """;
        var keys = new List<CardKey>();
        var total = 0;
        using (var reader = await command.ExecuteReaderAsync(ct))
        {
            while (await reader.ReadAsync(ct))
            {
                if (keys.Count == 0) total = reader.GetInt32(2);
                keys.Add(new(reader.GetString(0), reader.GetBoolean(1)));
            }
        }
        if (offset > 0 && keys.Count == 0)
        {
            // An empty window has no row carrying COUNT(*) OVER ().
            command.CommandText = $"{cards} SELECT COUNT(*) FROM cards";
            total = Convert.ToInt32(await command.ExecuteScalarAsync(ct), CultureInfo.InvariantCulture);
        }
        return (keys, total);
    }

    private static (string Single, string Group, string Order) CardSort(GetMediaListQuery query)
    {
        var direction = string.Equals(query.SortOrder, "asc", StringComparison.OrdinalIgnoreCase) ? "ASC" : "DESC";
        const string ties = "Title COLLATE media_ordinal, Id COLLATE NOCASE";
        var order = $"SortKey {direction} NULLS LAST, {ties}";
        const string created = "media_ticks(m.CreatedAt)";
        const string groupCreated = "MIN(media_ticks(m.CreatedAt))";
        const string steam = "CASE WHEN media_type(m.MediaType) = 'Game' THEN m.SteamLastPlayedAt END";
        return query.SortBy?.Trim().ToLowerInvariant() switch
        {
            "searchrelevance" when !string.IsNullOrWhiteSpace(query.Search) =>
                (created, groupCreated, """
                    IsGroup DESC, CASE WHEN media_exact(Title, @search) THEN 0
                                       WHEN contains_ci(Title, @search) THEN 1 ELSE 2 END,
                    SortKey DESC, Id COLLATE NOCASE
                    """),
            "completedat" or "finishedat" =>
                ($"media_ticks(COALESCE(m.FinishedAt, {steam}))",
                 $"COALESCE(MAX(media_ticks(m.FinishedAt)), MAX(media_ticks({steam})))", order),
            "score" or "userrating" => ("m.Score", "COALESCE(f.UserRatingOverride, AVG(m.Score))", order),
            "releaseyear" => ("CASE WHEN m.ReleaseYear > 0 THEN m.ReleaseYear END",
                "CASE WHEN MIN(m.ReleaseYear) > 0 THEN MIN(m.ReleaseYear) END", order),
            "progress" => (SingleProgress, GroupProgress, order),
            "title" => ("NULL", "NULL", $"Title COLLATE media_title {direction}, {ties}"),
            "updatedat" or "sortactivitydate" =>
                ("media_ticks(COALESCE(m.LastActivityAt, m.FinishedAt, m.UpdatedAt))",
                 "MAX(media_ticks(COALESCE(m.FinishedAt, m.UpdatedAt)))", order),
            _ => (created, groupCreated, order),
        };
    }

    // Ordinary cards prefer chapter progress. A group uses FranchiseAggregation.ProgressOf,
    // where books prefer pages and completed members with zero progress contribute the total.
    private const string SingleProgress = """
        CASE media_type(m.MediaType)
            WHEN 'Book' THEN COALESCE(m.CurrentChapter, m.CurrentPage, 0)
            WHEN 'Manga' THEN COALESCE(m.CurrentChapter, 0)
            WHEN 'Game' THEN COALESCE(m.HoursPlayed, 0)
            WHEN 'TvShow' THEN COALESCE((SELECT SUM(CurrentEpisode) FROM TvSeasons WHERE TvShowId = m.Id), 0)
            ELSE 0
        END
        """;

    private const string GroupProgress = """
        SUM(COALESCE(CASE media_type(m.MediaType)
            WHEN 'Book' THEN CASE
                WHEN m.TotalPages > 0 OR m.CurrentPage > 0 THEN
                    CASE WHEN m.Status = 2 AND COALESCE(m.CurrentPage, 0) = 0 THEN m.TotalPages ELSE m.CurrentPage END
                WHEN m.TotalChapters > 0 OR m.CurrentChapter > 0 THEN
                    CASE WHEN m.Status = 2 AND COALESCE(m.CurrentChapter, 0) = 0 THEN m.TotalChapters ELSE m.CurrentChapter END
                WHEN m.Manga_TotalVolumes > 0 OR m.CurrentVolume > 0 THEN
                    CASE WHEN m.Status = 2 AND COALESCE(m.CurrentVolume, 0) = 0 THEN m.Manga_TotalVolumes ELSE m.CurrentVolume END
                END
            WHEN 'Manga' THEN CASE WHEN m.Status = 2 AND COALESCE(m.CurrentChapter, 0) = 0
                                   THEN m.TotalChapters ELSE m.CurrentChapter END
            WHEN 'Game' THEN m.HoursPlayed
            WHEN 'Movie' THEN m.Status = 2
            WHEN 'TvShow' THEN (SELECT CASE WHEN m.Status = 2 AND SUM(CurrentEpisode) = 0
                                            THEN SUM(TotalEpisodes) ELSE SUM(CurrentEpisode) END
                                FROM TvSeasons WHERE TvShowId = m.Id)
        END, 0))
        """;

    private static async Task<CardPage> HydrateCardsAsync(
        SqliteConnection connection, SqliteTransaction transaction, GetMediaListQuery query,
        List<CardKey> keys, int total, CancellationToken ct)
    {
        var franchises = new Dictionary<string, Franchise>(StringComparer.Ordinal);
        var rows = new List<MediaItemRow>(keys.Count);
        var titles = query.IncludeSearchFields || !string.IsNullOrWhiteSpace(query.Search);
        var columns = ListProjection(titles, query.IncludeSearchFields);
        foreach (var chunk in keys.Chunk(500))
        {
            using var command = connection.CreateCommand();
            command.Transaction = transaction;
            var groups = BindIds(command, chunk.Where(key => key.IsGroup).Select(key => key.Id));
            if (groups.Length > 0)
            {
                command.CommandText = $"SELECT * FROM Franchises WHERE Id IN ({groups}) AND IsUserConfirmed = 1";
                using var groupReader = await command.ExecuteReaderAsync(ct);
                while (await groupReader.ReadAsync(ct))
                    franchises.Add(groupReader.GetString(groupReader.GetOrdinal("Id")), ReadFranchise(groupReader));
            }

            var singles = BindIds(command, chunk.Where(key => !key.IsGroup).Select(key => key.Id));
            var selection = new List<string>(2);
            if (groups.Length > 0) selection.Add($"m.FranchiseId IN ({groups})");
            if (singles.Length > 0) selection.Add($"m.Id IN ({singles})");
            // Caller order is restored from keys. Member order determines the group's leading
            // type and the insertion order of status counts in the wire response.
            command.CommandText = $"""
                SELECT {columns} FROM MediaItems m
                WHERE ({string.Join(" OR ", selection)}) AND {VisibleMediaPredicate}
                ORDER BY m.CreatedAt DESC, m.Id ASC
                """;
            command.Parameters.AddWithValue("@needsReview", (int)SyncStatus.NeedsReview);
            using var reader = await command.ExecuteReaderAsync(ct);
            var ordinals = new MediaItemOrdinals(reader, false, titles, query.IncludeSearchFields);
            while (await reader.ReadAsync(ct)) rows.Add(ReadMediaItemRow(reader, in ordinals));
        }

        // List cards need progress and season count only. Never fetch episode JSON or notes.
        var seasons = new Dictionary<string, List<TvSeason>>(StringComparer.OrdinalIgnoreCase);
        var shows = rows.Where(row => row.MediaType == SqliteSchemaInitializer.MediaTypes.TvShow);
        foreach (var chunk in shows.Chunk(500))
        {
            using var command = connection.CreateCommand();
            command.Transaction = transaction;
            var ids = BindIds(command, chunk.Select(show => show.Id.ToUpperInvariant()));
            command.CommandText = $"SELECT TvShowId, CurrentEpisode, TotalEpisodes FROM TvSeasons WHERE TvShowId IN ({ids})";
            using var reader = await command.ExecuteReaderAsync(ct);
            while (await reader.ReadAsync(ct))
            {
                var id = reader.GetString(0);
                if (!seasons.TryGetValue(id, out var list)) seasons[id] = list = [];
                list.Add(new TvSeason { Title = "", CurrentEpisode = reader.GetInt32(1), TotalEpisodes = reader.GetInt32(2) });
            }
        }
        var items = new List<MediaItem>(rows.Count);
        foreach (var row in rows)
        {
            var franchise = row.FranchiseId is null ? null : franchises.GetValueOrDefault(row.FranchiseId);
            items.Add(ToLibraryEntity(row, franchise, seasons.GetValueOrDefault(row.Id)));
        }
        return new(keys, total, items, franchises);
    }

    private static string BindIds(SqliteCommand command, IEnumerable<string> ids)
    {
        var names = new List<string>();
        foreach (var id in ids)
        {
            var name = $"@id{command.Parameters.Count}";
            command.Parameters.AddWithValue(name, id);
            names.Add(name);
        }
        return string.Join(",", names);
    }
}
