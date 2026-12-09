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
    /// Background jobs reserve this quota when it is smaller than the provider's limit.
    /// </summary>
    public const int DefaultSafetyReserve = 5;

    private readonly record struct Window(
        int Remaining, int Limit, int ResetSeconds, DateTime UpdatedAt, string ProviderName, bool IsCooldown = false)
    {
        public DateTime? ResetAt => ResetSeconds > 0 ? UpdatedAt.AddSeconds(ResetSeconds) : null;

        public int SecondsUntilReset(DateTime now) => ResetAt is { } resetAt
            ? Math.Max(0, (int)Math.Ceiling((resetAt - now).TotalSeconds))
            : 0;
    }

    private readonly ConcurrentDictionary<string, Window> _limits = new(StringComparer.OrdinalIgnoreCase);
    private readonly AsyncLocal<BackgroundRequestScope?> _backgroundScope = new();

    internal bool HasBackgroundQuota(string providerKey)
    {
        if (!_limits.TryGetValue(NormalizeKey(providerKey), out var window) ||
            window.Remaining > DefaultSafetyReserve)
            return true;

        return (window.ResetAt ?? window.UpdatedAt.AddSeconds(60)) <= DateTime.UtcNow;
    }

    internal bool IsCheckingBackgroundQuota => _backgroundScope.Value is not null;

    internal BackgroundRequestScope RestrictBackgroundRequests() => new(_backgroundScope);

    internal bool CanSendBackgroundRequest(string providerKey)
    {
        if (_backgroundScope.Value is not { } scope || HasBackgroundQuota(providerKey)) return true;
        scope.WasDenied = true;
        return false;
    }

    internal sealed class BackgroundRequestScope : IDisposable
    {
        private readonly AsyncLocal<BackgroundRequestScope?> _current;
        private readonly BackgroundRequestScope? _previous;

        internal BackgroundRequestScope(AsyncLocal<BackgroundRequestScope?> current)
        {
            _current = current;
            _previous = current.Value;
            current.Value = this;
        }

        internal bool WasDenied { get; set; }

        public void Dispose() => _current.Value = _previous;
    }

    private static string NormalizeKey(string providerKey)
    {
        if (string.IsNullOrWhiteSpace(providerKey)) return string.Empty;
        var norm = MediaMerger.NormalizeSourceKey(providerKey);
        return string.IsNullOrWhiteSpace(norm) ? providerKey.Trim().ToLowerInvariant() : norm;
    }

    public void Update(string providerKey, string providerName, int remaining, int limit, int resetSecondsRemaining)
    {
        var now = DateTime.UtcNow;
        var update = new Window(remaining, limit, resetSecondsRemaining, now, providerName);
        _limits.AddOrUpdate(
            NormalizeKey(providerKey),
            MakeWindow(update, limit),
            (_, previous) => previous.IsCooldown && previous.ResetAt > now
                ? previous
                : MakeWindow(update, limit > 0 ? limit : previous.Limit));
    }

    private static Window MakeWindow(Window update, int limit) =>
        update with { Limit = limit > 0 ? Math.Max(limit, update.Remaining) : 0 };

    public ApiRateLimitStatus? GetStatus(string providerKey) =>
        _limits.TryGetValue(NormalizeKey(providerKey), out var window)
            ? ToStatus(window, DateTime.UtcNow)
            : null;

    private static ApiRateLimitStatus ToStatus(Window window, DateTime now)
    {
        var hasReset = window.Limit > 0 || window.IsCooldown;
        return new ApiRateLimitStatus(
            window.ProviderName,
            window.Remaining,
            window.Limit,
            hasReset ? window.SecondsUntilReset(now) : 0,
            window.UpdatedAt,
            hasReset ? window.ResetAt : null);
    }

    public void RecordRateLimitExceeded(string providerKey, string providerName, int fallbackResetSeconds = 60, int limit = 0)
    {
        var cooldown = new Window(0, Math.Max(0, limit), fallbackResetSeconds, DateTime.UtcNow, providerName, IsCooldown: true);
        _limits.AddOrUpdate(
            NormalizeKey(providerKey),
            cooldown,
            (_, previous) => previous.IsCooldown && previous.ResetAt > cooldown.ResetAt
                ? previous
                : cooldown with { Limit = limit > 0 ? limit : previous.Limit });
    }

    /// <summary>
    /// Returns seconds a background job should wait before calling <paramref name="providerKey"/>
    /// so interactive UI calls always retain at least <paramref name="safetyReserve"/> requests.
    /// </summary>
    public int GetBackgroundWaitSeconds(string providerKey, int safetyReserve = DefaultSafetyReserve) =>
        _limits.TryGetValue(NormalizeKey(providerKey), out var window)
            ? GetBackgroundWaitSeconds(window, safetyReserve, DateTime.UtcNow)
            : 0;

    private static int GetBackgroundWaitSeconds(Window window, int safetyReserve, DateTime now)
    {
        if (!window.IsCooldown && (window.Limit <= Math.Max(0, safetyReserve) || window.Remaining > safetyReserve))
        {
            return 0;
        }

        if (window.ResetAt is not null)
        {
            return window.SecondsUntilReset(now);
        }

        return window.IsCooldown
            ? 0
            : Math.Max(0, (int)Math.Ceiling((window.UpdatedAt.AddSeconds(60) - now).TotalSeconds));
    }

    /// <summary>
    /// Returns all currently rate-limited providers whose remaining quota is at or below
    /// <paramref name="safetyReserve"/> and whose window reset is still pending.
    /// </summary>
    public IReadOnlyList<(string Key, ApiRateLimitStatus Status, int WaitSeconds)> GetConstrainedProviders(
        int safetyReserve = DefaultSafetyReserve)
    {
        var list = new List<(string Key, ApiRateLimitStatus Status, int WaitSeconds)>();
        var now = DateTime.UtcNow;
        foreach (var (key, window) in _limits)
        {
            var wait = GetBackgroundWaitSeconds(window, safetyReserve, now);
            if (wait > 0)
            {
                list.Add((key, ToStatus(window, now), wait));
            }
        }
        return list;
    }

    /// <summary>
    /// Waits for active cooldowns and rate-limit windows constrained by <paramref name="safetyReserve"/>.
    /// </summary>
    public async Task WaitForReserveAsync(
        string providerKey,
        CancellationToken ct,
        int safetyReserve = DefaultSafetyReserve,
        Func<ApiRateLimitStatus, int, Task>? onWait = null)
    {
        var key = NormalizeKey(providerKey);
        while (_limits.TryGetValue(key, out var window))
        {
            var now = DateTime.UtcNow;
            var waitSeconds = GetBackgroundWaitSeconds(window, safetyReserve, now);
            if (waitSeconds <= 0) return;

            if (onWait is not null)
            {
                await onWait(ToStatus(window, now), waitSeconds);
            }

            await Task.Delay(TimeSpan.FromSeconds(waitSeconds), ct);
            MarkWindowReset(key, safetyReserve);
        }
    }

    internal void MarkWindowReset(string providerKey, int safetyReserve = DefaultSafetyReserve)
    {
        var key = NormalizeKey(providerKey);
        var now = DateTime.UtcNow;
        if (_limits.TryGetValue(key, out var window)
            && (window.IsCooldown || (window.Limit > safetyReserve && window.Remaining <= safetyReserve))
            && GetBackgroundWaitSeconds(window, safetyReserve, now) == 0)
        {
            _limits.TryUpdate(key, new Window(window.Limit, window.Limit, 0, now, window.ProviderName), window);
        }
    }

    public IReadOnlyList<ApiRateLimitStatus> GetAll()
    {
        var now = DateTime.UtcNow;
        var result = new List<ApiRateLimitStatus>(_limits.Count);

        foreach (var window in _limits.Values)
        {
            result.Add(ToStatus(window, now));
        }

        result.Sort((a, b) => string.Compare(a.Provider, b.Provider, StringComparison.OrdinalIgnoreCase));
        return result;
    }
}
