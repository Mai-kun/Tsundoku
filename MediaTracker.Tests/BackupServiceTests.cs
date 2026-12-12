using System.IO.Compression;
using System.Net;
using System.Net.Http.Json;
using System.Text;
using FluentAssertions;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

/// <summary>
/// Backup/restore endpoints touch real files (AppPaths.DatabaseFilePath, Media/Covers dirs).
/// The test host uses matching AppPaths and SQLite registrations in an isolated
/// temporary directory, including the staging and previous-generation paths.
/// </summary>
public class BackupTestWebApplicationFactory : CustomWebApplicationFactory
{
    public string TestDataDirectory { get; } =
        Path.Combine(Path.GetTempPath(), $"tsundoku_backup_test_{Guid.NewGuid():N}");

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        base.ConfigureWebHost(builder);
        builder.ConfigureServices(services =>
        {
            services.AddSingleton(_ => new AppPaths(TestDataDirectory, isDevelopment: true, isDevSandbox: false));
            services.RemoveAll<AppDbContext>();
            services.AddScoped(sp => new AppDbContext(new SqliteConnectionStringBuilder
            {
                DataSource = sp.GetRequiredService<AppPaths>().DatabaseFilePath,
                Pooling = false,
            }.ToString()));
        });
    }

    protected override void Dispose(bool disposing)
    {
        base.Dispose(disposing);
        if (disposing)
        {
            try
            {
                if (Directory.Exists(TestDataDirectory))
                {
                    Directory.Delete(TestDataDirectory, recursive: true);
                }
            }
            catch
            {
                // Best-effort cleanup
            }
        }
    }
}

public class BackupServiceTests : IClassFixture<BackupTestWebApplicationFactory>
{

    private readonly HttpClient _client;
    private readonly AppPaths _appPaths;
    private static readonly byte[] SqliteHeader = "SQLite format 3\0"u8.ToArray();

    public BackupServiceTests(BackupTestWebApplicationFactory factory)
    {

        _client = factory.CreateClient();
        _appPaths = factory.Services.GetRequiredService<AppPaths>();
    }

    [Fact]
    public async Task Export_ShouldReturnZipWithDatabaseAndMediaFiles()
    {
        await File.WriteAllTextAsync(Path.Combine(_appPaths.MediaDirectory, "probe.txt"), "media-probe");
        await File.WriteAllTextAsync(Path.Combine(_appPaths.CoversDirectory, "cover-probe.txt"), "cover-probe");

        var response = await _client.GetAsync("/api/settings/backup/export");

        response.StatusCode.Should().Be(HttpStatusCode.OK);
        response.Content.Headers.ContentType?.MediaType.Should().Be("application/zip");

        var bytes = await response.Content.ReadAsByteArrayAsync();
        using var archive = new ZipArchive(new MemoryStream(bytes), ZipArchiveMode.Read);

        var dbEntry = archive.GetEntry("database.db");
        dbEntry.Should().NotBeNull();
        await using var dbStream = dbEntry!.Open();
        using var dbBytes = new MemoryStream();
        await dbStream.CopyToAsync(dbBytes);
        dbBytes.ToArray().AsSpan().StartsWith(SqliteHeader).Should().BeTrue();

        ReadEntry(archive, "media/probe.txt").Should().Be("media-probe");
        ReadEntry(archive, "covers/cover-probe.txt").Should().Be("cover-probe");
        ReadEntry(archive, "manifest.json").Should().Contain("sha256");
    }

    [Fact]
    public async Task Restore_ValidArchive_ShouldStageAndInstallDatabaseMediaAndCovers()
    {
        var zipBytes = BuildZip(
            ("database.db", CreateSqliteDatabase()),
            ("media/restore-item.txt", "restored media"u8.ToArray()),
            ("covers/cover.png", new byte[] { 1, 2, 3 }));

        var response = await PostBackup(zipBytes);

        response.StatusCode.Should().Be(HttpStatusCode.Accepted);
        File.Exists(Path.Combine(_appPaths.MediaDirectory, "restore-item.txt")).Should().BeFalse();
        using var offline = new AppPaths(_appPaths.DataDirectory, isDevelopment: true, isDevSandbox: false);
        var transaction = new BackupRestoreTransaction(offline);
        (await transaction.InstallPendingAsync(NullLogger.Instance)).Should().BeTrue();
        var retained = transaction.Commit();
        (await File.ReadAllTextAsync(Path.Combine(offline.MediaDirectory, "restore-item.txt")))
            .Should().Be("restored media");
        (await File.ReadAllBytesAsync(Path.Combine(offline.CoversDirectory, "cover.png")))
            .Should().Equal(1, 2, 3);
        File.Exists(Path.Combine(retained, "previous", Path.GetFileName(offline.DatabaseFilePath))).Should().BeTrue();
        var marker = ReadRestoredMarker();
        marker.Should().Be(1L, "restored tracker.db must be the archive's database");
    }

    [Fact]
    public async Task Restore_ArchiveWithoutDatabaseEntry_ShouldReturn400()
    {
        var response = await PostBackup(BuildZip(("junk.txt", "nothing useful"u8.ToArray())));

        await ShouldBeBadRequestWithFormatError(response);
    }

    [Fact]
    public async Task Restore_DatabaseEntryNotSqlite_ShouldReturn400()
    {
        var response = await PostBackup(BuildZip(("database.db", "not a database"u8.ToArray())));

        await ShouldBeBadRequestWithFormatError(response);
    }

    [Fact]
    public async Task Restore_EmptyFile_ShouldReturn400()
    {
        var response = await PostBackup([]);

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task Restore_InvalidSettingsEntry_ShouldRejectArchiveBeforeWriting()
    {
        var archive = BuildZip(
            ("database.db", CreateSqliteDatabase()),
            ("settings.jsonc", Encoding.UTF8.GetBytes("{ invalid settings")));
        var originalSettings = await File.ReadAllTextAsync(_appPaths.SettingsJsoncPath);
        var response = await PostBackup(archive);

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
        (await File.ReadAllTextAsync(_appPaths.SettingsJsoncPath)).Should().Be(originalSettings);
    }

    [Fact]
    public async Task Restore_MaliciousTraversalEntry_ShouldReturn400()
    {
        // '../' entry makes ZipArchive.ExtractToDirectory throw, exercising the catch path.
        var zipBytes = BuildZip(("../evil.txt", new byte[] { 1 }),
            ("database.db", CreateSqliteDatabase()));

        var response = await PostBackup(zipBytes);

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task Restore_DuplicateEntry_ShouldKeepTheCurrentLibrary()
    {
        var previous = await File.ReadAllBytesAsync(_appPaths.DatabaseFilePath);
        var response = await PostBackup(BuildZip(("database.db", CreateSqliteDatabase()),
            ("media/entry.txt", [1]), ("media/ENTRY.txt", [2])));
        await ShouldBeBadRequestWithFormatError(response);
        (await File.ReadAllBytesAsync(_appPaths.DatabaseFilePath)).Should().Equal(previous);
    }

    [Fact]
    public async Task Restore_FutureSchemaArchive_ShouldRejectBeforeStaging()
    {
        var previous = await File.ReadAllBytesAsync(_appPaths.DatabaseFilePath);
        var future = SqliteSchemaInitializer.CurrentSchemaVersion + 1;

        var response = await PostBackup(BuildZip(("database.db", CreateSqliteDatabase(future))));

        await ShouldBeBadRequestWithFormatError(response);
        (await response.Content.ReadAsStringAsync()).Should().Contain($"Unsupported SQLite schema version {future}");
        new BackupRestoreTransaction(_appPaths).HasPending.Should().BeFalse();
        (await File.ReadAllBytesAsync(_appPaths.DatabaseFilePath)).Should().Equal(previous);
    }

    private async Task<HttpResponseMessage> PostBackup(byte[] zipBytes)
    {
        using var content = new MultipartFormDataContent
        {
            { new ByteArrayContent(zipBytes), "backupFile", "backup.zip" },
        };
        return await _client.PostAsync("/api/settings/backup/restore", content);
    }

    private static async Task ShouldBeBadRequestWithFormatError(HttpResponseMessage response)
    {
        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
        response.Content.Headers.ContentType?.MediaType.Should().Be("application/problem+json");
        var problem = await response.Content.ReadAsStringAsync();
        problem.Should().Contain("Неверный формат");
    }

    private long ReadRestoredMarker()
    {
        using var conn = new SqliteConnection(
            new SqliteConnectionStringBuilder { DataSource = _appPaths.DatabaseFilePath, Mode = SqliteOpenMode.ReadOnly, Pooling = false }.ToString());
        conn.Open();
        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT id FROM marker";
        return cmd.ExecuteScalar() is long id ? id : 0;
    }

    private static string ReadEntry(ZipArchive archive, string entryName)
    {
        using var entry = archive.GetEntry(entryName)!.Open();
        using var reader = new StreamReader(entry);
        return reader.ReadToEnd();
    }

    private static byte[] CreateSqliteDatabase(int? version = null)
    {
        var path = Path.Combine(Path.GetTempPath(), $"tsundoku_restore_src_{Guid.NewGuid():N}.db");
        try
        {
            using (var conn = new SqliteConnection($"Data Source={path};Pooling=False"))
            {
                conn.Open();
                SqliteSchemaInitializer.InitializeAsync(conn, applyJournalMode: false).GetAwaiter().GetResult();
                using var cmd = conn.CreateCommand();
                cmd.CommandText = "CREATE TABLE marker(id INTEGER); INSERT INTO marker VALUES (1);";
                cmd.ExecuteNonQuery();
                if (version is not null)
                {
                    cmd.CommandText = $"PRAGMA user_version = {version};";
                    cmd.ExecuteNonQuery();
                }
            }
            return File.ReadAllBytes(path);
        }
        finally
        {
            if (File.Exists(path))
            {
                File.Delete(path);
            }
        }
    }

    private static byte[] BuildZip(params (string Name, byte[] Data)[] entries)
    {
        using var stream = new MemoryStream();
        using (var zip = new ZipArchive(stream, ZipArchiveMode.Create, leaveOpen: true))
        {
            foreach (var (name, data) in entries)
            {
                var entry = zip.CreateEntry(name);
                using var entryStream = entry.Open();
                entryStream.Write(data);
            }
        }
        return stream.ToArray();
    }

}
