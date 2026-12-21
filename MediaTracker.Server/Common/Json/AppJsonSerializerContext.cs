using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.Json.Serialization.Metadata;
using MediaTracker.Server.Common.Endpoints;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.RelinkMedia;
using MediaTracker.Server.Features.External.TranslateText;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Features.Goals;
using MediaTracker.Server.Features.History.GetHistoryEvents;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Features.Lists;
using MediaTracker.Server.Features.Logs.ClientLog;
using MediaTracker.Server.Features.Logs.Telemetry;
using MediaTracker.Server.Features.Media.Calendar;
using MediaTracker.Server.Features.Media.CreateMedia;
using MediaTracker.Server.Features.Media.GetCreatorSummary;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Media.PendingMatches;
using MediaTracker.Server.Features.Media.UpdateMedia;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Features.Media.UpdateProgress;
using MediaTracker.Server.Features.Media.UpdateStatus;
using MediaTracker.Server.Features.Seasons.UpdateSeasonProgress;
using MediaTracker.Server.Features.Settings.ApiTokens;
using MediaTracker.Server.Features.Settings.GenreQuarantine;
using MediaTracker.Server.Features.Settings.ReadingSettings;
using MediaTracker.Server.Features.Settings.ResetData;
using MediaTracker.Server.Features.Settings.SaveSourceKey;
using MediaTracker.Server.Features.Settings.ToggleSource;
using MediaTracker.Server.Features.Settings.UnifiedConfig;
using MediaTracker.Server.Features.System.GetSources;
using MediaTracker.Server.Features.System.Updates;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Offline;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.AniList;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Imdb;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Kinopoisk;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Kitsu;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.MangaDex;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.MangaUpdates;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.OpenLibrary;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Rawg;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Shikimori;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Simkl;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Steam;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Tmdb;
using MediaTracker.Server.Infrastructure.Storage;
using MediaTracker.Server.SelfChecks;
using Microsoft.AspNetCore.Mvc;

namespace MediaTracker.Server.Common.Json;

/// <summary>
/// Central reflection-free JSON contract for NativeAOT. Every type that crosses a Minimal API
/// boundary, a cached database blob, a settings row, an external provider payload or a typed
/// HttpClient call is registered here; the source generator walks each root type's property graph.
/// </summary>
[JsonSourceGenerationOptions(
    PropertyNamingPolicy = JsonKnownNamingPolicy.CamelCase,
    PropertyNameCaseInsensitive = true,
    // Терпимое чтение: единый файл настроек и прочие JSONC-блобы правятся руками
    // (комментарии и висячие запятые не должны ломать ни API, ни чтение настроек).
    ReadCommentHandling = JsonCommentHandling.Skip,
    AllowTrailingCommas = true,
    DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
    NumberHandling = JsonNumberHandling.AllowReadingFromString)]
// --- Minimal API: media contract ---
[JsonSerializable(typeof(MediaListDto))]
[JsonSerializable(typeof(Guid[]))]
[JsonSerializable(typeof(List<Guid>))]
[JsonSerializable(typeof(CreateFranchiseRequest))]
[JsonSerializable(typeof(UpdateFranchiseRequest))]
[JsonSerializable(typeof(FranchiseIdDto))]
[JsonSerializable(typeof(FranchiseSuggestionDto))]
[JsonSerializable(typeof(FranchiseSuggestionsDto))]
[JsonSerializable(typeof(FranchiseScanResult))]
[JsonSerializable(typeof(FranchiseRelationCount))]
[JsonSerializable(typeof(FranchiseRelationJob))]
[JsonSerializable(typeof(FranchiseSummaryDto))]
[JsonSerializable(typeof(FranchiseDetailsDto))]
[JsonSerializable(typeof(FranchiseCoverDto))]
[JsonSerializable(typeof(FranchiseSynopsisDto))]
[JsonSerializable(typeof(FranchiseMemberProgressDto))]
[JsonSerializable(typeof(FranchiseProgressDto))]
[JsonSerializable(typeof(FranchiseQuoteDto))]
[JsonSerializable(typeof(FranchiseNoteDto))]
[JsonSerializable(typeof(FranchiseFileDto))]
[JsonSerializable(typeof(FranchiseGalleryDto))]
[JsonSerializable(typeof(FranchiseExternalRatingDto))]
[JsonSerializable(typeof(FranchiseRecommendationDto))]
[JsonSerializable(typeof(FranchiseCountingSettingsDto))]
[JsonSerializable(typeof(AuthorStatDto))]
[JsonSerializable(typeof(TmdbCollection))]
[JsonSerializable(typeof(MediaDetailDto))]
[JsonSerializable(typeof(IReadOnlyList<MediaListDto>))]
[JsonSerializable(typeof(List<MediaListDto>))]
[JsonSerializable(typeof(IReadOnlyList<MediaDetailDto>))]
[JsonSerializable(typeof(MediaCoverItemDto))]
[JsonSerializable(typeof(List<MediaCoverItemDto>))]
[JsonSerializable(typeof(IReadOnlyList<MediaCoverItemDto>))]
[JsonSerializable(typeof(MediaAttachmentDto))]
[JsonSerializable(typeof(List<MediaAttachmentDto>))]
[JsonSerializable(typeof(IReadOnlyList<MediaAttachmentDto>))]
[JsonSerializable(typeof(MediaGalleryItemDto))]
[JsonSerializable(typeof(List<MediaGalleryItemDto>))]
[JsonSerializable(typeof(IReadOnlyList<MediaGalleryItemDto>))]
// --- Minimal API: requests ---
[JsonSerializable(typeof(AddCoverRequest))]
[JsonSerializable(typeof(SetCoverBlurRequest))]
[JsonSerializable(typeof(SetAutoRefreshRequest))]
[JsonSerializable(typeof(CoverBlurStateDto))]
[JsonSerializable(typeof(CreateMediaRequest))]
[JsonSerializable(typeof(UpdateMediaRequest))]
[JsonSerializable(typeof(UpdateStatusRequest))]
[JsonSerializable(typeof(CyclePage))]
[JsonSerializable(typeof(CycleChroniclePage))]
[JsonSerializable(typeof(CycleStats))]
[JsonSerializable(typeof(CycleProgress))]
[JsonSerializable(typeof(StartCycleRequest))]
[JsonSerializable(typeof(CorrectCycleRequest))]
[JsonSerializable(typeof(RemoveCycleRequest))]
[JsonSerializable(typeof(UpdateProgressRequest))]
[JsonSerializable(typeof(UpdateSeasonProgressRequest))]
[JsonSerializable(typeof(RefreshMetadataRequest))]
[JsonSerializable(typeof(EnrichMetadataRequest))]
[JsonSerializable(typeof(RelinkMediaRequest))]
[JsonSerializable(typeof(SteamImportRequest))]
[JsonSerializable(typeof(AniListProfileRequest))]
[JsonSerializable(typeof(MangaLibProfileRequest))]
[JsonSerializable(typeof(ImportPreviewRequest))]
[JsonSerializable(typeof(ImportCommitRequest))]
[JsonSerializable(typeof(ParsedMediaItemDto))]
[JsonSerializable(typeof(List<ParsedMediaItemDto>))]
[JsonSerializable(typeof(IReadOnlyList<ParsedMediaItemDto>))]
[JsonSerializable(typeof(ImportPreviewResponseDto))]
[JsonSerializable(typeof(Dictionary<string, int>))]
[JsonSerializable(typeof(ResolveMatchRequest))]
[JsonSerializable(typeof(TranslateRequest))]
[JsonSerializable(typeof(ClientLogRequest))]
[JsonSerializable(typeof(ResetDataRequest))]
[JsonSerializable(typeof(StorageRequest))]
[JsonSerializable(typeof(AppSettingsDto))]
[JsonSerializable(typeof(ServerInstanceInfo))]
[JsonSerializable(typeof(SystemEndpoints.RevealInExplorerRequest))]
[JsonSerializable(typeof(ToggleSourceRequest))]
[JsonSerializable(typeof(UpdateKeyRequest))]
// --- Вынесенные категории навигации (Features/Settings/NavigationCategories) ---
[JsonSerializable(typeof(Features.Settings.NavigationCategories.PromotedSubcategory))]
[JsonSerializable(typeof(Features.Settings.NavigationCategories.PromotedSubcategory[]))]
[JsonSerializable(typeof(Features.Settings.NavigationCategories.SaveNavigationCategoriesCommand))]
// --- Proxy settings (Features/Settings/ProxySettings) ---
[JsonSerializable(typeof(Features.Settings.ProxySettings.ProxySettingsBlob))]
[JsonSerializable(typeof(Features.Settings.ProxySettings.ProxySettingsDto))]
[JsonSerializable(typeof(Features.Settings.ProxySettings.SaveProxySettingsCommand))]
[JsonSerializable(typeof(Features.Settings.ProxySettings.SaveProxySettingsResponse))]
[JsonSerializable(typeof(Features.Settings.ProxySettings.TestProxyCommand))]
[JsonSerializable(typeof(Features.Settings.ProxySettings.ProxyTestResult))]
[JsonSerializable(typeof(Features.Settings.ProxySettings.ToggleSourceProxyCommand))]
[JsonSerializable(typeof(Features.Settings.ProxySettings.ToggleSourceProxyRequest))]
[JsonSerializable(typeof(Features.Settings.ProxySettings.ToggleSourceProxyResponse))]
// --- Единый файл настроек settings.jsonc (Features/Settings/UnifiedConfig) ---
[JsonSerializable(typeof(TsundokuSettingsConfig))]
[JsonSerializable(typeof(UnifiedSettingsPatch))]
[JsonSerializable(typeof(System.Text.Json.JsonElement))]
[JsonSerializable(typeof(WindowSettings))]
[JsonSerializable(typeof(AppearanceSettings))]
[JsonSerializable(typeof(StorageSettings))]
[JsonSerializable(typeof(NetworkSettings))]
[JsonSerializable(typeof(SourcesAndSearchSettings))]
[JsonSerializable(typeof(List<SearchAliasSetting>))]
[JsonSerializable(typeof(ProviderImportPreset))]
[JsonSerializable(typeof(Dictionary<string, ProviderImportPreset>))]
[JsonSerializable(typeof(ReadingAndPaceSettings))]
[JsonSerializable(typeof(MediaDetailSettings))]
[JsonSerializable(typeof(LibraryViewSettings))]
[JsonSerializable(typeof(SortPriorityRuleSetting))]
[JsonSerializable(typeof(List<SortPriorityRuleSetting>))]
[JsonSerializable(typeof(Dictionary<string, string>))]
[JsonSerializable(typeof(Dictionary<string, bool>))]
[JsonSerializable(typeof(Dictionary<string, List<string>>))]
[JsonSerializable(typeof(CreateListRequest))]
[JsonSerializable(typeof(UpdateListRequest))]
[JsonSerializable(typeof(AddMediaToListRequest))]
[JsonSerializable(typeof(CreateApiTokenRequest))]
[JsonSerializable(typeof(UpdateApiTokenRequest))]
[JsonSerializable(typeof(AuthPolicyDto))]
[JsonSerializable(typeof(IReadOnlyList<string>))]
[JsonSerializable(typeof(UpdateOfflineModeRequest))]
// --- Minimal API: responses ---
[JsonSerializable(typeof(OfflineModeResponse))]
[JsonSerializable(typeof(MediaStatsDto))]
[JsonSerializable(typeof(AdvancedStatsDto))]
[JsonSerializable(typeof(TasteProfileDto))]
[JsonSerializable(typeof(CreatorSummaryDto))]
[JsonSerializable(typeof(CalendarScheduleDto))]
[JsonSerializable(typeof(CalendarItemDto))]
[JsonSerializable(typeof(BacklogDeadlineDto))]
[JsonSerializable(typeof(List<BacklogDeadlineDto>))]
[JsonSerializable(typeof(IReadOnlyList<BacklogDeadlineDto>))]
[JsonSerializable(typeof(PendingMatchReviewDto))]
[JsonSerializable(typeof(IReadOnlyList<PendingMatchReviewDto>))]
[JsonSerializable(typeof(DuplicateConflictDto))]
[JsonSerializable(typeof(ResolveAllByPriorityResult))]
[JsonSerializable(typeof(ImportResultItemDto))]
[JsonSerializable(typeof(IReadOnlyList<ImportResultItemDto>))]
[JsonSerializable(typeof(List<ImportResultItemDto>))]
[JsonSerializable(typeof(ImportResultDto))]
[JsonSerializable(typeof(CustomListSummaryDto))]
[JsonSerializable(typeof(IReadOnlyList<CustomListSummaryDto>))]
[JsonSerializable(typeof(CustomListDetailDto))]
[JsonSerializable(typeof(HistoryEventDto))]
[JsonSerializable(typeof(IReadOnlyList<HistoryEventDto>))]
[JsonSerializable(typeof(JobProgressDto))]
[JsonSerializable(typeof(IReadOnlyList<JobProgressDto>))]
[JsonSerializable(typeof(SourceInfo))]
[JsonSerializable(typeof(IReadOnlyList<SourceInfo>))]
[JsonSerializable(typeof(ToggleSourceResponse))]
[JsonSerializable(typeof(SaveSourceKeyResponse))]
[JsonSerializable(typeof(MangalibSessionResponse))]
[JsonSerializable(typeof(GoalDto))]
[JsonSerializable(typeof(IReadOnlyList<GoalDto>))]
[JsonSerializable(typeof(List<GoalDto>))]
[JsonSerializable(typeof(CreateGoalRequest))]
[JsonSerializable(typeof(ConnectionTestResult))]
[JsonSerializable(typeof(ReadingSettingsDto))]
[JsonSerializable(typeof(ApiTokenDto))]
[JsonSerializable(typeof(IReadOnlyList<ApiTokenDto>))]
[JsonSerializable(typeof(ApiTokensResponse))]
[JsonSerializable(typeof(CreatedApiTokenResponse))]
[JsonSerializable(typeof(TranslateResponse))]
[JsonSerializable(typeof(UpdateCheckResultDto))]
[JsonSerializable(typeof(ReleaseEntryDto))]
[JsonSerializable(typeof(IReadOnlyList<ReleaseEntryDto>))]
[JsonSerializable(typeof(UpdateInstallProgressDto))]
[JsonSerializable(typeof(GitHubReleaseDto))]
[JsonSerializable(typeof(List<GitHubReleaseDto>))]
[JsonSerializable(typeof(GitHubAssetDto))]
[JsonSerializable(typeof(GameAchievementsResponse))]
[JsonSerializable(typeof(IReadOnlyList<GameRelatedItem>))]
// --- Minimal API: typed responses replacing anonymous objects ---
[JsonSerializable(typeof(ApiErrorDetail))]
[JsonSerializable(typeof(CreatedEntityId))]
[JsonSerializable(typeof(DismissedCount))]
[JsonSerializable(typeof(StoragePathsDto))]
[JsonSerializable(typeof(StorageInfoResponse))]
[JsonSerializable(typeof(StorageRestartResponse))]
[JsonSerializable(typeof(OfflineDatabaseStatusDto))]
[JsonSerializable(typeof(IReadOnlyList<OfflineDatabaseStatusDto>))]
[JsonSerializable(typeof(List<OfflineDatabaseStatusDto>))]
[JsonSerializable(typeof(OfflineDatabasesSummaryDto))]
[JsonSerializable(typeof(SearchCacheInfoDto))]
[JsonSerializable(typeof(TelemetryDto))]
// --- Genre dictionary + quarantine (Features/Media/GetMediaStats, Features/Settings/GenreQuarantine) ---
[JsonSerializable(typeof(GenreDictionaryModel))]
[JsonSerializable(typeof(GenreTaxonomyNode))]
[JsonSerializable(typeof(Dictionary<string, GenreTaxonomyNode>))]
[JsonSerializable(typeof(Dictionary<string, Dictionary<string, string[]>>))]
[JsonSerializable(typeof(UnknownGenreTagDto))]
[JsonSerializable(typeof(List<UnknownGenreTagDto>))]
[JsonSerializable(typeof(IReadOnlyList<UnknownGenreTagDto>))]
// --- Privacy-first library export (import-compatible with CustomImportParser) ---
[JsonSerializable(typeof(LibraryExportItemDto))]
[JsonSerializable(typeof(List<LibraryExportItemDto>))]
// --- External media payload graph (search, details, relations, recommendations) ---
[JsonSerializable(typeof(OfflineExtraData))]
[JsonSerializable(typeof(ExternalMediaDto))]
[JsonSerializable(typeof(IReadOnlyList<ExternalMediaDto>))]
[JsonSerializable(typeof(List<ExternalMediaDto>))]
[JsonSerializable(typeof(ExternalRatingDto))]
[JsonSerializable(typeof(IReadOnlyList<SourceContributionDto>))]
[JsonSerializable(typeof(CastMemberDto))]
[JsonSerializable(typeof(IReadOnlyList<CastMemberDto>))]
[JsonSerializable(typeof(List<CastMemberDto>))]
[JsonSerializable(typeof(ExternalStaffMemberDto))]
[JsonSerializable(typeof(IReadOnlyList<ExternalStaffMemberDto>))]
[JsonSerializable(typeof(List<ExternalStaffMemberDto>))]
[JsonSerializable(typeof(ExternalEpisodeDto))]
[JsonSerializable(typeof(IReadOnlyList<ExternalEpisodeDto>))]
[JsonSerializable(typeof(List<ExternalEpisodeDto>))]
[JsonSerializable(typeof(ExternalSeasonDto))]
[JsonSerializable(typeof(IReadOnlyList<ExternalSeasonDto>))]
[JsonSerializable(typeof(ExternalRecommendationDto))]
[JsonSerializable(typeof(IReadOnlyList<ExternalRecommendationDto>))]
[JsonSerializable(typeof(List<ExternalRecommendationDto>))]
[JsonSerializable(typeof(ExternalRelationDto))]
[JsonSerializable(typeof(IReadOnlyList<ExternalRelationDto>))]
[JsonSerializable(typeof(List<ExternalRelationDto>))]
// --- External provider response envelopes ---
[JsonSerializable(typeof(AniListSearchResponse))]
[JsonSerializable(typeof(AniListCreatorSearchResponse))]
[JsonSerializable(typeof(AniListDetailResponse))]
[JsonSerializable(typeof(AniListRelationsResponse))]
[JsonSerializable(typeof(AniListRecommendationsResponse))]
[JsonSerializable(typeof(AniListGraphQlPayload))]
[JsonSerializable(typeof(AniListProfileGraphQlPayload))]
[JsonSerializable(typeof(AniListVariables))]
[JsonSerializable(typeof(SimklItem))]
[JsonSerializable(typeof(IReadOnlyList<SimklItem>))]
[JsonSerializable(typeof(List<SimklItem>))]
[JsonSerializable(typeof(ShikimoriItem))]
[JsonSerializable(typeof(IReadOnlyList<ShikimoriItem>))]
[JsonSerializable(typeof(List<ShikimoriItem>))]
[JsonSerializable(typeof(ShikimoriPerson))]
[JsonSerializable(typeof(List<ShikimoriPerson>))]
[JsonSerializable(typeof(ShikimoriRelatedEntry))]
[JsonSerializable(typeof(List<ShikimoriRelatedEntry>))]
[JsonSerializable(typeof(MdMangaListResponse))]
[JsonSerializable(typeof(MdMangaSingleResponse))]
[JsonSerializable(typeof(MdRelationListResponse))]
[JsonSerializable(typeof(MdStatisticsResponse))]
[JsonSerializable(typeof(MdCoverListResponse))]
[JsonSerializable(typeof(KitsuSearchResponse))]
[JsonSerializable(typeof(KitsuSingleResponse))]
[JsonSerializable(typeof(KitsuRelatedResponse))]
[JsonSerializable(typeof(KitsuMediaRelationshipsResponse))]
[JsonSerializable(typeof(MediaTracker.Server.Infrastructure.Desktop.MemoryOptimizer.MemorySnapshot))]
[JsonSerializable(typeof(MediaTracker.Server.Infrastructure.Desktop.MemoryOptimizer.TrimMemoryResponse))]
[JsonSerializable(typeof(SteamStoreSearchResponse))]
[JsonSerializable(typeof(Dictionary<string, SteamAppDetailsWrapper>))]
[JsonSerializable(typeof(SteamReviewsResponse))]
[JsonSerializable(typeof(TmdbResponse))]
[JsonSerializable(typeof(TmdbItem))]
[JsonSerializable(typeof(TmdbPage))]
[JsonSerializable(typeof(MuSearchRequest))]
[JsonSerializable(typeof(MuSearchResponse))]
[JsonSerializable(typeof(MuSeriesRecord))]
[JsonSerializable(typeof(ImdbSuggestionResponse))]
[JsonSerializable(typeof(CinemetaResponse))]
[JsonSerializable(typeof(CinemetaVideo))]
[JsonSerializable(typeof(OpenLibraryResponse))]
[JsonSerializable(typeof(OpenLibraryEdition))]
[JsonSerializable(typeof(OpenLibraryWork))]
[JsonSerializable(typeof(List<int>))]
[JsonSerializable(typeof(IReadOnlyList<MediaTracker.Server.Domain.Rules.LinkedSourceDto>))]
[JsonSerializable(typeof(RawgResponse))]
[JsonSerializable(typeof(RawgGame))]
[JsonSerializable(typeof(RawgStoresResponse))]
[JsonSerializable(typeof(RawgSearchRoot))]
[JsonSerializable(typeof(RawgDetailRoot))]
[JsonSerializable(typeof(RawgSeriesRoot))]
[JsonSerializable(typeof(RawgAchievementsRoot))]
[JsonSerializable(typeof(SteamWebApiSchemaRoot))]
[JsonSerializable(typeof(SteamGlobalAchievements))]
[JsonSerializable(typeof(List<SteamCommunityAchievement>))]
[JsonSerializable(typeof(SteamPlayerAchievementsRoot))]
[JsonSerializable(typeof(KinopoiskSearchResponse))]
[JsonSerializable(typeof(KinopoiskDetailItem))]
[JsonSerializable(typeof(KinopoiskSeasonsResponse))]
[JsonSerializable(typeof(List<KinopoiskStaffMember>))]
[JsonSerializable(typeof(KinopoiskVideosResponse))]
// --- Cached database blobs (ratings, cast, staff, episodes, relations, recommendations) ---
[JsonSerializable(typeof(RatingSnapshot))]
[JsonSerializable(typeof(List<RatingSnapshot>))]
[JsonSerializable(typeof(IReadOnlyList<RatingSnapshot>))]
[JsonSerializable(typeof(MediaMetadataApplier.StoredRating))]
[JsonSerializable(typeof(List<MediaMetadataApplier.StoredRating>))]
[JsonSerializable(typeof(MediaRatingSerializer.MediaRatingRow))]
[JsonSerializable(typeof(List<MediaRatingSerializer.MediaRatingRow>))]
[JsonSerializable(typeof(CachedAchievementsPayload))]
[JsonSerializable(typeof(SqliteQueryPlanEntry))]
[JsonSerializable(typeof(SqliteQueryPlanReport))]
[JsonSerializable(typeof(SmartListQueryDto))]
[JsonSerializable(typeof(SmartListPreviewDto))]
// --- Settings and configuration ---
[JsonSerializable(typeof(string[]))]
[JsonSerializable(typeof(List<string>))]
[JsonSerializable(typeof(MediaTracker.Server.Domain.Rules.LinkedSourceDto))]
[JsonSerializable(typeof(List<MediaTracker.Server.Domain.Rules.LinkedSourceDto>))]
[JsonSerializable(typeof(MediaTracker.Server.Domain.Rules.LinkSourceRequest))]
[JsonSerializable(typeof(MediaTracker.Server.Features.Media.FindDuplicates.FindDuplicatesQuery))]
[JsonSerializable(typeof(MediaTracker.Server.Features.Media.FindDuplicates.DuplicateCandidateDto))]
[JsonSerializable(typeof(List<MediaTracker.Server.Features.Media.FindDuplicates.DuplicateCandidateDto>))]
[JsonSerializable(typeof(HashSet<string>))]
[JsonSerializable(typeof(Dictionary<string, string[]>))]
[JsonSerializable(typeof(Dictionary<string, CustomFolderSetting>))]
[JsonSerializable(typeof(StorageConfig))]
[JsonSerializable(typeof(ApiRateLimitStatus))]
[JsonSerializable(typeof(List<ApiRateLimitStatus>))]
[JsonSerializable(typeof(IReadOnlyList<ApiRateLimitStatus>))]
// --- Error surface ---
[JsonSerializable(typeof(ProblemDetails))]
[JsonSerializable(typeof(ApiErrorMessage))]
[JsonSerializable(typeof(HttpValidationProblemDetails))]
[JsonSerializable(typeof(ValidationProblemDetails))]
[JsonSerializable(typeof(BackupManifest))]
[JsonSerializable(typeof(MediaTracker.Server.Features.System.Updates.PackageUpdatePlan))]
internal sealed partial class AppJsonSerializerContext : JsonSerializerContext
{
    // SQLite searches the JSON text for literal title and synonym characters.
    private static readonly Lazy<AppJsonSerializerContext> s_searchableStorage = new(CreateSearchableStorage);

    private static AppJsonSerializerContext CreateSearchableStorage() =>
        new AppJsonSerializerContext(new JsonSerializerOptions(Default.Options)
        {
            Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
        });

    internal static AppJsonSerializerContext SearchableStorage => s_searchableStorage.Value;

    /// <summary>
    /// Reflection-free JsonTypeInfo lookup for generic helpers (provider envelopes, MediaJsonCache).
    /// Throws when the type was not registered, so a missing entry surfaces immediately in tests
    /// instead of falling back to reflection at runtime.
    /// </summary>
    internal static global::System.Text.Json.Serialization.Metadata.JsonTypeInfo<T> GetTypeInfo<T>() =>
        (global::System.Text.Json.Serialization.Metadata.JsonTypeInfo<T>)Default.Options.GetTypeInfo(typeof(T));
}
