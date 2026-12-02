using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using MediaTracker.Server.Infrastructure.ExternalApis.Offline;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

namespace MediaTracker.Server.Features.System.GetSources;

public sealed class GetSourcesHandler(
    IEnumerable<IMetadataProvider> providers,
    IOptions<ExternalApiOptions> options,
    ISourcePriorityService priorityService,
    IProxySettingsService proxySettings,
    OfflineDatabaseManager? dbManager = null,
    IServiceScopeFactory? scopeFactory = null,
    IHttpClientFactory? httpClientFactory = null) : IGetSourcesHandler
{
    public async Task<Result<IReadOnlyList<SourceInfo>>> HandleAsync(CancellationToken ct)
    {
        if (scopeFactory is not null && string.IsNullOrWhiteSpace(options.Value.SimklUserToken))
        {
            await BrowserSessionDetector.TryAutoDetectAndBindSimklSessionAsync(options, scopeFactory, ct);
        }

        var socialLibKey = options.Value.GetKey("sociallib");
        if (string.IsNullOrWhiteSpace(socialLibKey))
        {
            socialLibKey = options.Value.GetKey(ImportOnlyKeySources.MangaLib);
        }
        long? resolvedSocialLibUserId = null;
        if (!string.IsNullOrWhiteSpace(socialLibKey))
        {
            resolvedSocialLibUserId = BrowserSessionDetector.TryExtractUserIdFromJwt(socialLibKey);
            if (resolvedSocialLibUserId is not > 0 && httpClientFactory is not null)
            {
                resolvedSocialLibUserId = await BrowserSessionDetector.ResolveSocialLibUserIdAsync(
                    httpClientFactory.CreateClient("Import"), socialLibKey, ct);
            }
        }

        var disabled = await priorityService.GetDisabledSourcesAsync(ct);
        // Once at least one offline database is indexed, every "*.db" file is already listed as its
        // own "[Офлайн] ..." source below; the generic "offline" provider would duplicate both the
        // source list and the rating badges.
        var hasIndexedDatabases = dbManager is not null && dbManager.HasAnyDatabase;
        // Живой снимок настроек прокси: карточка источника показывает актуальный тумблер
        // «Через прокси» без рестарта и без похода в БД.
        var proxiedSources = proxySettings.Current.ProxiedSources;

        var sources = providers
            .DistinctBy(provider => provider.Id)
            .Where(provider => !(hasIndexedDatabases && provider.Id == "offline"))
            .Select(provider =>
            {
                var key = options.Value.GetKey(provider.Id);
                if (provider.Id == "sociallib" && string.IsNullOrWhiteSpace(key))
                {
                    key = options.Value.GetKey(ImportOnlyKeySources.MangaLib);
                }
                // A provider that works without a key is always configured; HasKey only reflects
                // whether an (optional) key was actually saved.
                var hasKey = !string.IsNullOrWhiteSpace(key);
                var isConfigured = !provider.RequiresApiKey || hasKey;
                if (provider is UniversalOfflineMetadataProvider offline)
                {
                    isConfigured = offline.IsDatabaseAvailable;
                }

                var hasSession = false;
                string? maskedSession = null;
                long? userId = null;
                if (provider.Id == "simkl")
                {
                    var simklToken = options.Value.SimklUserToken;
                    hasSession = !string.IsNullOrWhiteSpace(simklToken);
                    maskedSession = hasSession ? ApiKeyMask.Mask(simklToken) : null;
                }
                else if (provider.Id == "sociallib")
                {
                    hasSession = hasKey;
                    maskedSession = ApiKeyMask.Mask(key);
                    if (hasKey)
                    {
                        userId = resolvedSocialLibUserId is > 0 ? resolvedSocialLibUserId : null;
                    }
                }

                return new SourceInfo(
                    Id: provider.Id,
                    Name: provider.Name,
                    Description: provider.Description,
                    MediaTypes: [.. provider.MediaTypes],
                    RequiresApiKey: provider.RequiresApiKey,
                    OptionalApiKey: provider.OptionalApiKey,
                    IsConfigured: isConfigured,
                    HasKey: hasKey,
                    MaskedKey: ApiKeyMask.Mask(key),
                    IsEnabled: (!disabled.Contains(provider.Id)
                        && !disabled.Contains(MediaMerger.NormalizeSourceKey(provider.Id)))
                        && isConfigured,
                    IsScraper: provider.IsScraper,
                    IsProxied: proxiedSources.Contains(provider.Id),
                    HasSession: hasSession,
                    MaskedSession: maskedSession,
                    UserId: userId);
            })
            .OrderByDescending(source => source.IsEnabled)
            .ToList();

        if (dbManager is not null && dbManager.HasAnyDatabase)
        {
            var summary = await dbManager.GetSummaryAsync(ct);
            foreach (var db in summary.Databases)
            {
                if (!db.IsActive && db.TotalTitles <= 0) continue;

                var shortName = db.Type switch
                {
                    "movie" => "IMDb",
                    "anime" => "Anime",
                    "game" => "OpenVGDB",
                    _ => Path.GetFileNameWithoutExtension(db.FileName)
                };

                var mediaTypes = db.Type switch
                {
                    "movie" => new[] { "movie", "tvshow" },
                    "anime" => new[] { "anime" },
                    "game" => new[] { "game" },
                    _ => new[] { "anime", "movie", "tvshow", "game" }
                };

                sources.Add(new SourceInfo(
                    Id: $"offline:{db.FileName}",
                    Name: $"[Офлайн] {shortName}",
                    Description: $"Локальная база ({db.Name})",
                    MediaTypes: mediaTypes,
                    RequiresApiKey: false,
                    OptionalApiKey: false,
                    IsConfigured: true,
                    HasKey: false,
                    MaskedKey: null,
                    // The per-database toggle in the offline block uses the same DisabledSources
                    // setting as every other source, so a switched-off database shows as off here.
                    IsEnabled: !disabled.Contains($"offline:{db.FileName}")
                        && !disabled.Contains(MediaMerger.NormalizeSourceKey($"offline:{db.FileName}"))
                    ));
            }
        }

        return Result<IReadOnlyList<SourceInfo>>.Success(sources);
    }
}
