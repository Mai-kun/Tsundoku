using System.Text.Json;
using System.Text.RegularExpressions;
using MediaTracker.Server.Common.Json;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Providers.Steam;

internal static partial class SteamCoverArt
{
    public static string LibraryUrl(string appId) =>
        $"https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/{appId}/library_600x900.jpg";

    public static string LegacyHeaderUrl(string appId) =>
        $"https://cdn.akamai.steamstatic.com/steam/apps/{appId}/header.jpg";

    public static string? GetLegacyLibraryAppId(string? url)
    {
        if (!TryParseCdnUrl(url, out var uri)) return null;
        var match = LegacyLibraryPath().Match(uri.AbsolutePath);
        return match.Success ? match.Groups[1].Value : null;
    }

    public static string? GetStoreHeaderUrl(string? url, string appId) =>
        TryParseCdnUrl(url, out var uri) && uri.Scheme == "https"
            && uri.AbsolutePath.Contains($"/steam/apps/{appId}/", StringComparison.Ordinal)
            ? uri.AbsoluteUri
            : null;

    public static async Task<string?> FetchStoreHeaderUrlAsync(HttpClient client, string appId, CancellationToken ct)
    {
        try
        {
            var url = $"https://store.steampowered.com/api/appdetails?appids={appId}&cc=US";
            using var response = await client.GetAsync(url, HttpCompletionOption.ResponseHeadersRead, ct);
            if (!response.IsSuccessStatusCode) return null;

            var details = await response.Content.ReadFromJsonAsync(AppJsonSerializerContext.Default.DictionaryStringSteamAppDetailsWrapper, ct);
            return details is not null && details.TryGetValue(appId, out var detail) && detail.Success
                ? GetStoreHeaderUrl(detail.Data?.HeaderImage, appId)
                : null;
        }
        catch (Exception ex) when (ex is HttpRequestException or JsonException)
        {
            return null;
        }
    }

    private static bool TryParseCdnUrl(string? url, [System.Diagnostics.CodeAnalysis.NotNullWhen(true)] out Uri? uri) =>
        Uri.TryCreate(url, UriKind.Absolute, out uri)
        && uri.Scheme is "http" or "https"
        && (uri.Host.EndsWith(".steamstatic.com", StringComparison.OrdinalIgnoreCase)
            || uri.Host.Equals("steamcdn-a.akamaihd.net", StringComparison.OrdinalIgnoreCase));

    [GeneratedRegex(@"^(?:/store_item_assets)?/steam/apps/([0-9]+)/library_600x900[^/]*\.jpg$", RegexOptions.IgnoreCase)]
    private static partial Regex LegacyLibraryPath();
}
