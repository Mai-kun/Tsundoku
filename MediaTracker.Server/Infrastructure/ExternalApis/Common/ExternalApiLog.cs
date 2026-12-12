using System.Globalization;
using System.Net;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Common;

/// <summary>
/// Provider diagnostics without search terms, credentials or raw exception messages.
/// </summary>
internal static class ExternalApiLog
{
    public static void Querying(ILogger? logger, string provider, string mediaType, string query) =>
        logger?.LogInformation(
            "[ExternalApi] Querying {Provider} ({MediaType})",
            provider,
            mediaType);

    public static void Returned(ILogger? logger, string provider, int count, long elapsedMs) =>
        logger?.LogInformation(
            "[ExternalApi] {Provider} returned {Count} items in {ElapsedMs}ms",
            provider,
            count,
            elapsedMs);

    public static void Failed(ILogger? logger, string provider, HttpStatusCode? status, string url) =>
        logger?.LogWarning(
            "[ExternalApi] {Provider} failed with status {StatusCode}",
            provider,
            status is null ? "none" : ((int)status).ToString(CultureInfo.InvariantCulture));

    public static void Failed(ILogger? logger, string provider, Exception error, string url) =>
        logger?.LogWarning(
            "[ExternalApi] {Provider} failed ({ErrorType})",
            provider,
            error.GetType().Name);
}
