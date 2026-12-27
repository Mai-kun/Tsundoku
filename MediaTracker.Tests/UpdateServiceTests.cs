using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using MediaTracker.Server.Common.Utilities;
using MediaTracker.Server.Features.System.Updates;
using MediaTracker.Server.Infrastructure.Desktop;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class UpdateServiceTests
{
    [Fact]
    public void OfficialDesktopTrust_IsPinnedAndDoesNotFollowFeedOverrides()
    {
        var pem = ReleaseSignature.ResolveTrustedKey("Mai-kun/Tsundoku", "https://api.github.com", null, null, null);
        Assert.NotNull(pem);
        using var key = RSA.Create();
        key.ImportFromPem(pem);
        Assert.Equal(4096, key.KeySize);
        Assert.Equal("428D518B4C62A9EF95D87EAE3D9B186F2238DA45A39EC238B7976D24383129D8",
            Convert.ToHexString(SHA256.HashData(key.ExportSubjectPublicKeyInfo())));
        Assert.Null(ReleaseSignature.ResolveTrustedKey("other/tsundoku", ReleaseSignature.OfficialApi, "1", null, null));
        Assert.Null(ReleaseSignature.ResolveTrustedKey(ReleaseSignature.OfficialRepository, "https://example.org", "1", null, null));
    }

    [Fact]
    public void AdministratorTrust_TakesPrecedenceAndFailsClosed()
    {
        static string? Resolve(string? flag, string? pem, string? file) =>
            ReleaseSignature.ResolveTrustedKey(ReleaseSignature.OfficialRepository, ReleaseSignature.OfficialApi, flag, pem, file);

        using var key = RSA.Create(3072);
        var pem = key.ExportSubjectPublicKeyInfoPem();
        var file = Path.GetTempFileName();
        try
        {
            File.WriteAllText(file, pem);
            Assert.Equal(pem, Resolve("1", null, file));
            Assert.Equal(pem, Resolve(null, pem, null));
            Assert.Null(Resolve("0", null, file));
            Assert.Null(Resolve("0", null, null));
            Assert.Null(Resolve("invalid", null, null));
            Assert.Null(Resolve(null, pem, file));
            Assert.Null(Resolve(null, "broken", null));
            Assert.Null(Resolve(null, null, "relative.pem"));
            Assert.Null(Resolve(null, null, file + ".missing"));
        }
        finally
        {
            File.Delete(file);
        }
    }

    private sealed class StubHttpMessageHandler(Func<HttpRequestMessage, HttpResponseMessage> responder)
        : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(
            HttpRequestMessage request,
            CancellationToken cancellationToken) =>
            Task.FromResult(responder(request));
    }

    private sealed class StubHttpClientFactory(HttpMessageHandler handler) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(handler, disposeHandler: false);
    }

    private sealed class InterruptedDownload(byte[] firstBytes) : MemoryStream(firstBytes)
    {
        public override ValueTask<int> ReadAsync(Memory<byte> buffer, CancellationToken cancellationToken = default) =>
            Position == Length
                ? ValueTask.FromException<int>(new IOException("Fixture connection interrupted."))
                : base.ReadAsync(buffer, cancellationToken);
    }

    private sealed class StubHostLifetime : IHostApplicationLifetime
    {
        public CancellationToken ApplicationStarted => CancellationToken.None;
        public CancellationToken ApplicationStopping => CancellationToken.None;
        public CancellationToken ApplicationStopped => CancellationToken.None;
        public void StopApplication() { }
    }

    [Fact]
    public void SelectAsset_PicksWindowsZipOnWindows_AndLinuxAssetsOnLinux()
    {
        var assets = new List<GitHubAssetDto>
        {
            new("openapi.json", "https://example.com/openapi.json", 1024),
            new("Tsundoku-Linux-x64.zip", "https://example.com/Tsundoku-Linux-x64.zip", 35_000_000),
            new("Tsundoku-Windows-x64.zip", "https://example.com/Tsundoku-Windows-x64.zip", 58_000_000),
            new("Tsundoku-x86_64.AppImage", "https://example.com/Tsundoku-x86_64.AppImage", 60_000_000),
        };

        var winAsset = UpdateService.SelectAsset(assets, isWindows: true, isLinux: false, isAppImage: false);
        Assert.NotNull(winAsset);
        Assert.Equal("Tsundoku-Windows-x64.zip", winAsset.name);

        var linuxZip = UpdateService.SelectAsset(assets, isWindows: false, isLinux: true, isAppImage: false);
        Assert.NotNull(linuxZip);
        Assert.Equal("Tsundoku-Linux-x64.zip", linuxZip.name);

        var linuxAppImage = UpdateService.SelectAsset(assets, isWindows: false, isLinux: true, isAppImage: true);
        Assert.NotNull(linuxAppImage);
        Assert.Equal("Tsundoku-x86_64.AppImage", linuxAppImage.name);

        // Fallback matching when asset names vary slightly
        var altAssets = new List<GitHubAssetDto>
        {
            new("tsundoku-win-portable.zip", "https://example.com/win.zip", 10),
            new("tsundoku-Portable-x64.tar.gz", "https://example.com/linux.tar.gz", 10),
        };
        Assert.Equal("tsundoku-win-portable.zip", UpdateService.SelectAsset(altAssets, true, false, false)?.name);
        Assert.Equal("tsundoku-Portable-x64.tar.gz", UpdateService.SelectAsset(altAssets, false, true, false)?.name);
        Assert.Null(UpdateService.SelectAsset(altAssets, false, true, true));
    }

    [Theory]
    [InlineData("v99.1.0", true)]
    [InlineData("v0.0.0", false)]
    public async Task CheckForUpdatesAsync_ContainsReleaseButBlocksAnUnsignedUpdateOrDowngrade(string tag, bool updateAvailable)
    {
        var testDataDir = Path.Combine(Path.GetTempPath(), $"update_svc_test_{Guid.NewGuid():N}");
        Directory.CreateDirectory(testDataDir);
        var prevContainer = Environment.GetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER");
        var prevAppImage = Environment.GetEnvironmentVariable("APPIMAGE");
        Environment.SetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER", null);
        Environment.SetEnvironmentVariable("APPIMAGE", null);
        try
        {
            var json = """
                {
                  "tag_name": "v99.1.0",
                  "name": "Tsundoku v99.1.0",
                  "body": "- Windows auto-update",
                  "published_at": "2026-12-01T22:00:00Z",
                  "html_url": "https://github.com/Mai-kun/Tsundoku/releases/tag/v99.1.0",
                  "assets": [
                    { "name": "Tsundoku-Windows-x64.zip", "browser_download_url": "https://example.com/Tsundoku-Windows-x64.zip", "size": 58131629 },
                    { "name": "Tsundoku-Linux-x64.zip", "browser_download_url": "https://example.com/Tsundoku-Linux-x64.zip", "size": 35642520 }
                  ]
                }
                """;
            using var handler = new StubHttpMessageHandler(_ => new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(json.Replace("v99.1.0", tag, StringComparison.Ordinal), Encoding.UTF8, "application/json"),
            });
            var appPaths = new AppPaths(testDataDir, isDevelopment: true);
            using var dbContext = new AppDbContext($"Data Source={appPaths.DatabaseFilePath}");
            var service = new UpdateService(
                new StubHttpClientFactory(handler),
                appPaths,
                dbContext,
                new StubHostLifetime(),
                NullLogger<UpdateService>.Instance);

            var result = await service.CheckForUpdatesAsync(CancellationToken.None);

            Assert.Equal(updateAvailable, result.IsUpdateAvailable);
            Assert.Equal(tag, result.LatestVersion);
            if (OperatingSystem.IsWindows())
            {
                Assert.False(result.CanSelfUpdate);
                Assert.Equal("https://example.com/Tsundoku-Windows-x64.zip", result.DownloadUrl);
                Assert.Equal("signature_unavailable", result.SelfUpdateUnavailableReason);
            }
            else if (OperatingSystem.IsLinux())
            {
                Assert.False(result.CanSelfUpdate);
                Assert.Equal("https://example.com/Tsundoku-Linux-x64.zip", result.DownloadUrl);
                Assert.Equal("signature_unavailable", result.SelfUpdateUnavailableReason);
            }
        }
        finally
        {
            Environment.SetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER", prevContainer);
            Environment.SetEnvironmentVariable("APPIMAGE", prevAppImage);
            if (Directory.Exists(testDataDir)) Directory.Delete(testDataDir, recursive: true);
        }
    }

    [Fact]
    public async Task CheckForUpdatesAsync_ReturnsReasonCode_WhenPlatformAssetMissing()
    {
        var testDataDir = Path.Combine(Path.GetTempPath(), $"update_svc_no_asset_{Guid.NewGuid():N}");
        Directory.CreateDirectory(testDataDir);
        var prevContainer = Environment.GetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER");
        var prevAppImage = Environment.GetEnvironmentVariable("APPIMAGE");
        Environment.SetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER", null);
        Environment.SetEnvironmentVariable("APPIMAGE", null);
        try
        {
            var json = """
                {
                  "tag_name": "v99.2.0",
                  "name": "Tsundoku v99.2.0",
                  "body": "No binary assets",
                  "published_at": "2026-12-01T22:00:00Z",
                  "html_url": "https://github.com/Mai-kun/Tsundoku/releases/tag/v99.2.0",
                  "assets": [
                    { "name": "openapi.json", "browser_download_url": "https://example.com/openapi.json", "size": 1000 }
                  ]
                }
                """;
            using var handler = new StubHttpMessageHandler(_ => new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(json, Encoding.UTF8, "application/json"),
            });
            var appPaths = new AppPaths(testDataDir, isDevelopment: true);
            using var dbContext = new AppDbContext($"Data Source={appPaths.DatabaseFilePath}");
            var service = new UpdateService(
                new StubHttpClientFactory(handler),
                appPaths,
                dbContext,
                new StubHostLifetime(),
                NullLogger<UpdateService>.Instance);

            var result = await service.CheckForUpdatesAsync(CancellationToken.None);

            Assert.True(result.IsUpdateAvailable);
            Assert.False(result.CanSelfUpdate);
            Assert.Null(result.DownloadUrl);
            if (OperatingSystem.IsWindows())
            {
                Assert.Equal("no_asset_windows", result.SelfUpdateUnavailableReason);
            }
            else if (OperatingSystem.IsLinux())
            {
                Assert.Equal("no_asset_linux", result.SelfUpdateUnavailableReason);
            }
        }
        finally
        {
            Environment.SetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER", prevContainer);
            Environment.SetEnvironmentVariable("APPIMAGE", prevAppImage);
            if (Directory.Exists(testDataDir)) Directory.Delete(testDataDir, recursive: true);
        }
    }

    [Fact]
    public void ExtractAndSanitizeArchive_KeepsUiDataAssets_AndStripsProtectedUserPaths()
    {
        var testId = Guid.NewGuid().ToString("N");
        var srcDir = Path.Combine(Path.GetTempPath(), $"update_stage_src_{testId}");
        var stagingDir = Path.Combine(Path.GetTempPath(), $"update_stage_out_{testId}");
        var zipPath = Path.Combine(Path.GetTempPath(), $"update_stage_{testId}.zip");

        try
        {
            Directory.CreateDirectory(Path.Combine(srcDir, "ui", "data", "flutter_assets"));
            Directory.CreateDirectory(Path.Combine(srcDir, "data"));
            Directory.CreateDirectory(Path.Combine(srcDir, "data-dev"));
            Directory.CreateDirectory(Path.Combine(srcDir, "Databases"));

            File.WriteAllText(Path.Combine(srcDir, "Tsundoku.exe"), "NEW_EXE");
            File.WriteAllText(Path.Combine(srcDir, "openapi.json"), "{}");
            File.WriteAllText(Path.Combine(srcDir, "ui", "tsundoku_flutter.exe"), "NEW_UI");
            File.WriteAllText(Path.Combine(srcDir, "ui", "data", "flutter_assets", "AssetManifest.json"), "{}");

            // Protected user files/dirs accidentally present in payload:
            File.WriteAllText(Path.Combine(srcDir, "settings.jsonc"), "BAD");
            File.WriteAllText(Path.Combine(srcDir, "ui", "connections.json"), "BAD");
            File.WriteAllText(Path.Combine(srcDir, "ui", "settings.jsonc"), "BAD");
            File.WriteAllText(Path.Combine(srcDir, "storage.json"), "BAD");
            File.WriteAllText(Path.Combine(srcDir, ".secret.key"), "BAD");
            File.WriteAllText(Path.Combine(srcDir, "data", "tracker.db"), "BAD");
            File.WriteAllText(Path.Combine(srcDir, "data-dev", "tracker.dev.db"), "BAD");
            File.WriteAllText(Path.Combine(srcDir, "Databases", "user.db"), "BAD");

            ZipFile.CreateFromDirectory(srcDir, zipPath);

            var payloadRoot = UpdatePayloadApplier.ExtractAndSanitizeArchive(zipPath, stagingDir, isWindows: true);

            Assert.True(File.Exists(Path.Combine(payloadRoot, "Tsundoku.exe")));
            Assert.True(File.Exists(Path.Combine(payloadRoot, "ui", "tsundoku_flutter.exe")));
            Assert.True(File.Exists(Path.Combine(payloadRoot, "ui", "data", "flutter_assets", "AssetManifest.json")));

            Assert.False(Directory.Exists(Path.Combine(payloadRoot, "data")));
            Assert.False(Directory.Exists(Path.Combine(payloadRoot, "data-dev")));
            Assert.False(Directory.Exists(Path.Combine(payloadRoot, "Databases")));
            Assert.False(File.Exists(Path.Combine(payloadRoot, "settings.jsonc")));
            Assert.False(File.Exists(Path.Combine(payloadRoot, "ui", "connections.json")));
            Assert.False(File.Exists(Path.Combine(payloadRoot, "ui", "settings.jsonc")));
            Assert.False(File.Exists(Path.Combine(payloadRoot, "storage.json")));
            Assert.False(File.Exists(Path.Combine(payloadRoot, ".secret.key")));
        }
        finally
        {
            if (Directory.Exists(srcDir)) Directory.Delete(srcDir, recursive: true);
            if (Directory.Exists(stagingDir)) Directory.Delete(stagingDir, recursive: true);
            if (File.Exists(zipPath)) File.Delete(zipPath);
        }
    }

    [Fact]
    public void ApplyZip_UpdatesBinariesLibAndUi_PreservesSettingsConnectionsDataAndDatabases()
    {
        var testId = Guid.NewGuid().ToString("N");
        var baseDir = Path.Combine(Path.GetTempPath(), $"update_test_base_{testId}");
        var zipSourceDir = Path.Combine(Path.GetTempPath(), $"update_test_src_{testId}");
        var zipPath = Path.Combine(Path.GetTempPath(), $"update_payload_{testId}.zip");

        try
        {
            Directory.CreateDirectory(baseDir);
            Directory.CreateDirectory(zipSourceDir);

            // --- 1. Seed base application directory with old files and user data ---
            var oldBinaryBytes = Encoding.UTF8.GetBytes("OLD_BINARY_v1.0.0");
            var oldJsBytes = Encoding.UTF8.GetBytes("console.log('old wwwroot asset');");
            var originalStorageBytes = Encoding.UTF8.GetBytes("{\"mode\":\"portable\",\"customPath\":null}");
            var originalSettingsJsonc = Encoding.UTF8.GetBytes("// user settings\n{\"window\":{\"width\":1440}}");
            var originalConnectionsJson = Encoding.UTF8.GetBytes("[{\"id\":\"local\",\"url\":\"http://127.0.0.1:5000\"}]");
            var originalSecretKey = Encoding.UTF8.GetBytes("DO_NOT_TOUCH_SECRET_KEY_12345");
            var originalDbBytes = Encoding.UTF8.GetBytes("SQLITE_DATABASE_BINARY_HEADER_DATA_123");
            var originalDevDbBytes = Encoding.UTF8.GetBytes("DEV_SQLITE_DATA");
            var originalDatabasesBytes = Encoding.UTF8.GetBytes("OFFLINE_DATABASES_FILE");
            var originalCoverBytes = Encoding.UTF8.GetBytes("WEBP_IMAGE_PAYLOAD_ORIGINAL_COVER");
            var originalLogBytes = Encoding.UTF8.GetBytes("log entry: app started");
            var originalCustomDb = Encoding.UTF8.GetBytes("ANOTHER_DB_CONTENT");

            File.WriteAllBytes(Path.Combine(baseDir, "Tsundoku"), oldBinaryBytes);

            var oldWwwroot = Path.Combine(baseDir, "wwwroot", "assets");
            Directory.CreateDirectory(oldWwwroot);
            File.WriteAllBytes(Path.Combine(oldWwwroot, "old.js"), oldJsBytes);

            var baseUiDir = Path.Combine(baseDir, "ui");
            Directory.CreateDirectory(baseUiDir);
            File.WriteAllBytes(Path.Combine(baseUiDir, "tsundoku_flutter"), Encoding.UTF8.GetBytes("OLD_UI"));
            File.WriteAllBytes(Path.Combine(baseUiDir, "connections.json"), originalConnectionsJson);
            File.WriteAllBytes(Path.Combine(baseUiDir, "settings.jsonc"), originalSettingsJsonc);

            File.WriteAllBytes(Path.Combine(baseDir, "settings.jsonc"), originalSettingsJsonc);
            File.WriteAllBytes(Path.Combine(baseDir, "storage.json"), originalStorageBytes);
            File.WriteAllBytes(Path.Combine(baseDir, ".secret.key"), originalSecretKey);
            File.WriteAllBytes(Path.Combine(baseDir, "custom.db"), originalCustomDb);

            var dataMediaDir = Path.Combine(baseDir, "data", "media");
            var dataLogsDir = Path.Combine(baseDir, "data", "logs");
            Directory.CreateDirectory(dataMediaDir);
            Directory.CreateDirectory(dataLogsDir);
            Directory.CreateDirectory(Path.Combine(baseDir, "data-dev"));
            Directory.CreateDirectory(Path.Combine(baseDir, "Databases"));

            File.WriteAllBytes(Path.Combine(baseDir, "data", "tracker.db"), originalDbBytes);
            File.WriteAllBytes(Path.Combine(dataMediaDir, "test-cover.webp"), originalCoverBytes);
            File.WriteAllBytes(Path.Combine(dataLogsDir, "app.log"), originalLogBytes);
            File.WriteAllBytes(Path.Combine(baseDir, "data-dev", "tracker.dev.db"), originalDevDbBytes);
            File.WriteAllBytes(Path.Combine(baseDir, "Databases", "archive.db"), originalDatabasesBytes);

            // --- 2. Seed update payload zip (contains new files + accidental protected files) ---
            var newBinaryBytes = Encoding.UTF8.GetBytes("NEW_BINARY_v2.0.0_SUPER_FAST");
            var newNativeSoBytes = Encoding.UTF8.GetBytes("LIBE_SQLITE3_SO_NATIVE_BINARY");
            var newUiBytes = Encoding.UTF8.GetBytes("NEW_FLUTTER_UI_BINARY");
            var newAssetBytes = Encoding.UTF8.GetBytes("{\"asset\":\"v2\"}");
            var newIndexHtml = Encoding.UTF8.GetBytes("<!doctype html><html><body>New UI</body></html>");
            var newAppJs = Encoding.UTF8.GetBytes("console.log('new bundle');");

            File.WriteAllBytes(Path.Combine(zipSourceDir, "Tsundoku"), newBinaryBytes);
            Directory.CreateDirectory(Path.Combine(zipSourceDir, "lib"));
            File.WriteAllBytes(Path.Combine(zipSourceDir, "lib", "libe_sqlite3.so"), newNativeSoBytes);

            Directory.CreateDirectory(Path.Combine(zipSourceDir, "ui", "data", "flutter_assets"));
            File.WriteAllBytes(Path.Combine(zipSourceDir, "ui", "tsundoku_flutter"), newUiBytes);
            File.WriteAllBytes(Path.Combine(zipSourceDir, "ui", "data", "flutter_assets", "AssetManifest.json"), newAssetBytes);

            var newWwwroot = Path.Combine(zipSourceDir, "wwwroot", "assets");
            Directory.CreateDirectory(newWwwroot);
            File.WriteAllBytes(Path.Combine(zipSourceDir, "wwwroot", "index.html"), newIndexHtml);
            File.WriteAllBytes(Path.Combine(newWwwroot, "new.js"), newAppJs);

            // Payload accidentally contains user-owned protected files:
            var maliciousPayload = Encoding.UTF8.GetBytes("CORRUPTED_OVERWRITTEN_PAYLOAD");
            File.WriteAllBytes(Path.Combine(zipSourceDir, "settings.jsonc"), maliciousPayload);
            File.WriteAllBytes(Path.Combine(zipSourceDir, "ui", "connections.json"), maliciousPayload);
            File.WriteAllBytes(Path.Combine(zipSourceDir, "ui", "settings.jsonc"), maliciousPayload);
            File.WriteAllBytes(Path.Combine(zipSourceDir, "storage.json"), maliciousPayload);
            File.WriteAllBytes(Path.Combine(zipSourceDir, ".secret.key"), maliciousPayload);
            File.WriteAllBytes(Path.Combine(zipSourceDir, "custom.db"), maliciousPayload);

            var payloadDataMedia = Path.Combine(zipSourceDir, "data", "media");
            Directory.CreateDirectory(payloadDataMedia);
            Directory.CreateDirectory(Path.Combine(zipSourceDir, "data-dev"));
            Directory.CreateDirectory(Path.Combine(zipSourceDir, "Databases"));
            File.WriteAllBytes(Path.Combine(zipSourceDir, "data", "tracker.db"), maliciousPayload);
            File.WriteAllBytes(Path.Combine(payloadDataMedia, "test-cover.webp"), maliciousPayload);
            File.WriteAllBytes(Path.Combine(zipSourceDir, "data-dev", "tracker.dev.db"), maliciousPayload);
            File.WriteAllBytes(Path.Combine(zipSourceDir, "Databases", "archive.db"), maliciousPayload);

            ZipFile.CreateFromDirectory(zipSourceDir, zipPath);

            // --- 3. Execute update ---
            UpdatePayloadApplier.ApplyZip(zipPath, baseDir, isWindows: false);

            // --- 4. Assert binaries, lib/, ui/ and wwwroot are updated ---
            Assert.Equal(newBinaryBytes, File.ReadAllBytes(Path.Combine(baseDir, "Tsundoku")));
            Assert.Equal(newNativeSoBytes, File.ReadAllBytes(Path.Combine(baseDir, "lib", "libe_sqlite3.so")));
            Assert.Equal(newUiBytes, File.ReadAllBytes(Path.Combine(baseDir, "ui", "tsundoku_flutter")));
            Assert.Equal(newAssetBytes, File.ReadAllBytes(Path.Combine(baseDir, "ui", "data", "flutter_assets", "AssetManifest.json")));
            Assert.Equal(newIndexHtml, File.ReadAllBytes(Path.Combine(baseDir, "wwwroot", "index.html")));
            Assert.Equal(newAppJs, File.ReadAllBytes(Path.Combine(baseDir, "wwwroot", "assets", "new.js")));
            Assert.False(File.Exists(Path.Combine(baseDir, "wwwroot", "assets", "old.js")), "Old asset chunk in wwwroot must be deleted");

            // --- 5. Assert user data, db and config remain 100% byte-for-byte identical ---
            Assert.Equal(originalSettingsJsonc, File.ReadAllBytes(Path.Combine(baseDir, "settings.jsonc")));
            Assert.Equal(originalConnectionsJson, File.ReadAllBytes(Path.Combine(baseUiDir, "connections.json")));
            Assert.Equal(originalSettingsJsonc, File.ReadAllBytes(Path.Combine(baseUiDir, "settings.jsonc")));
            Assert.Equal(originalStorageBytes, File.ReadAllBytes(Path.Combine(baseDir, "storage.json")));
            Assert.Equal(originalSecretKey, File.ReadAllBytes(Path.Combine(baseDir, ".secret.key")));
            Assert.Equal(originalDbBytes, File.ReadAllBytes(Path.Combine(baseDir, "data", "tracker.db")));
            Assert.Equal(originalCoverBytes, File.ReadAllBytes(Path.Combine(dataMediaDir, "test-cover.webp")));
            Assert.Equal(originalLogBytes, File.ReadAllBytes(Path.Combine(dataLogsDir, "app.log")));
            Assert.Equal(originalCustomDb, File.ReadAllBytes(Path.Combine(baseDir, "custom.db")));
            Assert.Equal(originalDevDbBytes, File.ReadAllBytes(Path.Combine(baseDir, "data-dev", "tracker.dev.db")));
            Assert.Equal(originalDatabasesBytes, File.ReadAllBytes(Path.Combine(baseDir, "Databases", "archive.db")));
        }
        finally
        {
            if (Directory.Exists(baseDir)) Directory.Delete(baseDir, recursive: true);
            if (Directory.Exists(zipSourceDir)) Directory.Delete(zipSourceDir, recursive: true);
            if (File.Exists(zipPath)) File.Delete(zipPath);
        }
    }

    [Fact]
    public void Apply_WindowsExecutable_RenamesOldAndCopiesNew()
    {
        var testId = Guid.NewGuid().ToString("N");
        var baseDir = Path.Combine(Path.GetTempPath(), $"update_win_base_{testId}");
        var extractedDir = Path.Combine(Path.GetTempPath(), $"update_win_ext_{testId}");

        try
        {
            Directory.CreateDirectory(baseDir);
            Directory.CreateDirectory(extractedDir);

            var oldExeBytes = Encoding.UTF8.GetBytes("OLD_WINDOWS_EXE_v1");
            var newExeBytes = Encoding.UTF8.GetBytes("NEW_WINDOWS_EXE_v2");

            File.WriteAllBytes(Path.Combine(baseDir, "Tsundoku.exe"), oldExeBytes);
            File.WriteAllBytes(Path.Combine(extractedDir, "Tsundoku.exe"), newExeBytes);

            UpdatePayloadApplier.Apply(extractedDir, baseDir, isWindows: true);

            Assert.Equal(newExeBytes, File.ReadAllBytes(Path.Combine(baseDir, "Tsundoku.exe")));
            Assert.True(File.Exists(Path.Combine(baseDir, "Tsundoku.exe.old")));
            Assert.Equal(oldExeBytes, File.ReadAllBytes(Path.Combine(baseDir, "Tsundoku.exe.old")));

            // A second update cleans up the old .exe.old
            var v3ExeBytes = Encoding.UTF8.GetBytes("NEW_WINDOWS_EXE_v3");
            File.WriteAllBytes(Path.Combine(extractedDir, "Tsundoku.exe"), v3ExeBytes);

            UpdatePayloadApplier.Apply(extractedDir, baseDir, isWindows: true);

            Assert.Equal(v3ExeBytes, File.ReadAllBytes(Path.Combine(baseDir, "Tsundoku.exe")));
            Assert.Equal(newExeBytes, File.ReadAllBytes(Path.Combine(baseDir, "Tsundoku.exe.old")));
        }
        finally
        {
            if (Directory.Exists(baseDir)) Directory.Delete(baseDir, recursive: true);
            if (Directory.Exists(extractedDir)) Directory.Delete(extractedDir, recursive: true);
        }
    }

    [Fact]
    public void BuildWindowsUpdateScript_WaitsForProcessesCopiesRetriesAndRestartsWithoutAdoptArgs()
    {
        var filtered = AppRestartService.StripInternalHandoffArgs(
            ["--port", "5050", "--no-browser", "--adopt-browser-pid", "4321"]);
        Assert.Equal(["--port", "5050"], filtered);

        var workDir = Path.Combine(Path.GetTempPath(), "Tsundoku Update Fixture");
        var appDir = Path.Combine(workDir, "app");
        var stagingDir = Path.Combine(workDir, "staging");
        var script = UpdateService.BuildWindowsUpdateScript(
            serverPid: 9876,
            appDir: appDir + Path.DirectorySeparatorChar,
            stagingDir: stagingDir + Path.DirectorySeparatorChar,
            workDir: workDir + Path.DirectorySeparatorChar,
            restartArgs: filtered,
            uiPid: 4321);

        Assert.Contains("chcp 65001 >nul", script, StringComparison.Ordinal);
        Assert.Contains("set \"SERVER_PID=9876\"", script, StringComparison.Ordinal);
        Assert.Contains($"set \"APP_DIR={appDir}\"", script, StringComparison.Ordinal);
        Assert.Contains($"set \"STAGING_DIR={stagingDir}\"", script, StringComparison.Ordinal);
        Assert.Contains("tsundoku_flutter.exe", script, StringComparison.Ordinal);
        Assert.Contains("set \"UI_PID=4321\"", script, StringComparison.Ordinal);
        Assert.Contains("taskkill /F /PID %UI_PID%", script, StringComparison.Ordinal);
        Assert.DoesNotContain("taskkill /F /IM", script, StringComparison.Ordinal);
        Assert.Contains("robocopy \"%STAGING_DIR%\" \"%APP_DIR%\"", script, StringComparison.Ordinal);
        Assert.Contains("rmdir /S /Q \"%STAGING_DIR%\"", script, StringComparison.Ordinal);
        Assert.Contains("start \"\" /D \"%APP_DIR%\" \"%APP_DIR%\\Tsundoku.exe\" \"--port\" \"5050\"", script, StringComparison.Ordinal);
        Assert.Contains("del /F /Q \"%~f0\"", script, StringComparison.Ordinal);
    }

    private sealed class ActivationProbe(UpdateProgressTracker tracker) : IServiceScopeFactory, IServiceScope, IServiceProvider
    {
        public required UpdateService Worker { get; set; }
        public string? StageOnDispose { get; private set; }
        public string? Failure { get; set; }
        public int Attempts { get; private set; }
        public TaskCompletionSource Entered { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
        public TaskCompletionSource Continue { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
        public IServiceProvider ServiceProvider => this;

        public IServiceScope CreateScope()
        {
            Attempts++;
            Entered.TrySetResult();
            if (!Continue.Task.Wait(TimeSpan.FromSeconds(15))) throw new TimeoutException();
            if (Failure == "scope") throw new InvalidOperationException("scope unavailable");
            return this;
        }

        public object? GetService(Type serviceType) => serviceType != typeof(UpdateService) ? null : Failure switch
        {
            "missing" => null,
            "type" => new object(),
            "activation" => throw new InvalidOperationException("activation failed"),
            _ => Worker,
        };

        public void Dispose()
        {
            StageOnDispose = tracker.GetSnapshot().Stage;
            if (Failure == "dispose") throw new InvalidOperationException("scope disposal failed");
        }
    }

    [Theory]
    [InlineData("scheduler")]
    [InlineData("tracker")]
    [InlineData("dispose")]
    [InlineData("scope")]
    [InlineData("missing")]
    [InlineData("type")]
    [InlineData("activation")]
    [InlineData("download")]
    public async Task StartUpdateAsync_ActivationFailureSettlesAndAllowsRetry(string boundary)
    {
        var installation = Directory.CreateTempSubdirectory("update-activation-");
        using var key = RSA.Create(3072);
        var variables = new Dictionary<string, string?>
        {
            ["TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE"] = "1",
            ["TSUNDOKU_UPDATE_PUBLIC_KEY"] = key.ExportSubjectPublicKeyInfoPem(),
            ["TSUNDOKU_UPDATE_PUBLIC_KEY_FILE"] = null,
            ["TSUNDOKU_GITHUB_REPO"] = "mai-kun/tsundoku",
            ["TSUNDOKU_GITHUB_API_BASE"] = "https://api.github.com",
            ["DOTNET_RUNNING_IN_CONTAINER"] = null,
            ["APPIMAGE"] = null,
        };
        var previous = variables.Keys.ToDictionary(name => name, Environment.GetEnvironmentVariable);
        try
        {
            foreach (var (name, value) in variables) Environment.SetEnvironmentVariable(name, value);
            using var paths = new AppPaths(installation.FullName, isDevelopment: true, isDevSandbox: false);
            using var db = new AppDbContext("Data Source=:memory:");
            var asset = OperatingSystem.IsWindows() ? "Tsundoku-Windows-x64.zip" : "Tsundoku-Linux-x64.zip";
            var url = $"https://github.com/mai-kun/tsundoku/releases/download/v99.1.0/{asset}";
            var release = $$"""
                {"tag_name":"v99.1.0","assets":[
                  {"name":"{{asset}}","browser_download_url":"{{url}}"},
                  {"name":"{{asset}}.sig","browser_download_url":"{{url}}.sig"}]}
                """;
            var downloads = 0;
            using var handler = new StubHttpMessageHandler(request =>
            {
                if (request.RequestUri!.AbsoluteUri == url)
                {
                    Interlocked.Increment(ref downloads);
                    throw new IOException("fixture download stopped");
                }
                var json = request.RequestUri.AbsolutePath.EndsWith("/latest", StringComparison.Ordinal) ? release : "[]";
                return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(json, Encoding.UTF8, "application/json") };
            });
            var tracker = new UpdateProgressTracker();
            UpdateService Worker(UpdateProgressTracker progress) =>
                new(new StubHttpClientFactory(handler), paths, db, new StubHostLifetime(),
                    NullLogger<UpdateService>.Instance, progress);
            var probe = new ActivationProbe(tracker)
            {
                Failure = boundary,
                Worker = Worker(boundary == "tracker" ? new UpdateProgressTracker() : tracker),
            };
            var service = new UpdateService(new StubHttpClientFactory(handler), paths, db,
                new StubHostLifetime(), NullLogger<UpdateService>.Instance, tracker, probe)
            {
                Schedule = work => probe.Failure == "scheduler"
                    ? throw new InvalidOperationException("fixture scheduler rejected")
                    : Task.Run(work),
            };

            await Assert.ThrowsAnyAsync<OperationCanceledException>(() => service.StartUpdateAsync(new CancellationToken(true)));
            Assert.Equal("idle", tracker.GetSnapshot().Stage);
            using var request = new CancellationTokenSource();
            await service.StartUpdateAsync(request.Token);
            var attempt = tracker.BackgroundTask;
            try
            {
                if (boundary != "scheduler")
                {
                    await probe.Entered.Task.WaitAsync(TimeSpan.FromSeconds(15));
                    request.Cancel();
                    Assert.Equal("downloading", tracker.GetSnapshot().Stage);
                    await service.StartUpdateAsync(default);
                    Assert.Same(attempt, tracker.BackgroundTask);
                    Assert.Equal(1, probe.Attempts);
                }
            }
            finally
            {
                probe.Continue.TrySetResult();
            }

            await attempt.WaitAsync(TimeSpan.FromSeconds(15));
            Assert.Equal("failed", tracker.GetSnapshot().Stage);
            Assert.NotNull(tracker.GetSnapshot().ErrorMessage);
            if (boundary is not ("scheduler" or "scope"))
                Assert.Equal("downloading", probe.StageOnDispose);
            var reachedTransfer = boundary is "download" or "dispose";
            Assert.Equal(reachedTransfer ? 1 : 0, downloads);

            // Retry activates successfully, then the fake HTTP transport stops the transfer.
            probe.Failure = null;
            probe.Worker = Worker(tracker);
            await service.StartUpdateAsync(default);
            await tracker.BackgroundTask.WaitAsync(TimeSpan.FromSeconds(15));
            Assert.Equal(boundary == "scheduler" ? 1 : 2, probe.Attempts);
            Assert.Equal(reachedTransfer ? 2 : 1, downloads);
            Assert.Equal("failed", tracker.GetSnapshot().Stage);
            Assert.Equal("fixture download stopped", tracker.GetSnapshot().ErrorMessage);
            Assert.False(Directory.Exists(Path.Combine(installation.FullName, ".tsundoku-update-transfer", "active")));
        }
        finally
        {
            foreach (var (name, value) in previous) Environment.SetEnvironmentVariable(name, value);
            installation.Delete(recursive: true);
        }
    }

    [Fact]
    public void UpdateProgressTracker_ComputesPercentAndTransitionsStages()
    {
        var tracker = new UpdateProgressTracker();
        Assert.Equal("idle", tracker.GetSnapshot().Stage);
        Assert.Equal(0, UpdateProgressTracker.ComputeDownloadPercent(0, 1000));
        Assert.Equal(0, UpdateProgressTracker.ComputeDownloadPercent(500, null));
        Assert.Equal(45, UpdateProgressTracker.ComputeDownloadPercent(500, 1000));
        Assert.Equal(90, UpdateProgressTracker.ComputeDownloadPercent(1000, 1000));
        Assert.Equal(90, UpdateProgressTracker.ComputeDownloadPercent(1500, 1000));

        Assert.True(tracker.TryBegin(1000));
        Assert.False(tracker.TryBegin(1000)); // Rejects concurrent start while active

        tracker.ReportDownloading(500, null);
        var downloading = tracker.GetSnapshot();
        Assert.Equal("downloading", downloading.Stage);
        Assert.Equal(500, downloading.BytesReceived);
        Assert.Equal(1000, downloading.TotalBytes);
        Assert.Equal(45, downloading.Percent);

        tracker.SetExtracting(1000, 1000);
        var extracting = tracker.GetSnapshot();
        Assert.Equal("extracting", extracting.Stage);
        Assert.Equal(95, extracting.Percent);

        tracker.SetRestarting(1000, 1000);
        var restarting = tracker.GetSnapshot();
        Assert.Equal("restarting", restarting.Stage);
        Assert.Equal(100, restarting.Percent);

        tracker.SetFailed("disk full");
        var failed = tracker.GetSnapshot();
        Assert.Equal("failed", failed.Stage);
        Assert.Equal("disk full", failed.ErrorMessage);

        // Retry is allowed once previous attempt failed
        Assert.True(tracker.TryBegin(2000));
    }

    [Theory]
    [InlineData("modified archive")]
    [InlineData("invalid signature")]
    [InlineData("wrong signing tag")]
    [InlineData("wrong signing asset")]
    [InlineData("interrupted download")]
    [InlineData("truncated response")]
    [InlineData("signed nonarchive")]
    [InlineData("untrusted signer with default settings")]
    public async Task ApplyUpdateAsync_FailedVerificationOrTransferCleansStaging(string scenario)
    {
        const string repository = "mai-kun/tsundoku";
        const string tag = "v99.1.0";
        var asset = OperatingSystem.IsWindows() ? "Tsundoku-Windows-x64.zip" : "Tsundoku-Linux-x64.zip";
        var assetUrl = $"https://github.com/{repository}/releases/download/{tag}/{asset}";
        var installed = Directory.CreateTempSubdirectory("update-data-test-");
        var staging = installed.CreateSubdirectory("temp").FullName;
        var settings = Path.Combine(installed.FullName, "settings.jsonc");
        using var key = RSA.Create(3072);
        var original = "original fixture bytes"u8.ToArray();
        var expectedHash = SHA256.HashData(original);
        var signingTag = scenario == "wrong signing tag" ? "v99.1.1" : tag;
        var signingAsset = scenario == "wrong signing asset" ? "different.zip" : asset;
        var signature = key.SignData(ReleaseSignature.SignedMessage(repository, signingTag, signingAsset, expectedHash),
            HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
        if (scenario == "invalid signature") signature[^1] ^= 0x01;
        var variables = new Dictionary<string, string?>
        {
            ["TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE"] = scenario == "untrusted signer with default settings" ? null : "1",
            ["TSUNDOKU_UPDATE_PUBLIC_KEY"] = scenario == "untrusted signer with default settings" ? null : key.ExportSubjectPublicKeyInfoPem(),
            ["TSUNDOKU_UPDATE_PUBLIC_KEY_FILE"] = null,
            ["TSUNDOKU_GITHUB_REPO"] = repository,
            ["TSUNDOKU_GITHUB_API_BASE"] = "https://api.github.com",
            ["DOTNET_RUNNING_IN_CONTAINER"] = null,
            ["APPIMAGE"] = null,
            ["TMP"] = staging,
            ["TEMP"] = staging,
            ["TMPDIR"] = staging,
        };
        var previousVariables = variables.Keys.ToDictionary(name => name, Environment.GetEnvironmentVariable);
        try
        {
            // Resolve the test library while the original temp root still contains it.
            // The updater's transfer directory has its own narrower temp root.
            using var paths = new AppPaths(installed.FullName, isDevelopment: true);
            Assert.Equal(installed.FullName, paths.DataDirectory);
            foreach (var (name, value) in variables) Environment.SetEnvironmentVariable(name, value);
            Assert.Equal(staging, Path.TrimEndingDirectorySeparator(Path.GetTempPath()));
            await File.WriteAllTextAsync(settings, "{\"fixture\":true}");
            var release = $$"""
                {
                  "tag_name":"{{tag}}",
                  "assets":[
                    {"name":"{{asset}}","browser_download_url":"{{assetUrl}}"},
                    {"name":"{{asset}}.sig","browser_download_url":"{{assetUrl}}.sig"}
                  ]
                }
                """;
            var requestedUrls = new List<string>();
            using var handler = new StubHttpMessageHandler(request =>
            {
                var url = request.RequestUri!.AbsoluteUri;
                requestedUrls.Add(url);
                HttpContent content = url switch
                {
                    var value when value == assetUrl && scenario == "interrupted download" =>
                        new StreamContent(new InterruptedDownload("partial fixture"u8.ToArray())),
                    var value when value == assetUrl && scenario == "modified archive" =>
                        new ByteArrayContent("modified fixture bytes"u8.ToArray()),
                    var value when value == assetUrl => new ByteArrayContent(original),
                    var value when value == assetUrl + ".sig" => new ByteArrayContent(signature),
                    _ => new StringContent(release, Encoding.UTF8, "application/json"),
                };
                if (url == assetUrl && scenario == "truncated response") content.Headers.ContentLength = original.Length + 1;
                return new HttpResponseMessage(HttpStatusCode.OK) { Content = content };
            });
            using var dbContext = new AppDbContext($"Data Source={paths.DatabaseFilePath};Pooling=False");
            var service = new UpdateService(new StubHttpClientFactory(handler), paths, dbContext,
                new StubHostLifetime(), NullLogger<UpdateService>.Instance);

            if (scenario is "interrupted download" or "truncated response")
            {
                var failure = await Record.ExceptionAsync(() => service.ApplyUpdateAsync(CancellationToken.None));
                if (scenario == "interrupted download")
                    Assert.Equal("Fixture connection interrupted.", Assert.IsType<IOException>(failure).Message);
                else
                    Assert.Equal("The update download does not match the announced length.",
                        Assert.IsType<InvalidDataException>(failure).Message);
                Assert.Equal(assetUrl, requestedUrls[^1]);
                Assert.DoesNotContain(assetUrl + ".sig", requestedUrls);
            }
            else if (scenario == "signed nonarchive")
            {
                await Assert.ThrowsAsync<InvalidDataException>(() => service.ApplyUpdateAsync(CancellationToken.None));
                Assert.Single(Directory.EnumerateFiles(Path.Combine(paths.DataDirectory, "backups"), "*.db"));
                Assert.Equal(new[] { assetUrl, assetUrl + ".sig" }, requestedUrls.TakeLast(2));
            }
            else
            {
                var failure = await Assert.ThrowsAsync<InvalidDataException>(() => service.ApplyUpdateAsync(CancellationToken.None));
                Assert.Equal("Release signature verification failed.", failure.Message);
                Assert.Equal(new[] { assetUrl, assetUrl + ".sig" }, requestedUrls.TakeLast(2));
            }
            Assert.Equal($"https://api.github.com/repos/{repository}/releases/latest", requestedUrls[0]);
            Assert.Equal("failed", service.GetInstallProgress().Stage);
            Assert.Equal("{\"fixture\":true}", await File.ReadAllTextAsync(settings));
            Assert.Equal(scenario == "signed nonarchive", File.Exists(paths.DatabaseFilePath));
            Assert.False(Directory.Exists(Path.Combine(paths.DataDirectory, ".tsundoku-update-transfer", "active")));
            Assert.Empty(Directory.EnumerateFileSystemEntries(staging));
        }
        finally
        {
            foreach (var (name, value) in previousVariables) Environment.SetEnvironmentVariable(name, value);
            installed.Delete(recursive: true);
        }
    }

    [Fact]
    public async Task DownloadAssetAsync_StreamsInChunksAndUpdatesProgress()
    {
        var testDataDir = Path.Combine(Path.GetTempPath(), $"update_dl_test_{Guid.NewGuid():N}");
        var destPath = Path.Combine(testDataDir, "payload.zip");
        Directory.CreateDirectory(testDataDir);
        try
        {
            var payload = new byte[200 * 1024]; // Multiple 64 KB chunks
            Random.Shared.NextBytes(payload);

            using var handler = new StubHttpMessageHandler(_ => new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new ByteArrayContent(payload),
            });
            var appPaths = new AppPaths(testDataDir, isDevelopment: true);
            using var dbContext = new AppDbContext($"Data Source={appPaths.DatabaseFilePath}");
            var tracker = new UpdateProgressTracker();
            var service = new UpdateService(
                new StubHttpClientFactory(handler),
                appPaths,
                dbContext,
                new StubHostLifetime(),
                NullLogger<UpdateService>.Instance,
                tracker);

            Assert.True(tracker.TryBegin(payload.Length));
            var (bytesReceived, totalBytes) = await service.DownloadAssetAsync(
                "https://example.com/Tsundoku-Windows-x64.zip",
                destPath,
                payload.Length,
                CancellationToken.None);

            Assert.Equal(payload.Length, bytesReceived);
            Assert.Equal(payload.Length, totalBytes);
            var snapshot = service.GetInstallProgress();
            Assert.Equal("downloading", snapshot.Stage);
            Assert.Equal(payload.Length, snapshot.BytesReceived);
            Assert.Equal(payload.Length, snapshot.TotalBytes);
            Assert.Equal(90, snapshot.Percent);
            Assert.Equal(payload, File.ReadAllBytes(destPath));
        }
        finally
        {
            if (Directory.Exists(testDataDir)) Directory.Delete(testDataDir, recursive: true);
        }
    }

    [Fact]
    public void AppVersion_FormatsWithoutTrailingZeroRevision_AndComparesSemverEqually()
    {
        Assert.Equal("1.0.0", AppVersion.FormatVersion(new Version(1, 0, 0, 0)));
        Assert.Equal("1.2.3", AppVersion.FormatVersion(new Version(1, 2, 3, 0)));
        Assert.Equal("1.2.3.4", AppVersion.FormatVersion(new Version(1, 2, 3, 4)));
        Assert.Equal("1.2.3", AppVersion.FormatString("1.2.3.0"));
        Assert.Equal("1.2.3-rc.1", AppVersion.FormatString("v1.2.3-rc.1"));
        Assert.Equal(AppVersion.ParseComparable("v1.0.0"), AppVersion.ParseComparable("1.0.0.0"));
        Assert.False(AppVersion.Current.EndsWith(".0.0", StringComparison.Ordinal) && AppVersion.Current.Split('.').Length == 4);
    }

    [Fact]
    public async Task CheckForUpdatesAsync_FallsBackToReleasesListOn404_AndReturnsNoUpdateWhenEmpty()
    {
        var testDataDir = Path.Combine(Path.GetTempPath(), $"update_404_test_{Guid.NewGuid():N}");
        Directory.CreateDirectory(testDataDir);
        var prevContainer = Environment.GetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER");
        var prevAppImage = Environment.GetEnvironmentVariable("APPIMAGE");
        Environment.SetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER", null);
        Environment.SetEnvironmentVariable("APPIMAGE", null);
        try
        {
            var appPaths = new AppPaths(testDataDir, isDevelopment: true);
            using var dbContext = new AppDbContext($"Data Source={appPaths.DatabaseFilePath}");

            // Case 1: /releases/latest -> 404, /releases?per_page=5 -> non-draft release
            var requestedUrls = new List<string>();
            using var fallbackHandler = new StubHttpMessageHandler(req =>
            {
                var url = req.RequestUri!.ToString();
                requestedUrls.Add(url);
                if (url.EndsWith("/releases/latest", StringComparison.Ordinal))
                {
                    return new HttpResponseMessage(HttpStatusCode.NotFound);
                }

                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""
                    [
                      {
                        "tag_name": "v99.3.0-rc.1",
                        "name": "Pre-release",
                        "body": "RC",
                        "published_at": "2026-12-02T00:00:00Z",
                        "html_url": "https://github.com/Mai-kun/Tsundoku/releases/tag/v99.3.0-rc.1",
                        "draft": false,
                        "prerelease": true,
                        "assets": [
                          { "name": "Tsundoku-Windows-x64.zip", "browser_download_url": "https://example.com/win.zip", "size": 1234 },
                          { "name": "Tsundoku-Linux-x64.zip", "browser_download_url": "https://example.com/lin.zip", "size": 1234 }
                        ]
                      }
                    ]
                    """, Encoding.UTF8, "application/json"),
                };
            });

            var svc1 = new UpdateService(
                new StubHttpClientFactory(fallbackHandler),
                appPaths,
                dbContext,
                new StubHostLifetime(),
                NullLogger<UpdateService>.Instance);

            var res1 = await svc1.CheckForUpdatesAsync(CancellationToken.None);
            Assert.Contains(requestedUrls, u => u.EndsWith("/releases/latest", StringComparison.Ordinal));
            Assert.Contains(requestedUrls, u => u.EndsWith("/releases?per_page=5", StringComparison.Ordinal));
            Assert.True(res1.IsUpdateAvailable);
            Assert.Equal("v99.3.0-rc.1", res1.LatestVersion);

            // Case 2: /releases/latest -> 404, /releases?per_page=5 -> empty array -> UpdateAvailable = false
            using var emptyHandler = new StubHttpMessageHandler(req =>
                req.RequestUri!.ToString().EndsWith("/releases/latest", StringComparison.Ordinal)
                    ? new HttpResponseMessage(HttpStatusCode.NotFound)
                    : new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("[]", Encoding.UTF8, "application/json") });

            var svc2 = new UpdateService(
                new StubHttpClientFactory(emptyHandler),
                appPaths,
                dbContext,
                new StubHostLifetime(),
                NullLogger<UpdateService>.Instance);

            var res2 = await svc2.CheckForUpdatesAsync(CancellationToken.None);
            Assert.False(res2.IsUpdateAvailable);
            Assert.Null(res2.LatestVersion);
        }
        finally
        {
            Environment.SetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER", prevContainer);
            Environment.SetEnvironmentVariable("APPIMAGE", prevAppImage);
            if (Directory.Exists(testDataDir)) Directory.Delete(testDataDir, recursive: true);
        }
    }

    [Fact]
    public async Task CheckForUpdatesAsync_ExtractsChangelogTitleAndPublishedAt_WhenUpToDate()
    {
        var testDataDir = Path.Combine(Path.GetTempPath(), $"update_changelog_test_{Guid.NewGuid():N}");
        Directory.CreateDirectory(testDataDir);
        var prevContainer = Environment.GetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER");
        var prevAppImage = Environment.GetEnvironmentVariable("APPIMAGE");
        Environment.SetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER", null);
        Environment.SetEnvironmentVariable("APPIMAGE", null);
        try
        {
            var currentTag = $"v{AppVersion.Current}";
            var json = $$"""
                {
                  "tag_name": "{{currentTag}}",
                  "name": "Tsundoku {{currentTag}}",
                  "body": "### Highlights\n- **Fast** streaming updates",
                  "published_at": "2026-12-02T15:30:00Z",
                  "html_url": "https://github.com/Mai-kun/Tsundoku/releases/tag/{{currentTag}}",
                  "assets": []
                }
                """;
            using var handler = new StubHttpMessageHandler(_ => new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(json, Encoding.UTF8, "application/json"),
            });
            var appPaths = new AppPaths(testDataDir, isDevelopment: true);
            using var dbContext = new AppDbContext($"Data Source={appPaths.DatabaseFilePath}");
            var service = new UpdateService(
                new StubHttpClientFactory(handler),
                appPaths,
                dbContext,
                new StubHostLifetime(),
                NullLogger<UpdateService>.Instance);

            var result = await service.CheckForUpdatesAsync(CancellationToken.None);

            Assert.False(result.IsUpdateAvailable);
            Assert.Equal(currentTag, result.LatestVersion);
            Assert.Equal($"Tsundoku {currentTag}", result.ReleaseTitle);
            Assert.Equal("### Highlights\n- **Fast** streaming updates", result.ReleaseNotes);
            Assert.Equal("2026-12-02T15:30:00Z", result.PublishedAt);
        }
        finally
        {
            Environment.SetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER", prevContainer);
            Environment.SetEnvironmentVariable("APPIMAGE", prevAppImage);
            if (Directory.Exists(testDataDir)) Directory.Delete(testDataDir, recursive: true);
        }
    }

    [Fact]
    public async Task CheckForUpdatesAsync_HistoryContainsPublishedStableReleasesEvenWithoutNotes()
    {
        var result = await CheckReleaseHistoryAsync(request =>
        {
            var json = request.RequestUri!.AbsolutePath.EndsWith("/latest", StringComparison.Ordinal)
                ? """{"tag_name":"v99.1.0","body":"Next release"}"""
                : """
                    [
                      {"tag_name":"v99.2.0-rc.1","prerelease":true},
                      {"tag_name":"v99.2.0","draft":true},
                      {"tag_name":"v99.1.0","body":"Next release"},
                      {"tag_name":"v1.5.0","body":"Older release"},
                      {"tag_name":"v1.4.0"},
                      {"tag_name":"v1.3.0"},
                      {"tag_name":"v1.2.0"},
                      {"tag_name":"v1.1.0"}
                    ]
                    """;
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(json, Encoding.UTF8, "application/json"),
            };
        });
        Assert.True(result.IsUpdateAvailable);
        Assert.Equal("Next release", result.ReleaseNotes);
        Assert.NotNull(result.Releases);
        Assert.Equal(["v99.1.0", "v1.5.0", "v1.4.0", "v1.3.0", "v1.2.0", "v1.1.0"],
            result.Releases.Select(r => r.TagName));
        Assert.Null(result.Releases.Single(r => r.TagName == "v1.4.0").Notes);
    }

    [Fact]
    public async Task CheckForUpdatesAsync_DoesNotAttributeOlderReleaseNotesToUnpublishedBuild()
    {
        var result = await CheckReleaseHistoryAsync(request =>
        {
            var path = request.RequestUri!.AbsolutePath;
            if (path.Contains("/releases/tags/", StringComparison.Ordinal))
                return new HttpResponseMessage(HttpStatusCode.NotFound);

            var json = path.EndsWith("/latest", StringComparison.Ordinal)
                ? """{"tag_name":"v0.0.0","name":"Earlier version","body":"Earlier changes"}"""
                : """[{"tag_name":"v0.0.0","body":"Earlier changes"}]""";
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(json, Encoding.UTF8, "application/json"),
            };
        });
        Assert.False(result.IsUpdateAvailable);
        Assert.Null(result.ReleaseTitle);
        Assert.Null(result.ReleaseNotes);
        Assert.Equal("Earlier changes", Assert.Single(result.Releases!).Notes);
    }

    private static async Task<UpdateCheckResultDto> CheckReleaseHistoryAsync(
        Func<HttpRequestMessage, HttpResponseMessage> respond)
    {
        var testDirectory = Directory.CreateTempSubdirectory("tsundoku_update_history_");
        try
        {
            var appPaths = new AppPaths(testDirectory.FullName, isDevelopment: true, isDevSandbox: false);
            using var dbContext = new AppDbContext("Data Source=:memory:");
            using var handler = new StubHttpMessageHandler(respond);
            var service = new UpdateService(
                new StubHttpClientFactory(handler), appPaths, dbContext,
                new StubHostLifetime(), NullLogger<UpdateService>.Instance);

            return await service.CheckForUpdatesAsync(CancellationToken.None);
        }
        finally
        {
            testDirectory.Delete(recursive: true);
        }
    }
}
