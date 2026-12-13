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
        var siblingId = normalizedId switch
        {
            ImportOnlyKeySources.MangaLib => "sociallib",
            "sociallib" => ImportOnlyKeySources.MangaLib,
            _ => null,
        };
        var live = options.Value;
        await live.KeyWrites.WaitAsync(ct);
        try
        {
            var encrypted = string.IsNullOrEmpty(key) ? string.Empty : encryption.Encrypt(key);
            var updates = new Dictionary<string, string> { [$"ApiKey_{normalizedId}"] = encrypted };
            if (siblingId is not null) updates[$"ApiKey_{siblingId}"] = encrypted;
            await AppSettingStore.SetManyAsync(db, updates, ct);
            live.SetKey(normalizedId, key);
            if (siblingId is not null) live.SetKey(siblingId, key);
        }
        finally
        {
            live.KeyWrites.Release();
        }

        long? userId = null;
        if (siblingId is not null)
        {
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
