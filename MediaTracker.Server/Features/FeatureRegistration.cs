using FluentValidation;
using MediaTracker.Server.Features.External.EnrichMetadata;
using MediaTracker.Server.Features.External.GetExternalDetails;
using MediaTracker.Server.Features.External.GetExternalRelations;
using MediaTracker.Server.Features.External.GetGameAchievements;
using MediaTracker.Server.Features.External.GetGameRecommendations;
using MediaTracker.Server.Features.External.GetGameRelated;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.External.RelinkMedia;
using MediaTracker.Server.Features.External.SearchExternal;
using MediaTracker.Server.Features.External.TranslateText;
using MediaTracker.Server.Features.Goals;
using MediaTracker.Server.Features.History.ClearHistory;
using MediaTracker.Server.Features.History.DeleteHistoryEvent;
using MediaTracker.Server.Features.History.GetHistoryEvents;
using MediaTracker.Server.Features.Logs.ClientLog;
using MediaTracker.Server.Features.Lists;
using MediaTracker.Server.Features.Media.CreateMedia;
using MediaTracker.Server.Features.Media.DeleteMedia;
using MediaTracker.Server.Features.Media.GetMediaDetail;
using MediaTracker.Server.Features.Media.GetCreatorSummary;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.GetRecommendations;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.ManageAttachments;
using MediaTracker.Server.Features.Media.ManageCovers;
using MediaTracker.Server.Features.Media.PendingMatches;
using MediaTracker.Server.Features.Media.UpdateMedia;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Features.Media.UpdateProgress;
using MediaTracker.Server.Features.Media.UpdateStatus;
using MediaTracker.Server.Features.Seasons.UpdateSeasonProgress;
using MediaTracker.Server.Features.Settings.ApiTokens;
using MediaTracker.Server.Features.Settings.GetCategoryOrder;
using MediaTracker.Server.Features.Settings.GetSourceKeyStatus;
using MediaTracker.Server.Features.Settings.GetSourcePriority;
using MediaTracker.Server.Features.Settings.ProxySettings;
using MediaTracker.Server.Features.Settings.SaveCategoryOrder;
using MediaTracker.Server.Features.Settings.SaveSourceKey;
using MediaTracker.Server.Features.Settings.SaveSourcePriority;
using MediaTracker.Server.Features.Settings.ReadingSettings;
using MediaTracker.Server.Features.Settings.ResetData;
using MediaTracker.Server.Features.Settings.TestSource;
using MediaTracker.Server.Features.Settings.ToggleSource;
using MediaTracker.Server.Features.System.GetSources;

namespace MediaTracker.Server.Features;

/// <summary>
/// Registers every vertical slice. The list is explicit on purpose: a slice whose handler is not
/// registered fails at startup, not on the first request that happens to hit it.
/// </summary>
public static partial class FeatureRegistration
{
    public static IServiceCollection AddFeatures(this IServiceCollection services)
    {
        // Validators are registered by the generated AddGeneratedValidators (see MediaTracker.Generators),
        // replacing the reflection-based AddValidatorsFromAssemblyContaining.
        services.AddGeneratedValidators();

        // Media
        services.AddScoped<ListsService>();
        services.AddScoped<IGetMediaListHandler, GetMediaListHandler>();
        services.AddScoped<IGetMediaStatsHandler, GetMediaStatsHandler>();
        services.AddScoped<IGetMediaDetailHandler, GetMediaDetailHandler>();
        services.AddScoped<IGetCreatorSummaryHandler, GetCreatorSummaryHandler>();
        services.AddScoped<IGetRecommendationsHandler, GetRecommendationsHandler>();
        services.AddScoped<ICreateMediaHandler, CreateMediaHandler>();
        services.AddScoped<
            Features.Media.FindDuplicates.IFindDuplicatesHandler,
            Features.Media.FindDuplicates.FindDuplicatesHandler>();
        services.AddScoped<IUpdateMediaHandler, UpdateMediaHandler>();
        services.AddScoped<IUpdateStatusHandler, UpdateStatusHandler>();
        services.AddScoped<CycleService>();
        services.AddScoped<CycleChronicleService>();
        services.AddScoped<CycleStatsService>();
        services.AddScoped<IUpdateProgressHandler, UpdateProgressHandler>();
        services.AddScoped<IDeleteMediaHandler, DeleteMediaHandler>();
        services.AddScoped<ICoverManager, CoverManager>();
        services.AddScoped<IAttachmentManager, AttachmentManager>();
        services.AddScoped<ImportMediaHandler>();
        services.AddScoped<IGetPendingMatchesHandler, GetPendingMatchesHandler>();
        services.AddScoped<IResolveMatchHandler, ResolveMatchHandler>();
        services.AddScoped<IResolveAllByPriorityHandler, ResolveAllByPriorityHandler>();
        services.AddScoped<IDismissMatchHandler, DismissMatchHandler>();
        services.AddScoped<IDismissAllMatchesHandler, DismissAllMatchesHandler>();
        services.AddScoped<IMergeDuplicateHandler, MergeDuplicateHandler>();

        // Seasons
        services.AddScoped<IUpdateSeasonProgressHandler, UpdateSeasonProgressHandler>();

        // Goals
        services.AddScoped<IGoalsHandler, GoalsHandler>();

        // External
        services.AddScoped<ISearchExternalHandler, SearchExternalHandler>();
        services.AddScoped<IGetExternalDetailsHandler, GetExternalDetailsHandler>();
        services.AddScoped<ITranslateTextHandler, TranslateTextHandler>();
        services.AddScoped<IGetGameAchievementsHandler, GetGameAchievementsHandler>();
        services.AddScoped<IGetGameRelatedHandler, GetGameRelatedHandler>();
        services.AddScoped<IGetGameRecommendationsHandler, GetGameRecommendationsHandler>();
        services.AddScoped<IGetExternalRelationsHandler, GetExternalRelationsHandler>();
        services.AddScoped<IRefreshMetadataHandler, RefreshMetadataHandler>();
        services.AddScoped<IRelinkMediaHandler, RelinkMediaHandler>();
        services.AddScoped<IEnrichMetadataHandler, EnrichMetadataHandler>();

        // History
        services.AddScoped<IGetHistoryEventsHandler, GetHistoryEventsHandler>();
        services.AddScoped<IClearHistoryHandler, ClearHistoryHandler>();
        services.AddScoped<IDeleteHistoryEventHandler, DeleteHistoryEventHandler>();

        // System and settings
        services.AddScoped<IGetSourcesHandler, GetSourcesHandler>();
        services.AddScoped<ISaveSourceKeyHandler, SaveSourceKeyHandler>();
        services.AddScoped<IGetSourceKeyStatusHandler, GetSourceKeyStatusHandler>();
        services.AddScoped<IToggleSourceHandler, ToggleSourceHandler>();
        services.AddScoped<ITestSourceHandler, TestSourceHandler>();

        // Proxy: конфигурация выборочного проксирования внешних источников.
        services.AddScoped<IGetProxySettingsHandler, GetProxySettingsHandler>();
        services.AddScoped<ISaveProxySettingsHandler, SaveProxySettingsHandler>();
        services.AddScoped<ITestProxyHandler, TestProxyHandler>();
        services.AddScoped<IToggleSourceProxyHandler, ToggleSourceProxyHandler>();

        services.AddScoped<IGetCategoryOrderHandler, GetCategoryOrderHandler>();
        services.AddScoped<ISaveCategoryOrderHandler, SaveCategoryOrderHandler>();

        // Вынесенные категории навигации (промоутед подкатегории вроде «Комиксов»).
        services.AddScoped<
            MediaTracker.Server.Features.Settings.NavigationCategories.IGetNavigationCategoriesHandler,
            MediaTracker.Server.Features.Settings.NavigationCategories.GetNavigationCategoriesHandler>();
        services.AddScoped<
            MediaTracker.Server.Features.Settings.NavigationCategories.ISaveNavigationCategoriesHandler,
            MediaTracker.Server.Features.Settings.NavigationCategories.SaveNavigationCategoriesHandler>();

        services.AddScoped<IGetSourcePriorityHandler, GetSourcePriorityHandler>();
        services.AddScoped<ISaveSourcePriorityHandler, SaveSourcePriorityHandler>();
        services.AddScoped<IGetReadingSettingsHandler, GetReadingSettingsHandler>();
        services.AddScoped<ISaveReadingSettingsHandler, SaveReadingSettingsHandler>();
        services.AddScoped<IResetDataHandler, ResetDataHandler>();

        // API Tokens
        services.AddScoped<IGetApiTokensHandler, GetApiTokensHandler>();
        services.AddScoped<ICreateApiTokenHandler, CreateApiTokenHandler>();
        services.AddScoped<IUpdateApiTokenHandler, UpdateApiTokenHandler>();
        services.AddScoped<IRevokeApiTokenHandler, RevokeApiTokenHandler>();

        // Logs
        services.AddScoped<IClientLogHandler, ClientLogHandler>();

        return services;
    }
}
