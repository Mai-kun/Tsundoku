using System.Globalization;
using System.Text;
using System.Text.Json;
using Microsoft.Win32;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

public sealed record SteamLocalAppInfo(
    int PlaytimeMinutes,
    int Playtime2WeeksMinutes,
    DateTime? LastPlayedUtc);

public sealed record SteamLocalAccountData(
    IReadOnlyDictionary<string, string> CollectionsByAppId,
    IReadOnlyDictionary<string, SteamLocalAppInfo> AppStatsByAppId,
    string? SteamRoot);

/// <summary>
/// Reads local Steam custom collections (<c>cloud-storage-namespace-1.json</c>),
/// playtime/last-played stats (<c>localconfig.vdf</c>), and installed app manifests
/// (<c>appmanifest_*.acf</c>).
/// </summary>
public static class SteamCollectionReader
{
    private const long SteamId64Base = 76561197960265728L;

    public static IReadOnlyDictionary<string, string> ReadLocalCollections(string? steamId64 = null) =>
        ReadLocalAccountData(steamId64).CollectionsByAppId;

    public static SteamLocalAccountData ReadLocalAccountData(string? steamId64 = null) =>
        ReadLocalAccountData(FindSteamDirectory(), steamId64);

    internal static SteamLocalAccountData ReadLocalAccountData(string? steamRoot, string? steamId64)
    {
        if (string.IsNullOrWhiteSpace(steamRoot))
        {
            return new SteamLocalAccountData(
                new Dictionary<string, string>(StringComparer.Ordinal),
                new Dictionary<string, SteamLocalAppInfo>(StringComparer.Ordinal),
                null);
        }

        var accountDir = ResolveAccountDirectory(steamRoot, steamId64);
        var collections = new Dictionary<string, string>(StringComparer.Ordinal);
        var appStats = new Dictionary<string, SteamLocalAppInfo>(StringComparer.Ordinal);

        if (!string.IsNullOrWhiteSpace(accountDir))
        {
            var cloudPath = Path.Combine(accountDir, "config", "cloudstorage", "cloud-storage-namespace-1.json");
            if (File.Exists(cloudPath))
            {
                try
                {
                    foreach (var kvp in ParseCloudStorageJson(File.ReadAllText(cloudPath)))
                    {
                        collections[kvp.Key] = kvp.Value;
                    }
                }
                catch
                {
                    // Ignore unreadable or corrupt local Steam files.
                }
            }

            var localConfigPath = Path.Combine(accountDir, "config", "localconfig.vdf");
            if (File.Exists(localConfigPath))
            {
                try
                {
                    foreach (var kvp in ParseLocalConfigVdf(File.ReadAllText(localConfigPath)))
                    {
                        appStats[kvp.Key] = kvp.Value;
                    }
                }
                catch
                {
                    // Ignore unreadable or corrupt localconfig.vdf.
                }
            }
        }

        return new SteamLocalAccountData(collections, appStats, steamRoot);
    }

    public static IReadOnlyDictionary<string, string> ReadInstalledAppNames(
        string? steamRoot,
        IEnumerable<string> appIds)
    {
        var result = new Dictionary<string, string>(StringComparer.Ordinal);
        if (string.IsNullOrWhiteSpace(steamRoot)) return result;

        var targetIds = new HashSet<string>(
            appIds.Where(id => !string.IsNullOrWhiteSpace(id)).Select(id => id.Trim()),
            StringComparer.Ordinal);
        if (targetIds.Count == 0) return result;

        foreach (var steamAppsDir in GetSteamAppsDirectories(steamRoot))
        {
            foreach (var appId in targetIds)
            {
                if (result.ContainsKey(appId)) continue;
                var manifestPath = Path.Combine(steamAppsDir, $"appmanifest_{appId}.acf");
                if (!File.Exists(manifestPath)) continue;

                try
                {
                    var name = ParseAppManifestName(File.ReadAllText(manifestPath));
                    if (!string.IsNullOrWhiteSpace(name))
                    {
                        result[appId] = name;
                    }
                }
                catch
                {
                    // Ignore unreadable manifest.
                }
            }
        }

        return result;
    }

    public static IReadOnlyDictionary<string, string> ParseCloudStorageJson(string json)
    {
        var map = new Dictionary<string, string>(StringComparer.Ordinal);
        if (string.IsNullOrWhiteSpace(json)) return map;

        using var doc = JsonDocument.Parse(json);
        if (doc.RootElement.ValueKind != JsonValueKind.Array) return map;

        var parsedCollections = new List<(int Priority, int Order, string Name, List<string> AppIds)>();
        var order = 0;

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

                HashSet<string>? removed = null;
                if (colRoot.TryGetProperty("removed", out var removedProp) && removedProp.ValueKind == JsonValueKind.Array)
                {
                    foreach (var remEl in removedProp.EnumerateArray())
                    {
                        var remId = ExtractAppId(remEl);
                        if (!string.IsNullOrWhiteSpace(remId))
                        {
                            removed ??= new HashSet<string>(StringComparer.Ordinal);
                            removed.Add(remId);
                        }
                    }
                }

                var appIds = new List<string>();
                foreach (var appEl in addedProp.EnumerateArray())
                {
                    var appId = ExtractAppId(appEl);
                    if (!string.IsNullOrWhiteSpace(appId) && (removed is null || !removed.Contains(appId)))
                    {
                        appIds.Add(appId);
                    }
                }

                if (appIds.Count > 0)
                {
                    parsedCollections.Add((CollectionPriority(key, name), order++, name, appIds));
                }
            }
            catch (JsonException)
            {
                // Skip malformed collection entry.
            }
        }

        // Custom/status collections take precedence over Steam's built-in "Избранное"/"Скрыто"
        // so a completed game that is also starred stays in "Пройдено" instead of being stolen.
        foreach (var col in parsedCollections.OrderBy(c => c.Priority).ThenBy(c => c.Order))
        {
            foreach (var appId in col.AppIds)
            {
                map.TryAdd(appId, col.Name);
            }
        }

        return map;
    }

    public static IReadOnlyDictionary<string, SteamLocalAppInfo> ParseLocalConfigVdf(string vdfContent)
    {
        var result = new Dictionary<string, SteamLocalAppInfo>(StringComparer.Ordinal);
        if (string.IsNullOrWhiteSpace(vdfContent)) return result;

        var tokens = TokenizeVdf(vdfContent);
        var idx = 0;

        if (!TryEnterRootPath(tokens, ref idx, ["Software", "Valve", "Steam", "apps"]))
        {
            return result;
        }

        // Currently positioned right after '{' of "apps".
        while (idx < tokens.Count)
        {
            var token = tokens[idx++];
            if (token.Kind == VdfTokenKind.CloseBrace) break;
            if (token.Kind != VdfTokenKind.Word) continue;

            var appId = token.Value.Trim();
            if (idx >= tokens.Count) break;

            if (tokens[idx].Kind == VdfTokenKind.OpenBrace)
            {
                idx++; // consume '{'
                var playtime = 0;
                var playtime2Wks = 0;
                DateTime? lastPlayedUtc = null;

                while (idx < tokens.Count)
                {
                    var inner = tokens[idx++];
                    if (inner.Kind == VdfTokenKind.CloseBrace) break;
                    if (inner.Kind != VdfTokenKind.Word) continue;

                    var propKey = inner.Value;
                    if (idx >= tokens.Count) break;

                    if (tokens[idx].Kind == VdfTokenKind.OpenBrace)
                    {
                        idx++;
                        SkipVdfBlock(tokens, ref idx);
                    }
                    else if (tokens[idx].Kind == VdfTokenKind.Word)
                    {
                        var propVal = tokens[idx++].Value;
                        if (propKey.Equals("Playtime", StringComparison.OrdinalIgnoreCase) &&
                            int.TryParse(propVal, NumberStyles.Integer, CultureInfo.InvariantCulture, out var pt))
                        {
                            playtime = Math.Max(0, pt);
                        }
                        else if (propKey.Equals("Playtime2wks", StringComparison.OrdinalIgnoreCase) &&
                                 int.TryParse(propVal, NumberStyles.Integer, CultureInfo.InvariantCulture, out var pt2))
                        {
                            playtime2Wks = Math.Max(0, pt2);
                        }
                        else if (propKey.Equals("LastPlayed", StringComparison.OrdinalIgnoreCase) &&
                                 long.TryParse(propVal, NumberStyles.Integer, CultureInfo.InvariantCulture, out var unixSec) &&
                                 unixSec > 0)
                        {
                            lastPlayedUtc = DateTimeOffset.FromUnixTimeSeconds(unixSec).UtcDateTime;
                        }
                    }
                }

                if (!string.IsNullOrWhiteSpace(appId))
                {
                    result[appId] = new SteamLocalAppInfo(playtime, playtime2Wks, lastPlayedUtc);
                }
            }
            else if (tokens[idx].Kind == VdfTokenKind.Word)
            {
                idx++; // skip scalar
            }
        }

        return result;
    }

    public static string? ParseAppManifestName(string acfContent)
    {
        if (string.IsNullOrWhiteSpace(acfContent)) return null;
        var tokens = TokenizeVdf(acfContent);
        var idx = 0;

        if (!TryEnterRootPath(tokens, ref idx, []))
        {
            return null;
        }

        while (idx < tokens.Count)
        {
            var token = tokens[idx++];
            if (token.Kind == VdfTokenKind.CloseBrace) break;
            if (token.Kind != VdfTokenKind.Word) continue;

            if (idx >= tokens.Count) break;
            if (tokens[idx].Kind == VdfTokenKind.OpenBrace)
            {
                idx++;
                SkipVdfBlock(tokens, ref idx);
            }
            else if (tokens[idx].Kind == VdfTokenKind.Word)
            {
                var val = tokens[idx++].Value;
                if (token.Value.Equals("name", StringComparison.OrdinalIgnoreCase) &&
                    !string.IsNullOrWhiteSpace(val))
                {
                    return val.Trim();
                }
            }
        }

        return null;
    }

    public static IReadOnlyList<string> ParseLibraryFoldersVdf(string vdfContent)
    {
        var paths = new List<string>();
        if (string.IsNullOrWhiteSpace(vdfContent)) return paths;

        var tokens = TokenizeVdf(vdfContent);
        var idx = 0;
        if (!TryEnterRootPath(tokens, ref idx, []))
        {
            return paths;
        }

        while (idx < tokens.Count)
        {
            var token = tokens[idx++];
            if (token.Kind == VdfTokenKind.CloseBrace) break;
            if (token.Kind != VdfTokenKind.Word) continue;

            if (idx >= tokens.Count) break;
            if (tokens[idx].Kind == VdfTokenKind.OpenBrace)
            {
                idx++;
                while (idx < tokens.Count)
                {
                    var inner = tokens[idx++];
                    if (inner.Kind == VdfTokenKind.CloseBrace) break;
                    if (inner.Kind != VdfTokenKind.Word) continue;
                    if (idx >= tokens.Count) break;

                    if (tokens[idx].Kind == VdfTokenKind.OpenBrace)
                    {
                        idx++;
                        SkipVdfBlock(tokens, ref idx);
                    }
                    else if (tokens[idx].Kind == VdfTokenKind.Word)
                    {
                        var val = tokens[idx++].Value;
                        if (inner.Value.Equals("path", StringComparison.OrdinalIgnoreCase) &&
                            !string.IsNullOrWhiteSpace(val))
                        {
                            paths.Add(val.Trim());
                        }
                    }
                }
            }
            else if (tokens[idx].Kind == VdfTokenKind.Word)
            {
                idx++;
            }
        }

        return paths;
    }

    private static string? ResolveAccountDirectory(string steamRoot, string? steamId64)
    {
        var userdataDir = Path.Combine(steamRoot, "userdata");
        if (!Directory.Exists(userdataDir)) return null;

        if (long.TryParse(steamId64, out var id64) && id64 > SteamId64Base)
        {
            var accountId = (id64 - SteamId64Base).ToString(CultureInfo.InvariantCulture);
            var exactDir = Path.Combine(userdataDir, accountId);
            if (Directory.Exists(exactDir))
            {
                return exactDir;
            }
        }

        try
        {
            return Directory.EnumerateDirectories(userdataDir)
                .Select(dir => new
                {
                    Dir = dir,
                    CloudPath = Path.Combine(dir, "config", "cloudstorage", "cloud-storage-namespace-1.json"),
                    LocalConfigPath = Path.Combine(dir, "config", "localconfig.vdf")
                })
                .Select(x =>
                {
                    var hasCloud = File.Exists(x.CloudPath);
                    var hasLocal = File.Exists(x.LocalConfigPath);
                    if (!hasCloud && !hasLocal) return (x.Dir, Timestamp: DateTime.MinValue, Valid: false);
                    var ts = hasCloud
                        ? File.GetLastWriteTimeUtc(x.CloudPath)
                        : File.GetLastWriteTimeUtc(x.LocalConfigPath);
                    return (x.Dir, Timestamp: ts, Valid: true);
                })
                .Where(x => x.Valid)
                .OrderByDescending(x => x.Timestamp)
                .Select(x => x.Dir)
                .FirstOrDefault();
        }
        catch
        {
            return null;
        }
    }

    private static IReadOnlyList<string> GetSteamAppsDirectories(string steamRoot)
    {
        var dirs = new List<string>();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        void AddIfExists(string libRoot)
        {
            var appsDir = Path.Combine(libRoot, "steamapps");
            if (Directory.Exists(appsDir) && seen.Add(Path.GetFullPath(appsDir)))
            {
                dirs.Add(appsDir);
            }
        }

        AddIfExists(steamRoot);

        var libraryFoldersPath = Path.Combine(steamRoot, "steamapps", "libraryfolders.vdf");
        if (File.Exists(libraryFoldersPath))
        {
            try
            {
                foreach (var libPath in ParseLibraryFoldersVdf(File.ReadAllText(libraryFoldersPath)))
                {
                    AddIfExists(libPath);
                }
            }
            catch
            {
                // Ignore malformed libraryfolders.vdf.
            }
        }

        return dirs;
    }

    private static int CollectionPriority(string key, string name)
    {
        if (key.Equals("user-collections.hidden", StringComparison.OrdinalIgnoreCase)) return 3;
        if (key.Equals("user-collections.favorite", StringComparison.OrdinalIgnoreCase)) return 2;

        var lower = name.Trim().ToLowerInvariant();
        if (lower is "пройдено" or "completed" or "играю" or "играл" or "в планах" or "запланировано" or "отложено" or "брошено")
        {
            return 0;
        }
        return 1;
    }

    private static string? ExtractAppId(JsonElement el) => el.ValueKind switch
    {
        JsonValueKind.Number => el.GetRawText(),
        JsonValueKind.String => el.GetString()?.Trim(),
        _ => null
    };

    private enum VdfTokenKind { Word, OpenBrace, CloseBrace }
    private readonly record struct VdfToken(VdfTokenKind Kind, string Value);

    private static List<VdfToken> TokenizeVdf(string text)
    {
        var tokens = new List<VdfToken>();
        var i = 0;
        var len = text.Length;

        while (i < len)
        {
            var ch = text[i];
            if (char.IsWhiteSpace(ch))
            {
                i++;
                continue;
            }
            if (ch == '/' && i + 1 < len && text[i + 1] == '/')
            {
                i += 2;
                while (i < len && text[i] != '\n' && text[i] != '\r') i++;
                continue;
            }
            if (ch == '{')
            {
                tokens.Add(new VdfToken(VdfTokenKind.OpenBrace, "{"));
                i++;
                continue;
            }
            if (ch == '}')
            {
                tokens.Add(new VdfToken(VdfTokenKind.CloseBrace, "}"));
                i++;
                continue;
            }
            if (ch == '"')
            {
                i++;
                var sb = new StringBuilder();
                while (i < len && text[i] != '"')
                {
                    if (text[i] == '\\' && i + 1 < len)
                    {
                        i++;
                        sb.Append(text[i] switch
                        {
                            'n' => '\n',
                            'r' => '\r',
                            't' => '\t',
                            _ => text[i]
                        });
                    }
                    else
                    {
                        sb.Append(text[i]);
                    }
                    i++;
                }
                if (i < len && text[i] == '"') i++;
                tokens.Add(new VdfToken(VdfTokenKind.Word, sb.ToString()));
                continue;
            }

            var start = i;
            while (i < len && !char.IsWhiteSpace(text[i]) && text[i] is not '{' and not '}' and not '"') i++;
            tokens.Add(new VdfToken(VdfTokenKind.Word, text[start..i]));
        }

        return tokens;
    }

    private static bool TryEnterRootPath(List<VdfToken> tokens, ref int idx, string[] path)
    {
        // Consume top-level root object name (e.g. "UserLocalConfigStore" or "AppState") and its '{'.
        while (idx < tokens.Count && tokens[idx].Kind != VdfTokenKind.Word) idx++;
        if (idx >= tokens.Count) return false;
        idx++;
        if (idx >= tokens.Count || tokens[idx].Kind != VdfTokenKind.OpenBrace) return false;
        idx++;

        foreach (var targetKey in path)
        {
            var found = false;
            while (idx < tokens.Count)
            {
                var token = tokens[idx++];
                if (token.Kind == VdfTokenKind.CloseBrace) return false;
                if (token.Kind != VdfTokenKind.Word) continue;
                if (idx >= tokens.Count) return false;

                if (tokens[idx].Kind == VdfTokenKind.OpenBrace)
                {
                    idx++;
                    if (token.Value.Equals(targetKey, StringComparison.OrdinalIgnoreCase))
                    {
                        found = true;
                        break;
                    }
                    SkipVdfBlock(tokens, ref idx);
                }
                else if (tokens[idx].Kind == VdfTokenKind.Word)
                {
                    idx++;
                }
            }
            if (!found) return false;
        }

        return true;
    }

    private static void SkipVdfBlock(List<VdfToken> tokens, ref int idx)
    {
        var depth = 1;
        while (idx < tokens.Count && depth > 0)
        {
            if (tokens[idx].Kind == VdfTokenKind.OpenBrace) depth++;
            else if (tokens[idx].Kind == VdfTokenKind.CloseBrace) depth--;
            idx++;
        }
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
