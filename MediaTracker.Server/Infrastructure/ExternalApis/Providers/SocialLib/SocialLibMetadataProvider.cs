using System.Globalization;
using System.Text;
using System.Text.Json;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using Microsoft.Extensions.Options;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;

public sealed class SocialLibMetadataProvider(
    IHttpClientFactory httpClientFactory,
    IOptions<ExternalApiOptions> options,
    [ServiceKey] string? serviceKey = null) : MetadataProviderBase(Source)
{
    private const string PrimaryBaseUrl = "https://api.cdnlibs.org/api/";
    private const string FallbackBaseUrl = "https://api2.mangalib.me/api/";
    private const string BrowserUserAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

    public static MetadataSourceDescriptor Source { get; } = new(
        Id: "sociallib",
        Name: "SocialLib",
        Description: "Единый источник каталогов MangaLib, RanobeLib и AnimeLib",
        MediaTypes: ["manga", "book", "anime"],
        BaseAddress: PrimaryBaseUrl,
        RequiresApiKey: false,
        OptionalApiKey: true,
        Priority: 4,
        CanonicalName: "SocialLib",
        Aliases: ["mangalib", "ranobelib", "animelib", "slashlib", "hentailib"],
        UserAgent: BrowserUserAgent);

    private readonly (string MediaType, int SiteId, string Referer, string Origin, string DefaultSource) _site =
        ResolveSiteProfile(serviceKey);

    private string _mediaType => _site.MediaType;
    private int SiteId => _site.SiteId;

    /// <summary>
    /// Returns a site-scoped provider instance when the caller specifies a concrete SocialLib site
    /// (HentaiLib, SlashLib, RanobeLib, AnimeLib, MangaLib) so Site-Id, Referer and BasePath match.
    /// </summary>
    public SocialLibMetadataProvider ForSource(string? source, string? mediaType = null)
    {
        if (string.IsNullOrWhiteSpace(source)
            || source.Equals("sociallib", StringComparison.OrdinalIgnoreCase))
        {
            return this;
        }

        var key = string.IsNullOrWhiteSpace(mediaType) ? source : $"{mediaType}:{source}";
        var resolved = ResolveSiteProfile(key);
        return resolved == _site ? this : new SocialLibMetadataProvider(httpClientFactory, options, key);
    }

    private static (string MediaType, int SiteId, string Referer, string Origin, string DefaultSource) ResolveSiteProfile(string? key)
    {
        if (string.IsNullOrWhiteSpace(key))
        {
            return ("manga", 1, "https://mangalib.me/", "https://mangalib.me", "MangaLib");
        }

        if (key.Contains("hentailib", StringComparison.OrdinalIgnoreCase))
        {
            return ("manga", 4, "https://hentailib.me/", "https://hentailib.me", "HentaiLib");
        }

        if (key.Contains("slashlib", StringComparison.OrdinalIgnoreCase)
            || key.Contains("yaoilib", StringComparison.OrdinalIgnoreCase))
        {
            return ("manga", 2, "https://slashlib.me/", "https://slashlib.me", "SlashLib");
        }

        if (key.StartsWith("book", StringComparison.OrdinalIgnoreCase)
            || key.StartsWith("novel", StringComparison.OrdinalIgnoreCase)
            || key.StartsWith("ranobe", StringComparison.OrdinalIgnoreCase)
            || key.Contains("ranobelib", StringComparison.OrdinalIgnoreCase))
        {
            return ("book", 3, "https://ranobelib.me/", "https://ranobelib.me", "RanobeLib");
        }

        if (key.StartsWith("anime", StringComparison.OrdinalIgnoreCase)
            || key.Contains("animelib", StringComparison.OrdinalIgnoreCase))
        {
            return ("anime", 5, "https://v5.animelib.org/", "https://v5.animelib.org", "AnimeLib");
        }

        return ("manga", 1, "https://mangalib.me/", "https://mangalib.me", "MangaLib");
    }

    public override async Task<IReadOnlyList<ExternalMediaDto>> SearchAsync(string query, CancellationToken ct)
    {
        var cleaned = MediaTitleHelper.StripGarbageSuffixes(query);
        var effectiveQuery = !string.IsNullOrWhiteSpace(cleaned) ? cleaned : query;
        // The catalog answers 422 to fields[] on the search route: the list payload already
        // carries names/covers/slugs, and the heavy fields are fetched by the detail call.
        var url = $"{BasePath}?q={Uri.EscapeDataString(effectiveQuery)}&site_id[]={SiteId}";

        var json = await SendWithFallbackAsync(url, ct);
        return string.IsNullOrWhiteSpace(json) ? [] : ParseResults(json);
    }

    public override async Task<ExternalMediaDto?> GetDetailsAsync(string externalId, string title, CancellationToken ct)
    {
        // Bare numeric IDs return 404 on /api/manga/{id}; only slug_url ("12345--slug") or bare slug works.
        if (!string.IsNullOrWhiteSpace(externalId) && !externalId.All(char.IsDigit))
        {
            var mapped = await FetchDetailsBySlugAsync(externalId, ct);
            if (mapped is not null)
            {
                return mapped;
            }
        }

        if (string.IsNullOrWhiteSpace(title))
        {
            return null;
        }

        var results = await SearchAsync(title, ct);
        var best = results.FirstOrDefault(r => string.Equals(r.ExternalId, externalId, StringComparison.OrdinalIgnoreCase))
            ?? (results.Count > 0 ? results[0] : null);

        if (best is not null && !string.IsNullOrWhiteSpace(best.ExternalId) && !best.ExternalId.All(char.IsDigit))
        {
            var detailed = await FetchDetailsBySlugAsync(best.ExternalId, ct);
            if (detailed is not null)
            {
                return detailed;
            }
        }

        return best;
    }

    private async Task<ExternalMediaDto?> FetchDetailsBySlugAsync(string slugOrUrl, CancellationToken ct)
    {
        var fields = BasePath == "anime"
            ? "fields[]=summary&fields[]=genres&fields[]=tags&fields[]=releaseDate&fields[]=otherNames&fields[]=rate_avg&fields[]=rate"
            : "fields[]=summary&fields[]=genres&fields[]=tags&fields[]=authors&fields[]=artists&fields[]=publisher&fields[]=releaseDate&fields[]=otherNames&fields[]=rate_avg&fields[]=rate";

        var url = $"{BasePath}/{Uri.EscapeDataString(slugOrUrl)}?{fields}&site_id[]={SiteId}";
        var json = await SendWithFallbackAsync(url, ct);

        if (string.IsNullOrWhiteSpace(json))
        {
            return null;
        }

        try
        {
            using var doc = JsonDocument.Parse(json);
            var elem = doc.RootElement;
            if (elem.TryGetProperty("data", out var dataElem) && dataElem.ValueKind == JsonValueKind.Object)
            {
                elem = dataElem;
            }
            return MapElement(elem);
        }
        catch (JsonException)
        {
            return null;
        }
    }

    /// <summary>Manga, SlashLib, HentaiLib and RanobeLib live under /api/manga; AnimeLib uses /api/anime.</summary>
    private string BasePath => _mediaType == "anime" ? "anime" : "manga";

    private async Task<string?> SendWithFallbackAsync(string relativeUrl, CancellationToken ct)
    {
        var client = httpClientFactory.CreateClient(Id);

        // 1. Try primary host: api.cdnlibs.org
        try
        {
            using var request = CreateRequest(relativeUrl, PrimaryBaseUrl);
            using var response = await client.SendAsync(request, ct);
            if (response.IsSuccessStatusCode)
            {
                return await response.Content.ReadAsStringAsync(ct);
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch
        {
            // Primary network error or timeout -> proceed to fallback host
        }

        // 2. Fallback to secondary host: api2.mangalib.me
        try
        {
            using var fallbackRequest = CreateRequest(relativeUrl, FallbackBaseUrl);
            using var fallbackResponse = await client.SendAsync(fallbackRequest, ct);
            if (fallbackResponse.IsSuccessStatusCode)
            {
                return await fallbackResponse.Content.ReadAsStringAsync(ct);
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch
        {
            // Both hosts failed
        }

        return null;
    }

    private HttpRequestMessage CreateRequest(string relativeUrl, string baseUrl)
    {
        var fullUri = new Uri(new Uri(baseUrl), relativeUrl);
        var request = new HttpRequestMessage(HttpMethod.Get, fullUri);

        request.Headers.TryAddWithoutValidation("Site-Id", SiteId.ToString(CultureInfo.InvariantCulture));
        request.Headers.TryAddWithoutValidation("Referer", _site.Referer);
        request.Headers.TryAddWithoutValidation("Origin", _site.Origin);
        request.Headers.TryAddWithoutValidation("Accept", "application/json");

        if (!request.Headers.Contains("User-Agent"))
        {
            request.Headers.TryAddWithoutValidation("User-Agent", BrowserUserAgent);
        }

        request.Headers.TryAddWithoutValidation("Sec-Ch-Ua", "\"Chromium\";v=\"124\", \"Not-A.Brand\";v=\"99\"");
        request.Headers.TryAddWithoutValidation("Sec-Ch-Ua-Mobile", "?0");
        request.Headers.TryAddWithoutValidation("Sec-Ch-Ua-Platform", "\"Linux\"");
        request.Headers.TryAddWithoutValidation("Sec-Fetch-Dest", "empty");
        request.Headers.TryAddWithoutValidation("Sec-Fetch-Mode", "cors");
        request.Headers.TryAddWithoutValidation("Sec-Fetch-Site", "cross-site");

        var token = options.Value.GetKey("sociallib")
            ?? options.Value.GetKey(ImportOnlyKeySources.MangaLib)
            ?? options.Value.GetKey("ranobelib")
            ?? options.Value.GetKey("hentailib")
            ?? options.Value.GetKey("slashlib")
            ?? options.Value.GetKey("animelib");

        if (!string.IsNullOrWhiteSpace(token))
        {
            request.Headers.TryAddWithoutValidation("Authorization", $"Bearer {token}");
        }

        return request;
    }

    private IReadOnlyList<ExternalMediaDto> ParseResults(string json)
    {
        if (string.IsNullOrWhiteSpace(json))
        {
            return [];
        }

        try
        {
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (root.ValueKind == JsonValueKind.Object && root.TryGetProperty("data", out var data) && data.ValueKind == JsonValueKind.Array)
            {
                root = data;
            }

            if (root.ValueKind != JsonValueKind.Array)
            {
                return [];
            }

            var results = new List<ExternalMediaDto>();
            foreach (var elem in root.EnumerateArray())
            {
                var dto = MapElement(elem);
                if (dto is not null && !string.IsNullOrWhiteSpace(dto.Title))
                {
                    results.Add(dto);
                }
            }

            return results;
        }
        catch (JsonException)
        {
            return [];
        }
    }

    private ExternalMediaDto? MapElement(JsonElement elem)
    {
        if (elem.ValueKind != JsonValueKind.Object)
        {
            return null;
        }

        var rusName = elem.TryGetProperty("rus_name", out var rp) && rp.ValueKind == JsonValueKind.String ? rp.GetString() : null;
        var name = elem.TryGetProperty("name", out var np) && np.ValueKind == JsonValueKind.String ? np.GetString() : null;
        var engName = elem.TryGetProperty("eng_name", out var ep) && ep.ValueKind == JsonValueKind.String ? ep.GetString() : null;
        var title = !string.IsNullOrWhiteSpace(rusName) ? rusName : (!string.IsNullOrWhiteSpace(name) ? name : engName ?? string.Empty);
        var origTitle = !string.IsNullOrWhiteSpace(name) && name != title ? name : engName;
        var romajiTitle = !string.IsNullOrWhiteSpace(engName) ? engName : name;

        var id = elem.TryGetProperty("slug_url", out var sp) && sp.ValueKind == JsonValueKind.String ? sp.GetString()
            : (elem.TryGetProperty("id", out var ip) ? ip.ToString() : string.Empty);

        int? siteId = null;
        if (elem.TryGetProperty("site_id", out var sidProp) && sidProp.TryGetInt32(out var sId))
        {
            siteId = sId;
        }
        else if (elem.TryGetProperty("site", out var siteProp) && siteProp.TryGetInt32(out var sId2))
        {
            siteId = sId2;
        }

        string type;
        string externalSource;
        string? mangaFormat = null;

        switch (siteId)
        {
            case 1:
                type = "manga";
                externalSource = "MangaLib";
                break;
            case 2:
                type = "manga";
                externalSource = "SlashLib";
                break;
            case 3:
                type = "book";
                mangaFormat = "light_novel";
                externalSource = "RanobeLib";
                break;
            case 4:
                type = "manga";
                externalSource = "HentaiLib";
                break;
            case 5:
                type = "anime";
                externalSource = "AnimeLib";
                break;
            default:
                type = _mediaType;
                mangaFormat = type == "book" ? "light_novel" : null;
                externalSource = _site.DefaultSource;
                break;
        }

        int? count = ExtractCount(elem);
        int? volumes = ExtractVolumes(elem);
        var (releaseYear, releaseDate) = ExtractReleaseDate(elem);

        int? chapters = type != "anime" ? count : null;
        IReadOnlyList<ExternalEpisodeDto>? episodes = type == "anime" && count is > 0
            ? [.. Enumerable.Range(1, count.Value).Select(n => new ExternalEpisodeDto { Number = n, Title = $"Episode {n}" })]
            : null;

        var (rating, votes) = ExtractRating(elem);
        var ratings = rating.HasValue
            ? new List<ExternalRatingDto> { new() { Source = externalSource, Rating = rating.Value, Votes = votes } }
            : null;

        var authors = ExtractNameList(elem, "authors");
        var artists = ExtractNameList(elem, "artists");
        var authorText = JoinUnique(authors, artists);
        var publishers = ExtractNameList(elem, "publisher");

        return new ExternalMediaDto
        {
            ExternalId = id ?? string.Empty,
            ExternalSource = externalSource,
            Title = title,
            OriginalTitle = origTitle,
            RomajiTitle = romajiTitle,
            CoverUrl = ExtractCover(elem),
            Description = ExtractSummary(elem),
            Author = authorText,
            Publisher = publishers is { Count: > 0 } ? string.Join(", ", publishers) : null,
            Type = type,
            MangaFormat = mangaFormat,
            TotalCount = count,
            Chapters = chapters,
            Volumes = volumes,
            Episodes = episodes,
            ReleaseYear = releaseYear,
            ReleaseDate = releaseDate,
            ReleaseStatus = ExtractReleaseStatus(elem),
            Rating = rating,
            RatingVotes = votes,
            Ratings = ratings,
            Genres = ExtractNameList(elem, "genres"),
            Tags = ExtractNameList(elem, "tags"),
            Synonyms = ExtractNameList(elem, "otherNames"),
        };
    }

    /// <summary>
    /// The catalog reports the chapter/episode total under several shapes: the legacy numeric
    /// chap_count, episodes_count, and the newer items_count which arrived as a bare number and now
    /// comes as an object ({ uploaded, total }) whose numeric fields are all the count there is.
    /// </summary>
    private static int? ExtractCount(JsonElement elem)
    {
        if (elem.TryGetProperty("chap_count", out var cp))
        {
            if (cp.TryGetInt32(out var c)) return c;
        }

        if (elem.TryGetProperty("episodes_count", out var epCount) && epCount.TryGetInt32(out var ec))
        {
            return ec;
        }

        if (elem.TryGetProperty("items_count", out var ic))
        {
            if (ic.ValueKind == JsonValueKind.Number && ic.TryGetInt32(out var plain)) return plain;
            if (ic.ValueKind == JsonValueKind.Object)
            {
                foreach (var sub in new[] { "total", "uploaded" })
                {
                    if (ic.TryGetProperty(sub, out var subProp) && subProp.TryGetInt32(out var value) && value > 0)
                    {
                        return value;
                    }
                }
            }
        }

        return null;
    }

    /// <summary>
    /// The catalog's own release status: {"status": {"id": 2, "label": "Завершён"}}. Mapping the
    /// Russian label keeps a finished manhwa from being re-derived as "RELEASING" by another
    /// database that only knows the start date. The numeric id is the fallback for mirrors that
    /// ship the object without a label (1 ongoing, 2 finished, 3 announced, 4 frozen, 5/6 dropped).
    /// </summary>
    private static string? ExtractReleaseStatus(JsonElement elem)
    {
        if (!elem.TryGetProperty("status", out var status)) return null;

        if (status.ValueKind == JsonValueKind.Object)
        {
            if (status.TryGetProperty("label", out var label) && label.ValueKind == JsonValueKind.String)
            {
                var mapped = MapStatusLabel(label.GetString());
                if (mapped is not null) return mapped;
            }

            if (status.TryGetProperty("id", out var idProp) && idProp.TryGetInt32(out var id))
            {
                return id switch
                {
                    1 => ReleaseStatusRules.Releasing,
                    2 => ReleaseStatusRules.Finished,
                    3 => ReleaseStatusRules.NotYetReleased,
                    4 => "HIATUS",
                    5 or 6 => "CANCELLED",
                    _ => null
                };
            }

            return null;
        }

        return status.ValueKind == JsonValueKind.String ? MapStatusLabel(status.GetString()) : null;
    }

    private static string? MapStatusLabel(string? label)
    {
        if (string.IsNullOrWhiteSpace(label)) return null;

        var normalized = label.Trim().ToLowerInvariant();
        if (normalized.Contains("заверш")) return ReleaseStatusRules.Finished;
        if (normalized.Contains("онгоинг") || normalized.Contains("выходит")) return ReleaseStatusRules.Releasing;
        if (normalized.Contains("заморож")) return "HIATUS";
        if (normalized.Contains("анонс")) return ReleaseStatusRules.NotYetReleased;
        if (normalized.Contains("отмен") || normalized.Contains("заброш")) return "CANCELLED";
        return null;
    }

    /// <summary>
    /// summary used to be a plain string; the API now returns a TipTap document
    /// ({ content: [ { content: [ { text } ] } ] }) — walk it and collect the text runs.
    /// </summary>
    private static string? ExtractSummary(JsonElement elem)
    {
        if (!elem.TryGetProperty("summary", out var sum)) return null;
        if (sum.ValueKind == JsonValueKind.String)
        {
            var str = sum.GetString();
            return string.IsNullOrWhiteSpace(str) ? null : str.Trim();
        }

        if (sum.ValueKind != JsonValueKind.Object) return null;

        var sb = new StringBuilder();
        WalkTipTap(sum, sb);
        var text = sb.ToString().Trim();
        return text.Length > 0 ? text : null;

        static void WalkTipTap(JsonElement node, StringBuilder builder)
        {
            switch (node.ValueKind)
            {
                case JsonValueKind.Object:
                    if (node.TryGetProperty("text", out var textProp) && textProp.ValueKind == JsonValueKind.String)
                    {
                        builder.Append(textProp.GetString());
                        return;
                    }
                    if (node.TryGetProperty("content", out var content) && content.ValueKind == JsonValueKind.Array)
                    {
                        foreach (var child in content.EnumerateArray())
                        {
                            WalkTipTap(child, builder);
                        }
                    }
                    break;
                case JsonValueKind.Array:
                    foreach (var child in node.EnumerateArray())
                    {
                        WalkTipTap(child, builder);
                    }
                    break;
            }
        }
    }

    private static string? ExtractCover(JsonElement elem)
    {
        if (elem.TryGetProperty("cover", out var cover))
        {
            if (cover.ValueKind == JsonValueKind.String)
                return NormalizeCoverUrl(cover.GetString());
            if (cover.ValueKind == JsonValueKind.Object)
            {
                foreach (var sub in new[] { "default", "md", "thumbnail" })
                {
                    if (cover.TryGetProperty(sub, out var subProp) && subProp.ValueKind == JsonValueKind.String)
                    {
                        var str = NormalizeCoverUrl(subProp.GetString());
                        if (!string.IsNullOrWhiteSpace(str)) return str;
                    }
                }
            }
        }
        return null;
    }

    /// <summary>
    /// The catalog sometimes serves relative upload paths or scheme-less hosts; the card renders
    /// them only as absolute https URLs pointing at the shared cover CDN. Relative /uploads/
    /// paths resolve against cover.cdnlibs.org — the host the detail API itself returns them on
    /// (cover.imglib.info is the legacy mirror of the same tree).
    /// </summary>
    public static string? NormalizeCoverUrl(string? url)
    {
        var value = url?.Trim();
        if (string.IsNullOrWhiteSpace(value)) return null;
        if (value.StartsWith("//", StringComparison.Ordinal)) return ExternalImageUrlFilter.SanitizeCoverUrl($"https:{value}");
        if (value.StartsWith("/uploads/", StringComparison.OrdinalIgnoreCase) || value.StartsWith("uploads/", StringComparison.OrdinalIgnoreCase))
        {
            return ExternalImageUrlFilter.SanitizeCoverUrl($"https://cover.cdnlibs.org/{value.TrimStart('/')}");
        }

        return ExternalImageUrlFilter.SanitizeCoverUrl(value);
    }

    private static (double? Score, int? Votes) ExtractRating(JsonElement elem)
    {
        // The new API shape: rating: { average: "9.35", votes: 15384 }. The legacy rate:* fields
        // stay as a fallback for older mirrors.
        if (elem.TryGetProperty("rating", out var rating) && rating.ValueKind == JsonValueKind.Object)
        {
            double? score = null;
            int? votes = null;
            if (rating.TryGetProperty("average", out var avg))
            {
                if (avg.ValueKind == JsonValueKind.String && double.TryParse(avg.GetString(), NumberStyles.Float, CultureInfo.InvariantCulture, out var parsedStr))
                    score = Math.Round(parsedStr, 1);
                else if (avg.ValueKind == JsonValueKind.Number && avg.TryGetDouble(out var parsedNum))
                    score = Math.Round(parsedNum, 1);
            }

            if (rating.TryGetProperty("votes", out var v) && v.TryGetInt32(out var vt))
                votes = vt;

            if (score is not null || votes is not null)
            {
                return (score, votes);
            }
        }

        if (elem.TryGetProperty("rate", out var rate))
        {
            if (rate.ValueKind == JsonValueKind.Object)
            {
                double? score = null;
                int? votes = null;
                if (rate.TryGetProperty("value", out var val) && val.TryGetDouble(out var d))
                    score = Math.Round(d, 1);
                else if (rate.TryGetProperty("avg", out var avg) && avg.ValueKind == JsonValueKind.String && double.TryParse(avg.GetString(), NumberStyles.Float, CultureInfo.InvariantCulture, out var parsedAvg))
                    score = Math.Round(parsedAvg, 1);

                if (rate.TryGetProperty("votes", out var v) && v.TryGetInt32(out var vt))
                    votes = vt;
                return (score, votes);
            }
            if (rate.ValueKind == JsonValueKind.Number && rate.TryGetDouble(out var num))
                return (Math.Round(num, 1), null);
        }
        return (null, null);
    }

    private static int? ExtractVolumes(JsonElement elem)
    {
        if (elem.TryGetProperty("volumes_count", out var vp) && vp.TryGetInt32(out var v) && v > 0)
        {
            return v;
        }
        return null;
    }

    private static (int? Year, string? Date) ExtractReleaseDate(JsonElement elem)
    {
        string? raw = null;
        if (elem.TryGetProperty("releaseDate", out var rd))
        {
            if (rd.ValueKind == JsonValueKind.String) raw = rd.GetString()?.Trim();
            else if (rd.ValueKind == JsonValueKind.Number && rd.TryGetInt32(out var y)) return (y, y.ToString(CultureInfo.InvariantCulture));
        }

        if (string.IsNullOrWhiteSpace(raw) && elem.TryGetProperty("releaseDateString", out var rds) && rds.ValueKind == JsonValueKind.String)
        {
            raw = rds.GetString()?.Trim();
        }

        if (string.IsNullOrWhiteSpace(raw)) return (null, null);

        int? year = null;
        for (var i = 0; i <= raw.Length - 4; i++)
        {
            if (char.IsDigit(raw[i]) && char.IsDigit(raw[i + 1]) && char.IsDigit(raw[i + 2]) && char.IsDigit(raw[i + 3])
                && int.TryParse(raw.AsSpan(i, 4), NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsed)
                && parsed is >= 1900 and <= 2100)
            {
                year = parsed;
                break;
            }
        }

        var date = year.HasValue && raw.EndsWith("г.", StringComparison.Ordinal)
            ? year.Value.ToString(CultureInfo.InvariantCulture)
            : raw;
        return (year, date);
    }

    private static string? JoinUnique(List<string>? primary, List<string>? secondary)
    {
        var merged = new List<string>();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (primary is not null)
        {
            foreach (var item in primary)
            {
                if (seen.Add(item)) merged.Add(item);
            }
        }
        if (secondary is not null)
        {
            foreach (var item in secondary)
            {
                if (seen.Add(item)) merged.Add(item);
            }
        }
        return merged.Count > 0 ? string.Join(", ", merged) : null;
    }

    private static List<string>? ExtractNameList(JsonElement elem, string propertyName)
    {
        if (!elem.TryGetProperty(propertyName, out var prop) || prop.ValueKind != JsonValueKind.Array) return null;
        var list = new List<string>();
        foreach (var entry in prop.EnumerateArray())
        {
            if (entry.ValueKind == JsonValueKind.Object)
            {
                if (entry.TryGetProperty("name", out var nameProp) && nameProp.ValueKind == JsonValueKind.String && !string.IsNullOrWhiteSpace(nameProp.GetString()))
                    list.Add(nameProp.GetString()!.Trim());
                else if (entry.TryGetProperty("rus_name", out var rusProp) && rusProp.ValueKind == JsonValueKind.String && !string.IsNullOrWhiteSpace(rusProp.GetString()))
                    list.Add(rusProp.GetString()!.Trim());
            }
            else if (entry.ValueKind == JsonValueKind.String && !string.IsNullOrWhiteSpace(entry.GetString()))
            {
                list.Add(entry.GetString()!.Trim());
            }
        }
        return list.Count > 0 ? list : null;
    }
}
