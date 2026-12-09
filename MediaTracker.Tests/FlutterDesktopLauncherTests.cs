using FluentAssertions;
using MediaTracker.Server.Common.Cli;
using MediaTracker.Server.Infrastructure.Desktop;
using Xunit;

namespace MediaTracker.Tests;

public class FlutterDesktopLauncherTests
{
    [Fact]
    public void CommandLineOptions_ShouldParseNoUiAndNoBrowserFlags()
    {
        var opts1 = CommandLineOptions.Parse(["--no-ui"]);
        opts1.StartMinimized.Should().BeTrue();
        opts1.NoUi.Should().BeTrue();

        var opts2 = CommandLineOptions.Parse(["--no-browser"]);
        opts2.StartMinimized.Should().BeTrue();
        opts2.NoUi.Should().BeFalse();
        opts2.StartMinimized.Should().BeTrue();

        var opts3 = CommandLineOptions.Parse(["--no-ui", "--port", "5099"]);
        opts3.StartMinimized.Should().BeTrue();
        opts3.NoUi.Should().BeTrue();
        opts3.Port.Should().Be(5099);
    }

    [Fact]
    public void FindFlutterUiBinary_ShouldResolveInAdjacentUiFolder()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), "tsundoku_test_ui_" + Guid.NewGuid());
        var uiDir = Path.Combine(tempDir, "ui");
        Directory.CreateDirectory(uiDir);

        try
        {
            var binaryName = OperatingSystem.IsWindows() ? "tsundoku_flutter.exe" : "tsundoku_flutter";
            var fakeBinaryPath = Path.Combine(uiDir, binaryName);
            File.WriteAllText(fakeBinaryPath, "#!/bin/sh\necho ok");

            var resolved = BrowserLauncher.FindFlutterUiBinary(baseDir: tempDir);
            resolved.Should().NotBeNull();
            resolved.Should().Be(Path.GetFullPath(fakeBinaryPath));
        }
        finally
        {
            if (Directory.Exists(tempDir))
            {
                Directory.Delete(tempDir, recursive: true);
            }
        }
    }

    [Fact]
    public void FindFlutterUiBinary_ShouldResolveInAppImageStructure()
    {
        var appDir = Path.Combine(Path.GetTempPath(), "tsundoku_appdir_" + Guid.NewGuid());
        var binDir = Path.Combine(appDir, "bin");
        var uiDir = Path.Combine(appDir, "ui");
        Directory.CreateDirectory(binDir);
        Directory.CreateDirectory(uiDir);

        try
        {
            var binaryName = OperatingSystem.IsWindows() ? "tsundoku_flutter.exe" : "tsundoku_flutter";
            var fakeBinaryPath = Path.Combine(uiDir, binaryName);
            File.WriteAllText(fakeBinaryPath, "#!/bin/sh\necho ok");

            // BaseDir is $HERE/bin, UI is in $HERE/ui
            var resolved = BrowserLauncher.FindFlutterUiBinary(baseDir: binDir, contentRoot: appDir);
            resolved.Should().NotBeNull();
            resolved.Should().Be(Path.GetFullPath(fakeBinaryPath));
        }
        finally
        {
            if (Directory.Exists(appDir))
            {
                Directory.Delete(appDir, recursive: true);
            }
        }
    }

    [Theory]
    [InlineData("Debug", "Release")]
    [InlineData("Release", "Debug")]
    public void FindFlutterUiBinary_ShouldPreferMatchingWindowsConfiguration(string configuration, string fallback)
    {
        if (!OperatingSystem.IsWindows())
        {
            return;
        }

        var repoRoot = Path.Combine(Path.GetTempPath(), "tsundoku_win_dev_" + Guid.NewGuid());
        var serverBinDir = Path.Combine(repoRoot, "MediaTracker.Server", "bin", configuration, "net10.0", "win-x64");
        var flutterRunnerDir = Path.Combine(repoRoot, "tsundoku-flutter", "build", "windows", "x64", "runner");
        var primaryDir = Path.Combine(flutterRunnerDir, configuration);
        var fallbackDir = Path.Combine(flutterRunnerDir, fallback);
        Directory.CreateDirectory(serverBinDir);
        Directory.CreateDirectory(primaryDir);
        Directory.CreateDirectory(fallbackDir);

        try
        {
            var fakeBinaryPath = Path.Combine(primaryDir, "tsundoku_flutter.exe");
            var fallbackBinaryPath = Path.Combine(fallbackDir, "tsundoku_flutter.exe");
            File.WriteAllText(fakeBinaryPath, "MZ");
            File.WriteAllText(fallbackBinaryPath, "MZ");

            var resolved = BrowserLauncher.FindFlutterUiBinary(baseDir: serverBinDir, contentRoot: serverBinDir);
            resolved.Should().Be(Path.GetFullPath(fakeBinaryPath));

            File.Delete(fakeBinaryPath);
            BrowserLauncher.FindFlutterUiBinary(baseDir: serverBinDir, contentRoot: serverBinDir)
                .Should().Be(Path.GetFullPath(fallbackBinaryPath));
        }
        finally
        {
            if (Directory.Exists(repoRoot))
            {
                Directory.Delete(repoRoot, recursive: true);
            }
        }
    }

    [Fact]
    public void FindFlutterUiBinary_ShouldReturnNullWhenUiMissing()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), "tsundoku_empty_" + Guid.NewGuid());
        Directory.CreateDirectory(tempDir);

        try
        {
            var resolved = BrowserLauncher.FindFlutterUiBinary(baseDir: tempDir, contentRoot: tempDir);
            resolved.Should().BeNull();
        }
        finally
        {
            if (Directory.Exists(tempDir))
            {
                Directory.Delete(tempDir, recursive: true);
            }
        }
    }

    [Fact]
    public void OpenUrl_ShouldGracefullyFallbackToHeadlessWhenUiMissing()
    {
        BrowserLauncher.ApplySettings(BrowserLauncher.DefaultLaunchMode, BrowserLauncher.DefaultCloseAction);

        var act = () => BrowserLauncher.OpenUrl("http://127.0.0.1:5099");
        act.Should().NotThrow();
    }

    [Fact]
    public void ResolveLaunchTarget_ShouldPreferNativeFlutterUiOrHeadless()
    {
        var nativeTarget = BrowserLauncher.ResolveLaunchTarget(
            "http://127.0.0.1:5000",
            findFlutterUiBinary: () => "/fake/ui/tsundoku_flutter.exe");
        nativeTarget.Should().Be(BrowserLauncher.LaunchTarget.NativeFlutterUi);

        var missingTarget = BrowserLauncher.ResolveLaunchTarget(
            "http://127.0.0.1:5000",
            findFlutterUiBinary: () => null);
        missingTarget.Should().Be(BrowserLauncher.LaunchTarget.HeadlessMissingUi);

        var logsTarget = BrowserLauncher.ResolveLaunchTarget(
            "http://127.0.0.1:5000/api/logs/latest",
            findFlutterUiBinary: () => "/fake/ui/tsundoku_flutter.exe");
        logsTarget.Should().Be(BrowserLauncher.LaunchTarget.SystemBrowserLogs);
    }
}
