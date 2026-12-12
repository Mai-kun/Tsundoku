using System.Collections.Concurrent;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.AspNetCore.Mvc;

namespace MediaTracker.Server.Features.External.ProxyExternalImage;

/// <summary>
/// Outcome of a single-flight CDN download: the final cache path on success, the upstream status
/// code (or a mapped 413/502/504) on failure. Nothing but a fully downloaded body ever lands in
/// the cache.
/// </summary>
internal sealed record ProxyImageDownload(bool Success, int StatusCode, string? CachePath);

/// <summary>
/// Streams an external cover image through the server. Several sources (the SocialLib family on
/// cover.imglib.info behind DDoS-Guard, MangaDex's bot-walled uploads CDN) answer a plain browser
/// &lt;img&gt; request with 403 — the same URLs download fine server-side once the browser-ish
/// headers from <see cref="ImageStorageService.CreateImageRequest"/> are attached. Every external
/// search preview routes through this endpoint, so successful downloads also land in the disk
/// cache (<see cref="SearchCacheService"/>, three-day TTL): a repeat preview is streamed straight
/// from the local file with zero requests to the CDN. Nothing is buffered: both the download and
/// the response path flow through <c>FileStream</c>s, so no image bytes ever sit in a byte[].
/// </summary>
public static class ProxyExternalImageEndpoint
{
    /// <summary>
    /// Hard ceiling for one proxied image; the stream wrapper aborts anything larger, so a
    /// misbehaving host cannot push an unbounded body into the disk cache.
    /// </summary>
    internal const long MaxImageSizeBytes = 10 * 1024 * 1024;

    /// <summary>Total deadline for the shared download task (covers retries + host queue).</summary>
    private static readonly TimeSpan DownloadTimeout = TimeSpan.FromSeconds(18);

    /// <summary>Per-attempt deadline so a stalled upstream connection triggers a retry instead of burning the whole budget.</summary>
    private static readonly TimeSpan AttemptTimeout = TimeSpan.FromSeconds(7);

    /// <summary>Per-host concurrency cap so preview bursts (e.g. 500+ AniList covers) do not get tarpitted by CDNs.</summary>
    private const int MaxConcurrentDownloadsPerHost = 6;
    internal const int MaxConcurrentDownloads = 12;
    private static readonly SemaphoreSlim GlobalDownloadGate = new(MaxConcurrentDownloads);
    private static readonly SemaphoreSlim[] HostDownloadGates = Enumerable.Range(0, 64)
        .Select(_ => new SemaphoreSlim(MaxConcurrentDownloadsPerHost, MaxConcurrentDownloadsPerHost)).ToArray();

    /// <summary>
    /// Browser-side freshness hint, aligned with the server-side TTL: after three days the
    /// browser asks the server again, which either serves a fresh cache file or re-downloads.
    /// </summary>
    private const int CacheControlMaxAgeSeconds = 72 * 60 * 60;

    /// <summary>
    /// Single-flight dedup for parallel downloads of the same URL: the first caller starts the
    /// shared task, everyone else awaits it instead of paying the CDN a second time (the exact
    /// race the search grid produces — several results sharing one cover URL). Unconditional
    /// removal in the caller's finally: a torn removal only risks a rare duplicate download,
    /// never a lost result — waiters hold their task reference directly.
    /// </summary>
    private static readonly ConcurrentDictionary<string, Lazy<Task<ProxyImageDownload>>> InFlightDownloads =
        new(StringComparer.Ordinal);

    /// <summary>
    /// Downloads an image into the cache streaming-only: the <see cref="SizeLimitedStream"/>
    /// body goes straight into the temp <c>FileStream</c> (<see cref="FileMode.CreateNew"/>),
    /// then one atomic rename commits it. No MemoryStream, no byte[] — an oversized or failed
    /// download leaves nothing behind. Runs on its own 15 s deadline, not on any client's
    /// CancellationToken, so a waiting coalesced caller cannot abort the shared download.
    /// </summary>
    internal static async Task<ProxyImageDownload> DownloadAndCacheImageAsync(
        IHttpClientFactory httpClientFactory,
        SearchCacheService searchCache,
        string url)
    {
        using var timeout = new CancellationTokenSource(DownloadTimeout);
        var client = httpClientFactory.CreateClient("ExternalImageProxy");
        var host = Uri.TryCreate(url, UriKind.Absolute, out var parsedUri) ? parsedUri.Host : string.Empty;
        var gate = string.IsNullOrEmpty(host)
            ? null
            : HostDownloadGates[(uint)StringComparer.OrdinalIgnoreCase.GetHashCode(host) % HostDownloadGates.Length];

        if (!GlobalDownloadGate.Wait(0)) return new ProxyImageDownload(false, 429, null);
        var hostAcquired = false;

        try
        {
            if (gate is not null) hostAcquired = await gate.WaitAsync(DownloadTimeout, timeout.Token);
            if (gate is not null && !hostAcquired) return new ProxyImageDownload(false, 504, null);
            for (var attempt = 0; attempt < 2; attempt++)
            {
                string? tempPath = null;
                try
                {
                    using var attemptTimeout = CancellationTokenSource.CreateLinkedTokenSource(timeout.Token);
                    attemptTimeout.CancelAfter(AttemptTimeout);
                    var attemptToken = attemptTimeout.Token;

                    using var response = await ImageStorageService.SendImageRequestAsync(client, url, attemptToken);
                    if (!response.IsSuccessStatusCode)
                    {
                        var code = (int)response.StatusCode;
                        // One quick retry on transient CDN throttling / 5xx before giving up.
                        if (attempt == 0 && (code == 429 || code >= 500))
                        {
                            await Task.Delay(250, timeout.Token);
                            continue;
                        }
                        // Error bodies are never cached: a 403/404/429 today says nothing about tomorrow.
                        return new ProxyImageDownload(false, code, null);
                    }

                    await using var limited = new SizeLimitedStream(
                        await response.Content.ReadAsStreamAsync(attemptToken), MaxImageSizeBytes);
                    await using var tempStream = searchCache.OpenImageTempWriteStream(url);
                    tempPath = tempStream.Name;
                    await limited.CopyToAsync(tempStream, attemptToken);
                    await tempStream.FlushAsync(attemptToken);
                    await tempStream.DisposeAsync();

                    int inspection;
                    using (var preview = File.OpenRead(tempPath))
                    {
                        inspection = InspectImage(preview, out _);
                    }
                    if (inspection != 200)
                    {
                        searchCache.DiscardImageTemp(tempPath);
                        return new ProxyImageDownload(false, inspection, null);
                    }

                    var finalPath = searchCache.CommitImage(tempPath, url);
                    tempPath = null;
                    return new ProxyImageDownload(true, (int)response.StatusCode, finalPath);
                }
                catch (OversizedCoverException)
                {
                    if (tempPath is not null) searchCache.DiscardImageTemp(tempPath);
                    return new ProxyImageDownload(false, 413, null);
                }
                catch (OperationCanceledException) when (timeout.IsCancellationRequested)
                {
                    // Own overall timeout only: client cancellations never reach this shared task.
                    if (tempPath is not null) searchCache.DiscardImageTemp(tempPath);
                    return new ProxyImageDownload(false, 504, null);
                }
                catch (OperationCanceledException)
                {
                    // Single attempt stalled: clean up temp and retry on a fresh socket if budget remains.
                    if (tempPath is not null) searchCache.DiscardImageTemp(tempPath);
                    if (attempt == 0 && !timeout.IsCancellationRequested)
                    {
                        continue;
                    }
                    return new ProxyImageDownload(false, 504, null);
                }
                catch (Exception)
                {
                    if (tempPath is not null) searchCache.DiscardImageTemp(tempPath);
                    if (attempt == 0 && !timeout.IsCancellationRequested)
                    {
                        await Task.Delay(250, timeout.Token);
                        continue;
                    }
                    return new ProxyImageDownload(false, 502, null);
                }
            }
        }
        catch (OperationCanceledException) when (timeout.IsCancellationRequested)
        {
            return new ProxyImageDownload(false, 504, null);
        }
        finally
        {
            if (hostAcquired) gate!.Release();
            GlobalDownloadGate.Release();
        }

        return new ProxyImageDownload(false, 502, null);
    }

    /// <summary>
    /// Opens the cached file for reading and returns a streaming result. The returned stream is
    /// deliberately NOT wrapped in a using: Kestrel disposes it after the response body is
    /// copied. The MIME type is sniffed from the first bytes of the file itself, so the served
    /// Content-Type always matches the bytes, whatever the CDN claimed.
    /// </summary>
    private static async Task<IResult> ServeCachedFileAsync(string path, CancellationToken ct)
    {
        var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read, 64 * 1024, useAsync: true);
        try
        {
            ct.ThrowIfCancellationRequested();
            var status = InspectImage(stream, out var contentType);
            stream.Seek(0, SeekOrigin.Begin);
            if (status != 200)
            {
                await stream.DisposeAsync();
                return Results.StatusCode(status);
            }
            return Results.Stream(stream, contentType);
        }
        catch
        {
            await stream.DisposeAsync();
            throw;
        }
    }

    private static int InspectImage(Stream stream, out string contentType)
    {
        Span<byte> signature = stackalloc byte[12];
        var length = stream.ReadAtLeast(signature, signature.Length, false);
        contentType = SearchCacheService.DetectImageContentType(signature[..length]);
        if (contentType == "application/octet-stream") return 415;
        try
        {
            return ImageStorageService.AllowsPreviewDimensions(stream, contentType) ? 200 : 413;
        }
        catch (Exception error) when (error is IOException or ArgumentException or InvalidOperationException or NotSupportedException)
        {
            return 415;
        }
    }

    public static IEndpointRouteBuilder MapProxyExternalImageEndpoint(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/external/image-proxy", async (
            [FromQuery] string? url,
            [FromQuery] bool? forceRefresh,
            HttpContext context,
            [FromServices] IHttpClientFactory httpClientFactory,
            [FromServices] SearchCacheService searchCache,
            CancellationToken ct) =>
        {
            if (string.IsNullOrWhiteSpace(url)
                || !Uri.TryCreate(url.Trim(), UriKind.Absolute, out var uri)
                || !PublicHttpTransport.Allows(uri))
            {
                return Results.BadRequest(new ApiErrorMessage("url must be an absolute image URL on a public host"));
            }

            var trimmed = url.Trim();
            context.Response.Headers.CacheControl = $"private, max-age={CacheControlMaxAgeSeconds}";
            context.Response.Headers["X-Content-Type-Options"] = "nosniff";

            // Fresh disk copy answers with zero network activity; the user's explicit refresh
            // (forceRefresh) skips the cache and re-downloads.
            if (forceRefresh != true)
            {
                var cachedPath = searchCache.TryGetFreshImagePath(trimmed);
                if (cachedPath is not null)
                {
                    try
                    {
                        return await ServeCachedFileAsync(cachedPath, ct);
                    }
                    catch (FileNotFoundException)
                    {
                        // A sweep raced between the freshness check and this open: fall through
                        // to the network instead of answering the browser with a 500.
                    }
                }
            }

            var shared = InFlightDownloads.GetOrAdd(
                trimmed,
                _ => new Lazy<Task<ProxyImageDownload>>(
                    () => DownloadAndCacheImageAsync(httpClientFactory, searchCache, trimmed),
                    LazyThreadSafetyMode.ExecutionAndPublication));

            // Remove only when the shared download task itself completes (never on an individual client
            // cancellation), so parallel callers keep coalescing onto the same download stream.
            var downloadTask = shared.Value;
            _ = downloadTask.ContinueWith(
                _ => InFlightDownloads.TryRemove(new KeyValuePair<string, Lazy<Task<ProxyImageDownload>>>(trimmed, shared)),
                CancellationToken.None,
                TaskContinuationOptions.ExecuteSynchronously,
                TaskScheduler.Default);

            var download = await downloadTask.WaitAsync(ct);

            if (!download.Success)
            {
                return Results.StatusCode(download.StatusCode);
            }

            try
            {
                return await ServeCachedFileAsync(download.CachePath!, ct);
            }
            catch (FileNotFoundException)
            {
                // Committed, then swept/evicted before we could open it — a miss, not an error.
                return Results.StatusCode(502);
            }
        })
        .WithTags("Внешний поиск / External")
        .WithSummary("Прокси и дисковый кэш обложек внешнего поиска (TTL 3 дня, стриминг)");

        return app;
    }
}
