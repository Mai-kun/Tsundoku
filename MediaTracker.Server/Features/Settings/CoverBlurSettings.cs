using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Settings;

public static class CoverBlurSettings
{
    internal const string Key = "BlurredCoverSources";
    private static readonly IReadOnlyDictionary<string, string> KnownSources = MetadataSourceRegistry.BuildSourceKeyAliases();

    public static bool IsBlurred(MediaItem item, IReadOnlyList<string>? blurredSources = null) =>
        item.IsCoverBlurred ?? IsSourceBlurred(item.ExternalSource, blurredSources);

    public static bool IsSourceBlurred(string? externalSource, IReadOnlyList<string>? blurredSources) =>
        blurredSources is { Count: > 0 } && !string.IsNullOrWhiteSpace(externalSource)
        && blurredSources.Contains(NormalizeSource(externalSource), StringComparer.OrdinalIgnoreCase);

    public static string[]? Normalize(IEnumerable<string> sources)
    {
        var normalized = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var source in sources)
        {
            if (string.IsNullOrWhiteSpace(source) || !KnownSources.ContainsKey(source.Trim())) return null;
            var id = NormalizeSource(source);
            normalized.Add(id);
        }
        return normalized.Order(StringComparer.Ordinal).ToArray();
    }

    private static string NormalizeSource(string source)
    {
        var trimmed = source.Trim();
        if (!KnownSources.TryGetValue(trimmed, out var id)) return MediaMerger.NormalizeSourceKey(trimmed);
        // SocialLib shares a client across these sites, but their covers have separate defaults.
        return id == "sociallib" ? trimmed.ToLowerInvariant() : id;
    }

    public static async Task<string[]> ReadAsync(AppDbContext db, CancellationToken ct)
        => Parse(await AppSettingStore.ReadAsync(db, Key, ct));

    internal static string[] Parse(string? json)
    {
        if (json is null) return [];

        try
        {
            return JsonSerializer.Deserialize(json, AppJsonSerializerContext.Default.StringArray) ?? [];
        }
        catch (JsonException)
        {
            return [];
        }
    }

    internal static string Serialize(string[] sources) =>
        JsonSerializer.Serialize(sources, AppJsonSerializerContext.Default.StringArray);
}
