using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.System.GetSources;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;
using Microsoft.Extensions.Options;

namespace MediaTracker.Server.Features.Settings.SaveSourceKey;

public sealed record SaveSourceKeyCommand(string SourceId, string? ApiKey);

public sealed record SaveSourceKeyResponse(bool Success, bool HasKey, string? MaskedKey, long? UserId = null);

public interface ISaveSourceKeyHandler
{
    Task<Result<SaveSourceKeyResponse>> HandleAsync(SaveSourceKeyCommand command, CancellationToken ct);
}

/// <summary>Stores a provider key encrypted and pushes it into the live options so it applies at once.</summary>
public sealed class SaveSourceKeyHandler(
    AppDbContext db,
    IEncryptionService encryption,
    IOptions<ExternalApiOptions> options,
    IEnumerable<IMetadataProvider> providers,
    IHttpClientFactory? httpClientFactory = null) : ISaveSourceKeyHandler
{
    public async Task<Result<SaveSourceKeyResponse>> HandleAsync(
        SaveSourceKeyCommand command,
        CancellationToken ct)
    {
        var normalizedId = command.SourceId.Trim().ToLowerInvariant();
        var provider = providers.FirstOrDefault(p =>
            p.Id.Equals(normalizedId, StringComparison.OrdinalIgnoreCase));

        // Optional-key providers (Steam) may still store a key; import-only sources (MangaLib's
        // user Bearer token) have no provider but go through the same encrypted storage.
        var accepted = provider is not null && (provider.RequiresApiKey || provider.OptionalApiKey);
        if (!accepted && !ImportOnlyKeySources.AcceptsKey(normalizedId))
        {
            return Result<SaveSourceKeyResponse>.Failure(
                Error.Validation($"Source '{command.SourceId}' does not accept an API key."));
        }

        var key = command.ApiKey?.Trim() ?? string.Empty;
        var encrypted = string.IsNullOrEmpty(key) ? string.Empty : encryption.Encrypt(key);

        await AppSettingStore.SetAsync(db, $"ApiKey_{normalizedId}", encrypted, ct);
        options.Value.SetKey(normalizedId, key);

        // Keep "sociallib" (Sources tab) and "mangalib" (Import panel) synchronized.
        long? userId = null;
        if (normalizedId is ImportOnlyKeySources.MangaLib or "sociallib")
        {
            var siblingId = normalizedId == ImportOnlyKeySources.MangaLib ? "sociallib" : ImportOnlyKeySources.MangaLib;
            await AppSettingStore.SetAsync(db, $"ApiKey_{siblingId}", encrypted, ct);
            options.Value.SetKey(siblingId, key);
            if (!string.IsNullOrEmpty(key))
            {
                userId = BrowserSessionDetector.TryExtractUserIdFromJwt(key);
                if (userId is not > 0 && httpClientFactory is not null)
                {
                    userId = await BrowserSessionDetector.ResolveSocialLibUserIdAsync(
                        httpClientFactory.CreateClient("Import"), key, ct);
                }
            }
        }

        return Result<SaveSourceKeyResponse>.Success(
            new SaveSourceKeyResponse(true, !string.IsNullOrEmpty(key), ApiKeyMask.Mask(key), userId));
    }
}
