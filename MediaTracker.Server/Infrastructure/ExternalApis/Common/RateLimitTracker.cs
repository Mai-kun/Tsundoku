using System.Collections.Concurrent;
using MediaTracker.Server.Domain.Rules;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Common;

public sealed record ApiRateLimitStatus(
    string Provider,
    int Remaining,
    int Limit,
    int ResetSecondsRemaining,
    DateTime UpdatedAt,
    DateTime? ResetAt = null);

public sealed class RateLimitTracker
{
    /// <summary>
    /// Minimum remaining requests reserved exclusively for interactive user actions in the UI.
    /// Background enrichment jobs must pause at Remaining &lt;= SafetyReserve and wait for ResetAt.
    /// </summary>
    public const int DefaultSafetyReserve = 5;

    private readonly ConcurrentDictionary<string, (int Remaining, int Limit, int ResetSeconds, DateTime UpdatedAt, string ProviderName)> _limits =
        new(StringComparer.OrdinalIgnoreCase);

    private static string NormalizeKey(string providerKey)
    {
        if (string.IsNullOrWhiteSpace(providerKey)) return string.Empty;
        var norm = MediaMerger.NormalizeSourceKey(providerKey);
        return string.IsNullOrWhiteSpace(norm) ? providerKey.Trim().ToLowerInvariant() : norm;
    }

    public void Update(string providerKey, string providerName, int remaining, int limit, int resetSecondsRemaining)
    {
        var key = NormalizeKey(providerKey);
        if (limit <= 0 && _limits.TryGetValue(key, out var prev) && prev.Limit > 0)
        {
            limit = prev.Limit;
        }

        if (limit > 0 && remaining > limit)
        {
            limit = remaining;
        }

        _limits[key] = (remaining, limit, resetSecondsRemaining, DateTime.UtcNow, providerName);
    }

    public ApiRateLimitStatus? GetStatus(string providerKey)
    {
        var key = NormalizeKey(providerKey);
        if (_limits.TryGetValue(key, out var tuple))
        {
            var elapsed = (int)(DateTime.UtcNow - tuple.UpdatedAt).TotalSeconds;
            var currentReset = Math.Max(0, tuple.ResetSeconds - elapsed);
            var resetAt = tuple.ResetSeconds > 0
                ? tuple.UpdatedAt.AddSeconds(tuple.ResetSeconds)
                : (DateTime?)null;
            return new ApiRateLimitStatus(
                tuple.ProviderName,
                tuple.Remaining,
                tuple.Limit,
                currentReset,
                tuple.UpdatedAt,
                resetAt);
        }
        return null;
    }

    public void RecordRateLimitExceeded(string providerKey, string providerName, int fallbackResetSeconds = 60)
    {
        var key = NormalizeKey(providerKey);
        _limits.AddOrUpdate(
            key,
            _ => (0, 90, fallbackResetSeconds, DateTime.UtcNow, providerName),
            (_, prev) => (0, prev.Limit > 0 ? prev.Limit : 90, fallbackResetSeconds, DateTime.UtcNow, providerName));
    }

    /// <summary>
    /// Returns seconds a background job should wait before calling <paramref name="providerKey"/>
    /// so interactive UI calls always retain at least <paramref name="safetyReserve"/> requests.
    /// </summary>
    public int GetBackgroundWaitSeconds(string providerKey, int safetyReserve = DefaultSafetyReserve)
    {
        if (string.IsNullOrWhiteSpace(providerKey)) return 0;

        var status = GetStatus(providerKey);
        if (status is null || status.Remaining > safetyReserve)
        {
            return 0;
        }

        if (status.ResetSecondsRemaining > 0)
        {
            return status.ResetSecondsRemaining + 1;
        }

        // If the window already expired (ResetSecondsRemaining == 0) but no new response has arrived yet,
        // wait only if no reset duration was provided at all and we just hit <= reserve recently.
        if (status.ResetAt is null)
        {
            var elapsed = (int)(DateTime.UtcNow - status.UpdatedAt).TotalSeconds;
            if (elapsed < 60)
            {
                return Math.Max(1, 60 - elapsed);
            }
        }

        return 0;
    }

    /// <summary>
    /// Returns all currently rate-limited providers whose remaining quota is at or below
    /// <paramref name="safetyReserve"/> and whose window reset is still pending.
    /// </summary>
    public IReadOnlyList<(string Key, ApiRateLimitStatus Status, int WaitSeconds)> GetConstrainedProviders(
        int safetyReserve = DefaultSafetyReserve)
    {
        var list = new List<(string Key, ApiRateLimitStatus Status, int WaitSeconds)>();
        foreach (var key in _limits.Keys)
        {
            var wait = GetBackgroundWaitSeconds(key, safetyReserve);
            if (wait > 0 && GetStatus(key) is { } status)
            {
                list.Add((key, status, wait));
            }
        }
        return list;
    }

    /// <summary>
    /// Pauses the caller until the provider's rate-limit window resets whenever remaining quota is
    /// at or below <paramref name="safetyReserve"/>. Does not throw or skip the provider.
    /// </summary>
    public async Task WaitForReserveAsync(
        string providerKey,
        CancellationToken ct,
        int safetyReserve = DefaultSafetyReserve,
        Func<ApiRateLimitStatus, int, Task>? onWait = null)
    {
        var waitSeconds = GetBackgroundWaitSeconds(providerKey, safetyReserve);
        if (waitSeconds <= 0) return;

        var status = GetStatus(providerKey);
        if (status is not null && onWait is not null)
        {
            await onWait(status, waitSeconds);
        }

        await Task.Delay(TimeSpan.FromSeconds(waitSeconds), ct);
        MarkWindowReset(providerKey, safetyReserve);
    }

    internal void MarkWindowReset(string providerKey, int safetyReserve = DefaultSafetyReserve)
    {
        var key = NormalizeKey(providerKey);
        if (_limits.TryGetValue(key, out var tuple) && tuple.Remaining <= safetyReserve)
        {
            var restored = tuple.Limit > safetyReserve ? tuple.Limit : Math.Max(30, safetyReserve + 10);
            _limits[key] = (restored, tuple.Limit, 0, DateTime.UtcNow, tuple.ProviderName);
        }
    }

    public IReadOnlyList<ApiRateLimitStatus> GetAll()
    {
        var now = DateTime.UtcNow;
        var result = new List<ApiRateLimitStatus>(_limits.Count);

        foreach (var (_, (remaining, limit, resetSeconds, updatedAt, providerName)) in _limits)
        {
            var elapsed = (int)(now - updatedAt).TotalSeconds;
            var currentReset = Math.Max(0, resetSeconds - elapsed);
            var resetAt = resetSeconds > 0 ? updatedAt.AddSeconds(resetSeconds) : (DateTime?)null;
            result.Add(new ApiRateLimitStatus(
                providerName,
                remaining,
                limit,
                currentReset,
                updatedAt,
                resetAt));
        }

        result.Sort((a, b) => string.Compare(a.Provider, b.Provider, StringComparison.OrdinalIgnoreCase));
        return result;
    }
}
