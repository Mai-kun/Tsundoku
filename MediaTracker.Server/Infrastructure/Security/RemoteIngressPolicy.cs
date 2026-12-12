namespace MediaTracker.Server.Infrastructure.Security;

internal sealed class RemoteIngressPolicy
{
    private readonly string _host;

    internal RemoteIngressPolicy(string host)
    {
        _host = host.Trim().ToLowerInvariant();
        if (Uri.CheckHostName(_host) != UriHostNameType.Dns || !_host.Contains('.') ||
            _host.EndsWith('.'))
        {
            throw new InvalidOperationException("TSUNDOKU_REMOTE_HTTPS_HOST must be a DNS hostname without a port.");
        }
    }

    internal bool IsPublicRequest(HttpContext context) =>
        string.Equals(context.Request.Host.Host, _host, StringComparison.OrdinalIgnoreCase);

    internal bool Allows(HttpContext context) =>
        IsPublicRequest(context) ? context.Request.IsHttps :
            ApiKeyAuthMiddleware.IsLocalDesktopRequest(context);
}
