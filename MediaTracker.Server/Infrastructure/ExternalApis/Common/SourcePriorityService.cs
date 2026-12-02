using System.Collections.Frozen;
using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Offline;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Common;

public sealed class SourcePriorityService(
    IServiceScopeFactory scopeFactory,
    IMemoryCache cache,
    ILogger<SourcePriorityService> logger,
    AppPaths? appPaths = null,
    OfflineDatabaseManager? dbManager = null) : ISourcePriorityService
{
    public const string PriorityCacheKey = "settings:source_priority";
    public const string DisabledSourcesCacheKey = "settings:disabled_sources";
    private static readonly TimeSpan CacheDuration = TimeSpan.FromMinutes(10);

    /// <summary>
    /// Derived from what each provider declares, ordered by its own priority. It was a hand-written
    /// dictionary, so a source could be fully registered and still be missing from the cascade the
    /// aggregator walks whenever it needs to fill a gap.
    /// </summary>
    public static readonly FrozenDictionary<string, string[]> DefaultPriorities =
        BuildDefaultPrioritiesMap();

    private static FrozenDictionary<string, string[]> BuildDefaultPrioritiesMap()
    {
        var dict = new Dictionary<string, string[]>(MetadataSourceRegistry.BuildDefaultPriorities(), StringComparer.OrdinalIgnoreCase);
        dict["book"] = ["sociallib", "shikimori", "anilist", "kitsu", "openlibrary", "livelib"];
        return dict.ToFrozenDictionary(StringComparer.OrdinalIgnoreCase);
    }

    // Starts at 1 so a key of "v1" always means "no settings change yet".
    private int _version = 1;

    public int Version => Volatile.Read(ref _version);

    private void BumpVersion() => Interlocked.Increment(ref _version);

    public async ValueTask<IReadOnlyList<string>> GetPrioritiesAsync(string type, CancellationToken ct)
    {
        // DefaultPriorities, the cached dict and the disabled set are all OrdinalIgnoreCase, so the type
        // needs no normalisation copy on what is a per-search path.
        var normalizedType = type?.Trim() ?? string.Empty;
        var defaultSources = DefaultPriorities.TryGetValue(normalizedType, out var def) ? def : [normalizedType];

        if (cache.TryGetValue(PriorityCacheKey, out Dictionary<string, string[]>? cachedPriorityMap)
            && cachedPriorityMap is not null
            && cache.TryGetValue(DisabledSourcesCacheKey, out HashSet<string>? cachedDisabled)
            && cachedDisabled is not null)
        {
            IReadOnlyList<string> cachedResult = cachedPriorityMap.TryGetValue(normalizedType, out var cachedList) && cachedList.Length > 0
                ? MergePriorityLists(cachedList, defaultSources)
                : defaultSources;

            var resolved = cachedDisabled.Count == 0
                ? cachedResult
                : cachedResult.Where(s => !cachedDisabled.Contains(MediaMerger.NormalizeSourceKey(s)) && !cachedDisabled.Contains(s)).ToList();

            return FilterAvailable(resolved);
        }

        IReadOnlyList<string> basePriorities = defaultSources;

        if (cache.TryGetValue(PriorityCacheKey, out Dictionary<string, string[]>? cachedPriorities) && cachedPriorities is not null)
        {
            if (cachedPriorities.TryGetValue(normalizedType, out var cachedList) && cachedList.Length > 0)
            {
                basePriorities = MergePriorityLists(cachedList, defaultSources);
            }
        }
        else
        {
            try
            {
                using var scope = scopeFactory.CreateScope();
                var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
                var value = await db.GetSettingAsync("SourcePriority", ct);
                if (value is not null && !string.IsNullOrWhiteSpace(value))
                {
                    var dict = JsonSerializer.Deserialize(value, AppJsonSerializerContext.Default.DictionaryStringStringArray);
                    if (dict is not null)
                    {
                        cache.Set(PriorityCacheKey, dict, CacheDuration);
                        if (dict.TryGetValue(normalizedType, out var list) && list.Length > 0)
                        {
                            basePriorities = MergePriorityLists(list, defaultSources);
                        }
                    }
                }
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch (Exception ex)
            {
                logger.LogWarning(ex, "[SourcePriority] Failed to load source priorities from database, falling back to defaults");
            }
        }

        var disabled = await GetDisabledSourcesAsync(ct);
        var active = disabled.Count == 0
            ? basePriorities
            : basePriorities
                .Where(s => !disabled.Contains(MediaMerger.NormalizeSourceKey(s)) && !disabled.Contains(s))
                .ToList();

        return FilterAvailable(active);
    }

    private IReadOnlyList<string> FilterAvailable(IReadOnlyList<string> list)
    {
        var hasOffline = (dbManager != null && dbManager.HasAnyDatabase) ||
                         (appPaths != null && (File.Exists(appPaths.OfflineDatabasePath) ||
                                               File.Exists(Path.Combine(appPaths.OfflineDirectory, "movies_offline.db")) ||
                                               File.Exists(Path.Combine(appPaths.OfflineDirectory, "games_offline.db"))));

        if (hasOffline)
        {
            return list;
        }

        return list.Where(s => !string.Equals(s, UniversalOfflineMetadataProvider.Source.Id, StringComparison.OrdinalIgnoreCase)
                            && !string.Equals(s, "offline_anime", StringComparison.OrdinalIgnoreCase)).ToList();
    }

    public async Task<IReadOnlySet<string>> GetDisabledSourcesAsync(CancellationToken ct)
    {
        if (cache.TryGetValue(DisabledSourcesCacheKey, out HashSet<string>? cached) && cached is not null)
        {
            return cached;
        }

        try
        {
            using var scope = scopeFactory.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var value = await db.GetSettingAsync("DisabledSources", ct);
            if (value is not null && !string.IsNullOrWhiteSpace(value))
            {
                var list = JsonSerializer.Deserialize(value, AppJsonSerializerContext.Default.ListString);
                if (list is not null)
                {
                    // The set below compares OrdinalIgnoreCase, so the entries keep their original casing and no
                    // per-source lowercase copy is allocated while the settings are parsed.
                    var set = new HashSet<string>(list.Select(s => s.Trim()), StringComparer.OrdinalIgnoreCase);
                    cache.Set(DisabledSourcesCacheKey, set, CacheDuration);
                    return set;
                }
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            logger.LogWarning(ex, "[SourcePriority] Failed to read disabled sources from database");
        }

        var empty = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        cache.Set(DisabledSourcesCacheKey, empty, CacheDuration);
        return empty;
    }

    public async Task SetSourceEnabledAsync(string sourceId, bool enabled, CancellationToken ct)
    {
        var normId = sourceId.Trim().ToLowerInvariant();

        using var scope = scopeFactory.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var value = await db.GetSettingAsync("DisabledSources", ct);

        var list = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (value is not null && !string.IsNullOrWhiteSpace(value))
        {
            try
            {
                var parsed = JsonSerializer.Deserialize(value, AppJsonSerializerContext.Default.ListString);
                if (parsed is not null)
                {
                    foreach (var s in parsed) list.Add(s);
                }
            }
            catch { }
        }

        if (enabled)
        {
            list.Remove(normId);
            list.Remove(MediaMerger.NormalizeSourceKey(normId));
        }
        else
        {
            list.Add(normId);
        }

        var json = JsonSerializer.Serialize(list, AppJsonSerializerContext.Default.HashSetString);
        await db.SetSettingAsync("DisabledSources", json, ct);
        cache.Set(DisabledSourcesCacheKey, list, CacheDuration);
        cache.Remove(PriorityCacheKey);
        dbManager?.InvalidateDisabledFilesCache();
        BumpVersion();
    }

    public void InvalidateCache()
    {
        cache.Remove(PriorityCacheKey);
        cache.Remove(DisabledSourcesCacheKey);
        dbManager?.InvalidateDisabledFilesCache();
        BumpVersion();
    }

    /// <summary>
    /// Folds the user order into the shipped defaults: unknown or duplicate sources are dropped and
    /// any default the user has not mentioned is appended, so a new provider can never be lost by
    /// an old saved list.
    /// </summary>
    public static Dictionary<string, string[]> MergeWithDefaults(Dictionary<string, string[]>? userPriority)
    {
        var result = new Dictionary<string, string[]>(StringComparer.OrdinalIgnoreCase);

        foreach (var (type, defaultSources) in DefaultPriorities)
        {
            var userSources = userPriority is not null && userPriority.TryGetValue(type, out var stored) && stored.Length > 0
                ? stored
                : null;

            if (userSources is null)
            {
                result[type] = defaultSources;
                continue;
            }

            // If the user's stored list was the legacy single-item list ["openlibrary"], upgrade to full default book priorities
            if (string.Equals(type, "book", StringComparison.OrdinalIgnoreCase)
                && userSources.Length == 1
                && string.Equals(userSources[0], "openlibrary", StringComparison.OrdinalIgnoreCase))
            {
                result[type] = defaultSources;
                continue;
            }

            var merged = new List<string>();
            foreach (var source in userSources.Where(s => defaultSources.Contains(s, StringComparer.OrdinalIgnoreCase)))
            {
                if (!merged.Contains(source, StringComparer.OrdinalIgnoreCase))
                {
                    merged.Add(source);
                }
            }

            foreach (var source in defaultSources)
            {
                if (!merged.Contains(source, StringComparer.OrdinalIgnoreCase))
                {
                    merged.Add(source);
                }
            }

            result[type] = [.. merged];
        }

        return result;
    }

    private static List<string> MergePriorityLists(string[] userList, string[] defaultSources)
    {
        if (userList.Length == 1 && string.Equals(userList[0], "openlibrary", StringComparison.OrdinalIgnoreCase))
        {
            return [.. defaultSources];
        }

        var merged = userList.Where(s => defaultSources.Contains(s, StringComparer.OrdinalIgnoreCase)).ToList();
        foreach (var s in defaultSources)
        {
            if (!merged.Contains(s, StringComparer.OrdinalIgnoreCase))
            {
                merged.Add(s);
            }
        }
        return merged;
    }
}
