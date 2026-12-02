using System.Globalization;
using System.Text;
using System.Text.Json;
using MediaTracker.Server.Features.Settings.SaveSourceKey;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

namespace MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;

/// <summary>Detection result handed to the settings endpoint; the token is persisted encrypted.</summary>
public sealed record BrowserSession(long UserId, string Username, string Token, string SourcePath);

/// <summary>JSON contract of <c>POST /api/settings/sources/mangalib/detect-token</c>.</summary>
public sealed record MangalibSessionResponse(
    bool Success,
    long? UserId,
    string? Username,
    string? Source,
    string? Message);

/// <summary>
/// Picks up an existing SocialLib (MangaLib / AnimeLib / RanobeLib) or Simkl session from the
/// user's own browsers so the import never needs a hand-pasted token. All SQLite databases
/// (including WAL/SHM sidecars) and Chromium LevelDB files are copied into a temp snapshot using
/// <see cref="FileShare.ReadWrite"/> | <see cref="FileShare.Delete"/> before reading so active,
/// open browsers on Windows never trigger sharing-violation IOExceptions.
/// </summary>
public static class BrowserSessionDetector
{
    /// <summary>storage/default/ folder names are matched against these fragments (case-insensitive).</summary>
    private static readonly string[] StorageFolderPatterns =
    [
        "mangalib",
        "lib.social",
        "anilib",
        "animelib",
        "auth",
        "ranobelib",
        "slashlib",
        "hentailib",
        "simkl",
        "simkl.com",
    ];

    /// <summary>LocalStorage keys that carry the SocialLib auth JSON (any of them may hold it).</summary>
    private static readonly string[] AuthKeys = ["auth", "token", "access_token", "simkl_token", "user"];

    /// <summary>Origin folders that belong to Simkl and are skipped by the SocialLib scan.</summary>
    private const string SimklOriginFragment = "simkl";

    private static readonly SemaphoreSlim SimklAutoDetectLock = new(1, 1);
    private static long _lastSimklAutoDetectTicks;
    private static readonly TimeSpan SimklAutoDetectCooldown = TimeSpan.FromSeconds(60);

    /// <summary>
    /// Shared auto-pickup for Simkl Auth V2: if <see cref="ExternalApiOptions.SimklUserToken"/> is not
    /// configured yet, probes local browsers once per cooldown window and binds any detected token.
    /// </summary>
    public static async Task TryAutoDetectAndBindSimklSessionAsync(
        IOptions<ExternalApiOptions> options,
        IServiceScopeFactory? scopeFactory,
        CancellationToken ct = default)
    {
        if (!string.IsNullOrWhiteSpace(options.Value.SimklUserToken)) return;

        var nowTicks = DateTimeOffset.UtcNow.Ticks;
        var lastTicks = Interlocked.Read(ref _lastSimklAutoDetectTicks);
        if (lastTicks != 0 && nowTicks - lastTicks < SimklAutoDetectCooldown.Ticks)
        {
            return;
        }

        if (!await SimklAutoDetectLock.WaitAsync(0, ct))
        {
            return;
        }

        try
        {
            if (!string.IsNullOrWhiteSpace(options.Value.SimklUserToken)) return;

            nowTicks = DateTimeOffset.UtcNow.Ticks;
            lastTicks = Interlocked.Read(ref _lastSimklAutoDetectTicks);
            if (lastTicks != 0 && nowTicks - lastTicks < SimklAutoDetectCooldown.Ticks)
            {
                return;
            }

            Interlocked.Exchange(ref _lastSimklAutoDetectTicks, nowTicks);
            var session = await TryDetectSimklSessionAsync(ct);
            if (session is null) return;

            options.Value.SetKey(ImportOnlyKeySources.SimklSession, session.Token);

            if (scopeFactory is not null)
            {
                try
                {
                    using var scope = scopeFactory.CreateScope();
                    var saveKey = scope.ServiceProvider.GetService<ISaveSourceKeyHandler>();
                    if (saveKey is not null)
                    {
                        await saveKey.HandleAsync(
                            new SaveSourceKeyCommand(ImportOnlyKeySources.SimklSession, session.Token),
                            ct);
                    }
                }
                catch (Exception ex)
                {
                    Serilog.Log.Debug(ex, "[Auth] Failed to persist auto-detected Simkl session");
                }
            }

            Serilog.Log.Information(
                "[Auth] Automatically detected and bound Simkl session from {Source}",
                session.SourcePath);
        }
        finally
        {
            SimklAutoDetectLock.Release();
        }
    }

    public static Task<BrowserSession?> TryDetectSessionAsync(CancellationToken ct = default)
    {
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var stats = new DetectionStats();

        var zenProfiles = GetZenProfiles(home, out var checkedZenPaths);
        var firefoxRoots = GetFirefoxRoots(home);
        var allCheckedPaths = new List<string>(checkedZenPaths);
        allCheckedPaths.AddRange(firefoxRoots);

        // 1. Check Zen Browser profiles first
        foreach (var profile in zenProfiles)
        {
            ct.ThrowIfCancellationRequested();
            var session = TryFirefoxProfile(profile, stats);
            if (session is not null)
            {
                Serilog.Log.Information(
                    "MangaLib session found in Zen profile: {Profile}. Zen profiles found: {ZenCount}. Checked paths: {Paths}",
                    profile,
                    zenProfiles.Count,
                    string.Join(", ", allCheckedPaths));
                return Task.FromResult<BrowserSession?>(session);
            }
        }

        // 2. Check other Firefox-family profiles
        foreach (var root in firefoxRoots.Select(NormalizeHome).Where(Directory.Exists))
        {
            foreach (var profile in EnumerateProfileDirs(root))
            {
                ct.ThrowIfCancellationRequested();
                var session = TryFirefoxProfile(profile, stats);
                if (session is not null)
                {
                    Serilog.Log.Information(
                        "MangaLib session found in Firefox profile: {Profile}. Zen profiles found: {ZenCount}. Checked paths: {Paths}",
                        profile,
                        zenProfiles.Count,
                        string.Join(", ", allCheckedPaths));
                    return Task.FromResult<BrowserSession?>(session);
                }
            }
        }

        // 3. Chromium-family (Windows browsers + Tsundoku's isolated Chromium profile)
        var chromiumRoots = GetChromiumProfileRoots(home);
        allCheckedPaths.AddRange(chromiumRoots);
        foreach (var levelDbDir in EnumerateChromiumLevelDbDirs(chromiumRoots))
        {
            ct.ThrowIfCancellationRequested();
            var session = TryChromiumLevelDb(levelDbDir, simklMode: false);
            if (session is not null)
            {
                Serilog.Log.Information(
                    "MangaLib session found in Chromium LevelDB: {LevelDbDir}. Checked paths: {Paths}",
                    levelDbDir,
                    string.Join(", ", allCheckedPaths));
                return Task.FromResult<BrowserSession?>(session);
            }
        }

        // Nothing found: say what was actually inspected so a missing session is diagnosable.
        Serilog.Log.Information(
            "MangaLib session not found. Zen profiles found: {ZenCount} ({ZenProfiles}). Checked paths: {Paths}. Total profiles scanned: {TotalProfiles}. sqlite checked: {Databases}. Domains seen: {Domains}",
            zenProfiles.Count,
            zenProfiles.Count == 0 ? "(none)" : string.Join(", ", zenProfiles),
            string.Join(", ", allCheckedPaths),
            stats.ProfileDirs.Count == 0 ? "(none)" : string.Join(", ", stats.ProfileDirs),
            stats.DatabaseCount,
            stats.Domains.Count == 0 ? "(none)" : string.Join(", ", stats.Domains));

        return Task.FromResult<BrowserSession?>(null);
    }

    /// <summary>
    /// Picks up a Simkl session from the user's own browsers, mirroring <see cref="TryDetectSessionAsync"/>:
    /// Firefox/Zen localStorage/webappsstore/cookies archives and Chromium Local Storage leveldb.
    /// </summary>
    public static Task<BrowserSession?> TryDetectSimklSessionAsync(CancellationToken ct = default)
    {
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        var stats = new DetectionStats();

        var zenProfiles = GetZenProfiles(home, out var checkedZenPaths);
        var firefoxRoots = GetFirefoxRoots(home);
        var allCheckedPaths = new List<string>(checkedZenPaths);
        allCheckedPaths.AddRange(firefoxRoots);

        foreach (var profile in zenProfiles)
        {
            ct.ThrowIfCancellationRequested();
            var session = TrySimklFirefoxProfile(profile, stats);
            if (session is not null)
            {
                Serilog.Log.Information(
                    "Simkl session found in Zen profile: {Profile}. Checked paths: {Paths}",
                    profile,
                    string.Join(", ", allCheckedPaths));
                return Task.FromResult<BrowserSession?>(session);
            }
        }

        foreach (var root in firefoxRoots.Select(NormalizeHome).Where(Directory.Exists))
        {
            foreach (var profile in EnumerateProfileDirs(root))
            {
                ct.ThrowIfCancellationRequested();
                var session = TrySimklFirefoxProfile(profile, stats);
                if (session is not null)
                {
                    Serilog.Log.Information(
                        "Simkl session found in Firefox profile: {Profile}. Checked paths: {Paths}",
                        profile,
                        string.Join(", ", allCheckedPaths));
                    return Task.FromResult<BrowserSession?>(session);
                }
            }
        }

        var chromiumRoots = GetChromiumProfileRoots(home);
        allCheckedPaths.AddRange(chromiumRoots);
        foreach (var levelDbDir in EnumerateChromiumLevelDbDirs(chromiumRoots))
        {
            ct.ThrowIfCancellationRequested();
            var session = TryChromiumLevelDb(levelDbDir, simklMode: true);
            if (session is not null)
            {
                Serilog.Log.Information("Simkl session found in Chromium LevelDB: {LevelDbDir}", levelDbDir);
                return Task.FromResult<BrowserSession?>(session);
            }
        }

        foreach (var cookiesDb in EnumerateChromiumCookieDbs(chromiumRoots))
        {
            ct.ThrowIfCancellationRequested();
            var session = TrySimklChromiumCookiesDb(cookiesDb, stats);
            if (session is not null)
            {
                Serilog.Log.Information("Simkl session found in Chromium Cookies: {CookiesDb}", cookiesDb);
                return Task.FromResult<BrowserSession?>(session);
            }
        }

        Serilog.Log.Information(
            "Simkl session not found. Checked paths: {Paths}. sqlite checked: {Databases}. Domains seen: {Domains}",
            string.Join(", ", allCheckedPaths),
            stats.DatabaseCount,
            stats.Domains.Count == 0 ? "(none)" : string.Join(", ", stats.Domains));
        return Task.FromResult<BrowserSession?>(null);
    }

    private static bool IsSimklAuthCookieName(string name) =>
        AuthKeys.Contains(name, StringComparer.OrdinalIgnoreCase)
        || name.Contains("token", StringComparison.OrdinalIgnoreCase)
        || name.Contains("auth", StringComparison.OrdinalIgnoreCase)
        || name.Contains("simkl", StringComparison.OrdinalIgnoreCase);

    internal static BrowserSession? TrySimklChromiumCookiesDb(string cookiesDbPath, DetectionStats? stats = null)
    {
        if (!File.Exists(cookiesDbPath)) return null;
        if (stats is not null) stats.DatabaseCount++;

        var profileName = Directory.GetParent(cookiesDbPath)?.Name is "Network"
            ? Directory.GetParent(Path.GetDirectoryName(cookiesDbPath)!)?.Name ?? "Chromium"
            : Directory.GetParent(cookiesDbPath)?.Name ?? "Chromium";

        foreach (var (host, name, value) in ReadSqliteSnapshot(cookiesDbPath, TryQueryChromiumCookiesRows))
        {
            if (!host.Contains(SimklOriginFragment, StringComparison.OrdinalIgnoreCase)) continue;
            if (!IsSimklAuthCookieName(name)) continue;

            var session = ParseSimklValue(value, $"{profileName}/Cookies");
            if (session is not null) return session;
        }

        return null;
    }

    internal static IEnumerable<(string Host, string Name, string Value)> TryQueryChromiumCookiesRows(string dbPath)
    {
        var results = new List<(string, string, string)>();
        try
        {
            using var conn = OpenReadOnlySqlite(dbPath);
            using var cmd = conn.CreateCommand();
            cmd.CommandText = "SELECT host_key, name, value FROM cookies WHERE host_key LIKE '%simkl%';";
            using var reader = cmd.ExecuteReader();
            while (reader.Read())
            {
                if (reader.FieldCount < 3) continue;

                var host = reader.GetValue(0)?.ToString() ?? string.Empty;
                var name = reader.GetValue(1)?.ToString() ?? string.Empty;
                var value = DecodeStoredValue(reader.GetValue(2));
                if (value is not null)
                {
                    results.Add((host, name, value));
                }
            }
        }
        catch (SqliteException) { }
        catch (IOException) { }
        return results;
    }

    private static BrowserSession? TrySimklFirefoxProfile(string profileDir, DetectionStats stats)
    {
        stats.ProfileDirs.Add(profileDir);

        var storageDefault = Path.Combine(profileDir, "storage", "default");
        if (Directory.Exists(storageDefault))
        {
            foreach (var originDir in Directory.EnumerateDirectories(storageDefault))
            {
                var name = Path.GetFileName(originDir);
                stats.Domains.Add(name);

                if (!name.Contains(SimklOriginFragment, StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }

                IEnumerable<string> sqliteFiles;
                try
                {
                    sqliteFiles = Directory.EnumerateFiles(originDir, "data.sqlite", SearchOption.AllDirectories);
                }
                catch (Exception)
                {
                    continue;
                }

                foreach (var dbPath in sqliteFiles)
                {
                    stats.DatabaseCount++;
                    foreach (var raw in ReadSqliteSnapshot(dbPath, TryQueryAuthRows))
                    {
                        var session = ParseSimklValue(raw, $"{Path.GetFileName(profileDir)}/{name}");
                        if (session is not null) return session;
                    }
                }
            }
        }

        var webAppsStore = Path.Combine(profileDir, "webappsstore.sqlite");
        if (File.Exists(webAppsStore))
        {
            stats.DatabaseCount++;
            foreach (var (originKey, value) in ReadSqliteSnapshot(webAppsStore, TryQueryWebAppsStoreRows))
            {
                if (!originKey.Contains(SimklOriginFragment, StringComparison.OrdinalIgnoreCase)) continue;
                var session = ParseSimklValue(value, $"{Path.GetFileName(profileDir)}/webappsstore");
                if (session is not null) return session;
            }
        }

        var cookiesDb = Path.Combine(profileDir, "cookies.sqlite");
        if (File.Exists(cookiesDb))
        {
            stats.DatabaseCount++;
            foreach (var (host, name, value) in ReadSqliteSnapshot(cookiesDb, TryQueryCookiesRows))
            {
                if (!host.Contains(SimklOriginFragment, StringComparison.OrdinalIgnoreCase)) continue;
                if (!IsSimklAuthCookieName(name)) continue;
                var session = ParseSimklValue(value, $"{Path.GetFileName(profileDir)}/cookies");
                if (session is not null) return session;
            }
        }

        return null;
    }

    /// <summary>
    /// Simkl keeps the bearer token either as a plain opaque string under one of
    /// <see cref="AuthKeys"/> or as JSON carrying <c>access_token</c>/<c>user_token</c>.
    /// </summary>
    internal static BrowserSession? ParseSimklValue(string raw, string sourcePath)
    {
        var trimmed = raw.Trim();
        if (trimmed.Length >= 2 && trimmed[0] == '"' && trimmed[^1] == '"')
        {
            trimmed = trimmed[1..^1].Trim();
        }
        if (trimmed.Length == 0) return null;

        string? token = null;
        string? username = null;
        long userId = 0;

        if (trimmed.StartsWith('{'))
        {
            try
            {
                using var doc = JsonDocument.Parse(trimmed);
                var root = doc.RootElement;

                token = FirstString(root, "access_token", "user_token", "simkl_token", "token")
                    ?? ExtractToken(root);
                if (root.TryGetProperty("user", out var userEl) && userEl.ValueKind == JsonValueKind.Object)
                {
                    username = FirstString(userEl, "username", "login", "name");
                    if (userEl.TryGetProperty("id", out var idEl)
                        && long.TryParse(idEl.ToString(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsedId)
                        && parsedId > 0)
                    {
                        userId = parsedId;
                    }
                }
            }
            catch (JsonException)
            {
                return null;
            }
        }
        else
        {
            if (trimmed.Length < 20 ||
                trimmed.Any(ch => char.IsWhiteSpace(ch) || char.IsControl(ch) || ch is '{' or '}'))
            {
                return null;
            }
            token = trimmed;
        }

        if (string.IsNullOrWhiteSpace(token) || token.Length < 20) return null;
        return new BrowserSession(userId, username ?? string.Empty, token, sourcePath);
    }

    private static List<string> GetFirefoxRoots(string home)
    {
        var roots = new List<string>
        {
            Path.Combine(home, ".mozilla", "firefox"),
            Path.Combine(home, ".var", "app", "org.mozilla.firefox", ".mozilla", "firefox"),
            Path.Combine(home, "snap", "firefox", "common", ".mozilla", "firefox"),
        };

        var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        if (!string.IsNullOrWhiteSpace(appData))
        {
            roots.Add(Path.Combine(appData, "Mozilla", "Firefox", "Profiles"));
            roots.Add(Path.Combine(appData, "Mozilla", "Firefox"));
        }

        return roots;
    }

    private static List<string> GetZenProfiles(string home, out List<string> checkedZenPaths)
    {
        var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        var localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);

        checkedZenPaths =
        [
            Path.Combine(home, ".zen"),
            Path.Combine(home, ".config", "zen"),
            Path.Combine(home, ".zen-browser"),
            Path.Combine(home, ".var", "app", "app.zen_browser.zen"),
            Path.Combine(home, ".var", "app", "io.github.zen_browser.zen"),
        ];

        if (!string.IsNullOrWhiteSpace(appData))
        {
            checkedZenPaths.Add(Path.Combine(appData, "zen", "Profiles"));
            checkedZenPaths.Add(Path.Combine(appData, "zen"));
        }
        if (!string.IsNullOrWhiteSpace(localAppData))
        {
            checkedZenPaths.Add(Path.Combine(localAppData, "zen", "Profiles"));
            checkedZenPaths.Add(Path.Combine(localAppData, "zen"));
        }

        var profiles = new List<string>();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        void AddProfile(string dir)
        {
            if (Directory.Exists(dir) && seen.Add(dir))
            {
                profiles.Add(dir);
            }
        }

        var directRoots = new List<string>
        {
            Path.Combine(home, ".zen"),
            Path.Combine(home, ".config", "zen"),
            Path.Combine(home, ".zen-browser"),
        };
        if (!string.IsNullOrWhiteSpace(appData))
        {
            directRoots.Add(Path.Combine(appData, "zen", "Profiles"));
            directRoots.Add(Path.Combine(appData, "zen"));
        }
        if (!string.IsNullOrWhiteSpace(localAppData))
        {
            directRoots.Add(Path.Combine(localAppData, "zen", "Profiles"));
            directRoots.Add(Path.Combine(localAppData, "zen"));
        }

        foreach (var root in directRoots)
        {
            if (!Directory.Exists(root)) continue;
            foreach (var p in EnumerateProfileDirs(root)) AddProfile(p);
        }

        var flatpakRoots = new[]
        {
            Path.Combine(home, ".var", "app", "app.zen_browser.zen"),
            Path.Combine(home, ".var", "app", "io.github.zen_browser.zen"),
        };

        foreach (var flatpakDir in flatpakRoots)
        {
            if (!Directory.Exists(flatpakDir)) continue;

            foreach (var sub in new[] { ".zen", Path.Combine(".config", "zen"), ".zen-browser" })
            {
                var candidate = Path.Combine(flatpakDir, sub);
                if (Directory.Exists(candidate))
                {
                    foreach (var p in EnumerateProfileDirs(candidate)) AddProfile(p);
                }
            }

            try
            {
                foreach (var storage in Directory.EnumerateDirectories(flatpakDir, "storage", SearchOption.AllDirectories))
                {
                    if (Directory.Exists(Path.Combine(storage, "default")))
                    {
                        var parent = Directory.GetParent(storage)?.FullName;
                        if (!string.IsNullOrEmpty(parent)) AddProfile(parent);
                    }
                }
            }
            catch (Exception)
            {
                // Ignore filesystem exceptions in sandbox hierarchy
            }
        }

        return profiles;
    }

    private static List<string> GetChromiumProfileRoots(string home)
    {
        var roots = new List<string>
        {
            Path.Combine(AppPaths.GetSystemDataRoot(), "chromium-profile"),
            Path.Combine(AppPaths.GetAppDirectory(), "data", "chromium-profile"),
            Path.Combine(home, ".local", "share", "Tsundoku", "tsundoku-chromium-profile"),
            Path.Combine(home, ".local", "share", "Tsundoku", "chromium-profile"),
        };

        var localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);

        if (!string.IsNullOrWhiteSpace(localAppData))
        {
            roots.Add(Path.Combine(localAppData, "Google", "Chrome", "User Data"));
            roots.Add(Path.Combine(localAppData, "Microsoft", "Edge", "User Data"));
            roots.Add(Path.Combine(localAppData, "BraveSoftware", "Brave-Browser", "User Data"));
            roots.Add(Path.Combine(localAppData, "Chromium", "User Data"));
            roots.Add(Path.Combine(localAppData, "Yandex", "YandexBrowser", "User Data"));
            roots.Add(Path.Combine(localAppData, "Vivaldi", "User Data"));
            roots.Add(Path.Combine(localAppData, "Opera Software"));
        }

        if (!string.IsNullOrWhiteSpace(appData))
        {
            roots.Add(Path.Combine(appData, "Opera Software"));
        }

        return roots;
    }

    private static IEnumerable<string> EnumerateChromiumLevelDbDirs(IEnumerable<string> roots)
    {
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        foreach (var root in roots)
        {
            if (string.IsNullOrWhiteSpace(root) || !Directory.Exists(root))
            {
                continue;
            }

            var directLevelDb = Path.Combine(root, "Local Storage", "leveldb");
            if (Directory.Exists(directLevelDb) && seen.Add(directLevelDb))
            {
                yield return directLevelDb;
            }

            IEnumerable<string> subDirs;
            try
            {
                subDirs = Directory.EnumerateDirectories(root);
            }
            catch (Exception)
            {
                continue;
            }

            foreach (var profileDir in subDirs)
            {
                var nested = Path.Combine(profileDir, "Local Storage", "leveldb");
                if (Directory.Exists(nested) && seen.Add(nested))
                {
                    yield return nested;
                }
            }
        }
    }

    private static IEnumerable<string> EnumerateChromiumCookieDbs(IEnumerable<string> roots)
    {
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        static IEnumerable<string> CandidatePaths(string profileDir)
        {
            yield return Path.Combine(profileDir, "Network", "Cookies");
            yield return Path.Combine(profileDir, "Cookies");
        }

        foreach (var root in roots)
        {
            if (string.IsNullOrWhiteSpace(root) || !Directory.Exists(root))
            {
                continue;
            }

            foreach (var candidate in CandidatePaths(root))
            {
                if (File.Exists(candidate) && seen.Add(candidate))
                {
                    yield return candidate;
                }
            }

            IEnumerable<string> subDirs;
            try
            {
                subDirs = Directory.EnumerateDirectories(root);
            }
            catch (Exception)
            {
                continue;
            }

            foreach (var profileDir in subDirs)
            {
                foreach (var candidate in CandidatePaths(profileDir))
                {
                    if (File.Exists(candidate) && seen.Add(candidate))
                    {
                        yield return candidate;
                    }
                }
            }
        }
    }

    /// <summary>What the last scan actually looked at — logged when no session is found.</summary>
    internal sealed class DetectionStats
    {
        public List<string> ProfileDirs { get; } = [];
        public HashSet<string> Domains { get; } = new(StringComparer.OrdinalIgnoreCase);
        public int DatabaseCount { get; set; }
    }

    private static string NormalizeHome(string path) => path
        .Replace("~", Environment.GetFolderPath(Environment.SpecialFolder.UserProfile));

    private static IEnumerable<string> EnumerateProfileDirs(string root)
    {
        if (!Directory.Exists(root)) yield break;

        if (Directory.Exists(Path.Combine(root, "storage", "default"))
            || File.Exists(Path.Combine(root, "webappsstore.sqlite"))
            || File.Exists(Path.Combine(root, "cookies.sqlite")))
        {
            yield return root;
            yield break;
        }

        foreach (var dir in Directory.EnumerateDirectories(root))
        {
            yield return dir;
            if (dir.EndsWith("Profiles", StringComparison.OrdinalIgnoreCase))
            {
                foreach (var nested in Directory.EnumerateDirectories(dir)) yield return nested;
            }
        }
    }

    internal static BrowserSession? TryFirefoxProfile(string profileDir, DetectionStats? stats = null)
    {
        stats?.ProfileDirs.Add(profileDir);

        var storageDefault = Path.Combine(profileDir, "storage", "default");
        if (Directory.Exists(storageDefault))
        {
            foreach (var originDir in Directory.EnumerateDirectories(storageDefault))
            {
                var name = Path.GetFileName(originDir);
                stats?.Domains.Add(name);

                if (name.Contains(SimklOriginFragment, StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }

                var matchesOrigin = StorageFolderPatterns.Any(pattern =>
                    name.Contains(pattern, StringComparison.OrdinalIgnoreCase));

                IEnumerable<string> sqliteFiles;
                try
                {
                    if (matchesOrigin)
                    {
                        sqliteFiles = Directory.EnumerateFiles(originDir, "data.sqlite", SearchOption.AllDirectories);
                    }
                    else
                    {
                        sqliteFiles = Directory.EnumerateDirectories(originDir, "*", SearchOption.AllDirectories)
                            .Where(subDir => StorageFolderPatterns.Any(pattern =>
                                Path.GetFileName(subDir).Contains(pattern, StringComparison.OrdinalIgnoreCase)))
                            .SelectMany(subDir => Directory.EnumerateFiles(subDir, "data.sqlite", SearchOption.AllDirectories));
                    }
                }
                catch (Exception)
                {
                    continue;
                }

                foreach (var dbPath in sqliteFiles)
                {
                    if (stats is not null) stats.DatabaseCount++;

                    foreach (var raw in ReadSqliteSnapshot(dbPath, TryQueryAuthRows))
                    {
                        var session = ParseSocialLibValue(raw, $"{Path.GetFileName(profileDir)}/{name}");
                        if (session is not null) return session;
                    }
                }
            }
        }

        // Legacy/fallback Firefox localStorage & cookie stores
        var webAppsStore = Path.Combine(profileDir, "webappsstore.sqlite");
        if (File.Exists(webAppsStore))
        {
            if (stats is not null) stats.DatabaseCount++;
            foreach (var (originKey, value) in ReadSqliteSnapshot(webAppsStore, TryQueryWebAppsStoreRows))
            {
                if (originKey.Contains(SimklOriginFragment, StringComparison.OrdinalIgnoreCase)) continue;
                if (!StorageFolderPatterns.Any(p => originKey.Contains(p, StringComparison.OrdinalIgnoreCase))) continue;

                var session = ParseSocialLibValue(value, $"{Path.GetFileName(profileDir)}/webappsstore");
                if (session is not null) return session;
            }
        }

        var cookiesDb = Path.Combine(profileDir, "cookies.sqlite");
        if (File.Exists(cookiesDb))
        {
            if (stats is not null) stats.DatabaseCount++;
            foreach (var (host, name, value) in ReadSqliteSnapshot(cookiesDb, TryQueryCookiesRows))
            {
                if (host.Contains(SimklOriginFragment, StringComparison.OrdinalIgnoreCase)) continue;
                if (!StorageFolderPatterns.Any(p => host.Contains(p, StringComparison.OrdinalIgnoreCase))) continue;
                if (!AuthKeys.Contains(name, StringComparer.OrdinalIgnoreCase)) continue;

                var session = ParseSocialLibValue(value, $"{Path.GetFileName(profileDir)}/cookies");
                if (session is not null) return session;
            }
        }

        return null;
    }

    private static BrowserSession? ParseSocialLibValue(string raw, string sourcePath)
    {
        var session = ParseAuthJson(raw, sourcePath);
        if (session is not null) return session;

        return ExtractTokenByPattern(raw, sourcePath);
    }

    /// <summary>
    /// Copies a potentially browser-locked file to <paramref name="destinationPath"/> using
    /// <see cref="FileShare.ReadWrite"/> | <see cref="FileShare.Delete"/> so reading works while
    /// Chrome/Edge/Firefox/Zen/Yandex/Brave are open and actively writing on Windows.
    /// </summary>
    internal static void CopyFileShared(string sourcePath, string destinationPath)
    {
        using var source = new FileStream(
            sourcePath,
            FileMode.Open,
            FileAccess.Read,
            FileShare.ReadWrite | FileShare.Delete);
        using var destination = new FileStream(
            destinationPath,
            FileMode.Create,
            FileAccess.Write,
            FileShare.None);
        source.CopyTo(destination);
    }

    /// <summary>
    /// Reads a SQLite database from a temp snapshot (including -wal and -shm sidecars) copied
    /// with shared read/write/delete access.
    /// </summary>
    internal static IReadOnlyList<T> ReadSqliteSnapshot<T>(string dbPath, Func<string, IEnumerable<T>> query)
    {
        var temp = Path.Combine(Path.GetTempPath(), $"tsundoku_detect_{Guid.NewGuid():N}.sqlite");
        try
        {
            CopyFileShared(dbPath, temp);
            foreach (var suffix in new[] { "-wal", "-shm" })
            {
                var sidecar = dbPath + suffix;
                if (File.Exists(sidecar))
                {
                    try { CopyFileShared(sidecar, temp + suffix); }
                    catch (IOException) { /* sidecar is optional */ }
                    catch (UnauthorizedAccessException) { /* sidecar is optional */ }
                }
            }

            return query(temp).ToList();
        }
        catch (IOException)
        {
            return query(dbPath).ToList();
        }
        catch (UnauthorizedAccessException)
        {
            return query(dbPath).ToList();
        }
        finally
        {
            foreach (var suffix in new[] { "", "-wal", "-shm" })
            {
                try { File.Delete(temp + suffix); } catch { /* best effort cleanup */ }
            }
        }
    }

    internal static IEnumerable<string> TryQueryAuthRows(string dbPath)
    {
        var results = new List<string>();
        try
        {
            using var conn = OpenReadOnlySqlite(dbPath);
            var hasLsngColumns = HasColumns(conn, "data", "conversion_type", "compression_type");

            using var cmd = conn.CreateCommand();
            cmd.CommandText = hasLsngColumns
                ? "SELECT key, value, conversion_type, compression_type FROM data;"
                : "SELECT key, value FROM data;";
            using var reader = cmd.ExecuteReader();
            while (reader.Read())
            {
                if (reader.FieldCount < 2) continue;

                var text = hasLsngColumns && reader.FieldCount >= 4
                    ? DecodeLsngStoredValue(reader.GetValue(1), reader.GetValue(2), reader.GetValue(3))
                    : DecodeStoredValue(reader.GetValue(1));
                if (text is null) continue;

                var key = reader.GetValue(0)?.ToString();
                if (IsAuthCandidate(text) ||
                    (key is not null && AuthKeys.Contains(key, StringComparer.OrdinalIgnoreCase)))
                {
                    results.Add(text);
                }
            }
        }
        catch (SqliteException) { }
        catch (IOException) { }
        return results;
    }

    private static bool HasColumns(SqliteConnection conn, string tableName, params string[] expectedColumns)
    {
        try
        {
            using var cmd = conn.CreateCommand();
            cmd.CommandText = $"PRAGMA table_info({tableName});";
            using var reader = cmd.ExecuteReader();
            var cols = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            while (reader.Read())
            {
                if (reader.FieldCount >= 2 && reader.GetValue(1)?.ToString() is { } name)
                {
                    cols.Add(name);
                }
            }
            return expectedColumns.All(cols.Contains);
        }
        catch
        {
            return false;
        }
    }

    /// <summary>
    /// Decodes Firefox/Zen LSNG <c>data.sqlite</c> values: <c>compression_type == 1</c> is Snappy-compressed,
    /// <c>conversion_type == 0</c> is UTF-16LE and <c>1</c> is UTF-8. Falls back to <see cref="DecodeStoredValue"/>.
    /// </summary>
    internal static string? DecodeLsngStoredValue(object? raw, object? rawConversionType, object? rawCompressionType)
    {
        if (raw is not byte[] blob)
        {
            return DecodeStoredValue(raw);
        }

        var compressionType = int.TryParse(rawCompressionType?.ToString(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var comp) ? comp : 0;
        var conversionType = int.TryParse(rawConversionType?.ToString(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var conv) ? conv : -1;

        var payload = blob;
        if (compressionType == 1)
        {
            if (!TryDecompressSnappy(blob, out var decompressed))
            {
                return DecodeStoredValue(raw);
            }
            payload = decompressed;
        }

        if (conversionType == 0)
        {
            var utf16 = Encoding.Unicode.GetString(payload).TrimEnd('\0');
            return string.IsNullOrWhiteSpace(utf16) ? null : utf16;
        }

        if (conversionType == 1)
        {
            var utf8 = Encoding.UTF8.GetString(payload).TrimEnd('\0');
            return string.IsNullOrWhiteSpace(utf8) ? null : utf8;
        }

        return DecodeStoredValue(payload);
    }

    internal static bool TryDecompressSnappy(ReadOnlySpan<byte> input, out byte[] output)
    {
        output = [];
        if (input.IsEmpty) return false;

        try
        {
            var pos = 0;
            var uncompressedLen = 0;
            var shift = 0;
            while (pos < input.Length)
            {
                var b = input[pos++];
                if (shift > 28) return false;
                uncompressedLen |= (b & 0x7F) << shift;
                if ((b & 0x80) == 0) break;
                shift += 7;
            }

            if (uncompressedLen is <= 0 or > 16 * 1024 * 1024)
            {
                return false;
            }

            output = new byte[uncompressedLen];
            var outPos = 0;
            while (pos < input.Length && outPos < uncompressedLen)
            {
                var tag = input[pos++];
                var tagType = tag & 0x03;
                if (tagType == 0)
                {
                    var len = (tag >> 2) & 0x3F;
                    if (len < 60)
                    {
                        len += 1;
                    }
                    else
                    {
                        var extraBytes = len - 59;
                        if (pos + extraBytes > input.Length) return false;
                        len = 0;
                        for (var i = 0; i < extraBytes; i++)
                        {
                            len |= input[pos++] << (8 * i);
                        }
                        len += 1;
                    }

                    if (len <= 0 || pos + len > input.Length || outPos + len > uncompressedLen) return false;
                    input.Slice(pos, len).CopyTo(output.AsSpan(outPos));
                    pos += len;
                    outPos += len;
                }
                else
                {
                    int len;
                    int offset;
                    if (tagType == 1)
                    {
                        if (pos >= input.Length) return false;
                        len = ((tag >> 2) & 0x07) + 4;
                        offset = ((tag >> 5) << 8) | input[pos++];
                    }
                    else if (tagType == 2)
                    {
                        if (pos + 2 > input.Length) return false;
                        len = (tag >> 2) + 1;
                        offset = input[pos] | (input[pos + 1] << 8);
                        pos += 2;
                    }
                    else
                    {
                        if (pos + 4 > input.Length) return false;
                        len = (tag >> 2) + 1;
                        offset = input[pos] | (input[pos + 1] << 8) | (input[pos + 2] << 16) | (input[pos + 3] << 24);
                        pos += 4;
                    }

                    if (offset <= 0 || offset > outPos || outPos + len > uncompressedLen) return false;
                    for (var i = 0; i < len; i++)
                    {
                        output[outPos] = output[outPos - offset];
                        outPos++;
                    }
                }
            }

            return outPos == uncompressedLen;
        }
        catch
        {
            output = [];
            return false;
        }
    }

    internal static IEnumerable<(string OriginKey, string Value)> TryQueryWebAppsStoreRows(string dbPath)
    {
        var results = new List<(string, string)>();
        try
        {
            using var conn = OpenReadOnlySqlite(dbPath);
            using var cmd = conn.CreateCommand();
            cmd.CommandText = "SELECT originKey, key, value FROM webappsstore2;";
            using var reader = cmd.ExecuteReader();
            while (reader.Read())
            {
                if (reader.FieldCount < 3) continue;

                var originKey = reader.GetValue(0)?.ToString() ?? string.Empty;
                var key = reader.GetValue(1)?.ToString();
                var text = DecodeStoredValue(reader.GetValue(2));
                if (text is null) continue;

                if (IsAuthCandidate(text) ||
                    (key is not null && AuthKeys.Contains(key, StringComparer.OrdinalIgnoreCase)))
                {
                    results.Add((originKey, text));
                }
            }
        }
        catch (SqliteException) { }
        catch (IOException) { }
        return results;
    }

    internal static IEnumerable<(string Host, string Name, string Value)> TryQueryCookiesRows(string dbPath)
    {
        var results = new List<(string, string, string)>();
        try
        {
            using var conn = OpenReadOnlySqlite(dbPath);
            using var cmd = conn.CreateCommand();
            cmd.CommandText = "SELECT host, name, value FROM moz_cookies;";
            using var reader = cmd.ExecuteReader();
            while (reader.Read())
            {
                if (reader.FieldCount < 3) continue;

                var host = reader.GetValue(0)?.ToString() ?? string.Empty;
                var name = reader.GetValue(1)?.ToString() ?? string.Empty;
                var value = DecodeStoredValue(reader.GetValue(2));
                if (value is not null)
                {
                    results.Add((host, name, value));
                }
            }
        }
        catch (SqliteException) { }
        catch (IOException) { }
        return results;
    }

    private static SqliteConnection OpenReadOnlySqlite(string dbPath)
    {
        var conn = new SqliteConnection(
            new SqliteConnectionStringBuilder
            {
                DataSource = dbPath,
                Mode = SqliteOpenMode.ReadOnly,
                Cache = SqliteCacheMode.Private,
                Pooling = false,
            }.ToString());
        conn.Open();
        return conn;
    }

    /// <summary>TEXT is used as-is; BLOBs decode as UTF-8 first, then UTF-16LE (NUL-padded).</summary>
    internal static string? DecodeStoredValue(object? raw)
    {
        if (raw is null or DBNull) return null;

        if (raw is byte[] blob)
        {
            foreach (var encoding in new[] { Encoding.UTF8, Encoding.Unicode })
            {
                var text = encoding.GetString(blob).TrimEnd('\0');
                if (IsAuthCandidate(text)) return text;
            }

            return null;
        }

        var stored = raw.ToString();
        return string.IsNullOrWhiteSpace(stored) ? null : stored.TrimEnd('\0');
    }

    /// <summary>A usable payload: printable JSON without embedded NUL bytes.</summary>
    private static bool IsAuthCandidate(string text) =>
        !text.Contains('\0') &&
        (text.TrimStart().StartsWith('{') || text.Contains("eyJ", StringComparison.Ordinal));

    /// <summary>Last-resort extraction: a JWT substring straight out of arbitrary text.</summary>
    private static BrowserSession? ExtractTokenByPattern(string text, string sourcePath)
    {
        var start = text.IndexOf("eyJ", StringComparison.Ordinal);
        while (start >= 0)
        {
            var end = start;
            while (end < text.Length &&
                   (char.IsAsciiLetterOrDigit(text[end]) || text[end] is '-' or '_' or '.'))
            {
                end++;
            }

            var token = text[start..end];
            // A valid JWT has three dot-separated segments (header.payload.signature); reject truncated snippets.
            if (token.Length >= 40 && token.Count(c => c == '.') >= 2)
            {
                var userId = TryExtractUserIdFromJwt(token) ?? 0;
                return new BrowserSession(userId, string.Empty, token, sourcePath);
            }

            start = text.IndexOf("eyJ", start + 3, StringComparison.Ordinal);
        }
        return null;
    }

    internal static BrowserSession? TryChromiumLevelDb(string levelDbDir, bool simklMode = false)
    {
        if (!Directory.Exists(levelDbDir))
        {
            return null;
        }

        IEnumerable<string> files;
        try
        {
            files = Directory.EnumerateFiles(levelDbDir);
        }
        catch (Exception)
        {
            return null;
        }

        foreach (var file in files)
        {
            var ext = Path.GetExtension(file);
            if (ext is not (".log" or ".ldb" or ".sst")) continue;

            var tempCopy = Path.Combine(Path.GetTempPath(), $"tsundoku_ldb_{Guid.NewGuid():N}{ext}");
            try
            {
                if (new FileInfo(file).Length > 256L * 1024 * 1024) continue;
                CopyFileShared(file, tempCopy);
                var bytes = File.ReadAllBytes(tempCopy);
                var session = ScanChromiumBytes(bytes, Path.GetFileName(file), simklMode);
                if (session is not null) return session;
            }
            catch (IOException)
            {
                // The browser may be mid-rotation; continue scanning remaining files.
            }
            catch (UnauthorizedAccessException)
            {
                // Skip protected files.
            }
            finally
            {
                try { File.Delete(tempCopy); } catch { /* best effort cleanup */ }
            }
        }
        return null;
    }

    /// <summary>Chrome Local Storage keeps values as UTF-8 or UTF-16LE records inside leveldb
    /// log/table files: search both encodings for the auth JSON.</summary>
    internal static BrowserSession? ScanChromiumBytes(byte[] bytes, string sourceName, bool simklMode = false)
    {
        var markers = simklMode
            ? new[] { "\"access_token\":\"", "\"user_token\":\"", "\"simkl_token\":\"", "\"token\":\"" }
            : new[] { "\"access_token\":\"" };

        foreach (var encoding in new[] { Encoding.UTF8, Encoding.Unicode })
        {
            foreach (var markerText in markers)
            {
                var tokenMarker = encoding.GetBytes(markerText);
                var offset = IndexOf(bytes, tokenMarker);
                while (offset >= 0)
                {
                    var (window, markerOffsetInWindow) = DecodeWindow(bytes, offset, encoding, windowSize: 4096);
                    if (simklMode)
                    {
                        if (window.Contains("simkl", StringComparison.OrdinalIgnoreCase))
                        {
                            foreach (var jsonSlice in EnumerateEnclosingJsonObjects(window, markerOffsetInWindow))
                            {
                                var session = ParseSimklValue(jsonSlice, sourceName);
                                if (session is not null) return session;
                            }
                        }
                    }
                    else if (!window.Contains("simkl", StringComparison.OrdinalIgnoreCase))
                    {
                        foreach (var jsonSlice in EnumerateEnclosingJsonObjects(window, markerOffsetInWindow))
                        {
                            var session = ParseAuthJson(jsonSlice, sourceName);
                            if (session is not null) return session;
                        }

                        var jwtFallback = ExtractTokenByPattern(
                            window[Math.Max(0, markerOffsetInWindow)..],
                            sourceName);
                        if (jwtFallback is not null) return jwtFallback;
                    }

                    offset = IndexOf(bytes, tokenMarker, offset + tokenMarker.Length);
                }
            }
        }
        return null;
    }

    private static IEnumerable<string> EnumerateEnclosingJsonObjects(string window, int markerOffset)
    {
        var maxStart = Math.Min(markerOffset, window.Length - 1);
        // Walk from outermost '{' inward so {"token":{...},"user":{...}} is preferred over {"access_token":...}.
        for (var braceStart = 0; braceStart <= maxStart; braceStart++)
        {
            if (window[braceStart] != '{') continue;

            var jsonEnd = FindBalancedJsonObjectEnd(window, braceStart);
            if (jsonEnd > markerOffset)
            {
                yield return window[braceStart..(jsonEnd + 1)];
            }
        }
    }

    private static int FindBalancedJsonObjectEnd(string text, int start)
    {
        var depth = 0;
        var inString = false;
        var escaped = false;

        for (var i = start; i < text.Length; i++)
        {
            var ch = text[i];
            if (escaped)
            {
                escaped = false;
                continue;
            }

            if (inString)
            {
                if (ch == '\\') escaped = true;
                else if (ch == '"') inString = false;
                continue;
            }

            if (ch == '"')
            {
                inString = true;
            }
            else if (ch == '{')
            {
                depth++;
            }
            else if (ch == '}')
            {
                depth--;
                if (depth == 0) return i;
            }
        }

        return -1;
    }

    private static (string Window, int MarkerOffsetInWindow) DecodeWindow(
        byte[] bytes, int offset, Encoding encoding, int windowSize)
    {
        var start = Math.Max(0, offset - windowSize / 4);
        var length = Math.Min(bytes.Length - start, windowSize);
        if (encoding is UnicodeEncoding && (start & 1) == 1)
        {
            start--;
            length = Math.Min(bytes.Length - start, length + 1);
        }

        var decoded = encoding.GetString(bytes, start, length);
        var markerOffset = encoding.GetCharCount(bytes, start, Math.Max(0, offset - start));
        return (decoded, markerOffset);
    }

    private static int IndexOf(byte[] haystack, byte[] needle, int from = 0)
    {
        var last = haystack.Length - needle.Length;
        for (var i = Math.Max(0, from); i <= last; i++)
        {
            var match = true;
            for (var j = 0; j < needle.Length; j++)
            {
                if (haystack[i + j] == needle[j]) continue;
                match = false;
                break;
            }
            if (match) return i;
        }
        return -1;
    }

    /// <summary>
    /// Decodes a JWT payload (Base64Url) and extracts a positive numeric user ID from
    /// <c>sub</c>, <c>user_id</c>, <c>userId</c>, or <c>id</c>. Returns <c>null</c> when missing or &lt;= 0.
    /// </summary>
    public static long? TryExtractUserIdFromJwt(string? token)
    {
        if (string.IsNullOrWhiteSpace(token)) return null;

        var raw = token.Trim();
        if (raw.Contains('•')) return null;
        if (raw.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase))
        {
            raw = raw["Bearer ".Length..].Trim();
        }

        var firstDot = raw.IndexOf('.');
        if (firstDot < 0) return null;
        var secondDot = raw.IndexOf('.', firstDot + 1);
        var payloadPart = secondDot > firstDot
            ? raw[(firstDot + 1)..secondDot]
            : raw[(firstDot + 1)..];
        if (string.IsNullOrWhiteSpace(payloadPart)) return null;

        var base64 = payloadPart.Replace('-', '+').Replace('_', '/');
        switch (base64.Length % 4)
        {
            case 0: break;
            case 2: base64 += "=="; break;
            case 3: base64 += "="; break;
            default: return null;
        }

        try
        {
            var bytes = Convert.FromBase64String(base64);
            using var doc = JsonDocument.Parse(bytes);
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object) return null;

            var id = ExtractPositiveLong(root, "sub", "user_id", "userId", "id");
            if (id is > 0) return id;

            if (root.TryGetProperty("user", out var userEl) && userEl.ValueKind == JsonValueKind.Object)
            {
                id = ExtractPositiveLong(userEl, "id", "user_id", "userId", "sub");
                if (id is > 0) return id;
            }
        }
        catch (FormatException) { }
        catch (JsonException) { }

        return null;
    }

    private static readonly string[] SocialLibAuthMeEndpoints =
    [
        "https://api.cdnlibs.org/api/auth/me",
        "https://api.mangalib.me/api/auth/me",
    ];

    /// <summary>
    /// Resolves the SocialLib numeric user ID from an unmasked Bearer token: first by decoding
    /// the JWT payload (<c>sub</c>/<c>user_id</c>/<c>id</c>), then falling back to
    /// <c>GET /api/auth/me</c> when the token carries no embedded user ID.
    /// </summary>
    public static async Task<long?> ResolveSocialLibUserIdAsync(
        HttpClient client,
        string? rawToken,
        CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(rawToken) || rawToken.Contains('•'))
        {
            return null;
        }

        var jwtUserId = TryExtractUserIdFromJwt(rawToken);
        if (jwtUserId is > 0)
        {
            return jwtUserId;
        }

        var token = rawToken.Trim();
        if (token.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase))
        {
            token = token["Bearer ".Length..].Trim();
        }
        if (string.IsNullOrWhiteSpace(token))
        {
            return null;
        }

        foreach (var endpoint in SocialLibAuthMeEndpoints)
        {
            try
            {
                using var msg = new HttpRequestMessage(HttpMethod.Get, endpoint);
                msg.Headers.TryAddWithoutValidation("Site-Id", "1");
                msg.Headers.TryAddWithoutValidation("Accept", "application/json");
                msg.Headers.TryAddWithoutValidation("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36");
                msg.Headers.TryAddWithoutValidation("Origin", "https://mangalib.me");
                msg.Headers.TryAddWithoutValidation("Referer", "https://mangalib.me/");
                msg.Headers.TryAddWithoutValidation("Authorization", $"Bearer {token}");

                using var res = await client.SendAsync(msg, ct);
                if (!res.IsSuccessStatusCode) continue;

                var json = await res.Content.ReadAsStringAsync(ct);
                using var doc = JsonDocument.Parse(json);
                var root = doc.RootElement;
                if (root.ValueKind != JsonValueKind.Object) continue;

                long? id = null;
                if (root.TryGetProperty("data", out var dataEl) && dataEl.ValueKind == JsonValueKind.Object)
                {
                    id = ExtractPositiveLong(dataEl, "id", "user_id", "userId");
                }
                if (id is not > 0 && root.TryGetProperty("user", out var userEl) && userEl.ValueKind == JsonValueKind.Object)
                {
                    id = ExtractPositiveLong(userEl, "id", "user_id", "userId");
                }
                id ??= ExtractPositiveLong(root, "id", "user_id", "userId");

                if (id is > 0) return id;
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch
            {
                // Try fallback auth/me mirror
            }
        }

        return null;
    }

    internal static long? ExtractPositiveLong(JsonElement el, params string[] names)
    {
        foreach (var name in names)
        {
            if (!el.TryGetProperty(name, out var prop)) continue;
            if (prop.ValueKind == JsonValueKind.Number && prop.TryGetInt64(out var num) && num > 0)
            {
                return num;
            }
            if (prop.ValueKind == JsonValueKind.String
                && long.TryParse(prop.GetString()?.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsed)
                && parsed > 0)
            {
                return parsed;
            }
        }
        return null;
    }

    /// <summary>
    /// Extracts the token and user from the SocialLib localStorage auth JSON:
    /// <c>{"token":{"access_token":"eyJ…"},"user":{"id":123,"username":"…"}}</c>.
    /// </summary>
    internal static BrowserSession? ParseAuthJson(string json, string sourcePath)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object) return null;

            var hasAuth = root.TryGetProperty("auth", out var authEl) && authEl.ValueKind == JsonValueKind.Object;
            var token = ExtractToken(root) ?? (hasAuth ? ExtractToken(authEl) : null);
            if (string.IsNullOrWhiteSpace(token) || token.Length < 20) return null;

            var candidates = new List<JsonElement>(4);
            if (root.TryGetProperty("user", out var userEl) && userEl.ValueKind == JsonValueKind.Object)
                candidates.Add(userEl);
            if (hasAuth && authEl.TryGetProperty("user", out var authUserEl) && authUserEl.ValueKind == JsonValueKind.Object)
                candidates.Add(authUserEl);
            if (hasAuth)
                candidates.Add(authEl);
            candidates.Add(root);

            long id = 0;
            var username = string.Empty;
            foreach (var candidate in candidates)
            {
                if (id <= 0)
                {
                    id = ExtractPositiveLong(candidate, "id", "user_id", "userId") ?? 0;
                }
                if (string.IsNullOrEmpty(username))
                {
                    username = FirstString(candidate, "username", "login", "nickname", "name") ?? string.Empty;
                }
            }

            if (id <= 0)
            {
                id = TryExtractUserIdFromJwt(token) ?? 0;
            }

            return new BrowserSession(id, username, token, sourcePath);
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private static string? ExtractToken(JsonElement root)
    {
        if (root.TryGetProperty("token", out var tokenEl))
        {
            if (tokenEl.ValueKind == JsonValueKind.String && tokenEl.GetString() is { } raw &&
                raw.StartsWith("eyJ", StringComparison.Ordinal))
            {
                return raw;
            }
            if (tokenEl.ValueKind == JsonValueKind.Object &&
                tokenEl.TryGetProperty("access_token", out var nested) &&
                nested.ValueKind == JsonValueKind.String)
            {
                return nested.GetString();
            }
        }
        if (root.TryGetProperty("access_token", out var accessTokenEl) &&
            accessTokenEl.ValueKind == JsonValueKind.String)
        {
            return accessTokenEl.GetString();
        }
        return null;
    }

    private static string? FirstString(JsonElement el, params string[] names)
    {
        foreach (var name in names)
        {
            if (el.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.String)
            {
                var s = value.GetString();
                if (!string.IsNullOrWhiteSpace(s)) return s;
            }
        }
        return null;
    }
}
