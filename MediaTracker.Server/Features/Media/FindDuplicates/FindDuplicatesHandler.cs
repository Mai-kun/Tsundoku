using System.Data;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Persistence.Franchises;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Features.Media.FindDuplicates;

/// <summary>
/// The title being added: <see cref="Title"/> plus every variant the search result carried
/// (romaji, original, provider synonyms) — the cross-language bridge that lets Shikimori's
/// «Бездомный бог» recognize AniList's "Noragami" through the synonym list.
/// </summary>
public sealed record FindDuplicatesQuery(
    string Title,
    string? ExternalSource,
    string? ExternalId,
    string? RomajiTitle,
    string? OriginalTitle,
    IReadOnlyList<string>? Synonyms,
    int? ReleaseYear);

/// <summary>One library row that looks like the title being added.</summary>
public sealed record DuplicateCandidateDto(
    Guid Id,
    string Title,
    string Type,
    bool IsAnime,
    string? ExternalSource,
    string? ExternalId,
    int? ReleaseYear,
    string? CoverUrl,
    string MatchReason);

public interface IFindDuplicatesHandler
{
    Task<IReadOnlyList<DuplicateCandidateDto>> HandleAsync(FindDuplicatesQuery query, CancellationToken ct = default);
}

/// <summary>
/// Answers "is this title already in the library?" before a new row is created: the same title
/// arrives under different names from different providers (Shikimori's "Бездомный бог" is
/// AniList's "Noragami"), so the check compares every name variant and the stripped base title,
/// mirroring the franchise matcher minus the prefix bridge — a sequel must NOT read as a duplicate.
/// </summary>
public sealed class FindDuplicatesHandler(AppDbContext db, IFranchiseService franchiseService) : IFindDuplicatesHandler
{
    public async Task<IReadOnlyList<DuplicateCandidateDto>> HandleAsync(FindDuplicatesQuery query, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(query.Title))
        {
            return [];
        }

        var queryNames = new List<string>(3 + (query.Synonyms?.Count ?? 0));
        AddTrimmed(queryNames, query.Title);
        AddTrimmed(queryNames, query.RomajiTitle);
        AddTrimmed(queryNames, query.OriginalTitle);
        if (query.Synonyms is { Count: > 0 })
        {
            foreach (var s in query.Synonyms) AddTrimmed(queryNames, s);
        }

        var queryNameSet = new HashSet<string>(queryNames.Count, StringComparer.Ordinal);
        var queryRoots = new HashSet<string>(queryNames.Count, StringComparer.Ordinal);
        foreach (var name in queryNames)
        {
            var normalized = FranchiseService.NormalizeKey(name);
            if (normalized.Length > 0) queryNameSet.Add(normalized);
            var root = franchiseService.ExtractBaseTitle(name);
            if (root is { Length: > 4 }) queryRoots.Add(root);
        }

        var conn = db.Connection;
        if (conn.State != ConnectionState.Open) await conn.OpenAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT Id, Title, MediaType, TvShow_IsAnime, Movie_IsAnime,
                   ExternalSource, ExternalId, ReleaseYear, CoverUrl,
                   OriginalTitle, AltTitles, Movie_RomajiTitle, TvShow_RomajiTitle, Manga_RomajiTitle
            FROM MediaItems
            WHERE NOT (SyncStatus = @needsReview AND substr(COALESCE(PendingMatchesJson, ''), 1, 1) = '{')
            """;
        cmd.Parameters.Add(new SqliteParameter("@needsReview", (int)SyncStatus.NeedsReview));

        using var reader = await cmd.ExecuteReaderAsync(ct);
        var idOrd = reader.GetOrdinal("Id");
        var titleOrd = reader.GetOrdinal("Title");
        var typeOrd = reader.GetOrdinal("MediaType");
        var tvAnimeOrd = reader.GetOrdinal("TvShow_IsAnime");
        var movieAnimeOrd = reader.GetOrdinal("Movie_IsAnime");
        var extSourceOrd = reader.GetOrdinal("ExternalSource");
        var extIdOrd = reader.GetOrdinal("ExternalId");
        var yearOrd = reader.GetOrdinal("ReleaseYear");
        var coverOrd = reader.GetOrdinal("CoverUrl");
        var origTitleOrd = reader.GetOrdinal("OriginalTitle");
        var altTitlesOrd = reader.GetOrdinal("AltTitles");
        var movieRomajiOrd = reader.GetOrdinal("Movie_RomajiTitle");
        var tvRomajiOrd = reader.GetOrdinal("TvShow_RomajiTitle");
        var mangaRomajiOrd = reader.GetOrdinal("Manga_RomajiTitle");

        var candidates = new List<DuplicateCandidateDto>();
        var itemNames = new List<string>(8);
        var queryExtId = query.ExternalId?.Trim();
        var queryExtSource = query.ExternalSource?.Trim();
        var hasQueryExternal = !string.IsNullOrEmpty(queryExtId) && !string.IsNullOrEmpty(queryExtSource);

        while (await reader.ReadAsync(ct))
        {
            var extSource = reader.IsDBNull(extSourceOrd) ? null : reader.GetString(extSourceOrd);
            var extId = reader.IsDBNull(extIdOrd) ? null : reader.GetString(extIdOrd);
            var title = reader.GetString(titleOrd);
            var rawType = reader.GetString(typeOrd);
            var releaseYear = reader.IsDBNull(yearOrd) ? (int?)null : reader.GetInt32(yearOrd);
            var romaji = ResolveRomaji(rawType, reader, mangaRomajiOrd, movieRomajiOrd, tvRomajiOrd);
            var originalTitle = reader.IsDBNull(origTitleOrd) ? null : reader.GetString(origTitleOrd);
            var altTitles = reader.IsDBNull(altTitlesOrd) ? null : reader.GetString(altTitlesOrd);

            var reason = MatchReason(
                title,
                originalTitle,
                romaji,
                altTitles,
                extSource,
                extId,
                releaseYear,
                hasQueryExternal,
                queryExtSource,
                queryExtId,
                query.ReleaseYear,
                queryNameSet,
                queryRoots,
                itemNames);
            if (reason is null) continue;

            var apiType = MapApiType(rawType);
            var isAnime = (apiType == "tvshow" && !reader.IsDBNull(tvAnimeOrd) && reader.GetBoolean(tvAnimeOrd))
                || (apiType == "movie" && !reader.IsDBNull(movieAnimeOrd) && reader.GetBoolean(movieAnimeOrd));

            candidates.Add(new DuplicateCandidateDto(
                Guid.Parse(reader.GetString(idOrd)),
                title,
                apiType,
                isAnime,
                extSource,
                extId,
                releaseYear,
                reader.IsDBNull(coverOrd) ? null : reader.GetString(coverOrd),
                reason));
        }

        return candidates;
    }

    private static void AddTrimmed(List<string> list, string? value)
    {
        if (!string.IsNullOrWhiteSpace(value)) list.Add(value.Trim());
    }

    private static string? ResolveRomaji(
        string mediaType,
        global::System.Data.Common.DbDataReader reader,
        int mangaOrd,
        int movieOrd,
        int tvOrd)
    {
        if (mediaType.Equals(SqliteSchemaInitializer.MediaTypes.Manga, StringComparison.OrdinalIgnoreCase))
            return reader.IsDBNull(mangaOrd) ? null : reader.GetString(mangaOrd);
        if (mediaType.Equals(SqliteSchemaInitializer.MediaTypes.Movie, StringComparison.OrdinalIgnoreCase))
            return reader.IsDBNull(movieOrd) ? null : reader.GetString(movieOrd);
        if (mediaType.Equals(SqliteSchemaInitializer.MediaTypes.TvShow, StringComparison.OrdinalIgnoreCase))
            return reader.IsDBNull(tvOrd) ? null : reader.GetString(tvOrd);
        return null;
    }

    private static string MapApiType(string mediaType)
    {
        if (mediaType.Equals(SqliteSchemaInitializer.MediaTypes.Game, StringComparison.OrdinalIgnoreCase)) return "game";
        if (mediaType.Equals(SqliteSchemaInitializer.MediaTypes.Book, StringComparison.OrdinalIgnoreCase)) return "book";
        if (mediaType.Equals(SqliteSchemaInitializer.MediaTypes.Manga, StringComparison.OrdinalIgnoreCase)) return "manga";
        if (mediaType.Equals(SqliteSchemaInitializer.MediaTypes.Movie, StringComparison.OrdinalIgnoreCase)) return "movie";
        if (mediaType.Equals(SqliteSchemaInitializer.MediaTypes.TvShow, StringComparison.OrdinalIgnoreCase)) return "tvshow";
        return mediaType.ToLowerInvariant();
    }

    private string? MatchReason(
        string title,
        string? originalTitle,
        string? romajiTitle,
        string? altTitles,
        string? extSource,
        string? extId,
        int? releaseYear,
        bool hasQueryExternal,
        string? queryExtSource,
        string? queryExtId,
        int? queryReleaseYear,
        HashSet<string> queryNameSet,
        HashSet<string> queryRoots,
        List<string> itemNames)
    {
        if (hasQueryExternal
            && !string.IsNullOrWhiteSpace(extId)
            && !string.IsNullOrWhiteSpace(extSource)
            && string.Equals(extId.Trim(), queryExtId, StringComparison.OrdinalIgnoreCase)
            && string.Equals(extSource.Trim(), queryExtSource, StringComparison.OrdinalIgnoreCase))
        {
            return "same_source_record";
        }

        itemNames.Clear();
        AddTrimmed(itemNames, title);
        AddTrimmed(itemNames, romajiTitle);
        AddTrimmed(itemNames, originalTitle);
        if (!string.IsNullOrWhiteSpace(altTitles))
        {
            itemNames.AddRange(MediaMetadataApplier.DeserializeAltTitles(altTitles));
        }

        foreach (var name in itemNames)
        {
            var normalized = FranchiseService.NormalizeKey(name);
            if (normalized.Length > 0 && queryNameSet.Contains(normalized))
            {
                return "exact_name";
            }
        }

        if (YearsCompatible(releaseYear, queryReleaseYear))
        {
            foreach (var name in itemNames)
            {
                var root = franchiseService.ExtractBaseTitle(name);
                if (root is { Length: > 4 } && queryRoots.Contains(root))
                {
                    return "base_title";
                }
            }
        }

        return null;
    }

    /// <summary>A sequel is usually the next year, so base-root hits need the SAME year when
    /// both sides know one; a missing year keeps the check permissive.</summary>
    private static bool YearsCompatible(int? itemYear, int? queryYear) =>
        itemYear is null || queryYear is null || itemYear.Value == queryYear.Value;
}
