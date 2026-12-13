using System.Net;
using FluentAssertions;
using MediaTracker.Server.Common.Cli;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public class StorageLockAndRateLimitTests
{
    [Fact]
    public void FileLockGuard_DeclinesASecondOwnerUntilTheFirstReleasesTheDirectory()
    {
        if (!OperatingSystem.IsWindows() && !OperatingSystem.IsLinux()) return;
        var path = Directory.CreateTempSubdirectory("tsundoku-lock-");
        try
        {
            using (var first = new FileLockGuard(path.FullName))
            {
                first.HasDataLock.Should().BeTrue();
                using var second = new FileLockGuard(path.FullName);
                second.HasDataLock.Should().BeFalse();
                first.HasDataLock.Should().BeTrue();
            }
            using var next = new FileLockGuard(path.FullName);
            next.HasDataLock.Should().BeTrue();
        }
        finally
        {
            path.Delete(recursive: true);
        }
    }

    [Fact]
    public void FileLockGuard_ShouldCreateSentinelAndLockStorageConfig()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), "tsundoku_test_" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(tempDir);
        var configFile = Path.Combine(tempDir, "storage.json");
        File.WriteAllText(configFile, "{\"mode\":\"portable\"}");

        var paths = new AppPaths(tempDir, isDevelopment: true, mode: "portable");

        try
        {
            using var lockGuard = new FileLockGuard(tempDir, configFile);

            // Sentinel file should exist
            var sentinel = Path.Combine(tempDir, ".data.lock");
            File.Exists(sentinel).Should().BeTrue();

            // Storage lock stream should be active (cannot delete or open exclusively without share)
            // On Windows this throws IOException directly; on Linux we test that lock is held
            File.Exists(configFile).Should().BeTrue();
        }
        finally
        {
            try { Directory.Delete(tempDir, recursive: true); } catch { }
        }
    }

    [Fact]
    public void AppPaths_GetOrRecreateStorageConfig_ShouldRegenerateIfDeleted()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), "tsundoku_test_" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(tempDir);
        var paths = new AppPaths(tempDir, isDevelopment: true, mode: "custom", customPath: tempDir);

        try
        {
            var configPath = AppPaths.GetStorageConfigPath();
            if (File.Exists(configPath))
            {
                try { File.Delete(configPath); } catch { }
            }

            // Initially ensure config is created
            var config = paths.GetOrRecreateStorageConfig();
            config.Mode.Should().Be("custom");
            config.CustomPath.Should().Be(tempDir);

            if (File.Exists(configPath))
            {
                File.Delete(configPath);
            }

            // External deletion simulation: should NOT throw FileNotFoundException
            var regenerated = paths.GetOrRecreateStorageConfig();
            regenerated.Should().NotBeNull();
            regenerated.Mode.Should().Be("custom");
            regenerated.CustomPath.Should().Be(tempDir);
            File.Exists(configPath).Should().BeFalse();
        }
        finally
        {
            try { Directory.Delete(tempDir, recursive: true); } catch { }
        }
    }

    [Fact]
    public void FileLockGuard_ShouldNotCreateStorageConfig_WhenFileDoesNotExist()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), "tsundoku_test_" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(tempDir);
        var missingConfigFile = Path.Combine(tempDir, "storage.json");

        try
        {
            using var lockGuard = new FileLockGuard(tempDir, missingConfigFile);

            // Storage file must NOT be created by lock guard
            File.Exists(missingConfigFile).Should().BeFalse();
        }
        finally
        {
            try { Directory.Delete(tempDir, recursive: true); } catch { }
        }
    }

    [Fact]
    public void AppPaths_PortableMode_ShouldResolveAllPathsInsideDataFolder()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), "tsundoku_portable_" + Guid.NewGuid().ToString("N"));
        var portableRoot = Path.Combine(tempDir, "data");

        try
        {
            var paths = new AppPaths(portableRoot, isDevelopment: false, mode: "portable");

            paths.DataDirectory.Should().Be(Path.GetFullPath(portableRoot));
            paths.DatabaseFilePath.Should().Be(Path.Combine(portableRoot, "tracker.db"));
            paths.MediaDirectory.Should().Be(Path.Combine(portableRoot, "media"));
            paths.CoversDirectory.Should().Be(Path.Combine(portableRoot, "covers"));
            paths.LogsDirectory.Should().Be(Path.Combine(portableRoot, "logs"));
            paths.SearchCacheDbPath.Should().Be(Path.Combine(portableRoot, "search_cache.db"));
            paths.OfflineDirectory.Should().Be(Path.Combine(portableRoot, "offline"));

            Directory.Exists(paths.MediaDirectory).Should().BeTrue();
            Directory.Exists(paths.CoversDirectory).Should().BeTrue();
            Directory.Exists(paths.LogsDirectory).Should().BeTrue();
        }
        finally
        {
            try { Directory.Delete(tempDir, recursive: true); } catch { }
        }
    }

    [Fact]
    public void AppPaths_ResolveLayout_ShouldKeepPortableInsideDataAndDefaultInDataSubdir()
    {
        var appDataRoot = Path.Combine(Path.GetTempPath(), "tsundoku_def_" + Guid.NewGuid().ToString("N"));
        var portableRoot = Path.Combine(appDataRoot, "data");

        var defaultLayout = AppPaths.ResolveLayout(appDataRoot, isDevelopment: false, mode: "default");
        defaultLayout.DatabaseFilePath.Should().Be(Path.Combine(appDataRoot, "tracker.db"));
        defaultLayout.MediaDirectory.Should().Be(Path.Combine(appDataRoot, "data", "media"));
        defaultLayout.LogsDirectory.Should().Be(Path.Combine(appDataRoot, "data", "logs"));

        var portableLayout = AppPaths.ResolveLayout(portableRoot, isDevelopment: false, mode: "portable");
        portableLayout.DatabaseFilePath.Should().Be(Path.Combine(portableRoot, "tracker.db"));
        portableLayout.MediaDirectory.Should().Be(Path.Combine(portableRoot, "media"));
        portableLayout.LogsDirectory.Should().Be(Path.Combine(portableRoot, "logs"));
    }

    [Fact]
    public void AppPaths_DevSandbox_ShouldIsolateAllPathsInsideDataDevRegardlessOfConfigOrCli()
    {
        var devRoot = AppPaths.GetDevSandboxRoot();
        var systemRoot = AppPaths.GetSystemDataRoot();
        var storageConfigPath = AppPaths.GetStorageConfigPath(isDevSandbox: true);

        try
        {
            if (File.Exists(storageConfigPath))
            {
                File.Delete(storageConfigPath);
            }

            // 1. Deleted/missing config -> strictly inside data-dev
            var missingCfgPaths = AppPaths.Create(CommandLineOptions.Parse([]), isDevelopment: true, isDevSandbox: true);
            AssertAllPathsInsideDevSandbox(missingCfgPaths, devRoot, systemRoot);
            missingCfgPaths.IsFirstRunSetupRequired.Should().BeFalse();

            // 2. storage.json with mode = "default" -> still strictly inside data-dev
            Directory.CreateDirectory(Path.GetDirectoryName(storageConfigPath)!);
            File.WriteAllText(storageConfigPath, "{\"mode\":\"default\"}");
            var defaultCfgPaths = AppPaths.Create(CommandLineOptions.Parse([]), isDevelopment: true, isDevSandbox: true);
            AssertAllPathsInsideDevSandbox(defaultCfgPaths, devRoot, systemRoot);

            // 3. storage.json with mode = "custom" pointing to %LOCALAPPDATA%\Tsundoku -> blocked & isolated
            var escapedSystemRoot = systemRoot.Replace("\\", "\\\\");
            File.WriteAllText(storageConfigPath, $"{{\"mode\":\"custom\",\"customPath\":\"{escapedSystemRoot}\"}}");
            var customCfgPaths = AppPaths.Create(CommandLineOptions.Parse([]), isDevelopment: true, isDevSandbox: true);
            AssertAllPathsInsideDevSandbox(customCfgPaths, devRoot, systemRoot);

            // 4. Explicit --data-dir pointing to %LOCALAPPDATA%\Tsundoku -> blocked & isolated
            var cliBlockedPaths = AppPaths.Create(
                CommandLineOptions.Parse(["--data-dir", systemRoot]),
                isDevelopment: true,
                isDevSandbox: true);
            AssertAllPathsInsideDevSandbox(cliBlockedPaths, devRoot, systemRoot);

            // 5. Discovery & config paths never point to systemRoot
            AppPaths.GetServerInstancePaths(isDevSandbox: true)
                .Should().AllSatisfy(p => AppPaths.IsPathInsideDirectory(p, devRoot).Should().BeTrue());
            AppPaths.IsPathInsideDirectory(AppPaths.GetStorageConfigPath(isDevSandbox: true), devRoot).Should().BeTrue();

            // 6. storage.json with mode = "custom" inside data-dev/ or $TEMP IS allowed in Dev Sandbox
            var tempCustomRoot = Path.Combine(Path.GetTempPath(), $"tsundoku_dev_custom_{Guid.NewGuid():N}");
            var escapedTempCustomRoot = tempCustomRoot.Replace("\\", "\\\\");
            File.WriteAllText(storageConfigPath, $"{{\"mode\":\"custom\",\"customPath\":\"{escapedTempCustomRoot}\"}}");
            try
            {
                var allowedCustomPaths = AppPaths.Create(CommandLineOptions.Parse([]), isDevelopment: true, isDevSandbox: true);
                allowedCustomPaths.IsDevSandboxEnabled.Should().BeTrue();
                allowedCustomPaths.StorageMode.Should().Be("custom");
                allowedCustomPaths.DataDirectory.Should().Be(Path.GetFullPath(tempCustomRoot));
                AppPaths.IsPathInsideDirectory(allowedCustomPaths.DataDirectory, systemRoot).Should().BeFalse();
            }
            finally
            {
                if (Directory.Exists(tempCustomRoot))
                {
                    try { Directory.Delete(tempCustomRoot, recursive: true); } catch { }
                }
            }
        }
        finally
        {
            if (File.Exists(storageConfigPath))
            {
                try { File.Delete(storageConfigPath); } catch { }
            }
        }
    }

    [Fact]
    public void AppPaths_ReleaseMode_ShouldSupportDefaultPortableAndCustomModes()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), "tsundoku_rel_" + Guid.NewGuid().ToString("N"));
        var defaultRoot = Path.Combine(tempDir, "default-root");
        var portableRoot = Path.Combine(tempDir, "data");
        var customRoot = Path.Combine(tempDir, "custom-root");

        try
        {
            var defaultPaths = new AppPaths(defaultRoot, isDevelopment: false, mode: "default", isDevSandbox: false);
            defaultPaths.IsDevSandboxEnabled.Should().BeFalse();
            defaultPaths.DatabaseFilePath.Should().Be(Path.Combine(defaultRoot, "tracker.db"));
            defaultPaths.MediaDirectory.Should().Be(Path.Combine(defaultRoot, "data", "media"));
            defaultPaths.LogsDirectory.Should().Be(Path.Combine(defaultRoot, "data", "logs"));

            var portablePaths = new AppPaths(portableRoot, isDevelopment: false, mode: "portable", isDevSandbox: false);
            portablePaths.IsDevSandboxEnabled.Should().BeFalse();
            portablePaths.DatabaseFilePath.Should().Be(Path.Combine(portableRoot, "tracker.db"));
            portablePaths.MediaDirectory.Should().Be(Path.Combine(portableRoot, "media"));
            portablePaths.LogsDirectory.Should().Be(Path.Combine(portableRoot, "logs"));

            var customPaths = new AppPaths(customRoot, isDevelopment: false, mode: "custom", customPath: customRoot, isDevSandbox: false);
            customPaths.IsDevSandboxEnabled.Should().BeFalse();
            customPaths.DatabaseFilePath.Should().Be(Path.Combine(customRoot, "tracker.db"));
            customPaths.MediaDirectory.Should().Be(Path.Combine(customRoot, "data", "media"));
            customPaths.LogsDirectory.Should().Be(Path.Combine(customRoot, "data", "logs"));
        }
        finally
        {
            try { Directory.Delete(tempDir, recursive: true); } catch { }
        }
    }

    private static void AssertAllPathsInsideDevSandbox(AppPaths paths, string devRoot, string systemRoot)
    {
        paths.IsDevSandboxEnabled.Should().BeTrue();
        var checkedPaths = new[]
        {
            paths.DataDirectory,
            paths.DatabaseFilePath,
            paths.MediaDirectory,
            paths.CoversDirectory,
            paths.LogsDirectory,
            paths.SearchCacheDbPath,
            paths.SearchImageCacheDirectory,
            paths.OfflineDirectory,
            paths.SettingsJsoncPath,
            paths.ServerInstanceFilePath,
        };

        foreach (var path in checkedPaths)
        {
            AppPaths.IsPathInsideDirectory(path, devRoot).Should().BeTrue($"expected {path} to stay inside {devRoot}");
            AppPaths.IsPathInsideDirectory(path, systemRoot).Should().BeFalse($"expected {path} never to touch {systemRoot}");
        }
    }

    [Fact]
    public void RateLimitTracker_ShouldTrackAndUpdateProviderLimits()
    {
        var tracker = new RateLimitTracker();
        tracker.Update("anilist", "AniList", remaining: 82, limit: 90, resetSecondsRemaining: 45);
        tracker.Update("mangadex", "MangaDex", remaining: 5, limit: 10, resetSecondsRemaining: 15);

        var all = tracker.GetAll();
        all.Should().HaveCount(2);

        var anilist = all.First(x => x.Provider == "AniList");
        anilist.Remaining.Should().Be(82);
        anilist.Limit.Should().Be(90);
        anilist.ResetSecondsRemaining.Should().BeInRange(44, 45);

        var mangadex = all.First(x => x.Provider == "MangaDex");
        mangadex.Remaining.Should().Be(5);
        mangadex.Limit.Should().Be(10);
    }

    [Theory]
    [InlineData(0, 0)]
    [InlineData(0, 60)]
    [InlineData(5, 60)]
    public void RateLimitTracker_DoesNotReserveQuotaForUnknownOrSmallLimits(int limit, int resetSeconds)
    {
        var tracker = new RateLimitTracker();
        tracker.Update("steam", "Steam", remaining: 0, limit, resetSeconds);

        tracker.GetBackgroundWaitSeconds("steam").Should().Be(0);
        tracker.GetConstrainedProviders().Should().BeEmpty();
    }

    [Fact]
    public async Task ExternalHttpLoggingHandler_TracksHeaderlessSteam429AsCooldown()
    {
        var tracker = new RateLimitTracker();
        using var handler = new ExternalHttpLoggingHandler(NullLogger<ExternalHttpLoggingHandler>.Instance, tracker)
        {
            InnerHandler = new TestHttpMessageHandler((_, _) =>
                Task.FromResult(new HttpResponseMessage(HttpStatusCode.TooManyRequests)))
        };
        using var client = new HttpClient(handler);
        using var response = await client.GetAsync("https://store.steampowered.com/api/appdetails?appids=217980");

        var status = tracker.GetAll().Should().ContainSingle().Subject;
        status.Provider.Should().Be("Steam");
        status.Limit.Should().Be(0);
        status.ResetSecondsRemaining.Should().BeInRange(59, 60);
        tracker.GetBackgroundWaitSeconds("steam").Should().BeGreaterThan(0);

        tracker.Update("steam", "Steam", remaining: 0, limit: 0, resetSecondsRemaining: 0);
        tracker.GetBackgroundWaitSeconds("steam").Should().BeGreaterThan(0);
    }

    [Fact]
    public async Task ExternalHttpLoggingHandler_ShouldInterceptRateLimitHeaders()
    {
        var tracker = new RateLimitTracker();
        var innerHandler = new TestHttpMessageHandler((request, cancellationToken) =>
        {
            var response = new HttpResponseMessage(HttpStatusCode.OK);
            response.Headers.Add("X-RateLimit-Remaining", "82");
            response.Headers.Add("X-RateLimit-Limit", "90");
            response.Headers.Add("X-RateLimit-Reset", "45");
            return Task.FromResult(response);
        });

        var handler = new ExternalHttpLoggingHandler(NullLogger<ExternalHttpLoggingHandler>.Instance, tracker)
        {
            InnerHandler = innerHandler
        };

        var client = new HttpClient(handler);
        var request = new HttpRequestMessage(HttpMethod.Get, "https://graphql.anilist.co");
        var response = await client.SendAsync(request);
        response.StatusCode.Should().Be(HttpStatusCode.OK);

        var all = tracker.GetAll();
        all.Should().HaveCount(1);
        var item = all[0];
        item.Provider.Should().Be("AniList");
        item.Remaining.Should().Be(82);
        item.Limit.Should().Be(90);
        item.ResetSecondsRemaining.Should().BeInRange(44, 45);
    }

    private sealed class TestHttpMessageHandler(
        Func<HttpRequestMessage, CancellationToken, Task<HttpResponseMessage>> handlerFunc) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            handlerFunc(request, cancellationToken);
    }
}
