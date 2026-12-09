using System.Globalization;
using System.Text.Json.Serialization.Metadata;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using Microsoft.Extensions.Options;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Providers.Tmdb;

public sealed class TmdbRelationService(IHttpClientFactory httpClientFactory, IOptions<ExternalApiOptions> options)
{
    public async Task<IReadOnlyList<ExternalRelationDto>?> GetRelatedAsync(
        string? externalId,
        string? title,
        string mediaType,
        bool recommendationsOnly,
        bool seriesOnly,
        int? releaseYear,
        CancellationToken ct)
    {
        var apiKey = options.Value.TmdbApiKey;
        if (string.IsNullOrWhiteSpace(apiKey) || seriesOnly && mediaType != "movie")
        {
            return null;
        }

        var client = httpClientFactory.CreateClient(TmdbMetadataProvider.Source.Id);
        var keyQuery = $"api_key={Uri.EscapeDataString(apiKey)}";
        var id = await ResolveIdAsync(client, externalId, title, mediaType, keyQuery, releaseYear, ct);
        if (id is null)
        {
            return null;
        }

        var results = new List<ExternalRelationDto>();
        if (!recommendationsOnly && mediaType == "movie")
        {
            var movie = await GetAsync(client, $"movie/{id}?{keyQuery}", AppJsonSerializerContext.Default.TmdbItem, ct);
            if (movie is null || movie.Id != id.Value) return null;
            if (movie.BelongsToCollection is { Id: > 0 } collection)
            {
                var parts = await GetAsync(client, $"collection/{collection.Id}?{keyQuery}",
                    AppJsonSerializerContext.Default.TmdbCollection, ct);
                if (parts?.Parts is null) return null;
                AddRelations(results, parts.Parts, RelatedMediaCache.Collection, mediaType, id.Value);
            }
        }

        if (!seriesOnly)
        {
            var recommendations = await GetAsync(client, $"{mediaType}/{id}/recommendations?{keyQuery}",
                AppJsonSerializerContext.Default.TmdbPage, ct);
            if (recommendations?.Results is null) return null;
            AddRelations(results, recommendations.Results, "SIMILAR", mediaType, id.Value);
            if (!recommendationsOnly)
            {
                var similar = await GetAsync(client, $"{mediaType}/{id}/similar?{keyQuery}",
                    AppJsonSerializerContext.Default.TmdbPage, ct);
                if (similar?.Results is null) return null;
                AddRelations(results, similar.Results, "SIMILAR", mediaType, id.Value);
            }
        }

        return [.. results.DistinctBy(relation => relation.Media.ExternalId)];
    }

    private static async Task<long?> ResolveIdAsync(
        HttpClient client,
        string? externalId,
        string? title,
        string mediaType,
        string keyQuery,
        int? releaseYear,
        CancellationToken ct)
    {
        if (long.TryParse(externalId, NumberStyles.None, CultureInfo.InvariantCulture, out var numeric) && numeric > 0)
        {
            return numeric;
        }

        if (string.IsNullOrWhiteSpace(title))
        {
            return null;
        }

        var cleanTitle = title.Trim();
        var search = await GetAsync(client, $"search/{mediaType}?query={Uri.EscapeDataString(cleanTitle)}&{keyQuery}",
            AppJsonSerializerContext.Default.TmdbPage, ct);
        var ids = (search?.Results ?? [])
            .Where(item => Matches(item.Title, cleanTitle) || Matches(item.Name, cleanTitle)
                || Matches(item.OriginalTitle, cleanTitle) || Matches(item.OriginalName, cleanTitle))
            .Where(item => releaseYear is not > 0
                || DateOnly.TryParseExact(item.ReleaseDate ?? item.FirstAirDate, "yyyy-MM-dd",
                    CultureInfo.InvariantCulture, DateTimeStyles.None, out var date) && date.Year == releaseYear)
            .Select(item => item.Id)
            .OfType<long>()
            .Distinct()
            .Take(2)
            .ToArray();
        return ids is [var match] ? match : null;
    }

    private static bool Matches(string? candidate, string title) =>
        string.Equals(candidate?.Trim(), title, StringComparison.OrdinalIgnoreCase);

    private static void AddRelations(
        List<ExternalRelationDto> results,
        List<TmdbRelationItem> items,
        string relationType,
        string mediaType,
        long ownId)
    {
        foreach (var item in items)
        {
            if (item.Id is not { } id || id == ownId || (item.Title ?? item.Name) is not { Length: > 0 } title)
            {
                continue;
            }

            results.Add(new ExternalRelationDto(relationType, new ExternalMediaDto
            {
                ExternalId = id.ToString(CultureInfo.InvariantCulture),
                Title = title,
                OriginalTitle = item.OriginalTitle ?? item.OriginalName,
                Type = mediaType == "tv" ? "tvshow" : mediaType,
                ExternalSource = TmdbMetadataProvider.Source.Id,
                CoverUrl = item.PosterPath is null ? null : $"https://image.tmdb.org/t/p/w500{item.PosterPath}",
                ReleaseDate = item.ReleaseDate ?? item.FirstAirDate,
                Rating = item.VoteAverage is > 0 ? Math.Round(item.VoteAverage.Value * 2.0, 1) : null,
            }));
        }
    }

    private static async Task<T?> GetAsync<T>(
        HttpClient client, string path, JsonTypeInfo<T> typeInfo, CancellationToken ct)
    {
        using var response = await client.GetAsync(path, ct);
        response.EnsureSuccessStatusCode();
        return await response.Content.ReadFromJsonAsync(typeInfo, ct);
    }
}
