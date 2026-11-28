using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Settings.UnifiedConfig;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;

namespace MediaTracker.Server.Features.Settings.ApiTokens;

public interface IGetApiTokensHandler
{
    Task<Result<IReadOnlyList<ApiTokenDto>>> HandleAsync(CancellationToken ct);
    Task<Result<ApiTokensResponse>> HandleWithPolicyAsync(CancellationToken ct);
}

public sealed class GetApiTokensHandler(
    AppDbContext db,
    IUnifiedSettingsService? unifiedSettings = null) : IGetApiTokensHandler
{
    public async Task<Result<IReadOnlyList<ApiTokenDto>>> HandleAsync(CancellationToken ct)
    {
        var tokens = await db.GetAllApiTokensAsync(ct);
        var dtos = tokens.Select(ApiTokenDto.FromEntity).ToList();
        return Result<IReadOnlyList<ApiTokenDto>>.Success(dtos);
    }

    public async Task<Result<ApiTokensResponse>> HandleWithPolicyAsync(CancellationToken ct)
    {
        var tokensResult = await HandleAsync(ct);
        var mode = AuthRequirementModes.NormalizeOrDefault(unifiedSettings?.Current?.Network?.AuthRequirementMode);
        return Result<ApiTokensResponse>.Success(new ApiTokensResponse(mode, tokensResult.Value!));
    }
}
