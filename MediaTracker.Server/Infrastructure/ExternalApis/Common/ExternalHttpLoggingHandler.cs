using System.Diagnostics;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Common;

/// <summary>
/// Records outbound timing and status without logging request paths, bodies or credentials.
/// </summary>
public sealed class ExternalHttpLoggingHandler(
    ILogger<ExternalHttpLoggingHandler> logger,
    RateLimitTracker? rateLimitTracker = null) : DelegatingHandler
{
    protected override async Task<HttpResponseMessage> SendAsync(
        HttpRequestMessage request, CancellationToken cancellationToken)
    {
        if (rateLimitTracker is { IsCheckingBackgroundQuota: true } &&
            !rateLimitTracker.CanSendBackgroundRequest(ResolveProvider(request.RequestUri).Key))
        {
            throw new HttpRequestException("Provider quota is reserved for interactive requests.",
                null, System.Net.HttpStatusCode.ServiceUnavailable);
        }

        var safeUrl = BuildSafeUrl(request.RequestUri);
        var stopwatch = Stopwatch.StartNew();
        try
        {
            var response = await base.SendAsync(request, cancellationToken);
            stopwatch.Stop();
            TrackRateLimits(request, response);
            var status = (int)response.StatusCode;
            var message = "[ExternalHttp] <-- {StatusCode} from {Method} {Origin} in {ElapsedMs}ms";
            if (response.IsSuccessStatusCode)
            {
                logger.LogInformation(message, status, request.Method, safeUrl, stopwatch.ElapsedMilliseconds);
            }
            else
            {
                logger.LogWarning(message, status, request.Method, safeUrl, stopwatch.ElapsedMilliseconds);
            }

            return response;
        }
        catch (Exception error)
        {
            stopwatch.Stop();
            logger.LogWarning(
                "[ExternalHttp] {Method} {Origin} failed after {ElapsedMs}ms ({ErrorType})",
                request.Method, safeUrl, stopwatch.ElapsedMilliseconds, error.GetType().Name);
            throw;
        }
    }

    internal static string BuildSafeUrl(Uri? uri) => uri is { IsAbsoluteUri: true }
        ? new UriBuilder(uri.Scheme, uri.IdnHost, uri.Port).Uri.GetLeftPart(UriPartial.Authority)
        : "(no URL)";

    private void TrackRateLimits(HttpRequestMessage request, HttpResponseMessage response)
    {
        if (rateLimitTracker is null) return;

        var is429 = (int)response.StatusCode == 429;

        var remainingHeader = GetHeader(response, "X-RateLimit-Remaining")
            ?? GetHeader(response, "RateLimit-Remaining")
            ?? GetHeader(response, "X-Rate-Limit-Remaining");

        var limitHeader = GetHeader(response, "X-RateLimit-Limit")
            ?? GetHeader(response, "RateLimit-Limit")
            ?? GetHeader(response, "X-Rate-Limit-Limit");

        var resetHeader = GetHeader(response, "X-RateLimit-Reset")
            ?? GetHeader(response, "RateLimit-Reset")
            ?? GetHeader(response, "X-Rate-Limit-Reset")
            ?? GetHeader(response, "Retry-After");

        if (!is429 && remainingHeader is null && limitHeader is null && resetHeader is null)
        {
            return;
        }

        var hasRemaining = int.TryParse(remainingHeader, out var remaining);

        if (!int.TryParse(limitHeader, out var limit))
        {
            limit = 0;
        }

        var (providerKey, providerName) = ResolveProvider(request.RequestUri);
        if (is429)
        {
            var retryAfter = ParseResetHeader(GetHeader(response, "Retry-After"));
            var resetSeconds = retryAfter > 0 ? retryAfter : ParseResetHeader(resetHeader);
            rateLimitTracker.RecordRateLimitExceeded(providerKey, providerName, resetSeconds > 0 ? resetSeconds : 60, limit);
            return;
        }

        if (hasRemaining)
            rateLimitTracker.Update(providerKey, providerName, remaining, limit, ParseResetHeader(resetHeader));
    }

    private static string? GetHeader(HttpResponseMessage response, string headerName)
    {
        if (response.Headers.TryGetValues(headerName, out var values))
        {
            return values.FirstOrDefault();
        }

        if (response.Content != null && response.Content.Headers.TryGetValues(headerName, out var contentValues))
        {
            return contentValues.FirstOrDefault();
        }

        return null;
    }

    private static int ParseResetHeader(string? resetHeader)
    {
        if (string.IsNullOrWhiteSpace(resetHeader))
        {
            return 0;
        }

        if (double.TryParse(resetHeader, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out var num))
        {
            if (num > 1_000_000_000)
            {
                var resetTime = DateTimeOffset.FromUnixTimeSeconds((long)num);
                var seconds = (int)Math.Ceiling((resetTime - DateTimeOffset.UtcNow).TotalSeconds);
                return Math.Max(0, seconds);
            }

            return Math.Max(0, (int)Math.Ceiling(num));
        }

        if (DateTimeOffset.TryParse(resetHeader, System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.None, out var date))
        {
            var seconds = (int)Math.Ceiling((date - DateTimeOffset.UtcNow).TotalSeconds);
            return Math.Max(0, seconds);
        }

        return 0;
    }

    private static (string Key, string Name) ResolveProvider(Uri? uri)
    {
        if (uri is null) return ("unknown", "Unknown");

        var host = uri.Host;

        // The SocialLib provider rotates between api.cdnlibs.org, api2.mangalib.me and lib.social;
        // the registry only knows the primary BaseAddress, so without this the same provider showed
        // up in the rate-limit panel under three different keys.
        if (host.EndsWith("cdnlibs.org", StringComparison.OrdinalIgnoreCase)
            || host.EndsWith("mangalib.me", StringComparison.OrdinalIgnoreCase)
            || host.EndsWith("lib.social", StringComparison.OrdinalIgnoreCase))
        {
            return ("sociallib", "SocialLib");
        }

        foreach (var descriptor in MetadataSourceRegistry.All)
        {
            if (Uri.TryCreate(descriptor.BaseAddress, UriKind.Absolute, out var baseUri))
            {
                if (string.Equals(baseUri.Host, host, StringComparison.OrdinalIgnoreCase) ||
                    host.EndsWith("." + baseUri.Host, StringComparison.OrdinalIgnoreCase))
                {
                    return (descriptor.Id.ToLowerInvariant(), descriptor.RatingSourceName);
                }
            }
        }

        if (host.Contains("anilist", StringComparison.OrdinalIgnoreCase)) return ("anilist", "AniList");
        if (host.Contains("mangadex", StringComparison.OrdinalIgnoreCase)) return ("mangadex", "MangaDex");
        if (host.Contains("themoviedb", StringComparison.OrdinalIgnoreCase) || host.Contains("tmdb", StringComparison.OrdinalIgnoreCase)) return ("tmdb", "TMDB");
        if (host.Contains("shikimori", StringComparison.OrdinalIgnoreCase)) return ("shikimori", "Shikimori");
        if (host.Contains("rawg", StringComparison.OrdinalIgnoreCase)) return ("rawg", "RAWG");
        if (host.Contains("steam", StringComparison.OrdinalIgnoreCase)) return ("steam", "Steam");
        if (host.Contains("kinopoisk", StringComparison.OrdinalIgnoreCase)) return ("kinopoisk", "Kinopoisk");
        if (host.Contains("simkl", StringComparison.OrdinalIgnoreCase)) return ("simkl", "Simkl");
        if (host.Contains("kitsu", StringComparison.OrdinalIgnoreCase)) return ("kitsu", "Kitsu");
        if (host.Contains("openlibrary", StringComparison.OrdinalIgnoreCase)) return ("openlibrary", "OpenLibrary");

        return (host.ToLowerInvariant(), host);
    }

}
