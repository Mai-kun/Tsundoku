using System.Text.Json;
using Microsoft.Win32;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

/// <summary>
/// Reads local Steam custom collections from
/// <c>userdata/*/config/cloudstorage/cloud-storage-namespace-1.json</c>.
/// </summary>
public static class SteamCollectionReader
{
    private const long SteamId64Base = 76561197960265728L;

    public static IReadOnlyDictionary<string, string> ReadLocalCollections(string? steamId64 = null)
    {
        var steamRoot = FindSteamDirectory();
        if (string.IsNullOrWhiteSpace(steamRoot))
        {
            return new Dictionary<string, string>(StringComparer.Ordinal);
        }

        var userdataDir = Path.Combine(steamRoot, "userdata");
        if (!Directory.Exists(userdataDir))
        {
            return new Dictionary<string, string>(StringComparer.Ordinal);
        }

        var candidateFiles = new List<string>();
        if (long.TryParse(steamId64, out var id64) && id64 > SteamId64Base)
        {
            var accountId = (id64 - SteamId64Base).ToString(global::System.Globalization.CultureInfo.InvariantCulture);
            var exact = Path.Combine(userdataDir, accountId, "config", "cloudstorage", "cloud-storage-namespace-1.json");
            if (File.Exists(exact))
            {
                candidateFiles.Add(exact);
            }
        }

        if (candidateFiles.Count == 0)
        {
            try
            {
                foreach (var dir in Directory.EnumerateDirectories(userdataDir))
                {
                    var path = Path.Combine(dir, "config", "cloudstorage", "cloud-storage-namespace-1.json");
                    if (File.Exists(path))
                    {
                        candidateFiles.Add(path);
                    }
                }
            }
            catch
            {
                return new Dictionary<string, string>(StringComparer.Ordinal);
            }
        }

        foreach (var file in candidateFiles)
        {
            try
            {
                var json = File.ReadAllText(file);
                var parsed = ParseCloudStorageJson(json);
                if (parsed.Count > 0)
                {
                    return parsed;
                }
            }
            catch
            {
                // Ignore unreadable or corrupt local Steam files and continue.
            }
        }

        return new Dictionary<string, string>(StringComparer.Ordinal);
    }

    public static IReadOnlyDictionary<string, string> ParseCloudStorageJson(string json)
    {
        var map = new Dictionary<string, string>(StringComparer.Ordinal);
        if (string.IsNullOrWhiteSpace(json)) return map;

        using var doc = JsonDocument.Parse(json);
        if (doc.RootElement.ValueKind != JsonValueKind.Array) return map;

        foreach (var entry in doc.RootElement.EnumerateArray())
        {
            if (entry.ValueKind != JsonValueKind.Array || entry.GetArrayLength() < 2) continue;
            var key = entry[0].ValueKind == JsonValueKind.String ? entry[0].GetString() : null;
            if (string.IsNullOrWhiteSpace(key) || !key.StartsWith("user-collections.", StringComparison.Ordinal))
            {
                continue;
            }

            var meta = entry[1];
            if (meta.ValueKind != JsonValueKind.Object) continue;
            if (meta.TryGetProperty("is_deleted", out var deletedProp) && deletedProp.ValueKind == JsonValueKind.True)
            {
                continue;
            }

            if (!meta.TryGetProperty("value", out var valueProp) || valueProp.ValueKind != JsonValueKind.String)
            {
                continue;
            }

            var rawValue = valueProp.GetString();
            if (string.IsNullOrWhiteSpace(rawValue)) continue;

            try
            {
                using var colDoc = JsonDocument.Parse(rawValue);
                var colRoot = colDoc.RootElement;
                if (colRoot.ValueKind != JsonValueKind.Object) continue;

                var name = colRoot.TryGetProperty("name", out var nameProp) && nameProp.ValueKind == JsonValueKind.String
                    ? nameProp.GetString()?.Trim()
                    : null;
                if (string.IsNullOrWhiteSpace(name)) continue;

                if (!colRoot.TryGetProperty("added", out var addedProp) || addedProp.ValueKind != JsonValueKind.Array)
                {
                    continue;
                }

                foreach (var appEl in addedProp.EnumerateArray())
                {
                    var appId = appEl.ValueKind switch
                    {
                        JsonValueKind.Number => appEl.GetRawText(),
                        JsonValueKind.String => appEl.GetString()?.Trim(),
                        _ => null
                    };
                    if (!string.IsNullOrWhiteSpace(appId))
                    {
                        map.TryAdd(appId, name);
                    }
                }
            }
            catch (JsonException)
            {
                // Skip malformed collection entry.
            }
        }

        return map;
    }

    private static string? FindSteamDirectory()
    {
        if (OperatingSystem.IsWindows())
        {
            try
            {
                var hkcu = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) as string;
                if (!string.IsNullOrWhiteSpace(hkcu) && Directory.Exists(hkcu)) return hkcu;

                var hklmWow = Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Valve\Steam", "InstallPath", null) as string;
                if (!string.IsNullOrWhiteSpace(hklmWow) && Directory.Exists(hklmWow)) return hklmWow;

                var hklm = Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\Valve\Steam", "InstallPath", null) as string;
                if (!string.IsNullOrWhiteSpace(hklm) && Directory.Exists(hklm)) return hklm;
            }
            catch
            {
                // Registry unavailable or restricted.
            }

            foreach (var fallback in new[] { @"C:\Program Files (x86)\Steam", @"C:\Program Files\Steam" })
            {
                if (Directory.Exists(fallback)) return fallback;
            }
            return null;
        }

        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        if (string.IsNullOrWhiteSpace(home)) return null;

        foreach (var candidate in new[]
        {
            Path.Combine(home, ".steam", "steam"),
            Path.Combine(home, ".local", "share", "Steam"),
            Path.Combine(home, "Library", "Application Support", "Steam")
        })
        {
            if (Directory.Exists(candidate)) return candidate;
        }

        return null;
    }
}
