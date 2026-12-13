using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Settings.UnifiedConfig;

namespace MediaTracker.Server.Features.Settings.SaveCategoryOrder;

public sealed record SaveCategoryOrderCommand(string[] Order);

public interface ISaveCategoryOrderHandler
{
    Task<Result<string[]>> HandleAsync(SaveCategoryOrderCommand command, CancellationToken ct);
}

public sealed class SaveCategoryOrderHandler(IUnifiedSettingsService store) : ISaveCategoryOrderHandler
{
    public async Task<Result<string[]>> HandleAsync(SaveCategoryOrderCommand command, CancellationToken ct)
    {
        if (command.Order is null || command.Order.Length == 0)
        {
            return Result<string[]>.Failure(Error.Validation("A category order is required."));
        }

        var saved = await store.MutateAsync(config =>
        {
            config.SourcesAndSearch.CategoryOrder = [.. command.Order];
            return null;
        }, ct);
        return saved.IsSuccess
            ? Result<string[]>.Success(command.Order)
            : Result<string[]>.Failure(saved.Error!);
    }
}
