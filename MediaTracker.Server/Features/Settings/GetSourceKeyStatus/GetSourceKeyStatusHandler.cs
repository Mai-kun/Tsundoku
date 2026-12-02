using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Settings.SaveSourceKey;
using MediaTracker.Server.Features.System.GetSources;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

namespace MediaTracker.Server.Features.Settings.GetSourceKeyStatus;

public sealed record GetSourceKeyStatusQuery(string SourceId);

/// <summary>
/// Reports whether a credential is stored for a source without ever returning
/// the secret itself (only the masked form). Import-only sources (MangaLib)
/// have no provider entry, so the sources list endpoint cannot carry this.
/// </summary>
public interface IGetSourceKeyStatusHandler
{
    Task<Result<SaveSourceKeyResponse>> HandleAsync(GetSourceKeyStatusQuery query, CancellationToken ct);
}

public sealed class GetSourceKeyStatusHandler(
    IOptions<ExternalApiOptions> options,
    IServiceScopeFactory? scopeFactory = null,
    IHttpClientFactory? httpClientFactory = null)
    : IGetSourceKeyStatusHandler
{
    public async Task<Result<SaveSourceKeyResponse>> HandleAsync(GetSourceKeyStatusQuery query, CancellationToken ct)
    {
        var normalizedId = query.SourceId.Trim().ToLowerInvariant();
        if (scopeFactory is not null
            && normalizedId == ImportOnlyKeySources.SimklSession
            && string.IsNullOrWhiteSpace(options.Value.SimklUserToken))
        {
            await BrowserSessionDetector.TryAutoDetectAndBindSimklSessionAsync(options, scopeFactory, ct);
        }

        var key = options.Value.GetKey(normalizedId) ?? string.Empty;
        long? userId = null;
        if (normalizedId is ImportOnlyKeySources.MangaLib or "sociallib")
        {
            if (string.IsNullOrWhiteSpace(key))
            {
                var siblingId = normalizedId == ImportOnlyKeySources.MangaLib ? "sociallib" : ImportOnlyKeySources.MangaLib;
                key = options.Value.GetKey(siblingId) ?? string.Empty;
            }
            if (!string.IsNullOrWhiteSpace(key))
            {
                userId = BrowserSessionDetector.TryExtractUserIdFromJwt(key);
                if (userId is not > 0 && httpClientFactory is not null)
                {
                    userId = await BrowserSessionDetector.ResolveSocialLibUserIdAsync(
                        httpClientFactory.CreateClient("Import"), key, ct);
                }
            }
        }

        var hasKey = !string.IsNullOrWhiteSpace(key);
        return Result<SaveSourceKeyResponse>.Success(
            new SaveSourceKeyResponse(true, hasKey, ApiKeyMask.Mask(key), userId));
    }
}
