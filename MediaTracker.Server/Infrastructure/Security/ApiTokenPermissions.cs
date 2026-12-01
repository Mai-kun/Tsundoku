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
    ];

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

        // Prevent privilege escalation: only tokens with full write access to 'settings' can manage tokens/auth/unified config.
        if (PrivilegedSettingsPrefixes.Any(prefix => MatchesPrefix(path, prefix)))
        {
            var hasSettingsAccess = ruleMode switch
            {
                EndpointRuleModes.All => true,
                EndpointRuleModes.AllowList => scopes.Any(s => string.Equals(s, "settings", StringComparison.OrdinalIgnoreCase)),
                EndpointRuleModes.DenyList => !scopes.Any(s =>
                    string.Equals(s, "settings", StringComparison.OrdinalIgnoreCase)
                    || PrivilegedSettingsPrefixes.Any(p => MatchesPrefix(p, s))),
                _ => false,
            };

            if (!token.CanWrite || !hasSettingsAccess)
            {
                denialReason = "Token requires full write access to 'settings' scope for token and security policy management.";
                return false;
            }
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
