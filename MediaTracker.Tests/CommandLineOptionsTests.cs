using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Common.Cli;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.Storage;
using Xunit;

namespace MediaTracker.Tests;

public class CommandLineOptionsTests
{
    [Theory]
    [InlineData("--headless")]
    [InlineData("--no-ui")]
    [InlineData("--no-browser")]
    public void GetListenUrls_PreservesConfiguredSchemeHostAndPort(string flag)
    {
        const string configured = "https://127.0.0.1:5051;http://127.0.0.1:5052";
        var options = CommandLineOptions.Parse([flag]);

        options.GetListenUrls(isContainer: true, configured).Should().Be(configured);
        CommandLineOptions.GetClientUrl(configured).Should().Be("https://127.0.0.1:5051");
        CommandLineOptions.Parse([flag, "--port", "5053"])
            .GetListenUrls(isContainer: true, configured).Should().Be("https://127.0.0.1:5053");
    }

    [Fact]
    public void EffectiveHost_ShouldBindLocalhostByDefaultAndAllInterfacesWithNoUi()
    {
        var desktopOpts = CommandLineOptions.Parse([]);
        desktopOpts.NoUi.Should().BeFalse();
        desktopOpts.EffectiveHost.Should().Be("127.0.0.1");

        var trayOpts = CommandLineOptions.Parse(["--tray"]);
        trayOpts.StartMinimized.Should().BeTrue();
        trayOpts.NoUi.Should().BeFalse();
        trayOpts.EffectiveHost.Should().Be("127.0.0.1");

        var noUiOpts = CommandLineOptions.Parse(["--no-ui"]);
        noUiOpts.NoUi.Should().BeTrue();
        noUiOpts.StartMinimized.Should().BeTrue();
        noUiOpts.EffectiveHost.Should().Be("0.0.0.0");

        var noBrowserOpts = CommandLineOptions.Parse(["--no-browser"]);
        noBrowserOpts.NoUi.Should().BeFalse();
        noBrowserOpts.StartMinimized.Should().BeTrue();
        noBrowserOpts.EffectiveHost.Should().Be("127.0.0.1");

        var headlessOpts = CommandLineOptions.Parse(["--headless"]);
        headlessOpts.IsHeadless.Should().BeTrue();
        headlessOpts.EffectiveHost.Should().Be("0.0.0.0");
    }

    [Fact]
    public void HostOption_ShouldOverrideDefaultEffectiveHost()
    {
        var explicitHost = CommandLineOptions.Parse(["--host", "192.168.1.50"]);
        explicitHost.Error.Should().BeNull();
        explicitHost.Host.Should().Be("192.168.1.50");
        explicitHost.EffectiveHost.Should().Be("192.168.1.50");

        var noUiWithHost = CommandLineOptions.Parse(["--no-ui", "--host=127.0.0.1", "--port", "5055"]);
        noUiWithHost.Error.Should().BeNull();
        noUiWithHost.EffectiveHost.Should().Be("127.0.0.1");
        noUiWithHost.EffectivePort.Should().Be(5055);

        var missingHost = CommandLineOptions.Parse(["--host"]);
        missingHost.Error.Should().NotBeNullOrEmpty();
    }

    [Fact]
    public void WriteAndRemoveServerInstance_ShouldCreateAndCleanupDiscoveryFiles()
    {
        var tempRoot = Path.Combine(Path.GetTempPath(), "tsundoku_discovery_test_" + Guid.NewGuid().ToString("N"));
        var path1 = Path.Combine(tempRoot, "local", "server-instance.json");
        var path2 = Path.Combine(tempRoot, "data", "server-instance.json");

        try
        {
            AppPaths.WriteServerInstance(5051, pid: 424242, paths: [path1, path2]);

            File.Exists(path1).Should().BeTrue();
            File.Exists(path2).Should().BeTrue();

            var info1 = JsonSerializer.Deserialize(
                File.ReadAllText(path1),
                AppJsonSerializerContext.Default.ServerInstanceInfo);
            info1.Should().NotBeNull();
            info1!.Url.Should().Be("http://127.0.0.1:5051");
            info1.Pid.Should().Be(424242);

            // Different PID does not delete another instance's discovery file
            AppPaths.RemoveServerInstance(expectedPid: 999999, paths: [path1, path2]);
            File.Exists(path1).Should().BeTrue();

            // Matching PID cleans up both discovery files
            AppPaths.RemoveServerInstance(expectedPid: 424242, paths: [path1, path2]);
            File.Exists(path1).Should().BeFalse();
            File.Exists(path2).Should().BeFalse();
        }
        finally
        {
            if (Directory.Exists(tempRoot))
            {
                Directory.Delete(tempRoot, recursive: true);
            }
        }
    }
}
