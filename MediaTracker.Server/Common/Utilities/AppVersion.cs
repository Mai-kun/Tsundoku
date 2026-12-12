using System.Reflection;

namespace MediaTracker.Server.Common.Utilities;

/// <summary>
/// Resolves and formats the application version from assembly metadata without a trailing zero revision.
/// </summary>
internal static class AppVersion
{
    public static string Current { get; } = ResolveCurrent(typeof(AppVersion).Assembly);

    public static Version CurrentComparable { get; } = ParseComparable(Current);

    internal static void EnsureExpectedRelease(string tag)
    {
        if (!string.Equals(tag, $"v{Current}", StringComparison.Ordinal))
            throw new IOException($"The updated executable reports {Current}, but the signed release is {tag}.");
    }

    internal static string ResolveCurrent(Assembly assembly)
    {
        var infoVersion = assembly
            .GetCustomAttribute<AssemblyInformationalVersionAttribute>()?
            .InformationalVersion;

        if (!string.IsNullOrWhiteSpace(infoVersion))
        {
            var plusIdx = infoVersion.IndexOf('+', StringComparison.Ordinal);
            var clean = (plusIdx >= 0 ? infoVersion[..plusIdx] : infoVersion).Trim();
            if (!string.IsNullOrEmpty(clean))
            {
                return FormatString(clean);
            }
        }

        var version = assembly.GetName().Version;
        return version is null ? "0.0.0" : FormatVersion(version);
    }

    internal static string FormatString(string raw)
    {
        var trimmed = raw.Trim().TrimStart('v', 'V');
        if (trimmed.Contains('-', StringComparison.Ordinal))
        {
            return trimmed;
        }

        return Version.TryParse(trimmed, out var parsed)
            ? FormatVersion(parsed)
            : trimmed;
    }

    internal static string FormatVersion(Version version) =>
        version.Revision > 0
            ? version.ToString(4)
            : version.Build >= 0
                ? version.ToString(3)
                : version.ToString(2);

    internal static Version ParseComparable(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw))
        {
            return new Version(0, 0, 0, 0);
        }

        var core = raw.Trim().TrimStart('v', 'V');
        var sepIdx = core.IndexOf('-', StringComparison.Ordinal);
        if (sepIdx >= 0)
        {
            core = core[..sepIdx];
        }

        var plusIdx = core.IndexOf('+', StringComparison.Ordinal);
        if (plusIdx >= 0)
        {
            core = core[..plusIdx];
        }

        if (!Version.TryParse(core, out var parsed))
        {
            return new Version(0, 0, 0, 0);
        }

        return new Version(
            parsed.Major,
            Math.Max(0, parsed.Minor),
            Math.Max(0, parsed.Build),
            Math.Max(0, parsed.Revision));
    }
}
