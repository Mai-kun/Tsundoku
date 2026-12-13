using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Settings.UnifiedConfig;

namespace MediaTracker.Server.Features.Settings.SaveSourcePriority;

public sealed record SaveSourcePriorityCommand(Dictionary<string, string[]> Priority);

public interface ISaveSourcePriorityHandler
{
    Task<Result<Dictionary<string, string[]>>> HandleAsync(
        SaveSourcePriorityCommand command,
        CancellationToken ct);
}

public sealed class SaveSourcePriorityHandler(IUnifiedSettingsService store) : ISaveSourcePriorityHandler
{
    public async Task<Result<Dictionary<string, string[]>>> HandleAsync(
        SaveSourcePriorityCommand command,
        CancellationToken ct)
    {
        if (command.Priority is null || command.Priority.Count == 0 ||
            command.Priority.Values.Any(list => list is null) ||
            command.Priority.Keys.Distinct(StringComparer.OrdinalIgnoreCase).Count() != command.Priority.Count)
        {
            return Result<Dictionary<string, string[]>>.Failure(
                Error.Validation("A source priority order is required."));
        }

        var saved = await store.MutateAsync(config =>
        {
            config.SourcesAndSearch.SourcePriorities = command.Priority.ToDictionary(
                pair => pair.Key, pair => pair.Value.ToList(), StringComparer.OrdinalIgnoreCase);
            return null;
        }, ct);
        return saved.IsSuccess
            ? Result<Dictionary<string, string[]>>.Success(command.Priority)
            : Result<Dictionary<string, string[]>>.Failure(saved.Error!);
    }
}
