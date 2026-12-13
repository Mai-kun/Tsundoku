using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.System.GetSources;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using MediaTracker.Server.Features.Settings.UnifiedConfig;

namespace MediaTracker.Server.Features.Settings.ProxySettings;

public sealed record SaveProxySettingsCommand(
    bool Enabled,
    string? ProxyUrl,
    string? Username,
    string? Password,
    string[] ProxiedSources);

public sealed record SaveProxySettingsResponse(
    bool Success,
    bool Enabled,
    bool HasPassword,
    string? MaskedPassword,
    string[] ProxiedSources);

public interface ISaveProxySettingsHandler
{
    Task<Result<SaveProxySettingsResponse>> HandleAsync(SaveProxySettingsCommand command, CancellationToken ct);
}

/// <summary>
/// Сохраняет настройки прокси (пароль шифротекстом в блобе настроек) и сразу накатывает свежий
/// снимок в <see cref="IProxySettingsService"/>: клиенты провайдеров и обложек подхватывают
/// конфигурацию на следующем запросе — без рестарта сервера.
/// </summary>
public sealed class SaveProxySettingsHandler(
    IUnifiedSettingsService store,
    IProxySettingsService proxySettings) : ISaveProxySettingsHandler
{
    public async Task<Result<SaveProxySettingsResponse>> HandleAsync(
        SaveProxySettingsCommand command,
        CancellationToken ct)
    {
        var (snapshot, error) = ProxySettingsSnapshot.Build(
            command.Enabled, command.ProxyUrl, command.Username, command.Password, command.ProxiedSources ?? []);
        if (error is not null) return Result<SaveProxySettingsResponse>.Failure(Error.Validation(error));

        // null leaves the ciphertext unchanged, an empty password explicitly clears it.
        string? masked = null;
        var saved = await store.MutateAsync(config =>
        {
            var password = command.Password is null ? proxySettings.Current.Password : snapshot.Password;
            masked = password is null ? null : ApiKeyMask.Mask(password);
            config.Network.ProxyUrl = snapshot.ProxyUri?.ToString() ?? string.Empty;
            config.Network.ProxyUsername = snapshot.Username;
            config.Network.ProxyEnabled = snapshot.Enabled;
            config.Network.ProxiedSources = [.. snapshot.ProxiedSources];
            return null;
        }, ct, new LegacySettingsWrite
        {
            ProxyPassword = command.Password is null ? null : snapshot.Password ?? string.Empty,
        });

        return saved.IsSuccess
            ? Result<SaveProxySettingsResponse>.Success(new SaveProxySettingsResponse(
                true, snapshot.Enabled, masked is not null, masked, [.. snapshot.ProxiedSources]))
            : Result<SaveProxySettingsResponse>.Failure(saved.Error!);
    }
}
