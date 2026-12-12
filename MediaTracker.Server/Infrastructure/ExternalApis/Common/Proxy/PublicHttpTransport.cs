using System.Net;
using System.Net.Sockets;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;

/// <summary>Public egress for provider traffic and user-supplied media URLs.</summary>
internal sealed class PublicHttpTransport : HttpMessageHandler
{
    private const int MaxRedirects = 5;
    internal const long ProviderResponseBytes = 32L * 1024 * 1024;
    private readonly long? _responseLimit;
    private readonly IProxySettingsService _settings;
    private readonly DynamicSourceProxy _routing;
    private readonly HttpMessageInvoker _direct;
    private readonly HttpMessageInvoker _proxied;

    internal PublicHttpTransport(IProxySettingsService settings, string? sourceId = null, int connections = 8,
        long? responseLimit = ProviderResponseBytes)
        : this(settings, sourceId, MakeDirect(connections), MakeHandler(connections), responseLimit)
    {
    }

    internal PublicHttpTransport(IProxySettingsService settings, string? sourceId, HttpMessageHandler direct,
        HttpMessageHandler proxied, long? responseLimit = ProviderResponseBytes)
    {
        _settings = settings;
        _responseLimit = responseLimit;
        _routing = new DynamicSourceProxy(settings, sourceId);
        if (proxied is SocketsHttpHandler sockets) sockets.Proxy = _routing;
        _direct = new HttpMessageInvoker(direct);
        _proxied = new HttpMessageInvoker(proxied);
    }

    private static SocketsHttpHandler MakeDirect(int connections)
    {
        var direct = MakeHandler(connections);
        direct.UseProxy = false;
        direct.ConnectCallback = ConnectPublicAsync;
        return direct;
    }

    internal static bool Allows(Uri? uri) => uri is { IsAbsoluteUri: true } &&
        uri.Scheme is "http" or "https" && uri.IsDefaultPort && uri.UserInfo.Length == 0 &&
        ProxyAddressGuard.IsPublicHost(uri.IdnHost);

    private static SocketsHttpHandler MakeHandler(int connections) => new()
    {
        AllowAutoRedirect = false,
        UseCookies = false,
        MaxConnectionsPerServer = connections,
        ConnectTimeout = TimeSpan.FromSeconds(5),
        PooledConnectionLifetime = TimeSpan.FromMinutes(5),
        AutomaticDecompression = DecompressionMethods.All,
    };

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        HttpRequestMessage? redirected = null;
        try
        {
            for (var hop = 0; ; hop++)
            {
                var current = redirected ?? request;
                var destination = current.RequestUri;
                if (!Allows(destination)) throw Denied();
                var transport = _direct;
                // Configured proxies are trusted for their connection to known HTTPS provider
                // domains only. Unrecognized/user-chosen targets always use pinned direct DNS.
                if (destination!.Scheme == Uri.UriSchemeHttps && _settings.ResolveSourceId(destination, null) is not null &&
                    !_routing.IsBypassed(destination))
                {
                    await ResolvePublicAsync(destination.IdnHost, ct);
                    transport = _proxied;
                }

                var response = await transport.SendAsync(current, ct);
                if (current.Method != HttpMethod.Get && current.Method != HttpMethod.Head ||
                    (int)response.StatusCode is not (301 or 302 or 303 or 307 or 308) ||
                    response.Headers.Location is not { } target)
                {
                    if (_responseLimit is { } limit && current.Method != HttpMethod.Head)
                    {
                        try
                        {
                            // The HTTP handler has already decompressed the stream. Bound the
                            // actual payload even when the caller uses ResponseHeadersRead.
                            await response.Content.LoadIntoBufferAsync(limit, ct);
                        }
                        catch
                        {
                            response.Dispose();
                            throw;
                        }
                    }
                    return response;
                }
                response.Dispose();
                if (hop >= MaxRedirects || !Uri.TryCreate(destination, target, out var address) ||
                    !Allows(address) || (destination.Scheme == "https" && address.Scheme != "https"))
                {
                    throw Denied();
                }
                if (!SameOrigin(destination, address) && ContainsCredentials(current))
                {
                    throw new HttpRequestException("Credentialed external requests cannot redirect to a different origin.");
                }
                var next = new HttpRequestMessage(current.Method, address);
                foreach (var header in current.Headers)
                {
                    if (!header.Key.Equals("Host", StringComparison.OrdinalIgnoreCase) &&
                        (SameOrigin(destination, address) || header.Key is "Accept" or "User-Agent"))
                    {
                        next.Headers.TryAddWithoutValidation(header.Key, header.Value);
                    }
                }
                redirected?.Dispose();
                redirected = next;
            }
        }
        finally
        {
            redirected?.Dispose();
        }
    }

    internal static bool SameOrigin(Uri a, Uri b) =>
        a.Scheme == b.Scheme && a.IdnHost.Equals(b.IdnHost, StringComparison.OrdinalIgnoreCase) && a.Port == b.Port;

    private static bool ContainsCredentials(HttpRequestMessage request) =>
        request.Headers.Any(header => header.Key.Contains("auth", StringComparison.OrdinalIgnoreCase) ||
            header.Key.Contains("key", StringComparison.OrdinalIgnoreCase) ||
            header.Key.Contains("token", StringComparison.OrdinalIgnoreCase) ||
            header.Key.Equals("Cookie", StringComparison.OrdinalIgnoreCase));

    private static async ValueTask<Stream> ConnectPublicAsync(SocketsHttpConnectionContext context, CancellationToken ct)
    {
        var endpoint = context.DnsEndPoint;
        var addresses = await ResolvePublicAsync(endpoint.Host, ct);
        foreach (var ip in addresses)
        {
            ct.ThrowIfCancellationRequested();
            var socket = new Socket(ip.AddressFamily, SocketType.Stream, ProtocolType.Tcp) { NoDelay = true };
            try
            {
                await socket.ConnectAsync(new IPEndPoint(ip, endpoint.Port), ct);
                return new NetworkStream(socket, ownsSocket: true);
            }
            catch (SocketException)
            {
                socket.Dispose();
            }
            catch
            {
                socket.Dispose();
                throw;
            }
        }
        throw new HttpRequestException("No public address could be reached.");
    }

    internal static bool AllPublic(IReadOnlyCollection<IPAddress> addresses) =>
        addresses.Count > 0 && addresses.All(ProxyAddressGuard.IsPublicAddress);

    private static async Task<IPAddress[]> ResolvePublicAsync(string host, CancellationToken ct)
    {
        if (!ProxyAddressGuard.IsPublicHost(host)) throw Denied();
        var addresses = await Dns.GetHostAddressesAsync(host, ct);
        return AllPublic(addresses) ? addresses : throw Denied();
    }

    private static HttpRequestException Denied() => new("External HTTP destination is not allowed.");

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            _direct.Dispose();
            _proxied.Dispose();
        }
        base.Dispose(disposing);
    }
}
