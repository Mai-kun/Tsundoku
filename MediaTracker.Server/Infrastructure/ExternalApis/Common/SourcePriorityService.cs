using System.Collections.Frozen;
using MediaTracker.Server.Features.Settings;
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

    public async ValueTask<IReadOnlyList<string>> GetPrioritiesAsync(string type, CancellationToken ct)
    {
        var normalizedType = type?.Trim() ?? string.Empty;
        var defaults = DefaultPriorities.TryGetValue(normalizedType, out var def) ? def : [normalizedType];
        var (priorities, disabled) = await GetSnapshotAsync(ct);
        IReadOnlyList<string> ordered = priorities.TryGetValue(normalizedType, out var list) && list.Length > 0
            ? MergePriorityLists(list, defaults) : defaults;
        return FilterAvailable(disabled.Count == 0 ? ordered : ordered
            .Where(s => !disabled.Contains(MediaMerger.NormalizeSourceKey(s)) && !disabled.Contains(s)).ToList());
    }

    private sealed record SourceSnapshot(Dictionary<string, string[]> Priorities, HashSet<string> Disabled);

    private async ValueTask<SourceSnapshot> GetSnapshotAsync(CancellationToken ct)
    {
        // A read already in flight cannot repopulate the new generation after invalidation.
        var key = (PriorityCacheKey, Version);
        if (cache.TryGetValue(key, out SourceSnapshot? cached) && cached is not null) return cached;
        try
        {
            using var scope = scopeFactory.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var rows = await AppSettingStore.ReadManyAsync(db, ct, "SourcePriority", "DisabledSources");
            var priorities = JsonSettings.TryDeserialize<Dictionary<string, string[]>>(
                rows.GetValueOrDefault("SourcePriority")) ?? [];
            var disabled = JsonSettings.TryDeserialize<List<string>>(rows.GetValueOrDefault("DisabledSources")) ?? [];
            var snapshot = new SourceSnapshot(new(priorities, StringComparer.OrdinalIgnoreCase),
                new(disabled.Select(s => s.Trim()), StringComparer.OrdinalIgnoreCase));
            cache.Set(key, snapshot, CacheDuration);
            return snapshot;
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            logger.LogWarning(ex, "[SourcePriority] Failed to load source settings, falling back to defaults");
            return new SourceSnapshot([], []);
        }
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

    public async Task<IReadOnlySet<string>> GetDisabledSourcesAsync(CancellationToken ct) =>
        (await GetSnapshotAsync(ct)).Disabled;

    public void InvalidateCache()
    {
        var old = Interlocked.Increment(ref _version) - 1;
        cache.Remove((PriorityCacheKey, old));
        cache.Remove(("settings:offline_mode", old));
        dbManager?.InvalidateDisabledFilesCache();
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
