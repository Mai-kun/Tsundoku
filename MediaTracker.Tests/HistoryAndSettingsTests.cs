using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Infrastructure.Persistence;
using Xunit;

namespace MediaTracker.Tests;

public class HistoryAndSettingsTests
{
    private static AppDbContext CreateDbContext()
    {
        var dbPath = Path.Combine(Path.GetTempPath(), $"{Guid.NewGuid()}.db");
        return MediaFixtures.CreateDatabase($"Data Source={dbPath}");
    }

    [Fact]
    public async Task ClearHistoryHandlerTests_ShouldClearAllEvents()
    {
        using var db = CreateDbContext();
        var media = new Movie { Title = "Test" };
        await db.InsertMediaItemAsync(media);

        await db.InsertMediaEventAsync(new MediaEvent { MediaId = media.Id, Type = MediaEventType.StatusChanged, CreatedAt = DateTime.UtcNow });
        await db.InsertMediaEventAsync(new MediaEvent { MediaId = media.Id, Type = MediaEventType.StatusChanged, CreatedAt = DateTime.UtcNow });

        await db.DeleteAllMediaEventsAsync();

        (await db.GetMediaEventsAsync()).Should().HaveCount(0);
    }

    [Fact]
    public async Task DeleteHistoryEventHandlerTests_ShouldDeleteSpecificEvent()
    {
        using var db = CreateDbContext();
        var media = new Movie { Title = "Test" };
        await db.InsertMediaItemAsync(media);

        var e = new MediaEvent { MediaId = media.Id, Type = MediaEventType.StatusChanged, CreatedAt = DateTime.UtcNow };
        await db.InsertMediaEventAsync(e);

        await db.DeleteMediaEventAsync(e.Id);

        (await db.GetMediaEventsAsync(media.Id)).Should().BeEmpty();
    }

    [Fact]
    public async Task ApiTokenHandlersTests_ShouldManageTokens()
    {
        using var db = CreateDbContext();
        var token = new ApiToken { Name = "Test", TokenHash = "hash", TokenPrefix = "tsk_live_" };
        await db.CreateApiTokenAsync(token);

        await db.DeleteApiTokenAsync(token.Id);

        (await db.GetApiTokenByIdAsync(token.Id)).Should().BeNull();
    }

    [Fact]
    public async Task SaveReadingSettingsHandlerTests_ShouldSaveSettings()
    {
        using var db = CreateDbContext();
        var setting = new AppSetting { Key = "ReadingSpeed", Value = "100" };
        await db.SetSettingAsync(setting.Key, setting.Value);

        var saved = await db.GetSettingAsync("ReadingSpeed");
        saved.Should().Be("100");
    }

    [Fact]
    public void AppPaths_AppImageResolution_ShouldResolveNextToAppImage()
    {
        var tempDir = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(tempDir);
        var fakeAppImage = Path.Combine(tempDir, "Tsundoku.AppImage");
        File.WriteAllText(fakeAppImage, "fake");

        var originalAppImage = Environment.GetEnvironmentVariable("APPIMAGE");
        try
        {
            Environment.SetEnvironmentVariable("APPIMAGE", fakeAppImage);
            var resolvedDir = MediaTracker.Server.Infrastructure.Storage.AppPaths.GetAppDirectory();
            resolvedDir.Should().Be(tempDir);

            var resolvedExe = MediaTracker.Server.Infrastructure.Storage.AppPaths.GetExecutablePath();
            resolvedExe.Should().Be(fakeAppImage);
        }
        finally
        {
            Environment.SetEnvironmentVariable("APPIMAGE", originalAppImage);
            try { Directory.Delete(tempDir, true); } catch { }
        }
    }
}
