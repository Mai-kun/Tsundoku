using System.Net;
using System.Text.RegularExpressions;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Providers.AniList;

public sealed partial class AniListMetadataProvider(
    IHttpClientFactory httpClientFactory,
    [ServiceKey] string? serviceKey = null,
    RateLimitTracker? rateLimitTracker = null,
    ILogger<AniListMetadataProvider>? logger = null) : MetadataProviderBase(Source)
{
    public static MetadataSourceDescriptor Source { get; } = new(
        Id: "anilist",
        Name: "AniList",
        Description: "Anime and Manga metadata & ratings provider",
        MediaTypes: ["anime", "manga", "book"],
        BaseAddress: "https://graphql.anilist.co/",
        IsDefault: true,
        Priority: 1);

    private readonly string mediaType = serviceKey?.StartsWith("book", StringComparison.OrdinalIgnoreCase) is true
        ? "book"
        : (serviceKey?.Contains("manga", StringComparison.OrdinalIgnoreCase) is true ? "manga" : "anime");

    public override bool SearchReturnsFullDetails => true;

    public override async Task<IReadOnlyList<ExternalMediaDto>> SearchAsync(string query, CancellationToken ct)
    {
        var client = httpClientFactory.CreateClient(Id);
        var isBook = mediaType == "book";
        var graphQlType = isBook || mediaType == "manga" ? "MANGA" : "ANIME";
        var payload = new AniListGraphQlPayload(
            AniListGraphQlQueries.GraphQLSearchQuery,
            new AniListVariables(graphQlType, isBook ? "NOVEL" : null, Search: query));

        using var response = await client.PostAsJsonAsync(
            "", payload, AppJsonSerializerContext.Default.AniListGraphQlPayload, ct);
        if (IsRateLimited(response))
        {
            throw new HttpRequestException("AniList rate limited", null, HttpStatusCode.TooManyRequests);
        }
        response.EnsureSuccessStatusCode();

        var result = await response.Content.ReadFromJsonAsync(AppJsonSerializerContext.Default.AniListSearchResponse, ct);
        if (result?.Data?.Page?.Media is not { Count: > 0 } mediaList)
        {
            return [];
        }

        var dtoList = new List<ExternalMediaDto>();
        foreach (var item in mediaList)
        {
            if (isBook && !string.Equals(item.Format, "NOVEL", StringComparison.OrdinalIgnoreCase))
            {
                continue;
            }
            var dto = MapItem(item);
            dtoList.Add(dto);
        }

        // For anime, enrich top results with Kitsu rating for multi-source anime ratings
        if (mediaType == "anime" && dtoList.Count > 0)
        {
            await EnrichAnimeRatingsAsync(dtoList, ct);
        }

        return dtoList;
    }

    /// <summary>
    /// A "works by studio/author" query. Anime goes through the Studio node the API itself resolves,
    /// manga through the Staff node; when either answers nothing the regular search runs and only
    /// rows whose Studio/Author name the creator are kept, so the section is never simply empty.
    /// </summary>
    public override async Task<IReadOnlyList<ExternalMediaDto>> SearchByCreatorAsync(string creator, CancellationToken ct)
    {
        var clean = creator.Trim();
        if (clean.Length == 0) return [];

        try
        {
            var payload = new AniListGraphQlPayload(
                mediaType == "anime" ? AniListGraphQlQueries.GraphQLStudioSearchQuery : AniListGraphQlQueries.GraphQLStaffSearchQuery,
                new AniListVariables(mediaType == "anime" ? "ANIME" : "MANGA", Search: clean));

            using var response = await httpClientFactory.CreateClient(Id).PostAsJsonAsync(
                "", payload, AppJsonSerializerContext.Default.AniListGraphQlPayload, ct);
            if (IsRateLimited(response))
            {
                // The filtered-search fallback below then returns nothing instead of throwing.
                return [];
            }
            response.EnsureSuccessStatusCode();

            var data = (await response.Content.ReadFromJsonAsync(AppJsonSerializerContext.Default.AniListCreatorSearchResponse, ct))?.Data;
            var isAnime = mediaType == "anime";
            var nodes = isAnime ? data?.Studio?.Media?.Nodes : data?.Staff?.StaffMedia?.Nodes;

            var works = nodes?
                .Where(node => node is not null
                    // staffMedia carries everything a voice actor touched; keep only the kind asked.
                    && (node.Type is null
                        || node.Type.Equals(isAnime ? "ANIME" : "MANGA", StringComparison.OrdinalIgnoreCase))
                    && !string.IsNullOrWhiteSpace(
                        node.Title?.English ?? node.Title?.Romaji ?? node.Title?.Native))
                .Select(node => MapItem(node!, mediaType))
                .ToList();

            if (works is { Count: > 0 })
            {
                if (isAnime)
                {
                    await EnrichAnimeRatingsAsync(works, ct);
                }
                return works;
            }
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            // Fall through to the filtered search below.
        }

        var results = await SearchAsync(clean, ct);
        var matched = results
            .Where(dto => (mediaType == "anime" ? dto.Studio : dto.Author)?
                .Contains(clean, StringComparison.OrdinalIgnoreCase) is true)
            .ToList();
        return matched.Count > 0 ? matched : results;
    }

    internal static bool TryParseAniListId(string? externalId, out int id)
    {
        id = 0;
        if (string.IsNullOrWhiteSpace(externalId))
        {
            return false;
        }

        var trimmed = externalId.Trim();
        if (int.TryParse(trimmed, out id) && id > 0)
        {
            return true;
        }

        var match = AniListIdRegex().Match(trimmed);
        return match.Success && int.TryParse(match.Groups[1].Value, out id) && id > 0;
    }

    [GeneratedRegex(@"(?:anilist\.co/(?:anime|manga)/|^(?:anilist:|anime/|manga/))(\d+)", RegexOptions.IgnoreCase)]
    private static partial Regex AniListIdRegex();

    public override async Task<ExternalMediaDto?> GetDetailsAsync(string externalId, string title, CancellationToken ct)
    {
        if (TryParseAniListId(externalId, out var id))
        {
            var client = httpClientFactory.CreateClient(Id);
            var payload = new AniListGraphQlPayload(
                AniListGraphQlQueries.GraphQLDetailQuery,
                new AniListVariables(mediaType == "anime" ? "ANIME" : "MANGA", Id: id));

            using var response = await client.PostAsJsonAsync(
                "", payload, AppJsonSerializerContext.Default.AniListGraphQlPayload, ct);
            if (IsRateLimited(response))
            {
                throw new HttpRequestException("AniList rate limited", null, HttpStatusCode.TooManyRequests);
            }
            if (response.IsSuccessStatusCode)
            {
                var result = await response.Content.ReadFromJsonAsync(AppJsonSerializerContext.Default.AniListDetailResponse, ct);
                if (result?.Data?.Media is { } item)
                {
                    var dto = MapItem(item);
                    var dtoList = new List<ExternalMediaDto> { dto };
                    if (mediaType == "anime")
                    {
                        await EnrichAnimeRatingsAsync(dtoList, ct);
                    }
                    return dtoList[0];
                }
            }
            return null;
        }

        if (!string.IsNullOrWhiteSpace(title))
        {
            var searchResults = await SearchAsync(title, ct);
            return searchResults.Count > 0 ? searchResults[0] : null;
        }

        return null;
    }

    /// <summary>
    /// Related titles for this provider's own id, falling back to a MAL id and then to a title search.
    /// AniList resolves ids far more reliably than search, so the id wins and search is the last resort
    /// rather than the first — the same order the client used before this moved server-side.
    /// </summary>
    public async Task<IReadOnlyList<ExternalRelationDto>> GetRelationsAsync(
        string? externalId,
        bool externalIdIsMal,
        string? title,
        CancellationToken ct)
    {
        var edges = (await QueryAsync<AniListRelationsResponse, AniListRelationsData>(
                AniListGraphQlQueries.GraphQLRelationsQuery,
                LookupVariables(externalId, externalIdIsMal, title),
                ct)
            ?? (externalIdIsMal ? null : await QueryAsync<AniListRelationsResponse, AniListRelationsData>(
                AniListGraphQlQueries.GraphQLRelationsQuery,
                LookupVariables(externalId, true, title),
                ct))
            ?? await QueryAsync<AniListRelationsResponse, AniListRelationsData>(
                AniListGraphQlQueries.GraphQLRelationsQuery,
                SearchOnly(title),
                ct))?.Media?.Relations?.Edges ?? [];

        var relations = new List<ExternalRelationDto>();
        foreach (var edge in edges)
        {
            if (edge?.Node is not { } node || !HasTitle(node))
            {
                continue;
            }

            relations.Add(new ExternalRelationDto(
                edge.RelationType ?? "OTHER",
                MapItem(node, NormalizeType(node.Type))));
        }

        return relations;
    }

    /// <summary>
    /// What AniList itself recommends for this title, best-rated first. Same lookup cascade as
    /// <see cref="GetRelationsAsync"/>.
    /// </summary>
    public async Task<IReadOnlyList<ExternalRecommendationDto>> GetRecommendationsAsync(
        string? externalId,
        bool externalIdIsMal,
        string? title,
        CancellationToken ct)
    {
        var nodes = (await QueryAsync<AniListRecommendationsResponse, AniListRecommendationsData>(
                AniListGraphQlQueries.GraphQLRecommendationsQuery,
                LookupVariables(externalId, externalIdIsMal, title),
                ct)
            ?? (externalIdIsMal ? null : await QueryAsync<AniListRecommendationsResponse, AniListRecommendationsData>(
                AniListGraphQlQueries.GraphQLRecommendationsQuery,
                LookupVariables(externalId, true, title),
                ct))
            ?? await QueryAsync<AniListRecommendationsResponse, AniListRecommendationsData>(
                AniListGraphQlQueries.GraphQLRecommendationsQuery,
                SearchOnly(title),
                ct))?.Media?.Recommendations?.Nodes ?? [];

        return
        [
            .. nodes
                .Select(node => node?.MediaRecommendation)
                .Where(media => media is not null && !string.IsNullOrWhiteSpace(media.Title?.English ?? media.Title?.Romaji ?? media.Title?.Native))
                .Select(media => new ExternalRecommendationDto(
                    media!.Id.ToString(),
                    media.Title?.English ?? media.Title?.Romaji ?? media.Title?.Native!,
                    media.CoverImage?.ExtraLarge,
                    // AniList scores 0..100; the whole app stores 0..10.
                    media.AverageScore is > 0 ? Math.Round(media.AverageScore.Value / 10.0, 1) : null,
                    Source.Name))
        ];
    }

    private string GraphQlType => mediaType == "anime" ? "ANIME" : "MANGA";

    /// <summary>
    /// True when AniList answered 429: logs the hit, feeds the rate-limit panel
    /// (<see cref="RateLimitTracker.RecordRateLimitExceeded"/>) and lets the caller degrade to an
    /// empty result instead of escaping as <c>SourceUnavailableException</c>. The per-minute
    /// bucket resets quickly, so nothing long-lived is lost.
    /// </summary>
    private bool IsRateLimited(HttpResponseMessage response)
    {
        if ((int)response.StatusCode != 429)
        {
            return false;
        }

        int resetSeconds = 60;
        if (response.Headers.TryGetValues("Retry-After", out var values)
            && int.TryParse(values.FirstOrDefault(), out var parsed)
            && parsed > 0)
        {
            resetSeconds = Math.Min(parsed, 600);
        }

        logger?.LogWarning(
            "AniList answered 429 Too Many Requests; backing off for ~{ResetSeconds}s", resetSeconds);
        rateLimitTracker?.RecordRateLimitExceeded("anilist", "AniList", resetSeconds);
        return true;
    }

    private static bool HasTitle(AniListMedia node) =>
        !string.IsNullOrWhiteSpace(node.Title?.English ?? node.Title?.Romaji ?? node.Title?.Native);

    /// <summary>
    /// The id lookup wins when the row carries one; <c>search</c> is always sent alongside it so a miss
    /// can be retried by title instead of reporting the title as having nothing.
    /// </summary>
    private AniListVariables LookupVariables(string? externalId, bool externalIdIsMal, string? title) =>
        int.TryParse(externalId, out var numeric)
            ? externalIdIsMal
                ? new AniListVariables(GraphQlType, Search: title, IdMal: numeric)
                : new AniListVariables(GraphQlType, Search: title, Id: numeric)
            : new AniListVariables(GraphQlType, Search: title);

    private AniListVariables SearchOnly(string? title) => new(GraphQlType, Search: title);

    /// <summary>
    /// One GraphQL round trip, or null when the provider could not be reached. AniList answers 200 with
    /// an <c>errors</c> array for a rejected query, so failures are reported as "no data" rather than as
    /// exceptions for each caller to catch — the same trade-off the rating enrichment above already makes.
    /// </summary>
    private async Task<TData?> QueryAsync<TResponse, TData>(
        string query,
        AniListVariables variables,
        CancellationToken ct)
        where TResponse : class, IAniListEnvelope<TData>
        where TData : class
    {
        try
        {
            using var response = await httpClientFactory.CreateClient(Id).PostAsJsonAsync(
                "",
                new AniListGraphQlPayload(query, variables),
                AppJsonSerializerContext.Default.AniListGraphQlPayload,
                ct);

            return response.IsSuccessStatusCode
                ? (await response.Content.ReadFromJsonAsync(AppJsonSerializerContext.GetTypeInfo<TResponse>(), ct))?.Data
                : null;
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            return null;
        }
    }

    private static string ResolveItemType(AniListMedia item, string fallbackType)
    {
        if (fallbackType == "book")
        {
            return "book";
        }

        if (string.Equals(item.Type, "MANGA", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(item.Format, "MANGA", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(item.Format, "NOVEL", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(item.Format, "ONE_SHOT", StringComparison.OrdinalIgnoreCase))
        {
            return "manga";
        }

        if (string.Equals(item.Type, "ANIME", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(item.Format, "TV", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(item.Format, "TV_SHORT", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(item.Format, "MOVIE", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(item.Format, "SPECIAL", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(item.Format, "OVA", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(item.Format, "ONA", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(item.Format, "MUSIC", StringComparison.OrdinalIgnoreCase))
        {
            return "anime";
        }

        return fallbackType;
    }

    private static string NormalizeType(string? aniListType) =>
        aniListType?.Equals("MANGA", StringComparison.OrdinalIgnoreCase) is true ? "manga" : "anime";

    private ExternalMediaDto MapItem(AniListMedia item) => MapItem(item, mediaType);

    private ExternalMediaDto MapItem(AniListMedia item, string type)
    {
        var itemType = ResolveItemType(item, type);
        var primaryRating = item.AverageScore is { } score && score > 0
            ? Math.Round(score / 10.0, 1)
            : (double?)null;

        var ratings = new List<ExternalRatingDto>();
        if (primaryRating is not null)
        {
            ratings.Add(new ExternalRatingDto
            {
                Source = "AniList",
                Rating = primaryRating.Value
            });
        }

        var episodes = item.StreamingEpisodes?
            .Select((ep, idx) => new ExternalEpisodeDto
            {
                Number = idx + 1,
                Title = ep.Title ?? $"Episode {idx + 1}"
            })
            .ToList();

        // If no streaming episodes returned, but episodes count > 0, generate placeholders
        if ((episodes == null || episodes.Count == 0) && item.Episodes is > 0)
        {
            episodes = [.. Enumerable.Range(1, item.Episodes.Value)
                .Select(n => new ExternalEpisodeDto { Number = n, Title = $"Episode {n}" })];
        }

        // A source that only knows the year must not be rendered as "1 Jan": the GraphQL client fills the
        // missing month/day with 1, so we build the shortest date the source actually vouches for.
        string? releaseDate = FormatPartialDate(item.StartDate?.Year, item.StartDate?.Month, item.StartDate?.Day);
        string? endDate = FormatPartialDate(item.EndDate?.Year, item.EndDate?.Month, item.EndDate?.Day);

        return new ExternalMediaDto
        {
            ExternalId = item.Id.ToString(),
            ExternalSource = "AniList",
            ExternalUrl = $"https://anilist.co/{(itemType == "anime" ? "anime" : "manga")}/{item.Id}",
            Title = item.Title?.English ?? item.Title?.Romaji ?? item.Title?.Native ?? string.Empty,
            OriginalTitle = item.Title?.Native ?? item.Title?.Romaji,
            RomajiTitle = item.Title?.Romaji ?? item.Title?.English,
            CoverUrl = item.CoverImage?.ExtraLarge,
            Description = item.Description is null ? null : HtmlTags().Replace(item.Description, string.Empty),
            TrailerVideoId = item.Trailer is { Site: { } trailerSite } trailer
                && string.Equals(trailerSite, "youtube", StringComparison.OrdinalIgnoreCase)
                    ? trailer.Id
                    : null,
            ReleaseYear = item.StartDate?.Year,
            ReleaseDate = releaseDate,
            EndDate = endDate,
            ReleaseStatus = item.Status,
            CountryOfOrigin = item.CountryOfOrigin,
            RuntimeMinutes = item.Duration,
            Type = itemType,
            Format = item.Format,
            Author = itemType == "manga" || itemType == "book"
                ? (item.Staff?.Edges?.FirstOrDefault(e => e.Role?.Contains("Story", StringComparison.OrdinalIgnoreCase) is true || e.Role?.Contains("Art", StringComparison.OrdinalIgnoreCase) is true)?.Node?.Name?.Full
                   ?? item.Staff?.Edges?.FirstOrDefault()?.Node?.Name?.Full)
                : null,
            Studio = item.Studios?.Nodes?.FirstOrDefault()?.Name,
            TotalCount = itemType == "anime" ? item.Episodes : (item.Chapters ?? item.Volumes),
            Chapters = item.Chapters,
            Volumes = item.Volumes,
            MangaFormat = itemType == "book"
                ? "light_novel"
                : (itemType == "manga" ? MangaFormats.FromCountryOfOrigin(item.CountryOfOrigin) : null),
            Staff = MapStaff(item.Staff),
            Rating = primaryRating,
            Ratings = ratings,
            Cast = MapCast(item.Characters, itemType),
            Genres = item.Genres is { Count: > 0 } genres ? [.. genres.Where(g => !string.IsNullOrWhiteSpace(g))] : null,
            Synonyms = item.Synonyms is { Count: > 0 } syns ? [.. syns.Where(s => !string.IsNullOrWhiteSpace(s))] : null,
            Episodes = episodes
        };
    }

    /// <summary>
    /// Key crew, up to eight people. One person can sit on the same media twice ("Story" and "Art"),
    /// so their roles are joined into "Story & Art"-shaped rows rather than dropped.
    /// </summary>
    private static IReadOnlyList<ExternalStaffMemberDto>? MapStaff(AniListStaff? staff)
    {
        var grouped = new List<(string Name, string? Image, List<string> Roles)>();
        var names = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
        foreach (var edge in staff?.Edges ?? [])
        {
            var name = edge?.Node?.Name?.Full;
            if (string.IsNullOrWhiteSpace(name))
            {
                continue;
            }

            if (!names.TryGetValue(name, out var roles))
            {
                if (grouped.Count >= 8)
                {
                    break;
                }

                roles = [];
                names[name] = roles;
                grouped.Add((name, ExternalImageUrlFilter.SanitizePersonImageUrl(edge!.Node!.Image?.Best), roles));
            }

            if (!string.IsNullOrWhiteSpace(edge!.Role))
            {
                roles.Add(edge.Role);
            }
        }

        if (grouped.Count == 0)
        {
            return null;
        }

        return [.. grouped.Select(member => new ExternalStaffMemberDto(
            member.Name,
            string.Join(", ", member.Roles),
            member.Image))];
    }

    /// <summary>
    /// Anime: voice actor with the character they dub. Manga: the characters themselves. The
    /// backwards-compatible Name/Role/PhotoUrl trio mirrors the stronger fields so old readers of the
    /// stored JSON keep rendering.
    /// </summary>
    private static IReadOnlyList<CastMemberDto>? MapCast(AniListCharacters? characters, string type)
    {
        var edges = characters?.Edges?
            .Where(edge => !string.IsNullOrWhiteSpace(edge?.Node?.Name?.Full))
            .Take(12)
            .ToList() ?? [];

        if (edges.Count == 0)
        {
            return null;
        }

        return
        [
            .. edges.Select(edge =>
                {
                    var character = edge!.Node!;
                    // The Where filter above keeps only edges with a full character name.
                    var charName = character.Name!.Full!;
                    var charImg = ExternalImageUrlFilter.SanitizePersonImageUrl(character.Image?.Best);
                    if (type != "anime")
                    {
                        return new CastMemberDto(charName, charName, charImg)
                        {
                            CharacterImageUrl = charImg,
                            CharacterRole = edge.Role,
                        };
                    }

                    var va = edge.VoiceActors?.FirstOrDefault(actor => !string.IsNullOrWhiteSpace(actor.Name?.Full));
                    var vaName = va?.Name?.Full;
                    var vaImg = ExternalImageUrlFilter.SanitizePersonImageUrl(va?.Image?.Best);
                    return new CastMemberDto(vaName ?? charName, charName, vaImg ?? charImg)
                    {
                        CharacterImageUrl = charImg,
                        CharacterRole = edge.Role,
                        VoiceActorName = vaName,
                        VoiceActorImageUrl = vaImg,
                    };
                })
        ];
    }

    private async Task EnrichAnimeRatingsAsync(List<ExternalMediaDto> items, CancellationToken ct)
    {
        // Only enrich top 3 to keep search responsive
        var targets = items.Take(3).ToList();
        var client = httpClientFactory.CreateClient("kitsu");

        var tasks = targets.Select(async dto =>
        {
            try
            {
                using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                cts.CancelAfter(TimeSpan.FromSeconds(2));
                var queryTitle = !string.IsNullOrWhiteSpace(dto.OriginalTitle) ? dto.OriginalTitle : dto.Title;
                var res = await client.GetFromJsonAsync(
                    $"edge/anime?filter[text]={Uri.EscapeDataString(queryTitle)}&page[limit]=1",
                    AppJsonSerializerContext.Default.KitsuSearchResponse, cts.Token);

                if (res?.Data?.FirstOrDefault()?.Attributes is { } attr &&
                    !string.IsNullOrWhiteSpace(attr.AverageRating) &&
                    double.TryParse(attr.AverageRating, System.Globalization.CultureInfo.InvariantCulture, out var kitsuScore) &&
                    kitsuScore > 0)
                {
                    var kitsuRating = Math.Round(kitsuScore / 10.0, 1);
                    var list = dto.Ratings is not null ? new List<ExternalRatingDto>(dto.Ratings) : [];
                    if (!list.Any(r => r.Source == "Kitsu"))
                    {
                        list.Add(new ExternalRatingDto
                        {
                            Source = "Kitsu",
                            Rating = kitsuRating,
                            Votes = attr.UserCount
                        });
                    }

                    // Mutate with enriched ratings
                    var index = items.IndexOf(dto);
                    if (index >= 0)
                    {
                        items[index] = dto with { Ratings = list };
                    }
                }
            }
            catch
            {
                // Non-fatal if Kitsu fails/times out
            }
        });

        await Task.WhenAll(tasks);
    }

    [GeneratedRegex("<[^>]+>")]
    private static partial Regex HtmlTags();

    /// <summary>Shortest date the source actually vouches for: year, year+month, or a full date.</summary>
    private static string? FormatPartialDate(int? year, int? month, int? day)
    {
        if (year is not { } y) return null;
        if (month is not { } m) return $"{y:D4}";
        if (day is not { } d) return $"{y:D4}-{m:D2}";
        return $"{y:D4}-{m:D2}-{d:D2}";
    }
}
