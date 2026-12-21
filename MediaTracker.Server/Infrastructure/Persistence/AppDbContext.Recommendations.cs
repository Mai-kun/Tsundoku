using Dapper;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Infrastructure.Persistence;

public sealed partial class AppDbContext
{
    // The provider ran outside the transaction. Preserve unrelated edits and reject
    // responses for a replaced link, a reclassified title or a superseded request.
    internal async Task<bool> TryCacheRecommendationsAsync(
        MediaItem original, string json, DateTime requestedAt, CancellationToken ct)
    {
        var row = MediaItemRow.FromEntity(original);
        var connection = await OpenConnectionAsync(ct);
        ct.ThrowIfCancellationRequested();
        return await connection.ExecuteAsync(
            """
            UPDATE MediaItems
            SET RecommendationsJson = @json, RecommendationsUpdatedAt = @requestedAt
            WHERE Id = @Id AND TRIM(MediaType) = @MediaType COLLATE NOCASE
              AND CASE @MediaType WHEN 'Movie' THEN COALESCE(Movie_IsAnime, 0)
                  WHEN 'TvShow' THEN COALESCE(TvShow_IsAnime, 0) ELSE 0 END = @isAnime
              AND ExternalSource IS @ExternalSource AND ExternalId IS @ExternalId
              AND LinkedSourcesJson IS @LinkedSourcesJson AND Title = @Title
              AND OriginalTitle IS @OriginalTitle AND ReleaseYear IS @ReleaseYear
              AND RecommendationsJson IS @RecommendationsJson
              AND julianday(RecommendationsUpdatedAt) IS julianday(@RecommendationsUpdatedAt)
            """,
            new
            {
                row.Id,
                row.MediaType,
                isAnime = row.Movie_IsAnime ?? row.TvShow_IsAnime ?? false,
                row.ExternalSource,
                row.ExternalId,
                row.LinkedSourcesJson,
                row.Title,
                row.OriginalTitle,
                row.ReleaseYear,
                row.RecommendationsJson,
                row.RecommendationsUpdatedAt,
                json,
                requestedAt,
            }) == 1;
    }
}
