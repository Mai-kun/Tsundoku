using System.Net.Http.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Features.Settings.ReadingSettings;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using Xunit;

namespace MediaTracker.Tests;

public sealed class LegacyReadingSettingsTests
{
    [Fact]
    public async Task ExplicitReadingChoiceSurvivesRestartAfterLegacySqliteAndJsoncDisagree()
    {
        const string legacyJsonc = """
            {
              "readingAndPace": {
                "bookMinutesPerPage": 1.75,
                "mangaMinutesPerChapter": 8.5,
                "defaultPagePace": 47
              }
            }
            """;
        const string route = "/api/settings/reading";
        var reading = AppJsonSerializerContext.Default.ReadingSettingsDto;
        string reconciledJsonc;
        ReadingSettingsDto approved;
        using (var trial = new BackupTestWebApplicationFactory())
        {
            using var paths = new AppPaths(trial.TestDataDirectory, isDevelopment: true, isDevSandbox: false);
            await File.WriteAllTextAsync(paths.SettingsJsoncPath, legacyJsonc);

            // v0.9.0 could acknowledge this SQLite edit before a separate unified write.
            ReadingSettingsDto captured;
            using (var db = MediaFixtures.CreateDatabase(new SqliteConnectionStringBuilder
            {
                DataSource = paths.DatabaseFilePath,
                Pooling = false,
            }.ToString()))
            {
                await AppSettingStore.SetAsync(db, "Reading_BookPageMinutes", "2.25");
                await AppSettingStore.SetAsync(db, "Reading_MangaChapterMinutes", "7.75");
                captured = Assert.IsType<ReadingSettingsDto>((await new GetReadingSettingsHandler(db).HandleAsync(default)).Value);
                Assert.Equal(new ReadingSettingsDto(2.25, 7.75), captured);
            }

            using var client = trial.CreateClient();
            var canonical = new ReadingSettingsDto(1.75, 8.5);
            await AssertPairAsync(client, canonical);

            // The owner chose the captured book value and the JSONC manga value.
            approved = new ReadingSettingsDto(captured.BookPageMinutes, canonical.MangaChapterMinutes);
            using var response = await client.PutAsJsonAsync(route, approved, reading);
            response.EnsureSuccessStatusCode();
            await AssertPairAsync(client, approved);
            reconciledJsonc = await File.ReadAllTextAsync(paths.SettingsJsoncPath);
        }

        // A fresh server must reconstruct the approved pair from the file alone.
        using var restart = new BackupTestWebApplicationFactory();
        using var destination = new AppPaths(restart.TestDataDirectory, isDevelopment: true, isDevSandbox: false);
        await File.WriteAllTextAsync(destination.SettingsJsoncPath, reconciledJsonc);
        using var restarted = restart.CreateClient();
        await AssertPairAsync(restarted, approved);

        async Task AssertPairAsync(HttpClient client, ReadingSettingsDto expected)
        {
            Assert.Equal(expected, await client.GetFromJsonAsync(route, reading));
            var settings = await client.GetFromJsonAsync("/api/settings/unified",
                AppJsonSerializerContext.Default.TsundokuSettingsConfig);
            Assert.NotNull(settings);
            Assert.Equal(expected.BookPageMinutes, settings.ReadingAndPace.BookMinutesPerPage);
            Assert.Equal(expected.MangaChapterMinutes, settings.ReadingAndPace.MangaMinutesPerChapter);
            Assert.Equal(47, settings.ReadingAndPace.DefaultPagePace);
        }
    }
}
