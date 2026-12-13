using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Settings.UnifiedConfig;

namespace MediaTracker.Server.Features.Settings.ToggleSource;

public sealed record ToggleSourceCommand(string SourceId, bool Enabled);

public sealed record ToggleSourceResponse(bool Success, bool IsEnabled);

public interface IToggleSourceHandler
{
    Task<Result<ToggleSourceResponse>> HandleAsync(ToggleSourceCommand command, CancellationToken ct);
}

/// <summary>Enables or disables a source in the cascade the aggregator walks.</summary>
public sealed class ToggleSourceHandler(IUnifiedSettingsService store) : IToggleSourceHandler
{
    public async Task<Result<ToggleSourceResponse>> HandleAsync(
        ToggleSourceCommand command,
        CancellationToken ct)
    {
        var id = SettingsJsoncStore.SourceKey(command.SourceId);
        var saved = await store.MutateAsync(config =>
        {
            var enabled = config.SourcesAndSearch.EnabledSources;
            foreach (var alias in enabled.Keys.Where(key => SettingsJsoncStore.SourceKey(key) == id).ToArray())
                enabled.Remove(alias);
            enabled[id] = command.Enabled;
            return null;
        }, ct);
        return saved.IsSuccess
            ? Result<ToggleSourceResponse>.Success(new ToggleSourceResponse(true, command.Enabled))
            : Result<ToggleSourceResponse>.Failure(saved.Error!);
    }
}
