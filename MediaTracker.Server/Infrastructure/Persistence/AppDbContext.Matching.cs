using System.Text;
using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Infrastructure.Persistence;

public sealed partial class AppDbContext
{
    private const string MatchCategory = "match_category(m.MediaType, m.Movie_IsAnime, m.TvShow_IsAnime)";

    // Both matchers treat anime movies and series as one category. Use the same
    // Unicode whitespace and case normalization as the row reader on legacy rows.
    private static string Category(string type, long? movieAnime, long? showAnime) =>
        NormalizeMediaType(type) switch
        {
            SqliteSchemaInitializer.MediaTypes.Movie => movieAnime is null or 0 ? "movie" : "anime",
            SqliteSchemaInitializer.MediaTypes.TvShow => showAnime is null or 0 ? "tvshow" : "anime",
            SqliteSchemaInitializer.MediaTypes.Game => "game",
            SqliteSchemaInitializer.MediaTypes.Book => "book",
            SqliteSchemaInitializer.MediaTypes.Manga => "manga",
            _ => throw new InvalidOperationException($"Unknown media type '{type}'."),
        };

    /// <summary>
    /// Matching requires every visible row in the relevant categories, in the same
    /// tie order as LoadAllMediaItemsAsync. Commit needs complete entities because
    /// merge and healing can write them back. Read-only projections must never be saved.
    /// </summary>
    internal async Task<List<MediaItem>> LoadMatchingMediaAsync(
        CancellationToken ct, string[]? categories = null, Guid[]? selected = null, bool forUpdate = false,
        IReadOnlyCollection<Guid>? suggestionSeeds = null)
    {
        var conn = await OpenConnectionAsync(ct);
        if (categories is not null || suggestionSeeds is not null)
            conn.CreateFunction<string, long?, long?, string>("match_category", Category, isDeterministic: true);
        using var cmd = conn.CreateCommand();
        var columns = forUpdate ? "m.*" : ListMediaItemColumns +
            ", m.AltTitles, m.LinkedSourcesJson, m.ExternalRatingsJson" +
            (suggestionSeeds is null
                ? ", NULL AS Book_SeriesTitle, NULL AS RelatedMediaJson"
                : ", m.Book_SeriesTitle, m.RelatedMediaJson");
        var sql = new StringBuilder($"""
            SELECT {columns}, COALESCE(f.CustomTitle, f.Name) AS FranchiseName,
                   f.Description AS FranchiseDescription, COALESCE(f.CustomCoverUrl, f.CoverUrl) AS FranchiseCoverUrl
            """);
        AppendMediaFilters(sql, cmd, null, null, null, null, null, null, null);
        if (suggestionSeeds is not null)
        {
            // Read the seed categories in the same statement as their possible
            // partners. An imported film can seed an anime series and vice versa.
            sql.Append($"""
                 AND {MatchCategory} IN (
                     SELECT {MatchCategory} FROM MediaItems m
                     WHERE m.Id COLLATE NOCASE IN (SELECT value FROM json_each(@seeds)))
                """);
            cmd.Parameters.AddWithValue("@seeds",
                JsonSerializer.Serialize(suggestionSeeds.ToArray(), AppJsonSerializerContext.Default.GuidArray));
        }
        else if (categories is not null)
        {
            sql.Append($" AND ({MatchCategory} IN (SELECT value FROM json_each(@types))");
            cmd.Parameters.AddWithValue("@types", JsonSerializer.Serialize(categories, AppJsonSerializerContext.Default.StringArray));
            if (selected is { Length: > 0 })
            {
                sql.Append(" OR m.Id COLLATE NOCASE IN (SELECT value FROM json_each(@selected))");
                cmd.Parameters.AddWithValue("@selected", JsonSerializer.Serialize(selected, AppJsonSerializerContext.Default.GuidArray));
            }
            sql.Append(')');
        }
        sql.Append(" ORDER BY m.CreatedAt DESC, m.Id ASC;");
        cmd.CommandText = sql.ToString();
        return await ReadMediaListAsync(cmd, forUpdate, includeSearchTitles: true, includeSearchFields: false, ct,
            includeMatching: true, includeSeasons: suggestionSeeds is null);
    }
}
