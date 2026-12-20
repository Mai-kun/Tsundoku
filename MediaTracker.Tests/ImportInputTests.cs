using System.IO.Compression;
using System.Net;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.Import.Parsers;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class ImportInputTests
{
    private static ImportMediaHandler Handler(AppDbContext db, IHttpClientFactory? clients = null) =>
        new(db, clients!, new ConfigurationBuilder().Build(), Options.Create(new ExternalApiOptions()));

    [Fact]
    public void SteamJsonHelpDescribesBothOwnedGamesEnvelopes()
    {
        const string games = """{"games":[{"appid":42,"name":"A Game","playtime_forever":180}]}""";
        foreach (var json in new[] { games, "{\"response\":" + games + "}" })
        {
            var item = Assert.Single(SteamLibraryParser.Parse(json));
            Assert.Equal("42", item.ExternalId);
            Assert.Equal("A Game", item.Title);
            Assert.Equal(180, item.PlaytimeMinutes);
        }
    }

    [Fact]
    public async Task ValidateUploadAndDecompressedBytesBeforeParsing()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var handler = Handler(db);
        using var input = new MemoryStream();
        ImportFileRequest Form(long length) => new(new FormFile(input, 0, length, "file", "list.xml.gz"), "mal");
        await Assert.ThrowsAsync<FormatException>(() => handler.PreviewFileAsync(Form(0), default));
        await Assert.ThrowsAsync<FormatException>(() => handler.ImportFileAsync(Form(ImportInput.MaximumInputBytes + 1), default));
        using (var gzip = new GZipStream(input, CompressionLevel.Fastest, leaveOpen: true))
        {
            var block = new byte[8192];
            for (var i = 0; i <= ImportInput.MaximumInputBytes; i += block.Length)
                gzip.Write(block);
        }
        var error = await Assert.ThrowsAsync<FormatException>(() => handler.PreviewFileAsync(Form(input.Length), default));
        Assert.Contains("decompressed", error.Message);
        Assert.Empty(await db.LoadAllMediaItemsAsync());
    }

    [Fact]
    public async Task EnforceActualByteCountWhenUploadMetadataUnderreports()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var upload = new ImportFileRequest(new UnderreportedFile(), "goodreads");
        var error = await Assert.ThrowsAsync<FormatException>(() => Handler(db).PreviewFileAsync(upload, default));
        Assert.Contains("25 MB", error.Message);
    }

    private sealed class UnderreportedFile() : FormFile(Stream.Null, 0, 1, "file", "books.csv"), IFormFile
    {
        Stream IFormFile.OpenReadStream() => new MemoryStream(new byte[ImportInput.MaximumInputBytes + 1]);
    }

    [Theory]
    [InlineData("goodreads", "books.csv", """
        Book Id,Title,Author,My Rating,Number of Pages,Exclusive Shelf
        42,"Title, One",Writer,4,300,read
        """, "Title, One", "book", 300)]
    [InlineData("letterboxd", "diary.csv", """
        Date,Name,Year,Letterboxd URI,Rating,Rewatch,Tags,Watched Date
        2025-02-01,Film,2024,https://boxd.it/42,4,No,,2025-01-31
        """, "Film", "movie", null)]
    [InlineData("mal", "animelist.xml.gz", """
        <myanimelist><anime><series_animedb_id>42</series_animedb_id><series_title>Series</series_title>
        <series_episodes>12</series_episodes><my_status>Completed</my_status><my_score>8</my_score>
        <my_watched_episodes>12</my_watched_episodes></anime></myanimelist>
        """, "Series", "anime", 12)]
    [InlineData("mal", "mangalist.xml", """
        <myanimelist><manga><manga_mangadb_id>42</manga_mangadb_id><manga_title>Comic</manga_title>
        <manga_chapters>24</manga_chapters><my_status>Completed</my_status><my_score>8</my_score>
        <my_read_chapters>24</my_read_chapters></manga></myanimelist>
        """, "Comic", "manga", 24)]
    [InlineData("mal", "anime.json", """
        {"data":[{"node":{"id":42,"title":"Series","num_episodes":12},
         "list_status":{"status":"completed","num_episodes_watched":12,"score":8}}]}
        """, "Series", "anime", 12)]
    [InlineData("shikimori", "list.json", """
        [{"target_title":"Comic","target_title_ru":"Манга","target_type":"Manga","target_id":42,
          "status":"completed","score":8,"chapters":10,"volumes":2}]
        """, "Манга", "manga", null)]
    [InlineData("shikimori", "anime.xml", """
        <myanimelist><anime><series_animedb_id>42</series_animedb_id><series_title>Series</series_title>
        <series_episodes>12</series_episodes><my_status>2</my_status><my_score>8</my_score></anime></myanimelist>
        """, "Series", "anime", 12)]
    public async Task OfflineProviderUploadPreviewsBeforeCommit(
        string provider, string filename, string content, string title, string type, int? total)
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        using var file = new MemoryStream();
        var bytes = System.Text.Encoding.UTF8.GetBytes(content);
        if (filename.EndsWith(".gz", StringComparison.Ordinal))
        {
            using var gzip = new GZipStream(file, CompressionMode.Compress, leaveOpen: true);
            gzip.Write(bytes);
        }
        else file.Write(bytes);
        var handler = Handler(db);
        var request = new ImportFileRequest(new FormFile(file, 0, file.Length, "file", filename), provider);
        var response = await handler.PreviewFileAsync(request, default);
        Assert.True(response.TryGetValue(out var preview));
        var item = Assert.Single(preview.Items);
        Assert.Equal((provider, type, title), (item.SourceProvider, item.Type, item.Title));
        Assert.Equal(total, item.TotalCount);
        Assert.Equal(MediaStatus.Completed, item.Status);
        Assert.Equal(8, item.Score);
        Assert.Equal(provider == "letterboxd" ? "https://boxd.it/42" : "42", item.ExternalId);
        Assert.Empty(await db.LoadAllMediaItemsAsync());
        var result = await handler.CommitAsync(new([item]), default);
        Assert.Equal(1, result.ImportedCount);
        Assert.Equal(title, Assert.Single(await db.LoadAllMediaItemsAsync()).Title);
    }

    [Theory]
    [InlineData("mal", "<myanimelist>")]
    [InlineData("mal", """{"data":[{"node":null}]}""")]
    [InlineData("shikimori", "[null]")]
    [InlineData("mal", "<!DOCTYPE a [<!ENTITY foo 'abc'>]><myanimelist/>")]
    [InlineData("custom", "[{")]
    public async Task RejectMalformedDocuments(string provider, string payload)
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        await Assert.ThrowsAsync<FormatException>(() => Handler(db).PreviewAsync(new(provider, Content: payload), default));
    }

    [Fact]
    public async Task CustomFileCountsLogicalCsvRecordsAndCommitsOnlyAcceptedSelection()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var handler = Handler(db);
        using var file = new MemoryStream("""
            название,тип,заметки
            Книга,книга,"one
            two"
            ,игра,missing
            Other,unknown,
            ,,
            Movie,film,
            """u8.ToArray());
        var request = new ImportFileRequest(new FormFile(file, 0, file.Length, "file", "list.csv"), "custom");
        var response = await handler.PreviewFileAsync(request, default);
        Assert.True(response.TryGetValue(out var preview));
        var report = Assert.IsType<ImportFileReportDto>(preview.FileReport);
        Assert.Equal(("csv", 5, 2, 3), (report.Format, report.SourceCount, report.AcceptedCount, report.RejectedCount));
        Assert.Equal([new ImportRejectedRowDto(2, "missingTitle"), new(3, "unknownType"), new(4, "missingTitle")],
            report.RejectedRows);
        Assert.Equal(2, preview.TotalCount);
        Assert.Empty(await db.LoadAllMediaItemsAsync());
        var result = await handler.CommitAsync(new([preview.Items[1]], TotalPreviewCount: preview.TotalCount), default);
        Assert.Equal(2, result.TotalFound);
        Assert.Equal("Movie", Assert.Single(await db.LoadAllMediaItemsAsync()).Title);
    }

    [Fact]
    public async Task CustomJsonIndexesIncludeNonObjectsAndReportPrecedesFilters()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var result = await Handler(db).PreviewAsync(new("custom", Content: """
            {"items":[null,{"type":"book","title":"Valid"},{"title":"Unknown"},{"type":"movie"}]}
            """, SelectedLists: ["other"]), default);
        Assert.True(result.TryGetValue(out var preview));
        Assert.Empty(preview.Items);
        var report = Assert.IsType<ImportFileReportDto>(preview.FileReport);
        Assert.Equal(("json", 4, 1, 3), (report.Format, report.SourceCount, report.AcceptedCount, report.RejectedCount));
        Assert.Equal([new ImportRejectedRowDto(0, "invalidRecord"), new(2, "unknownType"), new(3, "missingTitle")],
            report.RejectedRows);
    }

    [Fact]
    public async Task WhollyRejectedCustomFileLimitsDetailsButCountsEveryRecord()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var content = "title,type\n" + string.Concat(Enumerable.Repeat(",book\n", 70));
        var result = await Handler(db).PreviewAsync(new("custom", Content: content), default);
        Assert.True(result.TryGetValue(out var preview));
        Assert.Empty(preview.Items);
        var report = Assert.IsType<ImportFileReportDto>(preview.FileReport);
        Assert.Equal(70, report.RejectedCount);
        Assert.Equal(50, report.RejectedRows.Count);
        Assert.Empty(await db.LoadAllMediaItemsAsync());
    }

    [Fact]
    public async Task CsvQuotesAndRepeatedRowsPreserveStablePreviewSelection()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var handler = Handler(db);
        var request = new ImportPreviewRequest(" GoodReads ", Content: """"
            Title,Author,Number of Pages,Book Id
            "A, ""B""",A,70,42
            "A, ""B""",A,70,42
            """");
        var first = await handler.PreviewAsync(request, default);
        var second = await handler.PreviewAsync(request, default);
        Assert.True(first.TryGetValue(out var a));
        Assert.True(second.TryGetValue(out var b));
        Assert.Equal("A, \"B\"", a.Items[0].Title);
        Assert.Equal(2, a.Items.Select(i => i.PreviewId).Distinct().Count());
        Assert.Equal(a.Items.Select(i => i.PreviewId), b.Items.Select(i => i.PreviewId));
        Assert.Empty(await db.LoadAllMediaItemsAsync());
        var result = await handler.CommitAsync(new([a.Items[1]]), default);
        Assert.Equal(1, result.ImportedCount);
    }

    [Fact]
    public void GuardSparseCsvExpansionAndStopCancelledParsingAndIndexing()
    {
        var header = string.Join(',', Enumerable.Range(1, 2000));
        Assert.Throws<FormatException>(() => GoodreadsCsvParser.Parse(header + string.Concat(Enumerable.Repeat("\nx", 2000))));
        var cancelled = new CancellationToken(canceled: true);
        Assert.Throws<OperationCanceledException>(() => GoodreadsCsvParser.Parse("Title\nTest", cancelled));
        Assert.Throws<OperationCanceledException>(() => LibraryDuplicateDetector.BuildIndex([new Book { Title = "Test", Author = "Author" }], cancelled));
    }

    [Fact]
    public async Task RejectOversizedProviderResponseBeforeBuffering()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        using var http = new OversizedProvider();
        await Assert.ThrowsAsync<HttpRequestException>(() =>
            Handler(db, http).PreviewAsync(new("mal", Username: "fixture"), default));
    }

    private sealed class OversizedProvider : HttpMessageHandler, IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(this, disposeHandler: false);

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct) =>
            Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = new OversizedBody() });
    }

    private sealed class OversizedBody : HttpContent
    {
        protected override bool TryComputeLength(out long length)
        {
            length = ImportInput.MaximumInputBytes + 1;
            return true;
        }

        protected override Task SerializeToStreamAsync(Stream stream, TransportContext? context) =>
            throw new InvalidOperationException("The declared oversized body should never be read.");
    }
}
