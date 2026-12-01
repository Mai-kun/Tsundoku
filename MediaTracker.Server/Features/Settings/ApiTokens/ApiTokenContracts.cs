using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.Security;

namespace MediaTracker.Server.Features.Settings.ApiTokens;

public sealed record ApiTokenDto(
    Guid Id,
    string Name,
    string TokenPrefix,
    DateTime CreatedAt,
    DateTime? LastUsedAt,
    DateTime? ExpiresAt,
    bool CanRead,
    bool CanWrite,
    bool CanDelete,
    string EndpointRuleMode,
    IReadOnlyList<string> EndpointScopes)
{
    public static ApiTokenDto FromEntity(ApiToken token) => new(
        token.Id,
        token.Name,
        token.TokenPrefix,
        token.CreatedAt,
        token.LastUsedAt,
        token.ExpiresAt,
        token.CanRead,
        token.CanWrite,
        token.CanDelete,
        EndpointRuleModes.NormalizeOrDefault(token.EndpointRuleMode),
        ApiEndpointScopes.ParseScopes(token.EndpointScopesJson));
}

public sealed record ApiTokensResponse(
    string AuthRequirementMode,
    IReadOnlyList<ApiTokenDto> Tokens);

public sealed record CreateApiTokenRequest(
    string Name,
    int? ExpiresInDays,
    bool CanRead = true,
    bool CanWrite = true,
    bool CanDelete = true,
    string EndpointRuleMode = "all",
    IReadOnlyList<string>? EndpointScopes = null);

public sealed record UpdateApiTokenRequest(
    string Name,
    bool CanRead = true,
    bool CanWrite = true,
    bool CanDelete = true,
    string EndpointRuleMode = "all",
    IReadOnlyList<string>? EndpointScopes = null);

public sealed record CreatedApiTokenResponse(
    Guid Id,
    string Name,
    string TokenPrefix,
    string RawToken,
    bool CanRead,
    bool CanWrite,
    bool CanDelete,
    string EndpointRuleMode,
    IReadOnlyList<string> EndpointScopes);

public sealed record AuthPolicyDto(string AuthRequirementMode);
