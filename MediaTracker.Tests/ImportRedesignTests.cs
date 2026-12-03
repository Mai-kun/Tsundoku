using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.Import.Parsers;
using Xunit;

namespace MediaTracker.Tests;

public class ImportRedesignTests : IClassFixture<CustomWebApplicationFactory>
{
    private readonly HttpClient _client;
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public ImportRedesignTests(CustomWebApplicationFactory factory)
    {
        _client = factory.CreateClient();
    }

    [Fact]
    public async Task Anixart_RealCsvFile_ParsesAndPreviewsWithOriginalListNames()
    {
        const string path = @"C:\Users\Admin\Downloads\Anixart_Bookmarks_04.12.2026.csv";
        if (!File.Exists(path)) return;

        var csv = await File.ReadAllTextAsync(path, Encoding.UTF8);
        var parsed = AnixartCsvParser.Parse(csv, unwatchingStatus: MediaStatus.Planned, createFavoritesList: true);

        parsed.Should().NotBeEmpty();
        parsed.Should().Contain(i => i.Score == 6, "scores like '3 из 5' should be scaled to 6/10");
        parsed.Should().Contain(i => i.SourceListName == "Просмотрено");

        using var form = new MultipartFormDataContent();
        form.Add(new StringContent("anixart"), "provider");
        var fileContent = new ByteArrayContent(Encoding.UTF8.GetBytes(csv));
        fileContent.Headers.ContentType = MediaTypeHeaderValue.Parse("text/csv");
        form.Add(fileContent, "file", "Anixart_Bookmarks_04.12.2026.csv");

        var res = await _client.PostAsync("/api/media/import/preview", form);
        res.StatusCode.Should().Be(HttpStatusCode.OK);

        var preview = await res.Content.ReadFromJsonAsync<ImportPreviewResponseDto>(JsonOptions);
        preview.Should().NotBeNull();
        preview!.TotalCount.Should().BeGreaterThan(500);
        preview.CountsByList.Should().ContainKey("Просмотрено");
    }

    [Fact]
    public void AniListImportParser_MapsFormatsAndPreservesRealListNames()
    {
        const string graphQlJson = """
        {
          "data": {
            "MediaListCollection": {
              "lists": [
                {
                  "name": "Completed Manga",
                  "isCustomList": false,
                  "entries": [
                    { "status": "COMPLETED", "score": 9, "progress": 100, "media": { "id": 1, "type": "MANGA", "format": "MANGA", "title": { "romaji": "Manga A" } } }
                  ]
                },
                {
                  "name": "Completed Novel",
                  "isCustomList": false,
                  "entries": [
                    { "status": "COMPLETED", "score": 10, "progress": 12, "media": { "id": 2, "type": "MANGA", "format": "NOVEL", "title": { "romaji": "Novel B" } } }
                  ]
                },
                {
                  "name": "Completed One-Shot",
                  "isCustomList": false,
                  "entries": [
                    { "status": "COMPLETED", "score": 8, "progress": 1, "media": { "id": 3, "type": "MANGA", "format": "ONE_SHOT", "title": { "romaji": "OneShot C" } } }
                  ]
                },
                {
                  "name": "Reading",
                  "isCustomList": false,
                  "entries": [
                    { "status": "CURRENT", "score": 0, "progress": 5, "media": { "id": 4, "type": "MANGA", "format": "MANGA", "title": { "romaji": "Reading D" } } }
                  ]
                }
              ]
            }
          }
        }
        """;

        var items = AniListImportParser.Parse(graphQlJson, mangaFile: true);
        items.Should().HaveCount(4);

        items[0].Type.Should().Be("manga");
        items[0].SourceListName.Should().Be("Completed Manga");

        items[1].Type.Should().Be("book");
        items[1].SourceListName.Should().Be("Completed Novel");

        items[2].Type.Should().Be("manga");
        items[2].SourceListName.Should().Be("Completed One-Shot");

        items[3].Type.Should().Be("manga");
        items[3].SourceListName.Should().Be("Reading");
    }

    [Fact]
    public async Task AniListPreview_For4svfox_ReturnsRealListsWithoutError()
    {
        var res = await _client.PostAsJsonAsync("/api/media/import/preview", new ImportPreviewRequest(
            Provider: "anilist",
            Username: "4svfox"));

        res.StatusCode.Should().Be(HttpStatusCode.OK);
        var preview = await res.Content.ReadFromJsonAsync<ImportPreviewResponseDto>(JsonOptions);
        preview.Should().NotBeNull();
        preview!.TotalCount.Should().BeGreaterThan(0);
        preview.CountsByList.Should().ContainKey("Completed Manga");
        preview.CountsByList.Should().ContainKey("Completed One-Shot");
    }

    [Theory]
    [InlineData("76561198000000000", "76561198000000000", null)]
    [InlineData("https://steamcommunity.com/profiles/76561198000000000/", "76561198000000000", null)]
    [InlineData("https://steamcommunity.com/id/4svfox/", null, "4svfox")]
    [InlineData("steamcommunity.com/id/4svfox", null, "4svfox")]
    [InlineData("4svfox", null, "4svfox")]
    public void SteamInputParser_ExtractsSteamId64OrVanity(string input, string? expectedId, string? expectedVanity)
    {
        var (id, vanity) = ImportMediaHandler.ParseSteamInput(input);
        id.Should().Be(expectedId);
        vanity.Should().Be(expectedVanity);
    }

    [Fact]
    public void SteamCollectionsAndPlaytimeGrouping_WorkCorrectly()
    {
        const string cloudJson = """
        [
          ["user-collections.uc-1", { "value": "{\"id\":\"uc-1\",\"name\":\"Любимые RPG\",\"added\":[10,20]}" }],
          ["user-collections.uc-deleted", { "is_deleted": true, "value": "{\"id\":\"uc-deleted\",\"name\":\"Deleted\",\"added\":[30]}" }]
        ]
        """;

        var collections = SteamCollectionReader.ParseCloudStorageJson(cloudJson);
        collections.Should().ContainKey("10").WhoseValue.Should().Be("Любимые RPG");
        collections.Should().NotContainKey("30");

        const string ownedGamesJson = """
        {
          "response": {
            "games": [
              { "appid": 10, "name": "Witcher 3", "playtime_forever": 1200 },
              { "appid": 30, "name": "Hades II", "playtime_forever": 300, "playtime_2weeks": 120 },
              { "appid": 40, "name": "Portal 2", "playtime_forever": 500 },
              { "appid": 50, "name": "Backlog Game", "playtime_forever": 0 }
            ]
          }
        }
        """;

        var games = SteamLibraryParser.Parse(ownedGamesJson, minPlaytimeMinutes: 0, collectionsByAppId: collections);
        games.Should().HaveCount(4);
        games.Single(g => g.Title == "Witcher 3").SourceListName.Should().Be("Любимые RPG");
        games.Single(g => g.Title == "Hades II").SourceListName.Should().Be("Недавно запускались");
        games.Single(g => g.Title == "Portal 2").SourceListName.Should().Be("Играл");
        games.Single(g => g.Title == "Backlog Game").SourceListName.Should().Be("Не запускались (0 ч.)");
    }
}
