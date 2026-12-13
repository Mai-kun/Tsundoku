using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Settings.UnifiedConfig;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;

namespace MediaTracker.Server.Features.Settings.ProxySettings;

public sealed record ToggleSourceProxyCommand(string SourceId, bool Proxied);

/// <summary>Тело запроса: id источника приходит из маршрута.</summary>
public sealed record ToggleSourceProxyRequest(bool Proxied);

public sealed record ToggleSourceProxyResponse(
    bool Success,
    bool IsProxied,
    string[] ProxiedSources);

public interface IToggleSourceProxyHandler
{
    Task<Result<ToggleSourceProxyResponse>> HandleAsync(ToggleSourceProxyCommand command, CancellationToken ct);
}

/// <summary>
/// Переключает конкретный источник на прокси одним кликом с карточки источника. Блокирует
/// включение, пока прокси не настроен (нет адреса при выключенном мастере) — иначе тумблер
/// создавал бы иллюзию работы. Снимок обновляется сразу: следующий же запрос источника
/// уходит через прокси, рестарт не нужен.
/// </summary>
public sealed class ToggleSourceProxyHandler(IUnifiedSettingsService store) : IToggleSourceProxyHandler
{
    public async Task<Result<ToggleSourceProxyResponse>> HandleAsync(
        ToggleSourceProxyCommand command,
        CancellationToken ct)
    {
        var normalizedId = command.SourceId.Trim().ToLowerInvariant();
        var knownId = MetadataSourceRegistry.All
            .Select(descriptor => descriptor.Id)
            .FirstOrDefault(id => id.Equals(normalizedId, StringComparison.OrdinalIgnoreCase));
        if (knownId is null || knownId.Equals("offline", StringComparison.OrdinalIgnoreCase))
        {
            return Result<ToggleSourceProxyResponse>.Failure(
                Error.NotFound($"Source '{command.SourceId}' cannot be routed through a proxy."));
        }

        var saved = await store.MutateAsync(config =>
        {
            var network = config.Network;
            if (command.Proxied && string.IsNullOrWhiteSpace(network.ProxyUrl))
                return "Configure the proxy URL before routing sources through it.";

            var sources = network.ProxiedSources.ToHashSet(StringComparer.OrdinalIgnoreCase);
            if (command.Proxied) sources.Add(knownId);
            else sources.Remove(knownId);
            network.ProxiedSources = [.. sources];
            return null;
        }, ct);

        return saved.TryGetValue(out var result)
            ? Result<ToggleSourceProxyResponse>.Success(new ToggleSourceProxyResponse(
                true, command.Proxied, [.. result.Network.ProxiedSources]))
            : Result<ToggleSourceProxyResponse>.Failure(saved.Error!);
    }
}
