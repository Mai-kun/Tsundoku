using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Infrastructure.Security;

public static class AuthRequirementModes
{
    public const string Disabled = "disabled";
    public const string PublicIpOnly = "public_ip_only";
    public const string ExternalOnly = "external_only";
    public const string Always = "always";

    public static readonly string[] All = [Disabled, PublicIpOnly, ExternalOnly, Always];

    public static bool IsValid(string? mode) =>
        !string.IsNullOrWhiteSpace(mode) && All.Contains(mode, StringComparer.OrdinalIgnoreCase);

    public static string NormalizeOrDefault(string? mode) =>
        All.FirstOrDefault(m => string.Equals(m, mode, StringComparison.OrdinalIgnoreCase)) ?? PublicIpOnly;
}

public static class EndpointRuleModes
{
    public const string All = "all";
    public const string AllowList = "allow_list";
    public const string DenyList = "deny_list";

    public static readonly string[] Supported = [All, AllowList, DenyList];

    public static bool IsValid(string? mode) =>
        !string.IsNullOrWhiteSpace(mode) && Supported.Contains(mode, StringComparer.OrdinalIgnoreCase);

    public static string NormalizeOrDefault(string? mode) =>
        Supported.FirstOrDefault(m => string.Equals(m, mode, StringComparison.OrdinalIgnoreCase)) ?? All;
}

public static class ApiEndpointScopes
{
    private static readonly Dictionary<string, string[]> CanonicalPrefixes = new(StringComparer.OrdinalIgnoreCase)
    {
        ["media"] = ["/api/media", "/media-assets", "/covers"],
        ["seasons"] = ["/api/seasons"],
        ["lists"] = ["/api/lists"],
        ["goals"] = ["/api/goals"],
        ["calendar"] = ["/api/calendar", "/api/media/calendar"],
        ["history"] = ["/api/history"],
        ["external"] = ["/api/external"],
        ["jobs"] = ["/api/jobs"],
        ["settings"] = ["/api/settings"],
        ["system"] = ["/api/system", "/api/logs"],
    };

    private static readonly string[] PrivilegedSettingsPrefixes =
    [
        "/api/settings/api-tokens",
        "/api/settings/tokens",
        "/api/settings/auth-policy",
        "/api/settings/unified",
        "/api/settings/backup",
        "/api/settings/storage",
        "/api/settings/proxy",
        "/api/settings/update/apply",
        "/api/system/updates/apply",
        "/api/system/shutdown",
        "/api/logs/latest",
        "/api/logs/telemetry",
    ];

    internal static bool RequiresAdministrator(string path) =>
        PrivilegedSettingsPrefixes.Any(prefix => MatchesPrefix(path, prefix)) ||
        (MatchesPrefix(path, "/api/settings/sources") && path.TrimEnd('/').EndsWith("/key", StringComparison.OrdinalIgnoreCase));

    internal static bool RequiresLocalDesktop(string path) =>
        MatchesPrefix(path, "/api/system/open-ui") || MatchesPrefix(path, "/api/system/open-logs") ||
        MatchesPrefix(path, "/api/system/open-data-dir") || MatchesPrefix(path, "/api/system/reveal-in-explorer") ||
        (MatchesPrefix(path, "/api/media") && path.Contains("/files/", StringComparison.OrdinalIgnoreCase) &&
            path.TrimEnd('/').EndsWith("/open", StringComparison.OrdinalIgnoreCase)) ||
        (MatchesPrefix(path, "/api/settings/sources") &&
            (path.TrimEnd('/').EndsWith("/detect-token", StringComparison.OrdinalIgnoreCase) ||
             path.TrimEnd('/').EndsWith("/open-login", StringComparison.OrdinalIgnoreCase)));

    public static (List<string> Normalized, string? Error) NormalizeScopes(IEnumerable<string>? scopes)
    {
        var result = new List<string>();
        if (scopes is null)
        {
            return (result, null);
        }

        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var raw in scopes)
        {
            var trimmed = raw?.Trim();
            if (string.IsNullOrEmpty(trimmed))
            {
                continue;
            }

            string normalized;
            if (CanonicalPrefixes.Keys.FirstOrDefault(k => string.Equals(k, trimmed, StringComparison.OrdinalIgnoreCase)) is { } canonical)
            {
                normalized = canonical;
            }
            else if (trimmed.StartsWith("/api/", StringComparison.OrdinalIgnoreCase))
            {
                normalized = trimmed.Length > 5 ? trimmed.TrimEnd('/') : trimmed;
            }
            else
            {
                return ([], $"Unknown endpoint scope '{trimmed}'. Use a canonical scope ({string.Join(", ", CanonicalPrefixes.Keys)}) or a path prefix starting with '/api/'.");
            }

            if (seen.Add(normalized))
            {
                result.Add(normalized);
            }
        }

        return (result, null);
    }

    public static List<string> ParseScopes(string? json)
    {
        if (string.IsNullOrWhiteSpace(json))
        {
            return [];
        }

        try
        {
            return JsonSerializer.Deserialize(json, AppJsonSerializerContext.Default.ListString) ?? [];
        }
        catch (JsonException)
        {
            return [];
        }
    }

    public static string SerializeScopes(IReadOnlyList<string> scopes) =>
        JsonSerializer.Serialize(scopes, AppJsonSerializerContext.Default.IReadOnlyListString);

    public static bool MatchesScope(string path, string scopeOrPrefix)
    {
        if (CanonicalPrefixes.TryGetValue(scopeOrPrefix, out var prefixes))
        {
            return prefixes.Any(prefix => MatchesPrefix(path, prefix));
        }

        return MatchesPrefix(path, scopeOrPrefix);
    }

    public static bool IsTokenAllowed(ApiToken token, string httpMethod, string path, out string? denialReason)
    {
        if (HttpMethods.IsGet(httpMethod) || HttpMethods.IsHead(httpMethod) || HttpMethods.IsOptions(httpMethod))
        {
            if (!token.CanRead)
            {
                denialReason = "Token lacks 'canRead' permission for read requests.";
                return false;
            }
        }
        else if (HttpMethods.IsPost(httpMethod) || HttpMethods.IsPut(httpMethod) || HttpMethods.IsPatch(httpMethod))
        {
            if (!token.CanWrite)
            {
                denialReason = "Token lacks 'canWrite' permission for write requests.";
                return false;
            }

            var route = path.TrimEnd('/');
            var cycle = route.StartsWith("/api/media/", StringComparison.OrdinalIgnoreCase)
                && route.Split('/') is ["", _, _, _, var resource, ..]
                && resource.Equals("cycles", StringComparison.OrdinalIgnoreCase);
            if (!token.CanRead && (cycle || route.Equals("/api/goals/preview", StringComparison.OrdinalIgnoreCase)))
            {
                denialReason = "Token lacks 'canRead' permission for this response.";
                return false;
            }
            if (cycle && !token.CanDelete && route.EndsWith("/remove", StringComparison.OrdinalIgnoreCase))
            {
                denialReason = "Token lacks 'canDelete' permission to remove a repeat.";
                return false;
            }
        }
        else if (HttpMethods.IsDelete(httpMethod))
        {
            if (!token.CanDelete)
            {
                denialReason = "Token lacks 'canDelete' permission for delete requests.";
                return false;
            }
        }
        else
        {
            denialReason = $"HTTP method '{httpMethod}' is not permitted.";
            return false;
        }

        var ruleMode = EndpointRuleModes.NormalizeOrDefault(token.EndpointRuleMode);
        var scopes = ParseScopes(token.EndpointScopesJson);

        // A delegated token must not mint a more powerful token or replace its own policy.
        if (RequiresAdministrator(path) &&
            (!token.CanRead || !token.CanWrite || !token.CanDelete || ruleMode != EndpointRuleModes.All))
        {
            denialReason = "This endpoint requires an unrestricted administrator token.";
            return false;
        }

        if (HttpMethods.IsPost(httpMethod) && !token.CanDelete &&
            (path.TrimEnd('/').Equals("/api/settings/reset", StringComparison.OrdinalIgnoreCase) ||
             path.TrimEnd('/').Equals("/api/settings/reset/selected-categories", StringComparison.OrdinalIgnoreCase)))
        {
            denialReason = "Token lacks 'canDelete' permission to reset library data.";
            return false;
        }

        if (ruleMode == EndpointRuleModes.AllowList && !scopes.Any(s => MatchesScope(path, s)))
        {
            denialReason = $"Endpoint '{path}' is not included in the token's allow_list scopes.";
            return false;
        }

        if (ruleMode == EndpointRuleModes.DenyList && scopes.Any(s => MatchesScope(path, s)))
        {
            denialReason = $"Endpoint '{path}' is blocked by the token's deny_list scopes.";
            return false;
        }

        denialReason = null;
        return true;
    }

    private static bool MatchesPrefix(string path, string prefix)
    {
        if (string.IsNullOrEmpty(path) || string.IsNullOrEmpty(prefix))
        {
            return false;
        }

        var cleanPrefix = prefix.Length > 1 ? prefix.TrimEnd('/') : prefix;
        if (path.Equals(cleanPrefix, StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        return path.StartsWith(cleanPrefix + "/", StringComparison.OrdinalIgnoreCase);
    }
}
