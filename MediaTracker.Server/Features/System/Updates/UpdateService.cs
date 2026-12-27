using System.Diagnostics;
using System.Buffers;
using System.Formats.Tar;
using System.Globalization;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using MediaTracker.Server.Common.Cli;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Common.Utilities;
using MediaTracker.Server.Infrastructure.Desktop;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Logging;

namespace MediaTracker.Server.Features.System.Updates;

public interface IUpdateService
{
    Task<UpdateCheckResultDto> CheckForUpdatesAsync(CancellationToken ct);
    Task ApplyUpdateAsync(CancellationToken ct);
    Task StartUpdateAsync(CancellationToken ct);
    UpdateInstallProgressDto GetInstallProgress();
}

public sealed class UpdateProgressTracker
{
    private readonly Lock _lock = new();
    private UpdateInstallProgressDto _state = Idle;

    public static readonly UpdateInstallProgressDto Idle = new("idle", 0, null, 0, null);

    public UpdateInstallProgressDto GetSnapshot()
    {
        lock (_lock)
        {
            return _state;
        }
    }

    internal Task BackgroundTask { get; private set; } = Task.CompletedTask;

    public bool TryBegin(long? totalBytes) => TryBegin(totalBytes, null);

    internal bool TryBegin(long? totalBytes, Func<Task>? start)
    {
        lock (_lock)
        {
            if (_state.Stage is "downloading" or "extracting" or "restarting")
            {
                return false;
            }

            _state = new UpdateInstallProgressDto("downloading", 0, totalBytes, 0, null);
            // Publish the task with its reservation, even when activation fails immediately.
            if (start is not null) BackgroundTask = start();
            return true;
        }
    }

    public void ReportDownloading(long bytesReceived, long? totalBytes)
    {
        lock (_lock)
        {
            var effectiveTotal = totalBytes ?? _state.TotalBytes;
            var percent = ComputeDownloadPercent(bytesReceived, effectiveTotal);
            _state = new UpdateInstallProgressDto("downloading", bytesReceived, effectiveTotal, percent, null);
        }
    }

    public void SetExtracting(long bytesReceived, long? totalBytes)
    {
        lock (_lock)
        {
            var effectiveTotal = totalBytes ?? _state.TotalBytes;
            _state = new UpdateInstallProgressDto("extracting", bytesReceived, effectiveTotal, 95, null);
        }
    }

    public void SetRestarting(long bytesReceived, long? totalBytes)
    {
        lock (_lock)
        {
            var effectiveTotal = totalBytes ?? _state.TotalBytes;
            _state = new UpdateInstallProgressDto("restarting", bytesReceived, effectiveTotal, 100, null);
        }
    }

    public void SetFailed(string errorMessage)
    {
        lock (_lock)
        {
            _state = new UpdateInstallProgressDto(
                "failed",
                _state.BytesReceived,
                _state.TotalBytes,
                _state.Percent,
                errorMessage);
        }
    }

    public void Reset()
    {
        lock (_lock)
        {
            _state = Idle;
        }
    }

    /// <summary>
    /// Maps download byte progress linearly into 0..90% so extraction (95%) and restart (100%)
    /// remain distinct visible milestones.
    /// </summary>
    internal static int ComputeDownloadPercent(long bytesReceived, long? totalBytes)
    {
        if (bytesReceived <= 0 || totalBytes is not > 0)
        {
            return 0;
        }

        var pct = (int)(bytesReceived * 90L / totalBytes.Value);
        return Math.Clamp(pct, 0, 90);
    }
}

public sealed class UpdateService(
    IHttpClientFactory httpClientFactory,
    AppPaths appPaths,
    AppDbContext dbContext,
    IHostApplicationLifetime hostLifetime,
    ILogger<UpdateService> logger,
    UpdateProgressTracker? progressTracker = null,
    IServiceScopeFactory? scopeFactory = null) : IUpdateService
{
    private const int DownloadBufferSize = 128 * 1024;
    private const long MaxUpdateBytes = 2L * 1024 * 1024 * 1024;
    private readonly UpdateProgressTracker _progress = progressTracker ?? new UpdateProgressTracker();

    public UpdateInstallProgressDto GetInstallProgress() => _progress.GetSnapshot();

    private static readonly TimeSpan UpdateCheckTimeout = TimeSpan.FromSeconds(6);

    public async Task<UpdateCheckResultDto> CheckForUpdatesAsync(CancellationToken ct)
    {
        var repo = Environment.GetEnvironmentVariable("TSUNDOKU_GITHUB_REPO") ?? ReleaseSignature.OfficialRepository;
        var apiBase = (Environment.GetEnvironmentVariable("TSUNDOKU_GITHUB_API_BASE") ?? ReleaseSignature.OfficialApi)
            .TrimEnd('/');
        var client = httpClientFactory.CreateClient("GitHubUpdater");
        if (client.DefaultRequestHeaders.UserAgent.Count == 0)
        {
            client.DefaultRequestHeaders.UserAgent.ParseAdd("Tsundoku-Updater");
        }

        using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeoutCts.CancelAfter(UpdateCheckTimeout);
        var checkCt = timeoutCts.Token;

        var currentVersionStr = AppVersion.Current;
        var currentVersion = AppVersion.CurrentComparable;
        var release = await FetchReleaseAsync(client, apiBase, repo, checkCt);
        if (release is null)
        {
            return new UpdateCheckResultDto(currentVersionStr, null, false, false, null, null, null, null, null, null);
        }

        var latestVersion = AppVersion.ParseComparable(release.tag_name);
        var isUpdateAvailable = latestVersion > currentVersion;

        // A local build may be ahead of the published release. Show its own
        // notes if published and leave earlier versions in the history.
        GitHubReleaseDto? changelogRelease = release;
        if (!isUpdateAvailable && latestVersion < currentVersion)
        {
            changelogRelease = await FetchReleaseByVersionAsync(client, apiBase, repo, currentVersionStr, checkCt);
        }

        var isWindows = OperatingSystem.IsWindows();
        var isLinux = OperatingSystem.IsLinux();
        var isAppImage = isLinux && !string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("APPIMAGE"));

        var asset = SelectAsset(release.assets ?? [], isWindows, isLinux, isAppImage);
        var targetDir = AppPaths.GetAppDirectory();
        var unavailableReason = ResolveUnavailableReason(
            isRunningInContainer: CommandLineOptions.IsRunningInContainer,
            isWindows: isWindows,
            isLinux: isLinux,
            isAppImage: isAppImage,
            hasMatchingAsset: asset is not null,
            isTargetWritable: !CommandLineOptions.IsRunningInContainer && IsDirectoryWritable(targetDir));
        var signature = asset is null || release.draft || release.prerelease
            ? null
            : ReleaseSignature.Create(repo, release.tag_name, asset, release.assets ?? [],
                ReleaseSignature.ResolveTrustedKey(repo, apiBase,
                    Environment.GetEnvironmentVariable("TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE"),
                    Environment.GetEnvironmentVariable("TSUNDOKU_UPDATE_PUBLIC_KEY"),
                    Environment.GetEnvironmentVariable("TSUNDOKU_UPDATE_PUBLIC_KEY_FILE")));
        if (unavailableReason is null && signature is null)
        {
            unavailableReason = "signature_unavailable";
        }

        var canSelfUpdate = isUpdateAvailable && unavailableReason is null;
        var recentReleases = await FetchRecentReleasesAsync(client, apiBase, repo, checkCt);

        return new UpdateCheckResultDto(
            currentVersionStr,
            release.tag_name,
            isUpdateAvailable,
            canSelfUpdate,
            changelogRelease?.name,
            changelogRelease?.body,
            changelogRelease?.published_at,
            changelogRelease?.html_url,
            asset?.browser_download_url,
            asset?.size,
            unavailableReason,
            recentReleases)
        { Signature = signature };
    }

    private static async Task<IReadOnlyList<ReleaseEntryDto>?> FetchRecentReleasesAsync(
        HttpClient client,
        string apiBase,
        string repo,
        CancellationToken ct)
    {
        try
        {
            using var response = await client.GetAsync($"{apiBase}/repos/{repo}/releases?per_page=20", ct);
            if (!response.IsSuccessStatusCode) return null;

            var list = await response.Content.ReadFromJsonAsync(
                AppJsonSerializerContext.Default.ListGitHubReleaseDto,
                cancellationToken: ct);
            if (list is null or { Count: 0 }) return null;

            return list
                .Where(r => !r.draft && !r.prerelease && !string.IsNullOrWhiteSpace(r.tag_name))
                .Select(r => new ReleaseEntryDto(
                    r.tag_name,
                    r.name,
                    r.body,
                    r.published_at,
                    r.html_url))
                .ToArray();
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch
        {
            // Best-effort: stubbed test handlers or network hiccups may only answer /releases/latest.
            return null;
        }
    }

    private static async Task<GitHubReleaseDto?> FetchReleaseAsync(
        HttpClient client,
        string apiBase,
        string repo,
        CancellationToken ct)
    {
        using var response = await client.GetAsync($"{apiBase}/repos/{repo}/releases/latest", ct);
        if (response.StatusCode == HttpStatusCode.NotFound)
        {
            using var listResponse = await client.GetAsync($"{apiBase}/repos/{repo}/releases?per_page=5", ct);
            if (!listResponse.IsSuccessStatusCode)
            {
                return null;
            }

            var releases = await listResponse.Content.ReadFromJsonAsync(
                AppJsonSerializerContext.Default.ListGitHubReleaseDto,
                cancellationToken: ct);
            if (releases is null or { Count: 0 })
            {
                return null;
            }

            return releases.FirstOrDefault(r => !r.draft && !r.prerelease)
                ?? releases.FirstOrDefault(r => !r.draft);
        }

        if (!response.IsSuccessStatusCode)
        {
            return null;
        }

        return await response.Content.ReadFromJsonAsync(
            AppJsonSerializerContext.Default.GitHubReleaseDto,
            cancellationToken: ct);
    }

    private static async Task<GitHubReleaseDto?> FetchReleaseByVersionAsync(
        HttpClient client,
        string apiBase,
        string repo,
        string version,
        CancellationToken ct)
    {
        var normalized = version.Trim().TrimStart('v', 'V');
        foreach (var tag in new[] { $"v{normalized}", normalized })
        {
            try
            {
                using var response = await client.GetAsync($"{apiBase}/repos/{repo}/releases/tags/{tag}", ct);
                if (response.IsSuccessStatusCode)
                {
                    var tagged = await response.Content.ReadFromJsonAsync(
                        AppJsonSerializerContext.Default.GitHubReleaseDto,
                        cancellationToken: ct);
                    if (tagged is { draft: false, prerelease: false })
                    {
                        return tagged;
                    }
                }
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch
            {
                // Best-effort lookup for current version's release notes.
            }
        }

        return null;
    }

    private async Task<UpdateCheckResultDto> RequireUpdateAsync(CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        var check = await CheckForUpdatesAsync(ct);
        if (!check.IsUpdateAvailable || !check.CanSelfUpdate || check.Signature is null || string.IsNullOrWhiteSpace(check.DownloadUrl))
        {
            throw new InvalidOperationException(
                check.SelfUpdateUnavailableReason ?? "No compatible update asset found for the current OS.");
        }

        ct.ThrowIfCancellationRequested();
        return check;
    }

    public async Task StartUpdateAsync(CancellationToken ct)
    {
        var check = await RequireUpdateAsync(ct);
        // Duplicates keep returning 202. An accepted operation outlives the HTTP request.
        _progress.TryBegin(check.AssetSizeBytes, () => RunBackgroundAsync(check));
    }

    internal Func<Func<Task>, Task> Schedule { get; init; } = Task.Run;

    private async Task RunBackgroundAsync(UpdateCheckResultDto check)
    {
        var activated = false;
        var handedOff = false;
        try
        {
            await Schedule(async () =>
            {
                if (scopeFactory is null)
                {
                    activated = true;
                    await ExecuteValidatedUpdateAsync(check, CancellationToken.None);
                    return;
                }

                await using var scope = scopeFactory.CreateAsyncScope();
                var worker = scope.ServiceProvider.GetRequiredService<UpdateService>();
                if (!ReferenceEquals(worker._progress, _progress))
                    throw new InvalidOperationException("The update worker must share the reserved progress tracker.");

                activated = true;
                await worker.ExecuteValidatedUpdateAsync(check, CancellationToken.None);
                handedOff = true;
            });
        }
        catch (Exception ex)
        {
            // Release only after the scope unwinds. Disposal after a successful handoff
            // must never reopen admission while the package worker owns the restart.
            if (!handedOff) _progress.SetFailed(activated ? ex.Message : "Could not start the update installation.");
            logger.LogError(ex, "[Update] Background update installation or cleanup failed");
        }
    }

    public async Task ApplyUpdateAsync(CancellationToken ct)
    {
        var check = await RequireUpdateAsync(ct);
        if (!_progress.TryBegin(check.AssetSizeBytes)) return;
        try
        {
            await ExecuteValidatedUpdateAsync(check, ct);
        }
        catch (Exception ex)
        {
            _progress.SetFailed(ex.Message);
            throw;
        }
    }

    private async Task ExecuteValidatedUpdateAsync(UpdateCheckResultDto check, CancellationToken ct)
    {
        var signature = check.Signature ?? throw new InvalidOperationException("No trusted release signature is configured.");

        var downloadUri = new Uri(check.DownloadUrl!, UriKind.Absolute);
        var remoteName = Path.GetFileName(downloadUri.LocalPath);
        var isAppImageUpdate = OperatingSystem.IsLinux()
            && !string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("APPIMAGE"))
            && remoteName.EndsWith(".AppImage", StringComparison.OrdinalIgnoreCase);

        var archiveName = isAppImageUpdate
            ? "Tsundoku.AppImage.new"
            : remoteName.EndsWith(".tar.gz", StringComparison.OrdinalIgnoreCase) || remoteName.EndsWith(".tgz", StringComparison.OrdinalIgnoreCase)
                ? "update.tar.gz"
                : "update.zip";
        using var transfer = UpdateTransferWorkspace.Open(appPaths.DataDirectory);
        var workDir = transfer.ActivePath;
        var downloadPath = Path.Combine(workDir, archiveName);
        var (bytesReceived, totalBytes) = await DownloadAssetAsync(
            check.DownloadUrl!,
            downloadPath,
            check.AssetSizeBytes,
            ct);
        var signatureFile = Path.Combine(workDir, "release.sig");
        await DownloadAssetAsync(signature.SignatureUri.AbsoluteUri, signatureFile, null, ct, maxBytes: 4096);
        await using (var verifiedAsset = File.OpenRead(downloadPath))
        {
            var hash = await SHA256.HashDataAsync(verifiedAsset, ct);
            if (!signature.Verify(hash, await File.ReadAllBytesAsync(signatureFile, ct)))
            {
                throw new InvalidDataException("Release signature verification failed.");
            }
        }
        await CreatePreUpdateBackupAsync(ct);

        if (isAppImageUpdate)
        {
            var imageTransaction = PackageUpdateTransaction.ForAppImage(AppPaths.GetExecutablePath());
            var imageRestartArgs = AppRestartService.StripInternalHandoffArgs(Environment.GetCommandLineArgs().Skip(1));
            var imagePlan = imageTransaction.PrepareAppImage(downloadPath, appPaths.DataDirectory, imageRestartArgs.ToArray(), ct, signature.Tag);
            transfer.Dispose();
            imageTransaction.StartWorker(imagePlan.Id);
            _progress.SetRestarting(bytesReceived, totalBytes);
            SchedulePackageShutdown();
            return;
        }

        _progress.SetExtracting(bytesReceived, totalBytes);
        var stagingDir = Path.Combine(workDir, "staging");
        var payloadRoot = UpdatePayloadApplier.ExtractAndSanitizeArchive(
            downloadPath,
            stagingDir,
            isWindows: OperatingSystem.IsWindows());

        var appDir = AppPaths.GetAppDirectory();
        if (OperatingSystem.IsWindows())
        {
            var uiPid = BrowserLauncher.GetWindowPidForHandoff();
            EnsureNoOtherUiIsUsingBundle(appDir, uiPid);
        }
        var transaction = new PackageUpdateTransaction(appDir);
        var restartArgs = AppRestartService.StripInternalHandoffArgs(Environment.GetCommandLineArgs().Skip(1));
        var plan = transaction.Prepare(payloadRoot, appPaths.DataDirectory, restartArgs.ToArray(), ct, signature.Tag);
        transfer.Dispose();
        _progress.SetRestarting(bytesReceived, totalBytes);
        if (OperatingSystem.IsWindows())
        {
            try
            {
                await BrowserLauncher.CloseWindowsClientForUpdateAsync(ct);
            }
            catch (Exception error)
            {
                transaction.CancelUnstarted(plan.Id, error.Message);
                throw;
            }
        }
        transaction.StartWorker(plan.Id);
        logger.LogInformation("[Update] Staged release {Version} for verified package handoff", check.LatestVersion);

        SchedulePackageShutdown();
    }

    private void SchedulePackageShutdown() => _ = Task.Run(async () =>
    {
        await Task.Delay(300);
        BrowserLauncher.CloseBrowser();
        hostLifetime.StopApplication();
    }, CancellationToken.None);

    internal static GitHubAssetDto? SelectAsset(
        IReadOnlyList<GitHubAssetDto> assets,
        bool isWindows,
        bool isLinux,
        bool isAppImage)
    {
        if (assets.Count == 0)
        {
            return null;
        }

        if (isWindows)
        {
            return assets.FirstOrDefault(a =>
                       string.Equals(a.name, "Tsundoku-Windows-x64.zip", StringComparison.OrdinalIgnoreCase)
                       || string.Equals(a.name, "tsundoku-win-x64.zip", StringComparison.OrdinalIgnoreCase))
                   ?? assets.FirstOrDefault(a =>
                       a.name.EndsWith(".zip", StringComparison.OrdinalIgnoreCase)
                       && !a.name.Contains("darwin", StringComparison.OrdinalIgnoreCase)
                       && (a.name.Contains("windows", StringComparison.OrdinalIgnoreCase)
                           || a.name.Contains("win", StringComparison.OrdinalIgnoreCase)));
        }

        if (isLinux)
        {
            if (isAppImage)
            {
                return assets.FirstOrDefault(a =>
                    a.name.EndsWith(".AppImage", StringComparison.OrdinalIgnoreCase));
            }

            static bool IsLinuxArchive(GitHubAssetDto a) =>
                a.name.EndsWith(".tar.gz", StringComparison.OrdinalIgnoreCase)
                || a.name.EndsWith(".tgz", StringComparison.OrdinalIgnoreCase)
                || a.name.EndsWith(".zip", StringComparison.OrdinalIgnoreCase);

            return assets.FirstOrDefault(a =>
                       string.Equals(a.name, "Tsundoku-Linux-x64.zip", StringComparison.OrdinalIgnoreCase))
                   ?? assets.FirstOrDefault(a =>
                       IsLinuxArchive(a)
                       && a.name.Contains("linux", StringComparison.OrdinalIgnoreCase))
                   ?? assets.FirstOrDefault(a =>
                       IsLinuxArchive(a)
                       && a.name.Contains("portable", StringComparison.OrdinalIgnoreCase)
                       && !a.name.Contains("win", StringComparison.OrdinalIgnoreCase)
                       && !a.name.Contains("mac", StringComparison.OrdinalIgnoreCase)
                       && !a.name.Contains("osx", StringComparison.OrdinalIgnoreCase));
        }

        return null;
    }

    internal static string? ResolveUnavailableReason(
        bool isRunningInContainer,
        bool isWindows,
        bool isLinux,
        bool isAppImage,
        bool hasMatchingAsset,
        bool isTargetWritable)
    {
        if (isRunningInContainer)
        {
            return "container";
        }

        if (!isWindows && !isLinux)
        {
            return "unsupported_os";
        }

        if (!hasMatchingAsset)
        {
            if (isWindows)
            {
                return "no_asset_windows";
            }

            return isAppImage ? "no_asset_linux_appimage" : "no_asset_linux";
        }

        if (!isTargetWritable)
        {
            return "read_only";
        }

        return null;
    }

    private static void EnsureNoOtherUiIsUsingBundle(string appDir, int ownedUiPid)
    {
        var executable = Path.GetFullPath(Path.Combine(appDir, "ui", "tsundoku_flutter.exe"));
        foreach (var process in Process.GetProcessesByName("tsundoku_flutter"))
        {
            using (process)
            {
                if (process.Id == ownedUiPid) continue;

                string? runningExecutable;
                try
                {
                    runningExecutable = process.MainModule?.FileName;
                }
                catch (Exception error) when (error is InvalidOperationException or global::System.ComponentModel.Win32Exception)
                {
                    continue;
                }
                if (string.Equals(executable, runningExecutable, StringComparison.OrdinalIgnoreCase))
                {
                    throw new IOException("Закройте другие окна Tsundoku, запущенные из этой папки, и повторите обновление.");
                }
            }
        }
    }

    internal static string BuildWindowsUpdateScript(
        int serverPid,
        string appDir,
        string stagingDir,
        string workDir,
        IReadOnlyList<string> restartArgs,
        int uiPid = 0)
    {
        var cleanAppDir = Path.GetFullPath(appDir).TrimEnd('\\', '/');
        var cleanStagingDir = Path.GetFullPath(stagingDir).TrimEnd('\\', '/');
        var cleanWorkDir = Path.GetFullPath(workDir).TrimEnd('\\', '/');
        var pidText = serverPid.ToString(CultureInfo.InvariantCulture);

        var formattedArgs = restartArgs.Count == 0
            ? string.Empty
            : " " + string.Join(' ', restartArgs.Select(a =>
                $"\"{a.Replace("\"", "\\\"", StringComparison.Ordinal).Replace("%", "%%", StringComparison.Ordinal)}\""));

        return string.Join(
            "\r\n",
            "@echo off",
            "chcp 65001 >nul",
            "setlocal EnableExtensions",
            $"set \"SERVER_PID={pidText}\"",
            $"set \"UI_PID={uiPid.ToString(CultureInfo.InvariantCulture)}\"",
            $"set \"APP_DIR={cleanAppDir}\"",
            $"set \"STAGING_DIR={cleanStagingDir}\"",
            $"set \"WORK_DIR={cleanWorkDir}\"",
            string.Empty,
            "set /a ATTEMPTS=0",
            ":wait_server",
            "tasklist /FI \"PID eq %SERVER_PID%\" /FO CSV /NH 2>nul | findstr /C:\",\\\"%SERVER_PID%\\\",\" >nul",
            "if not errorlevel 1 (",
            "    set /a ATTEMPTS+=1",
            "    if %ATTEMPTS% GEQ 15 (",
            "        taskkill /F /PID %SERVER_PID% >nul 2>&1",
            "        goto wait_ui",
            "    )",
            "    ping -n 2 127.0.0.1 >nul",
            "    goto wait_server",
            ")",
            string.Empty,
            ":wait_ui",
            "if %UI_PID% LEQ 0 goto copy_files",
            "set /a UI_ATTEMPTS=0",
            ":wait_ui_loop",
            "tasklist /FI \"PID eq %UI_PID%\" /FI \"IMAGENAME eq tsundoku_flutter.exe\" /FO CSV /NH 2>nul | findstr /I /C:\"\\\"tsundoku_flutter.exe\\\"\" >nul",
            "if not errorlevel 1 (",
            "    set /a UI_ATTEMPTS+=1",
            "    if %UI_ATTEMPTS% GEQ 5 (",
            "        taskkill /F /PID %UI_PID% >nul 2>&1",
            "        goto copy_files",
            "    )",
            "    ping -n 2 127.0.0.1 >nul",
            "    goto wait_ui_loop",
            ")",
            string.Empty,
            ":copy_files",
            "set /a COPY_ATTEMPTS=0",
            ":copy_retry",
            "robocopy \"%STAGING_DIR%\" \"%APP_DIR%\" /E /IS /IT /R:5 /W:1 /NFL /NDL /NJH /NJS /NC /NS /NP >nul",
            "if errorlevel 8 (",
            "    set /a COPY_ATTEMPTS+=1",
            "    if %COPY_ATTEMPTS% LSS 5 (",
            "        ping -n 2 127.0.0.1 >nul",
            "        goto copy_retry",
            "    )",
            "    xcopy \"%STAGING_DIR%\\*\" \"%APP_DIR%\\\" /E /Y /I /Q /R >nul 2>&1",
            "    if errorlevel 1 exit /b 1",
            ")",
            string.Empty,
            "rmdir /S /Q \"%STAGING_DIR%\" >nul 2>&1",
            "rmdir /S /Q \"%WORK_DIR%\\staging\" >nul 2>&1",
            "del /F /Q \"%WORK_DIR%\\update.*\" >nul 2>&1",
            string.Empty,
            $"start \"\" /D \"%APP_DIR%\" \"%APP_DIR%\\Tsundoku.exe\"{formattedArgs}",
            string.Empty,
            "cd /d \"%TEMP%\"",
            "(goto) 2>nul & del /F /Q \"%~f0\" >nul 2>&1 & rmdir /Q \"%WORK_DIR%\" >nul 2>&1",
            string.Empty);
    }

    private async Task CreatePreUpdateBackupAsync(CancellationToken ct)
    {
        var backupDir = Path.Combine(appPaths.DataDirectory, "backups");
        Directory.CreateDirectory(backupDir);
        var backupPath = Path.Combine(backupDir, $"tracker_pre_update_{DateTime.UtcNow:yyyyMMdd_HHmmss}.db");
        var conn = await dbContext.OpenConnectionAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = $"VACUUM INTO '{backupPath.Replace("'", "''", StringComparison.Ordinal)}';";
        await cmd.ExecuteNonQueryAsync(ct);
    }

    internal async Task<(long BytesReceived, long? TotalBytes)> DownloadAssetAsync(
        string downloadUrl,
        string destinationPath,
        long? expectedTotalBytes,
        CancellationToken ct, long maxBytes = MaxUpdateBytes)
    {
        var client = httpClientFactory.CreateClient("GitHubDownloader");
        if (client.DefaultRequestHeaders.UserAgent.Count == 0)
        {
            client.DefaultRequestHeaders.UserAgent.ParseAdd("Tsundoku-Updater");
        }
        client.Timeout = TimeSpan.FromMinutes(10);

        using var request = new HttpRequestMessage(HttpMethod.Get, downloadUrl);
        using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, ct);
        response.EnsureSuccessStatusCode();

        var totalBytes = response.Content.Headers.ContentLength ??
            (expectedTotalBytes is > 0 ? expectedTotalBytes : null);
        if (totalBytes > maxBytes) throw new InvalidDataException("Update download exceeds the size limit.");
        long bytesReceived = 0;
        _progress.ReportDownloading(0, totalBytes);

        await using (var networkStream = await response.Content.ReadAsStreamAsync(ct))
        await using (var fs = new FileStream(destinationPath, FileMode.CreateNew, FileAccess.Write, FileShare.None, DownloadBufferSize, useAsync: true))
        {
            var buffer = new byte[DownloadBufferSize];
            int read;
            while ((read = await networkStream.ReadAsync(buffer, ct)) > 0)
            {
                bytesReceived += read;
                if (bytesReceived > maxBytes) throw new InvalidDataException("Update download exceeds the size limit.");
                await fs.WriteAsync(buffer.AsMemory(0, read), ct);
                _progress.ReportDownloading(bytesReceived, totalBytes);
            }
        }

        var info = new FileInfo(destinationPath);
        if (!info.Exists || info.Length == 0)
        {
            throw new InvalidDataException("Downloaded update archive is empty.");
        }
        if (totalBytes is > 0 && bytesReceived != totalBytes)
        {
            throw new InvalidDataException("The update download does not match the announced length.");
        }

        return (bytesReceived, totalBytes ?? info.Length);
    }

    private static bool IsDirectoryWritable(string directory)
    {
        try
        {
            if (!Directory.Exists(directory))
            {
                return false;
            }

            var probePath = Path.Combine(directory, $".tsundoku-write-probe-{Guid.NewGuid():N}");
            File.WriteAllText(probePath, string.Empty);
            File.Delete(probePath);
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return false;
        }
    }
}

/// <summary>
/// Installs an extracted release payload into the app directory. The rules are strict on purpose:
/// <list type="bullet">
/// <item>the executable, native libraries, <c>ui/</c> and legacy <c>wwwroot/</c> are updated;</item>
/// <item>anything user-owned (<c>data/</c>, <c>data-dev/</c>, <c>Databases/</c>, <c>settings.jsonc</c>,
/// <c>ui/connections.json</c>, <c>storage.json</c>, <c>.portable</c>, <c>.secret.key</c>, databases)
/// is never copied over and never deleted, even if the payload carried it.</item>
/// </list>
/// </summary>
internal static class UpdatePayloadApplier
{
    private static readonly string[] ProtectedTopLevelDirectories =
    [
        "data",
        "data-dev",
        "databases",
        PackageUpdateTransaction.JournalName,
    ];

    private static readonly string[] ProtectedFileNames =
    [
        "storage.json",
        ".portable",
        ".secret.key",
        "settings.jsonc",
        "settings.schema.json",
        "connections.json",
    ];

    private static readonly string[] ProtectedFileExtensions =
    [
        ".db",
        ".db-wal",
        ".db-shm",
    ];

    public static string ExtractAndSanitizeArchive(string archivePath, string stagingDir, bool isWindows)
    {
        var fileInfo = new FileInfo(archivePath);
        if (!fileInfo.Exists || fileInfo.Length == 0)
        {
            throw new InvalidDataException("Update archive file is missing or empty.");
        }

        Directory.CreateDirectory(stagingDir);

        if (archivePath.EndsWith(".tar.gz", StringComparison.OrdinalIgnoreCase)
            || archivePath.EndsWith(".tgz", StringComparison.OrdinalIgnoreCase))
        {
            using var fs = File.OpenRead(archivePath);
            using var gz = new GZipStream(fs, CompressionMode.Decompress);
            ExtractTar(gz, stagingDir);
        }
        else
        {
            ExtractZip(archivePath, stagingDir);
        }

        var payloadRoot = ResolvePayloadRoot(stagingDir, isWindows);
        var expectedExe = isWindows ? "Tsundoku.exe" : "Tsundoku";
        if (!File.Exists(Path.Combine(payloadRoot, expectedExe)))
        {
            throw new InvalidDataException($"Update archive does not contain expected binary '{expectedExe}'.");
        }

        SanitizeStagingDirectory(payloadRoot);
        return payloadRoot;
    }

    private static void ExtractZip(string archivePath, string destination)
    {
        using var source = File.OpenRead(archivePath);
        ZipDirectoryBudget.Validate(source, 20_000);
        using var archive = new ZipArchive(source);
        if (archive.Entries.Count is 0 or > 20_000)
        {
            throw new InvalidDataException("Invalid update entry count.");
        }
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        long total = 0;
        foreach (var entry in archive.Entries)
        {
            var directory = entry.FullName.EndsWith('/');
            var unixType = (entry.ExternalAttributes >> 16) & 0xF000;
            if ((entry.ExternalAttributes & (int)FileAttributes.ReparsePoint) != 0 ||
                (unixType != 0 && unixType != (directory ? 0x4000 : 0x8000)))
            {
                throw new InvalidDataException("Update archive contains an unsupported file type.");
            }
            using var input = entry.Open();
            ExtractEntry(destination, entry.FullName, directory, entry.Length, input, seen, ref total);
        }
    }

    private static void ExtractTar(Stream archive, string destination)
    {
        using var tar = new TarReader(archive, leaveOpen: true);
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        long total = 0;
        for (var entry = tar.GetNextEntry(); entry is not null; entry = tar.GetNextEntry())
        {
            var directory = entry.EntryType == TarEntryType.Directory;
            if (!directory && entry.EntryType is not (TarEntryType.RegularFile or TarEntryType.V7RegularFile))
            {
                throw new InvalidDataException("Update archive contains an unsupported file type.");
            }
            if (directory && entry.Name is "." or "./") continue;
            var name = entry.Name.StartsWith("./", StringComparison.Ordinal) ? entry.Name[2..] : entry.Name;
            ExtractEntry(destination, name, directory, entry.Length, entry.DataStream, seen, ref total);
        }
    }

    private static void ExtractEntry(string destination, string name, bool directory, long length,
        Stream? source, HashSet<string> seen, ref long total)
    {
        const long maxExpanded = 8L * 1024 * 1024 * 1024;
        var relative = BackupArchive.ValidateName(directory ? name.TrimEnd('/') : name);
        if (seen.Count == 20_000 || !seen.Add(relative) || length < 0 ||
            length > maxExpanded - total || (directory && length != 0))
        {
            throw new InvalidDataException("Update archive has duplicate entries or exceeds its extraction limits.");
        }
        var target = Path.Combine(destination, relative);
        if (directory)
        {
            Directory.CreateDirectory(target);
            return;
        }
        Directory.CreateDirectory(Path.GetDirectoryName(target)!);
        using var output = new FileStream(target, FileMode.CreateNew, FileAccess.Write, FileShare.None);
        if (source is null && length != 0) throw new InvalidDataException("Update entry has no payload.");
        if (source is not null)
        {
            var buffer = ArrayPool<byte>.Shared.Rent(65536);
            try
            {
                var copied = 0L;
                int read;
                while ((read = source.Read(buffer)) != 0)
                {
                    copied += read;
                    if (copied > length) throw new InvalidDataException("Update entry length does not match.");
                    output.Write(buffer, 0, read);
                }
                if (copied != length) throw new InvalidDataException("Update entry is truncated.");
            }
            finally
            {
                ArrayPool<byte>.Shared.Return(buffer);
            }
        }
        total += length;
    }

    internal static string ResolvePayloadRoot(string stagingDir, bool isWindows)
    {
        var expectedExe = isWindows ? "Tsundoku.exe" : "Tsundoku";
        if (File.Exists(Path.Combine(stagingDir, expectedExe)))
        {
            return stagingDir;
        }

        var subDirs = Directory.GetDirectories(stagingDir);
        if (subDirs.Length == 1 && File.Exists(Path.Combine(subDirs[0], expectedExe)))
        {
            return subDirs[0];
        }

        return stagingDir;
    }

    internal static void SanitizeStagingDirectory(string payloadRoot)
    {
        foreach (var dirName in ProtectedTopLevelDirectories)
        {
            foreach (var dir in Directory.EnumerateDirectories(payloadRoot, "*", SearchOption.TopDirectoryOnly))
            {
                if (string.Equals(Path.GetFileName(dir), dirName, StringComparison.OrdinalIgnoreCase))
                {
                    Directory.Delete(dir, recursive: true);
                }
            }
        }

        foreach (var file in Directory.EnumerateFiles(payloadRoot, "*", SearchOption.AllDirectories))
        {
            var relative = Path.GetRelativePath(payloadRoot, file);
            if (IsProtected(relative)
                || string.Equals(relative, "update.zip", StringComparison.OrdinalIgnoreCase)
                || string.Equals(relative, "update.tar.gz", StringComparison.OrdinalIgnoreCase))
            {
                File.Delete(file);
            }
        }
    }

    public static void ApplyZip(string zipPath, string baseDir, bool isWindows)
    {
        var tempDir = Path.Combine(Path.GetTempPath(), "tsundoku_update_" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(tempDir);
        try
        {
            ExtractZip(zipPath, tempDir);
            var payloadRoot = ResolvePayloadRoot(tempDir, isWindows);
            Apply(payloadRoot, baseDir, isWindows);
        }
        finally
        {
            try
            {
                if (Directory.Exists(tempDir))
                {
                    Directory.Delete(tempDir, recursive: true);
                }
            }
            catch
            {
                // Best-effort cleanup of temp directory.
            }
        }
    }

    public static void Apply(string extractedDir, string baseDir, bool isWindows)
    {
        var exeName = isWindows ? "Tsundoku.exe" : "Tsundoku";

        // 1. Executable: a running process cannot overwrite its own binary on Windows, so the old
        //    one is renamed aside first and cleaned up on the next update.
        var oldExe = Path.Combine(baseDir, exeName + ".old");
        if (File.Exists(oldExe))
        {
            File.Delete(oldExe);
        }

        var newExe = Path.Combine(extractedDir, exeName);
        if (File.Exists(newExe))
        {
            var currentExe = Path.Combine(baseDir, exeName);
            if (File.Exists(currentExe))
            {
                File.Move(currentExe, oldExe, overwrite: true);
            }

            File.Copy(newExe, currentExe, overwrite: true);
            SetLinuxExecutableIfNeeded(currentExe, isWindows);
        }

        // 2. wwwroot (legacy) is replaced wholesale if present: leftover asset chunks from old builds
        //    must not survive.
        var newWwwroot = Path.Combine(extractedDir, "wwwroot");
        var destWwwroot = Path.Combine(baseDir, "wwwroot");
        if (Directory.Exists(newWwwroot))
        {
            if (Directory.Exists(destWwwroot))
            {
                Directory.Delete(destWwwroot, recursive: true);
            }

            CopyDirectory(newWwwroot, destWwwroot);
        }

        // 3. Everything else in the payload (lib/, ui/, openapi.json, scripts, native libs)
        //    is copied over, skipping user-owned files and directories regardless of payload contents.
        foreach (var source in Directory.EnumerateFiles(extractedDir, "*", SearchOption.AllDirectories))
        {
            var relative = Path.GetRelativePath(extractedDir, source);
            var normalized = relative.Replace('\\', '/');
            if (IsProtected(relative)
                || string.Equals(relative, exeName, StringComparison.OrdinalIgnoreCase)
                || string.Equals(relative, "update.zip", StringComparison.OrdinalIgnoreCase)
                || string.Equals(relative, "update.tar.gz", StringComparison.OrdinalIgnoreCase)
                || normalized.StartsWith("wwwroot/", StringComparison.OrdinalIgnoreCase)
                || string.Equals(normalized, "wwwroot", StringComparison.OrdinalIgnoreCase))
            {
                continue;
            }

            var destination = Path.Combine(baseDir, relative);
            Directory.CreateDirectory(Path.GetDirectoryName(destination)!);
            if (isWindows)
            {
                File.Copy(source, destination, overwrite: true);
                continue;
            }

            var stagedFile = destination + $".{Guid.NewGuid():N}.update";
            try
            {
                File.Copy(source, stagedFile);
                if (IsLinuxExecutableRelativePath(normalized))
                {
                    SetLinuxExecutableIfNeeded(stagedFile, isWindows);
                }
                File.Move(stagedFile, destination, overwrite: true);
            }
            finally
            {
                File.Delete(stagedFile);
            }
        }
    }

    private static bool IsLinuxExecutableRelativePath(string normalizedPath) =>
        string.Equals(normalizedPath, "ui/tsundoku_flutter", StringComparison.OrdinalIgnoreCase)
        || string.Equals(normalizedPath, "install-linux.sh", StringComparison.OrdinalIgnoreCase)
        || string.Equals(normalizedPath, "uninstall-linux.sh", StringComparison.OrdinalIgnoreCase);

    internal static bool IsLinuxExecutable(string normalizedPath) =>
        normalizedPath == "Tsundoku" || IsLinuxExecutableRelativePath(normalizedPath);

    private static void SetLinuxExecutableIfNeeded(string filePath, bool isWindows)
    {
        if (!isWindows && !OperatingSystem.IsWindows())
        {
            File.SetUnixFileMode(
                filePath,
                UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute
                | UnixFileMode.GroupRead | UnixFileMode.GroupExecute
                | UnixFileMode.OtherRead | UnixFileMode.OtherExecute);
        }
    }

    /// <summary>
    /// User-owned paths. Matched on the payload-relative name, so a release that accidentally
    /// packaged <c>tracker.db</c>, <c>settings.jsonc</c>, <c>ui/connections.json</c> or <c>data/</c>
    /// still cannot clobber the user's data.
    /// </summary>
    internal static bool IsProtected(string relativePath)
    {
        var normalized = relativePath.Replace('\\', '/').TrimStart('/');
        var segments = normalized.Split('/', StringSplitOptions.RemoveEmptyEntries);
        if (segments.Length == 0)
        {
            return false;
        }

        if (ProtectedTopLevelDirectories.Contains(segments[0], StringComparer.OrdinalIgnoreCase) ||
            PackageUpdateTransaction.IsAppImageJournal(segments[0]))
        {
            return true;
        }

        var fileName = segments[^1];
        if (ProtectedFileNames.Contains(fileName, StringComparer.OrdinalIgnoreCase))
        {
            return true;
        }

        return ProtectedFileExtensions.Any(ext => fileName.EndsWith(ext, StringComparison.OrdinalIgnoreCase));
    }

    private static void CopyDirectory(string sourceDir, string destDir)
    {
        Directory.CreateDirectory(destDir);

        foreach (var directory in Directory.EnumerateDirectories(sourceDir, "*", SearchOption.AllDirectories))
        {
            Directory.CreateDirectory(Path.Combine(destDir, Path.GetRelativePath(sourceDir, directory)));
        }

        foreach (var file in Directory.EnumerateFiles(sourceDir, "*", SearchOption.AllDirectories))
        {
            File.Copy(file, Path.Combine(destDir, Path.GetRelativePath(sourceDir, file)), overwrite: true);
        }
    }
}

public sealed record GitHubReleaseDto(
    string tag_name,
    string? name,
    string? body,
    string? published_at,
    string html_url,
    List<GitHubAssetDto>? assets,
    bool draft = false,
    bool prerelease = false);
public sealed record GitHubAssetDto(string name, string browser_download_url, long size);
