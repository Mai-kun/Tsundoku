using System.Net;
using System.Net.Sockets;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Settings.UnifiedConfig;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.AspNetCore.Mvc;
using Serilog;

namespace MediaTracker.Server.Infrastructure.Security;

public sealed class ApiKeyAuthMiddleware(RequestDelegate next)
{
    public async Task InvokeAsync(HttpContext context)
    {
        if (HttpMethods.IsOptions(context.Request.Method))
        {
            await next(context);
            return;
        }

        var path = context.Request.Path.Value ?? string.Empty;

        var assets = context.Request.Path.StartsWithSegments("/media-assets")
            || context.Request.Path.StartsWithSegments("/covers");
        if ((!assets && !path.StartsWith("/api/", StringComparison.OrdinalIgnoreCase))
            || context.Request.Path.StartsWithSegments("/api/docs"))
        {
            await next(context);
            return;
        }

        var settings = context.RequestServices.GetService<IUnifiedSettingsService>();
        var authMode = context.RequestServices.GetService<RemoteIngressPolicy>()?.IsPublicRequest(context) == true
            ? AuthRequirementModes.Always
            : AuthRequirementModes.NormalizeOrDefault(settings?.Current?.Network?.AuthRequirementMode);
        var (isLoopback, _) = ClassifyClientNetwork(context);
        var isLocalDesktop = isLoopback && IsLoopbackHost(context.Request.Host.Host);

        if (ApiEndpointScopes.RequiresLocalDesktop(path) && !isLocalDesktop)
        {
            await ReturnProblemAsync(context, StatusCodes.Status403Forbidden, "Forbidden",
                "This endpoint requires a local desktop connection.");
            return;
        }

        var authHeader = context.Request.Headers.Authorization.ToString();
        var apiKeyHeader = context.Request.Headers["X-Api-Key"].ToString();
        var token = ExtractToken(authHeader, apiKeyHeader);
        var hasAuthHeader = !string.IsNullOrWhiteSpace(authHeader) || !string.IsNullOrWhiteSpace(apiKeyHeader);

        if (!hasAuthHeader)
        {
            if (IsTokenRequired(context, authMode) || (isLoopback && !isLocalDesktop) ||
                (!isLocalDesktop && ApiEndpointScopes.RequiresAdministrator(path)))
            {
                await ReturnProblemAsync(
                    context,
                    StatusCodes.Status401Unauthorized,
                    "Unauthorized",
                    "API token is required for this request.");
                return;
            }

            await next(context);
            return;
        }

        if (string.IsNullOrEmpty(token))
        {
            await ReturnProblemAsync(
                context,
                StatusCodes.Status401Unauthorized,
                "Unauthorized",
                "API token is invalid.");
            return;
        }

        var tokenHash = ApiTokenHelper.ComputeHash(token);
        // A job stream can stay open for hours. Release its SQLite lease after
        // authentication while ordinary requests keep sharing their scoped context.
        ApiToken? apiToken;
        using (var lookup = context.Request.Path.StartsWithSegments("/api/jobs/stream")
            ? context.RequestServices.CreateScope()
            : null)
        {
            var db = (lookup?.ServiceProvider ?? context.RequestServices).GetRequiredService<AppDbContext>();
            apiToken = await db.GetApiTokenByHashAsync(tokenHash, context.RequestAborted);
        }

        if (apiToken is null || apiToken.ExpiresAt is { } exp && exp <= DateTime.UtcNow)
        {
            await ReturnProblemAsync(
                context,
                StatusCodes.Status401Unauthorized,
                "Unauthorized",
                "Invalid or expired API token.");
            return;
        }

        if (!ApiEndpointScopes.IsTokenAllowed(apiToken, context.Request.Method, path, out var denialReason))
        {
            await ReturnProblemAsync(
                context,
                StatusCodes.Status403Forbidden,
                "Forbidden",
                denialReason ?? "API token does not have permission for this action.");
            return;
        }

        // Update LastUsedAt in background if more than 1 minute has elapsed
        if (!apiToken.LastUsedAt.HasValue || (DateTime.UtcNow - apiToken.LastUsedAt.Value) > TimeSpan.FromMinutes(1))
        {
            var scopeFactory = context.RequestServices.GetRequiredService<IServiceScopeFactory>();
            var tokenId = apiToken.Id;
            _ = Task.Run(async () =>
            {
                try
                {
                    using var scope = scopeFactory.CreateScope();
                    var scopeDb = scope.ServiceProvider.GetRequiredService<AppDbContext>();
                    await scopeDb.UpdateApiTokenLastUsedAsync(tokenId, DateTime.UtcNow);
                }
                catch (Exception ex)
                {
                    Log.Warning(ex, "Failed to update LastUsedAt for API token {TokenId}", tokenId);
                }
            });
        }

        await next(context);
    }

    public static bool IsTokenRequired(HttpContext context, string authMode)
    {
        var normalizedMode = AuthRequirementModes.NormalizeOrDefault(authMode);
        if (normalizedMode == AuthRequirementModes.Disabled)
        {
            return false;
        }

        if (normalizedMode == AuthRequirementModes.Always)
        {
            return true;
        }

        var (isLoopback, isPrivateOrLan) = ClassifyClientNetwork(context);
        return normalizedMode switch
        {
            AuthRequirementModes.PublicIpOnly => !(isLoopback || isPrivateOrLan),
            AuthRequirementModes.ExternalOnly => !isLoopback,
            _ => !(isLoopback || isPrivateOrLan),
        };
    }

    public static (bool IsLoopback, bool IsPrivateOrLan) ClassifyClientNetwork(HttpContext context)
    {
        // The framework populates RemoteIpAddress for explicitly trusted proxies.
        // Leftover forwarding headers must never grant the caller a more trusted identity.
        if (context.Request.Headers.ContainsKey("X-Forwarded-For")
            || context.Request.Headers.ContainsKey("X-Real-IP")
            || context.Request.Headers.ContainsKey("Forwarded"))
        {
            return (false, false);
        }

        var remoteIp = NormalizeIp(context.Connection.RemoteIpAddress);
        return remoteIp is null ? (false, false) : (IsLoopbackAddress(remoteIp), IsPrivateOrLanAddress(remoteIp));
    }

    private static IPAddress? NormalizeIp(IPAddress? address) =>
        address is not null && address.IsIPv4MappedToIPv6 ? address.MapToIPv4() : address;

    private static bool IsLoopbackAddress(IPAddress address) => IPAddress.IsLoopback(address);

    internal static bool IsLocalDesktopRequest(HttpContext context) =>
        ClassifyClientNetwork(context).IsLoopback && IsLoopbackHost(context.Request.Host.Host);

    private static bool IsLoopbackHost(string host) =>
        host.Equals("localhost", StringComparison.OrdinalIgnoreCase) ||
        (IPAddress.TryParse(host, out var address) && IsLoopbackAddress(NormalizeIp(address)!));

    private static bool IsPrivateOrLanAddress(IPAddress address)
    {
        if (IPAddress.IsLoopback(address))
        {
            return true;
        }

        if (address.AddressFamily == AddressFamily.InterNetwork)
        {
            Span<byte> bytes = stackalloc byte[4];
            if (!address.TryWriteBytes(bytes, out _))
            {
                return false;
            }

            return bytes[0] == 10
                || (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31)
                || (bytes[0] == 192 && bytes[1] == 168)
                || (bytes[0] == 169 && bytes[1] == 254);
        }

        if (address.AddressFamily == AddressFamily.InterNetworkV6)
        {
            if (address.IsIPv6LinkLocal)
            {
                return true;
            }

            Span<byte> bytes = stackalloc byte[16];
            return address.TryWriteBytes(bytes, out _) && (bytes[0] & 0xFE) == 0xFC;
        }

        return false;
    }

    private static string? ExtractToken(string authHeader, string apiKeyHeader)
    {
        if (!string.IsNullOrWhiteSpace(authHeader))
        {
            const string bearerPrefix = "Bearer ";
            return authHeader.StartsWith(bearerPrefix, StringComparison.OrdinalIgnoreCase)
                ? authHeader[bearerPrefix.Length..].Trim()
                : authHeader.Trim();
        }

        return !string.IsNullOrWhiteSpace(apiKeyHeader) ? apiKeyHeader.Trim() : null;
    }

    private static async Task ReturnProblemAsync(HttpContext context, int statusCode, string title, string detail)
    {
        context.Response.StatusCode = statusCode;
        context.Response.ContentType = "application/problem+json; charset=utf-8";
        var problem = new ProblemDetails
        {
            Status = statusCode,
            Title = title,
            Detail = detail,
        };
        await context.Response.WriteAsJsonAsync(problem, AppJsonSerializerContext.Default.ProblemDetails);
    }
}
