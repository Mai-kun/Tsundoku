using MediaTracker.Server.Domain.Rules;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;

public sealed record ExternalRatingDto
{
    public required string Source { get; init; }
    public required double Rating { get; init; }
    public int? Votes { get; init; }
}

public sealed record ExternalEpisodeDto
{
    public int Number { get; init; }
    public required string Title { get; init; }
    public string? AirDate { get; init; }
}

/// <summary>
/// One real season of a series. Sources that report a season tree (Kinopoisk) map to this instead of
/// flattening every episode into one list, which is what collapsed "Breaking Bad" into a single season.
/// </summary>
public sealed record ExternalSeasonDto
{
    public required int Number { get; init; }

    public string? Title { get; init; }

    public required int TotalEpisodes { get; init; }

    public IReadOnlyList<ExternalEpisodeDto>? Episodes { get; init; }
}

/// <summary>
/// One recommended title, normalised across providers. AniList answers in GraphQL, TMDb in REST, and
/// neither shape matches the other, so the tab renders this instead of a provider-specific row.
/// </summary>
public sealed record ExternalRecommendationDto(
    string Id,
    string Title,
    string? CoverUrl,
    double? Rating,
    string Source = "");

public sealed record CastMemberDto(string Name, string? Character, string? PhotoUrl)
{
    /// <summary>MAIN / SUPPORTING, as the source spelled it; null for a plain actor role.</summary>
    public string? CharacterRole { get; init; }

    public string? CharacterImageUrl { get; init; }

    /// <summary>Japanese voice actor of the character; null for manga entries and legacy flat cast.</summary>
    public string? VoiceActorName { get; init; }

    public string? VoiceActorImageUrl { get; init; }
}

/// <summary>One key crew member; old rows still render through the creator card via Role.</summary>
public sealed record ExternalStaffMemberDto(string Name, string? Role, string? ImageUrl);

/// <summary>
/// Filters out known external provider placeholder avatar/cover URLs (such as AniList's
/// <c>/default.jpg</c> or Shikimori's <c>missing_original.jpg</c>) so the proxy never wastes
/// requests on static "NO IMAGE" images.
/// </summary>
public static class ExternalImageUrlFilter
{
    public static string? SanitizePersonImageUrl(string? url) => Sanitize(url, rejectDefaultFileName: true);

    public static string? SanitizeCoverUrl(string? url) => Sanitize(url, rejectDefaultFileName: false);

    private static string? Sanitize(string? url, bool rejectDefaultFileName)
    {
        if (string.IsNullOrWhiteSpace(url))
        {
            return null;
        }

        var trimmed = url.Trim();
        var pathEnd = trimmed.IndexOfAny(['?', '#']);
        var pathOnly = pathEnd >= 0 ? trimmed[..pathEnd] : trimmed;

        if (rejectDefaultFileName
            && (pathOnly.EndsWith("/default.jpg", StringComparison.OrdinalIgnoreCase)
                || pathOnly.EndsWith("/default.png", StringComparison.OrdinalIgnoreCase)
                || pathOnly.EndsWith("/default.webp", StringComparison.OrdinalIgnoreCase)))
        {
            return null;
        }

        if (pathOnly.Contains("missing_original", StringComparison.OrdinalIgnoreCase)
            || pathOnly.Contains("/missing.", StringComparison.OrdinalIgnoreCase)
            || pathOnly.Contains("no_image", StringComparison.OrdinalIgnoreCase)
            || pathOnly.Contains("no-image", StringComparison.OrdinalIgnoreCase)
            || pathOnly.Contains("placeholder", StringComparison.OrdinalIgnoreCase))
        {
            return null;
        }

        return trimmed;
    }
}

/// <summary>
/// What one enrichment source actually added to the merged payload. Built by diffing the merge
/// input and output per source, so the linked-sources panel can register the contributor with an
/// honest list of the fields it supplied instead of a static label.
/// </summary>
public sealed record SourceContributionDto(
    string Source,
    string? ExternalId,
    string? Title,
    IReadOnlyList<string> Fields,
    string? Url = null);

/// <summary>
/// A related title plus the relationship that produced it. The media payload reuses
/// <see cref="ExternalMediaDto"/> rather than repeating it: every field the Related tab renders
/// already lives there, so adding a second copy of them here would only create a second thing to keep
/// in sync.
/// </summary>
public sealed record ExternalRelationDto(string RelationType, ExternalMediaDto Media);

public sealed record ExternalMediaDto
{
    public string? SeriesTitle { get; init; }

    public required string ExternalId { get; init; }

    public required string Title { get; init; }

    public string? OriginalTitle { get; init; }

    public string? RomajiTitle { get; init; }

    public string? Isbn { get; init; }

    public string? SteamAppId { get; init; }
    public string? AnilistId { get; init; }
    public string? MalId { get; init; }
    public string? KitsuId { get; init; }
    public string? AnidbId { get; init; }

    public string? CoverUrl { get; init; }

    /// <summary>Alternative cover URLs discovered during enrichment / search.</summary>
    public IReadOnlyList<string>? Covers { get; init; }

    public string? Description { get; init; }

    public string? TrailerVideoId { get; init; }

    public int? ReleaseYear { get; init; }

    public string? ReleaseDate { get; init; }

    public string? EndDate { get; init; }

    public string? ReleaseStatus { get; init; }

    public string? OriginalLanguage { get; init; }

    public string? CountryOfOrigin { get; init; }

    public IReadOnlyList<CastMemberDto>? Cast { get; init; }

    /// <summary>Key crew the provider lists (director, script, art...); kept rather than the one mangaka.</summary>
    public IReadOnlyList<ExternalStaffMemberDto>? Staff { get; init; }

    /// <summary>Photo of the director, or logo of the studio the card shows. Null when unknown.</summary>
    public string? CreatorImageUrl { get; init; }

    /// <summary>Provider's own format label (MANGA, NOVEL, TV, MOVIE...). Null when it reports none.</summary>
    public string? Format { get; init; }

    public int? MatchScore { get; init; }

    public int? RuntimeMinutes { get; init; }

    public required string Type { get; init; }

    public string? Author { get; init; }

    /// <summary>Book publisher / edition house (LiveLib's "Издательство"); null for other media.</summary>
    public string? Publisher { get; init; }

    /// <summary>Movie/TV director name. Separate from Author so movies and books never cross-wire.</summary>
    public string? Director { get; init; }

    public string? Studio { get; init; }

    public int? TotalCount { get; init; }

    public int? Chapters { get; init; }

    public int? Volumes { get; init; }

    /// <summary>One of the <see cref="MangaFormats"/> constants. Null when no source could tell.</summary>
    public string? MangaFormat { get; init; }

    public string? Platform { get; init; }

    public string? ExternalSource { get; init; }

    public string? ExternalUrl { get; init; }

    public double? Rating { get; init; }

    public int? RatingVotes { get; init; }

    public IReadOnlyList<ExternalRatingDto>? Ratings { get; init; }

    public IReadOnlyList<ExternalEpisodeDto>? Episodes { get; init; }

    /// <summary>Real per-season breakdown. Null for sources that only report a flat episode count.</summary>
    public IReadOnlyList<ExternalSeasonDto>? Seasons { get; init; }

    public IReadOnlyList<string>? Genres { get; init; }

    public IReadOnlyList<string>? Tags { get; init; }

    public IReadOnlyList<string>? Synonyms { get; init; }

    /// <summary>
    /// Per-source provenance of this payload, filled by the enrichment fan-out. Null whenever no
    /// secondary source answered, so most payloads carry no extra weight.
    /// </summary>
    public IReadOnlyList<SourceContributionDto>? SourceContributions { get; init; }
}
