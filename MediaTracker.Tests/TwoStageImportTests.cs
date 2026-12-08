using System.IO.Compression;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

public class TwoStageImportTests : IClassFixture<CustomWebApplicationFactory>
{
    private readonly CustomWebApplicationFactory _factory;
    private readonly HttpClient _client;
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public TwoStageImportTests(CustomWebApplicationFactory factory)
    {
        _factory = factory;
        _client = factory.CreateClient();
    }

    [Fact]
    public async Task PreviewEndpoint_FileUpload_DetectsExistingAndNewWithoutWritingDb_ThenCommitSavesSelectedOnly()
    {
        // Seed one existing book in DB so IsExistingInLibrary detects it.
        var existingTitle = $"Existing Book {Guid.NewGuid():N}";
        var newTitle1 = $"Selected New Book {Guid.NewGuid():N}";
        var newTitle2 = $"Unchecked New Book {Guid.NewGuid():N}";

        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            db.MediaItems.Add(new Book
            {
                Title = existingTitle,
                Author = "Author A",
                Status = MediaStatus.Completed,
                ExternalId = "gr-1",
                ExternalSource = "goodreads"
            });
            await db.SaveChangesAsync();
        }

        var csv = $"""
            Title,Author,Number of Pages,My Rating,Exclusive Shelf,Book Id
            "{existingTitle}","Author A",300,5,read,gr-1
            "{newTitle1}","Author B",420,4,currently-reading,gr-2
            "{newTitle2}","Author C",150,0,to-read,gr-3
            """;

        using var form = new MultipartFormDataContent();
        form.Add(new StringContent("goodreads"), "provider");
        var fileContent = new ByteArrayContent(Encoding.UTF8.GetBytes(csv));
        fileContent.Headers.ContentType = MediaTypeHeaderValue.Parse("text/csv");
        form.Add(fileContent, "file", "goodreads.csv");

        // 1. Preview
        var previewRes = await _client.PostAsync("/api/media/import/preview", form);
        previewRes.StatusCode.Should().Be(HttpStatusCode.OK);

        var preview = await previewRes.Content.ReadFromJsonAsync<ImportPreviewResponseDto>(JsonOptions);
        preview.Should().NotBeNull();
        preview!.Provider.Should().Be("goodreads");
        preview.TotalCount.Should().Be(3);
        preview.ExistingCount.Should().Be(1);
        preview.NewCount.Should().Be(2);
        preview.Items.Should().HaveCount(3);
        preview.Items.Should().OnlyContain(i => !string.IsNullOrWhiteSpace(i.PreviewId));
        preview.Items.Should().OnlyContain(i => i.SourceProvider == "goodreads" && i.SourceSiteName == "Goodreads");

        var existingPreviewItem = preview.Items.Single(i => i.Title == existingTitle);
        existingPreviewItem.IsExistingInLibrary.Should().BeTrue();
        existingPreviewItem.SourceListName.Should().Be("Прочитано");

        var selectedItem = preview.Items.Single(i => i.Title == newTitle1);
        selectedItem.IsExistingInLibrary.Should().BeFalse();
        selectedItem.SourceListName.Should().Be("Читаю");

        preview.CountsByList.Should().ContainKey("Прочитано").WhoseValue.Should().Be(1);
        preview.CountsByList.Should().ContainKey("Читаю").WhoseValue.Should().Be(1);
        preview.CountsByList.Should().ContainKey("В планах").WhoseValue.Should().Be(1);
        preview.CountsBySite.Should().ContainKey("Goodreads").WhoseValue.Should().Be(3);

        // Verify NOTHING was written to DB during preview!
        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var all = await db.LoadAllMediaItemsAsync();
            all.Should().NotContain(i => i.Title == newTitle1);
            all.Should().NotContain(i => i.Title == newTitle2);
        }

        // 2. Commit ONLY selectedItem (newTitle1)
        var commitRes = await _client.PostAsJsonAsync(
            "/api/media/import/commit",
            new ImportCommitRequest([selectedItem], SkipDuplicates: true),
            JsonOptions);
        commitRes.StatusCode.Should().Be(HttpStatusCode.OK);

        var commitResult = await commitRes.Content.ReadFromJsonAsync<ImportResultDto>(JsonOptions);
        commitResult.Should().NotBeNull();
        commitResult!.ImportedCount.Should().Be(1);

        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var all = await db.LoadAllMediaItemsAsync();
            all.Should().ContainSingle(i => i.Title == newTitle1);
            all.Should().NotContain(i => i.Title == newTitle2);
        }
    }

    [Theory]
    [InlineData("anilist", "anilist.json", """[{"status":"COMPLETED","progress":12,"media":{"id":9001,"type":"ANIME","title":{"romaji":"Test AniList"},"episodes":12}}]""", "AniList", "Просмотрено")]
    [InlineData("mangalib", "mangalib.json", """[{"rus_name":"Тест МангаЛиб","status":4,"site_id":1,"slug_url":"9002--ml"}]""", "MangaLib", "Прочитано")]
    [InlineData("mal", "mal.xml", """<myanimelist><anime><series_animedb_id>9003</series_animedb_id><series_title>Test MAL</series_title><my_status>2</my_status></anime></myanimelist>""", "MyAnimeList", "Просмотрено")]
    [InlineData("shikimori", "shiki.json", """[{"status":"watching","episodes":5,"anime":{"id":9004,"name":"Test Shiki","russian":"Тест Шики","episodes":12}}]""", "Shikimori", "Смотрю")]
    [InlineData("letterboxd", "lb.csv", "Name,Year,Rating,Watched Date,Letterboxd URI\nTest Movie,2024,4.5,2025-01-01,https://boxd.it/1", "Letterboxd", "Просмотрено")]
    [InlineData("steam", "steam.json", """{"response":{"games":[{"appid":9005,"name":"Test Game","playtime_forever":120}]}}""", "Steam", "Играл")]
    [InlineData("anixart", "anixart.csv", "Русское название,Оригинальное название,Статус просмотра,Моя оценка\nТест Аниксарт,Test Anixart,Просмотрено,9", "Anixart", "Просмотрено")]
    [InlineData("custom", "custom.json", """[{"title":"Test Custom","type":"book","status":"planned"}]""", "Custom", "В планах")]
    public async Task PreviewEndpoint_SupportsAllFileProvidersWithListAndSiteMetadata(
        string provider,
        string fileName,
        string content,
        string expectedSite,
        string expectedList)
    {
        using var form = new MultipartFormDataContent();
        form.Add(new StringContent(provider), "provider");
        form.Add(new ByteArrayContent(Encoding.UTF8.GetBytes(content)), "file", fileName);

        var res = await _client.PostAsync("/api/media/import/preview", form);
        res.StatusCode.Should().Be(HttpStatusCode.OK);

        var preview = await res.Content.ReadFromJsonAsync<ImportPreviewResponseDto>(JsonOptions);
        preview.Should().NotBeNull();
        preview!.TotalCount.Should().Be(1);
        preview.Items[0].SourceProvider.Should().Be(provider);
        preview.Items[0].SourceSiteName.Should().Be(expectedSite);
        preview.Items[0].SourceListName.Should().Be(expectedList);
        preview.Items[0].PreviewId.Should().NotBeNullOrWhiteSpace();
    }

    [Fact]
    public async Task PreviewEndpoint_FiltersStatusesInCompressedMyAnimeListExport()
    {
        const string xml = """
            <myanimelist>
              <anime><series_animedb_id>1</series_animedb_id><series_title>Kept</series_title><my_status>2</my_status></anime>
              <anime><series_animedb_id>2</series_animedb_id><series_title>Dropped</series_title><my_status>4</my_status></anime>
            </myanimelist>
            """;
        using var buffer = new MemoryStream();
        using (var gzip = new GZipStream(buffer, CompressionMode.Compress, leaveOpen: true))
        {
            await gzip.WriteAsync(Encoding.UTF8.GetBytes(xml));
        }

        using var form = new MultipartFormDataContent();
        form.Add(new StringContent("mal"), "provider");
        form.Add(new StringContent("1,2,4,6"), "statusIds");
        form.Add(new ByteArrayContent(buffer.ToArray()), "file", "anime.xml.gz");

        using var response = await _client.PostAsync("/api/media/import/preview", form);
        response.StatusCode.Should().Be(HttpStatusCode.OK);
        var preview = await response.Content.ReadFromJsonAsync<ImportPreviewResponseDto>(JsonOptions);
        preview!.Items.Should().ContainSingle().Which.Title.Should().Be("Kept");
    }
}
