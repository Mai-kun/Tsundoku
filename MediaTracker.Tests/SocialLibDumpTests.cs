using System.Text;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.Import.Parsers;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class SocialLibDumpTests : IDisposable
{
    private readonly DirectoryInfo _root = Directory.CreateTempSubdirectory("tsundoku-dump-test-");

    [Fact]
    public async Task OnlySuccessfulImportsPublishReimportableBookmarksWithoutCredentials()
    {
        using var paths = new AppPaths(_root.FullName, hasExplicitDataDir: true, isDevSandbox: false);
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var handler = new ImportMediaHandler(db, null!, new ConfigurationBuilder().Build(),
            Options.Create(new ExternalApiOptions()), appPaths: paths);
        var bytes = Encoding.UTF8.GetBytes("""
            [{"media":{"rus_name":"Synthetic","site_id":5,"slug_url":"id-1","chap_count":12,
             "cover_url":"https://example.test/a.jpg?token=private","authorization":"private"},
             "status_id":1,"item":{"number":4,"rating":8},"notes":"private","bearerToken":"private",
             "user":{"email":"private@example.test"}}]
            """);
        using var stream = new MemoryStream(bytes);
        var upload = new ImportFileRequest(new FormFile(stream, 0, bytes.Length, "file", "source.json"), "animelib");
        await Assert.ThrowsAsync<FormatException>(() =>
            handler.ImportFileAsync(upload with { TargetListId = Guid.NewGuid() }, default));
        Assert.Null(SocialLibDumps.Find(_root.FullName));

        var result = await handler.ImportFileAsync(upload, default);
        Assert.Equal(1, result.ImportedCount);
        var file = SocialLibDumps.Find(_root.FullName, Assert.IsType<string>(result.DumpFileName));
        Assert.NotNull(file);
        Assert.Equal($"/api/media/import/dump/{file.Name}", result.DumpUrl);
        Assert.Equal(file.Name, SocialLibDumps.Find(_root.FullName)?.Name);
        var json = await File.ReadAllTextAsync(file.FullName);
        Assert.DoesNotContain("private", json);
        var bookmark = Assert.Single(MangalibParser.Parse(json));
        Assert.Equal("AnimeLib", bookmark.ExternalSource);
        Assert.Equal("id-1", bookmark.ExternalId);
        Assert.Equal(4, bookmark.CurrentProgress);
        Assert.Equal(8, bookmark.Score);
        Assert.Equal(MediaStatus.InProgress, bookmark.Status);
    }

    [Fact]
    public void ExpireOnlyManagedFilesAndRecoverAbandonedStagingFiles()
    {
        ParsedMediaItemDto[] items = [new("Synthetic", "book", MediaStatus.Planned)];
        var root = _root.FullName;
        var name = SocialLibDumps.Save(root, items, default)!;
        var saved = SocialLibDumps.Find(root, name)!;
        var managed = saved.Directory!;
        var legacy = Path.Combine(root, "imports", "tsundoku-sociallib-20200101-000000.json");
        var unknown = Path.Combine(managed.FullName, "tsundoku-sociallib-personal.json");
        var stale = Path.Combine(managed.FullName, $"tsundoku-sociallib-{Guid.NewGuid():N}.json.tmp");
        foreach (var path in new[] { legacy, unknown, stale }) File.WriteAllText(path, "[]");
        File.SetLastWriteTimeUtc(saved.FullName, DateTime.UtcNow.AddDays(-8));
        Assert.Null(SocialLibDumps.Find(root, name));
        Assert.False(File.Exists(saved.FullName));
        Assert.False(File.Exists(stale));
        Assert.True(File.Exists(unknown));
        Assert.Equal(legacy, SocialLibDumps.Find(root, Path.GetFileName(legacy))?.FullName);

        var names = Enumerable.Range(0, SocialLibDumps.Limit + 2)
            .Select(_ => SocialLibDumps.Save(root, items, default)).ToArray();
        Assert.Equal(names.Length, names.Distinct().Count());
        Assert.Equal(SocialLibDumps.Limit, names.Count(n => SocialLibDumps.Find(root, n) != null));
        Assert.True(File.Exists(legacy));
        Assert.True(File.Exists(unknown));
        Assert.Null(SocialLibDumps.Save(root, items, new CancellationToken(canceled: true)));
        Assert.Empty(managed.EnumerateFiles("*.tmp"));
    }

    [Fact]
    public void UnavailableDirectoryDoesNotOverwriteExistingFile()
    {
        var source = Path.Combine(_root.FullName, "imports");
        File.WriteAllText(source, "source");
        Assert.Null(SocialLibDumps.Save(_root.FullName, [new("Synthetic", "book", MediaStatus.Planned)], default));
        Assert.Equal("source", File.ReadAllText(source));
    }

    public void Dispose() => _root.Delete(recursive: true);
}
