using System.Net;
using System.Net.Http.Json;
using FluentAssertions;
using MediaTracker.Server.Common.Endpoints;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

public sealed class StorageSelectionTests
{
    [Fact]
    public void StoragePreparationRejectsReadOnlyDatabaseInWritableDirectory()
    {
        var temp = Directory.CreateTempSubdirectory("tsundoku-readonly-");
        try
        {
            var target = AppPaths.ResolveLayout(temp.FullName, mode: "custom", isDevSandbox: false);
            var file = new FileInfo(target.DatabaseFilePath);
            File.WriteAllText(file.FullName, "untouched");
            file.IsReadOnly = true;
            try
            {
                SettingsEndpoints.TryPrepareStorage(target).Should().BeFalse();
                file.Refresh();
                file.IsReadOnly.Should().BeTrue();
                File.ReadAllText(file.FullName).Should().Be("untouched");
            }
            finally
            {
                file.IsReadOnly = false;
            }
        }
        finally
        {
            temp.Delete(recursive: true);
        }
    }

    [Fact]
    public void StoragePreparationChecksNewAndExistingTargetsWithoutReplacingFiles()
    {
        var temp = Directory.CreateTempSubdirectory("tsundoku-storage-");
        try
        {
            var target = AppPaths.ResolveLayout(Path.Combine(temp.FullName, "fresh"), isDevSandbox: false);
            SettingsEndpoints.TryPrepareStorage(target).Should().BeTrue();
            Directory.Exists(target.MediaDirectory).Should().BeTrue();
            Directory.Exists(target.CoversDirectory).Should().BeTrue();
            Directory.Exists(target.LogsDirectory).Should().BeTrue();
            File.WriteAllText(target.DatabaseFilePath, "keep");
            SettingsEndpoints.TryPrepareStorage(target).Should().BeTrue();
            File.ReadAllText(target.DatabaseFilePath).Should().Be("keep");
            if (OperatingSystem.IsWindows())
            {
                using var active = File.Open(target.DatabaseFilePath, FileMode.Open, FileAccess.ReadWrite, FileShare.Read);
                SettingsEndpoints.TryPrepareStorage(target).Should().BeFalse();
                SettingsEndpoints.TryPrepareStorage(target, isCurrentRoot: true).Should().BeTrue();
            }
            Directory.GetFiles(temp.FullName, "*", SearchOption.AllDirectories).Should().Equal(target.DatabaseFilePath);

            var blocked = AppPaths.ResolveLayout(target.DatabaseFilePath, isDevSandbox: false);
            SettingsEndpoints.TryPrepareStorage(blocked).Should().BeFalse();
            File.ReadAllText(target.DatabaseFilePath).Should().Be("keep");

            var restoring = AppPaths.ResolveLayout(Path.Combine(temp.FullName, "restoring"), isDevSandbox: false);
            Directory.CreateDirectory(Path.Combine(restoring.RootDirectory, ".restore-tracker.db", "pending"));
            SettingsEndpoints.TryPrepareStorage(restoring).Should().BeFalse();
            Directory.Exists(restoring.MediaDirectory).Should().BeFalse();
        }
        finally
        {
            temp.Delete(recursive: true);
        }
    }

    [Fact]
    public async Task StorageWithoutMigrationRejectsObstructedDirectoryBeforeSaving()
    {
        using var factory = new BackupTestWebApplicationFactory();
        using var client = factory.CreateClient();
        var paths = factory.Services.GetRequiredService<AppPaths>();
        var config = Path.Combine(factory.TestDataDirectory, "storage.json");
        const string previous = """{"mode":"portable"}""";
        await File.WriteAllTextAsync(config, previous);
        // Keep the same root so that even an erroneous acceptance cannot restart
        // the test host. Block a mandatory directory with a regular file.
        Directory.Delete(paths.MediaDirectory);
        await File.WriteAllTextAsync(paths.MediaDirectory, "keep");

        var original = Environment.GetEnvironmentVariable("APPIMAGE");
        try
        {
            // Route the actual application configuration write to our isolated fixture.
            Environment.SetEnvironmentVariable("APPIMAGE", Path.Combine(factory.TestDataDirectory, "fixture.AppImage"));
            AppPaths.GetAppDirectory().Should().Be(factory.TestDataDirectory);
            using var response = await client.PostAsJsonAsync("/api/settings/storage", new
            {
                mode = "custom",
                customPath = paths.DataDirectory,
                migrateExistingData = false
            });

            response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
            using var invalidRoot = await client.PostAsJsonAsync("/api/settings/storage", new
            {
                mode = "custom",
                customPath = paths.MediaDirectory,
                migrateExistingData = false
            });
            invalidRoot.StatusCode.Should().Be(HttpStatusCode.BadRequest);
            (await invalidRoot.Content.ReadAsStringAsync()).Should().Contain("customPath");
            (await File.ReadAllTextAsync(config)).Should().Be(previous);
            (await File.ReadAllTextAsync(paths.MediaDirectory)).Should().Be("keep");
            paths.StorageChangePending.Should().BeFalse();
        }
        finally
        {
            Environment.SetEnvironmentVariable("APPIMAGE", original);
        }
    }
}
