using System.Globalization;
using System.Text.RegularExpressions;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Providers.Steam;

public sealed class SteamMetadataProvider(IHttpClientFactory httpClientFactory) : MetadataProviderBase(Source)
{
    public static MetadataSourceDescriptor Source { get; } = new(
        Id: "steam",
        Name: "Steam",
        Description: "PC games metadata & achievements. The Steam Web API key enables the full achievement database and syncing the player's unlocked achievements by SteamID64",
        MediaTypes: ["game"],
        BaseAddress: "https://store.steampowered.com/api/",
        RequiresApiKey: false,
        OptionalApiKey: true,
        Priority: 2);

    public override async Task<IReadOnlyList<ExternalMediaDto>> SearchAsync(string query, CancellationToken ct)
    {
        var cleanedQuery = SteamTitleRules.CleanSteamTitle(query);
        if (cleanedQuery.Length == 0) return [];

        var client = httpClientFactory.CreateClient(Id);
        var endpoint = $"storesearch/?term={Uri.EscapeDataString(cleanedQuery)}&l=english&cc=US";

        try
        {
            var res = await client.GetFromJsonAsync(endpoint, AppJsonSerializerContext.Default.SteamStoreSearchResponse, ct);
            if (res?.Items is null || res.Items.Count == 0)
            {
                return [];
            }

            return res.Items.ConvertAll(MapSearchItem);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
    }

    public override async Task<ExternalMediaDto?> GetDetailsAsync(string externalId, string title, CancellationToken ct)
    {
        var client = httpClientFactory.CreateClient(Id);
        var cleanedTitle = SteamTitleRules.CleanSteamTitle(title);
        var storeAppId = externalId;
        var data = await FetchAppDetailsAsync(client, externalId, "US", ct)
            ?? await FetchAppDetailsAsync(client, externalId, "ru", ct);

        if (data is null && cleanedTitle.Length > 0)
        {
            var matches = await SearchAsync(cleanedTitle, ct);
            var baseGame = matches.FirstOrDefault(match =>
                match.SteamAppId is not null && match.SteamAppId != externalId
                && string.Equals(match.Title?.Trim(), cleanedTitle, StringComparison.OrdinalIgnoreCase));
            if (baseGame?.SteamAppId is { } baseAppId)
            {
                storeAppId = baseAppId;
                data = await FetchAppDetailsAsync(client, storeAppId, "US", ct);
            }
        }

        if (data is null)
        {
            return null;
        }

        var coverUrl = await ResolveCoverAsync(client, storeAppId, data.HeaderImage, ct);
        var dto = MapDetailsItem(externalId, data, coverUrl);
        if (cleanedTitle.Length > 0 && cleanedTitle != title.Trim())
        {
            dto = dto with
            {
                Title = storeAppId == externalId ? dto.Title : title.Trim(),
                Synonyms = [cleanedTitle]
            };
        }

        try
        {
            using var reviewsCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
            reviewsCts.CancelAfter(TimeSpan.FromSeconds(5));
            var reviewsRes = await client.GetFromJsonAsync($"https://store.steampowered.com/appreviews/{storeAppId}?json=1&purchase_type=all&language=all", AppJsonSerializerContext.Default.SteamReviewsResponse, reviewsCts.Token);

            if (reviewsRes?.QuerySummary is { TotalReviews: > 0 } summary)
            {
                var rating = Math.Round((double)summary.TotalPositive / summary.TotalReviews * 10.0, 1);
                dto = dto with
                {
                    Rating = rating,
                    RatingVotes = summary.TotalReviews,
                    Ratings = [new ExternalRatingDto { Source = "Steam", Rating = rating, Votes = summary.TotalReviews }]
                };
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch
        {
            // Reviews are optional enrichment.
        }

        return dto;
    }

    private static async Task<SteamAppDetails?> FetchAppDetailsAsync(
        HttpClient client, string appId, string country, CancellationToken ct)
    {
        var endpoint = $"appdetails?appids={Uri.EscapeDataString(appId)}&l=russian&cc={country}";
        // Keep the mature-content cookie on each regional request.
        using var request = new HttpRequestMessage(HttpMethod.Get, endpoint);
        request.Headers.TryAddWithoutValidation("Cookie", "birthtime=283996801; mature_content=1;");
        using var response = await client.SendAsync(request, ct);
        response.EnsureSuccessStatusCode();

        var details = await response.Content.ReadFromJsonAsync(AppJsonSerializerContext.Default.DictionaryStringSteamAppDetailsWrapper, ct);
        return details is not null && details.TryGetValue(appId, out var wrapper) && wrapper.Success
            ? wrapper.Data
            : null;
    }

    private static async Task<string> ResolveCoverAsync(HttpClient client, string appId, string? headerImage, CancellationToken ct)
    {
        var libraryUrl = SteamCoverArt.LibraryUrl(appId);
        using var probeCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        probeCts.CancelAfter(TimeSpan.FromSeconds(2));
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Head, libraryUrl);
            using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, probeCts.Token);
            if (response.IsSuccessStatusCode) return libraryUrl;
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
        }
        catch (HttpRequestException)
        {
        }

        return SteamCoverArt.GetStoreHeaderUrl(headerImage, appId) ?? SteamCoverArt.LegacyHeaderUrl(appId);
    }

    private static ExternalMediaDto MapSearchItem(SteamSearchItem item)
    {
        double? score = null;
        if (!string.IsNullOrWhiteSpace(item.Metascore) && double.TryParse(item.Metascore, NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed) && parsed > 0)
        {
            score = Math.Round(parsed / 10.0, 1);
        }

        var ratings = new List<ExternalRatingDto>();
        if (score.HasValue)
        {
            ratings.Add(new ExternalRatingDto
            {
                Source = "Steam",
                Rating = score.Value,
                Votes = null
            });
        }

        var cover = item.Id > 0
            ? SteamCoverArt.LibraryUrl(item.Id.ToString(CultureInfo.InvariantCulture))
            : item.TinyImage;

        return new ExternalMediaDto
        {
            ExternalId = item.Id.ToString(CultureInfo.InvariantCulture),
            ExternalSource = "Steam",
            SteamAppId = item.Id > 0 ? item.Id.ToString(CultureInfo.InvariantCulture) : null,
            Title = item.Name,
            CoverUrl = cover,
            Platform = "PC",
            Type = "game",
            Rating = score,
            Ratings = ratings
        };
    }

    private static ExternalMediaDto MapDetailsItem(string externalId, SteamAppDetails data, string coverUrl)
    {
        double? score = null;
        if (data.Metacritic?.Score is > 0)
        {
            score = Math.Round(data.Metacritic.Score.Value / 10.0, 1);
        }

        var ratings = new List<ExternalRatingDto>();
        if (score.HasValue)
        {
            ratings.Add(new ExternalRatingDto
            {
                Source = "Steam",
                Rating = score.Value,
                Votes = null
            });
        }

        int? releaseYear = null;
        string? formattedDate = null;
        if (!string.IsNullOrWhiteSpace(data.ReleaseDate?.Date))
        {
            var raw = data.ReleaseDate.Date.Trim();
            // l=russian answers "9 сентября 2023 г.", so the Russian culture parse runs alongside
            // the invariant one; the bare-year regex is the last resort for formats neither parses.
            if (DateTime.TryParse(raw, CultureInfo.InvariantCulture, DateTimeStyles.None, out var relDate) ||
                DateTime.TryParse(raw, CultureInfo.GetCultureInfo("ru-RU"), DateTimeStyles.None, out relDate) ||
                DateTime.TryParse(raw, CultureInfo.CurrentCulture, DateTimeStyles.None, out relDate) ||
                DateTime.TryParse(raw, out relDate))
            {
                releaseYear = relDate.Year;
                formattedDate = relDate.ToString("yyyy-MM-dd");
            }
            else
            {
                var yearMatch = Regex.Match(raw, """\d{4}""");
                if (yearMatch.Success && int.TryParse(yearMatch.Value, out var yr))
                {
                    releaseYear = yr;
                    formattedDate = $"{yr}-01-01";
                }
            }
        }

        var studio = data.Developers is { Count: > 0 } ? string.Join(", ", data.Developers) : null;
        var genres = data.Genres?.Select(g => g.Description).Where(d => !string.IsNullOrWhiteSpace(d)).Select(d => d!).ToList();

        return new ExternalMediaDto
        {
            ExternalId = externalId,
            ExternalSource = "Steam",
            SteamAppId = externalId,
            Title = data.Name ?? "Unknown Game",
            CoverUrl = coverUrl,
            Description = !string.IsNullOrWhiteSpace(data.ShortDescription) ? data.ShortDescription : data.DetailedDescription,
            ReleaseDate = formattedDate,
            ReleaseYear = releaseYear,
            ReleaseStatus = DetermineStatus(data.ReleaseDate, data.Genres),
            Genres = genres,
            Studio = studio,
            Platform = "PC",
            Type = "game",
            Rating = score,
            Ratings = ratings
        };
    }

    private static string DetermineStatus(SteamReleaseDate? releaseDate, List<SteamGenre>? genres)
    {
        if (releaseDate?.ComingSoon == true) return "Coming Soon";
        if (!string.IsNullOrWhiteSpace(releaseDate?.Date) && DateTime.TryParse(releaseDate.Date, out var dt) && dt > DateTime.UtcNow)
            return "Coming Soon";
        if (genres?.Any(g => g.Id == "73" || g.Description?.Contains("Early Access", StringComparison.OrdinalIgnoreCase) == true) == true)
            return "Early Access";
        return "Full Release";
    }
}
