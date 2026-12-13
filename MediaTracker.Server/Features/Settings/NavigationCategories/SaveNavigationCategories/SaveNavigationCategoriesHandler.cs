using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Settings.UnifiedConfig;

namespace MediaTracker.Server.Features.Settings.NavigationCategories;

public sealed record SaveNavigationCategoriesCommand(PromotedSubcategory[] Categories);

public interface ISaveNavigationCategoriesHandler
{
    Task<Result<PromotedSubcategory[]>> HandleAsync(SaveNavigationCategoriesCommand command, CancellationToken ct);
}

/// <summary>
/// Сохраняет полный список вынесенных категорий навигации (клиент присылает итоговый список:
/// добавление/удаление/порядок — одна запись) и сразу накатывает снимок в сервис: SQL-фильтры
/// списков и статистики, сайдбар и «Книги» перестраиваются на лету, без рестарта.
/// </summary>
public sealed class SaveNavigationCategoriesHandler(IUnifiedSettingsService store) : ISaveNavigationCategoriesHandler
{
    public async Task<Result<PromotedSubcategory[]>> HandleAsync(
        SaveNavigationCategoriesCommand command,
        CancellationToken ct)
    {
        var (categories, error) = PromotedSubcategory.NormalizeList(command.Categories ?? []);
        if (error is not null)
        {
            return Result<PromotedSubcategory[]>.Failure(Domain.Common.Error.Validation(error));
        }

        var saved = await store.MutateAsync(config =>
        {
            config.SourcesAndSearch.PromotedSubcategories = [.. categories];
            return null;
        }, ct);
        return saved.IsSuccess
            ? Result<PromotedSubcategory[]>.Success(categories)
            : Result<PromotedSubcategory[]>.Failure(saved.Error!);
    }
}
