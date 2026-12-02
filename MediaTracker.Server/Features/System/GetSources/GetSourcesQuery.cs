using MediaTracker.Server.Domain.Common;

namespace MediaTracker.Server.Features.System.GetSources;

public sealed record SourceInfo(
    string Id,
    string Name,
    string Description,
    string[] MediaTypes,
    bool RequiresApiKey,
    bool OptionalApiKey,
    bool IsConfigured,
    bool HasKey,
    string? MaskedKey,
    bool IsEnabled,
    /// <summary>True for site scrapers (no public API); the settings list splits on it.</summary>
    bool IsScraper = false,
    /// <summary>Источник отмечен в ProxiedSources — его трафик идёт через настроенный прокси.</summary>
    bool IsProxied = false,
    /// <summary>True when a browser session / user token is active (e.g. SocialLib or Simkl Auth V2).</summary>
    bool HasSession = false,
    /// <summary>Masked preview of the active browser session token.</summary>
    string? MaskedSession = null,
    /// <summary>Numeric user ID extracted server-side from the raw session token when available.</summary>
    long? UserId = null);

/// <summary>
/// The settings screen's source list. It is produced by asking the container what providers exist,
/// so a new provider file shows up here without anyone maintaining a second list.
/// </summary>
public interface IGetSourcesHandler
{
    Task<Result<IReadOnlyList<SourceInfo>>> HandleAsync(CancellationToken ct);
}
