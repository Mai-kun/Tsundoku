using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;

namespace MediaTracker.Server.Features.Settings.ApiTokens;

public interface IUpdateApiTokenHandler
{
    Task<Result<ApiTokenDto>> HandleAsync(Guid id, UpdateApiTokenRequest request, CancellationToken ct);
}

public sealed class UpdateApiTokenHandler(AppDbContext db) : IUpdateApiTokenHandler
{
    public async Task<Result<ApiTokenDto>> HandleAsync(Guid id, UpdateApiTokenRequest request, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(request.Name))
        {
            return Result<ApiTokenDto>.Failure(Error.Validation("Token name is required."));
        }

        var trimmedName = request.Name.Trim();
        if (trimmedName.Length > 100)
        {
            return Result<ApiTokenDto>.Failure(Error.Validation("Token name must not exceed 100 characters."));
        }

        if (!EndpointRuleModes.IsValid(request.EndpointRuleMode))
        {
            return Result<ApiTokenDto>.Failure(Error.Validation(
                $"endpointRuleMode must be one of: {string.Join(", ", EndpointRuleModes.Supported)}."));
        }

        var (normalizedScopes, scopeError) = ApiEndpointScopes.NormalizeScopes(request.EndpointScopes);
        if (scopeError is not null)
        {
            return Result<ApiTokenDto>.Failure(Error.Validation(scopeError));
        }

        var updated = await db.UpdateApiTokenAsync(
            id, trimmedName, request.CanRead, request.CanWrite, request.CanDelete,
            EndpointRuleModes.NormalizeOrDefault(request.EndpointRuleMode),
            ApiEndpointScopes.SerializeScopes(normalizedScopes), ct);
        return updated is null
            ? Result<ApiTokenDto>.Failure(Error.NotFound("API token not found."))
            : Result<ApiTokenDto>.Success(ApiTokenDto.FromEntity(updated));
    }
}
