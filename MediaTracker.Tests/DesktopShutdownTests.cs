using MediaTracker.Server.Infrastructure.Desktop;
using Xunit;

namespace MediaTracker.Tests;

public sealed class DesktopShutdownTests
{
    [Fact]
    public void ManagedWindowReceivesFlushRequestWithoutInteractiveClose()
    {
        var directory = Directory.CreateTempSubdirectory("tsundoku-close-test-");
        try
        {
            var requested = BrowserLauncher.RequestClientClose(
                directory.FullName, () => throw new InvalidOperationException("Unexpected WM_CLOSE"));

            Assert.True(requested);
            Assert.True(File.Exists(Path.Combine(directory.FullName, "close-for-update")));
        }
        finally
        {
            directory.Delete(recursive: true);
        }
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void MissingMarkerChannelUsesWindowCloseAndReturnsItsResult(bool canClose)
    {
        var directory = Directory.CreateTempSubdirectory("tsundoku-close-test-");
        try
        {
            var missing = Path.Combine(directory.FullName, "missing");
            var attempts = 0;
            bool CloseWindow()
            {
                attempts++;
                return canClose;
            }

            Assert.Equal(canClose, BrowserLauncher.RequestClientClose(null, CloseWindow));
            Assert.Equal(canClose, BrowserLauncher.RequestClientClose(missing, CloseWindow));
            Assert.Equal(2, attempts);
            Assert.False(Directory.Exists(missing));
        }
        finally
        {
            directory.Delete();
        }
    }
}
