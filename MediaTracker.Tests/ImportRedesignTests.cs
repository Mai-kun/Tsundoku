using System.Net;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.Import.Parsers;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

public class ImportRedesignTests : IClassFixture<CustomWebApplicationFactory>
{
    private readonly CustomWebApplicationFactory _factory;
    private readonly HttpClient _client;
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public ImportRedesignTests(CustomWebApplicationFactory factory)
    {
        _factory = factory;
        _client = factory.CreateClient();
    }

    [Fact]
    public async Task Anixart_ExportPreviewGroupsTitlesByViewingStatus()
    {
        using var form = new MultipartFormDataContent();
        form.Add(new StringContent("anixart"), "provider");
        form.Add(new StringContent("planned"), "customFolderStatus");
        form.Add(new StringContent("true"), "createCustomLists");
        form.Add(new StringContent("\uFEFF" + AnixartCsvParserTests.ExportCsv, Encoding.UTF8, "text/csv"),
            "file", "FullAnixart_Bookmarks.csv");

        var res = await _client.PostAsync("/api/media/import/preview", form);
        res.StatusCode.Should().Be(HttpStatusCode.OK);

        var preview = await res.Content.ReadFromJsonAsync<ImportPreviewResponseDto>(JsonOptions);
        preview.Should().NotBeNull();
        preview!.TotalCount.Should().Be(7);
        preview.CountsByList.Should().BeEquivalentTo(new Dictionary<string, int>
        {
            ["В планах"] = 3,
            ["Смотрю"] = 1,
            ["Просмотрено"] = 2,
            ["Отложено"] = 1,
        });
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
    [Trait("Category", "LiveExternal")]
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

    [Fact]
    public async Task SteamPlaytime_PreservesMinutesWithoutDoubleDivisionAndSavesExactHours()
    {
        const string ownedGamesJson = """
        {
          "response": {
            "games": [
              { "appid": 381210, "name": "Dead by Daylight", "playtime_forever": 86400 },
              { "appid": 588650, "name": "Dead Cells", "playtime_forever": 7200 },
              { "appid": 999999, "name": "Short Session", "playtime_forever": 6 }
            ]
          }
        }
        """;

        var parsed = SteamLibraryParser.Parse(ownedGamesJson);
        parsed.Should().HaveCount(3);

        var dbd = parsed.Single(g => g.Title == "Dead by Daylight");
        dbd.PlaytimeMinutes.Should().Be(86400);
        dbd.CurrentProgress.Should().Be(1440);

        var cells = parsed.Single(g => g.Title == "Dead Cells");
        cells.PlaytimeMinutes.Should().Be(7200);
        cells.CurrentProgress.Should().Be(120);

        var shortSession = parsed.Single(g => g.Title == "Short Session");
        shortSession.PlaytimeMinutes.Should().Be(6);
        shortSession.CurrentProgress.Should().Be(0);

        var uniqueTitle = $"Dead by Daylight {Guid.NewGuid():N}";
        var commitItem = dbd with { Title = uniqueTitle, ExternalId = $"steam-test-{Guid.NewGuid():N}" };
        var commitRes = await _client.PostAsJsonAsync(
            "/api/media/import/commit",
            new ImportCommitRequest([commitItem], SkipDuplicates: true),
            JsonOptions);
        commitRes.StatusCode.Should().Be(HttpStatusCode.OK);

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var saved = (await db.LoadAllMediaItemsAsync())
            .OfType<VideoGame>()
            .Single(g => g.Title == uniqueTitle);
        saved.HoursPlayed.Should().Be(1440);
    }

    [Fact]
    public async Task SteamLastPlayed_SurvivesDuplicateImportsAndLocalActivity()
    {
        const string gamesJson = """
        { "response": { "games": [
          { "appid": 10, "name": "Zeta Played", "playtime_forever": 120, "rtime_last_played": 1740787200 },
          { "appid": 20, "name": "Alpha Zero", "playtime_forever": 120, "rtime_last_played": 0 },
          { "appid": 30, "name": "Beta Missing", "playtime_forever": 120 }
        ] } }
        """;
        var prefix = $"Steam dates {Guid.NewGuid():N}";
        var games = SteamLibraryParser.Parse(gamesJson).Select(item => item with
        {
            Title = $"{prefix} {item.Title}",
            ExternalId = $"{prefix}-{item.ExternalId}",
        }).ToList();
        var url = $"/api/media?search={Uri.EscapeDataString(prefix)}&sortBy=completedAt&sortOrder=desc";

        async Task CommitAsync(List<ParsedMediaItemDto> items, List<ParsedMediaItemDto>? skipped = null)
        {
            using var response = await _client.PostAsJsonAsync("/api/media/import/commit",
                new ImportCommitRequest(items, SkipDuplicates: true, SkippedItems: skipped), JsonOptions);
            response.EnsureSuccessStatusCode();
        }

        await CommitAsync(games);
        using var before = JsonDocument.Parse(await _client.GetStringAsync(url));
        before.RootElement[0].GetProperty("steamLastPlayedAt").GetDateTime().Should().Be(
            new DateTime(2025, 3, 1, 0, 0, 0, DateTimeKind.Utc));
        var parsedUpdate = SteamLibraryParser.Parse(gamesJson.Replace("1740787200", "1743465600"));
        // The two-stage import must receive the new timestamp from the parser, including on duplicates.
        await CommitAsync([parsedUpdate[0] with { Title = games[0].Title, ExternalId = games[0].ExternalId }]);
        var skippedUpdate = SteamLibraryParser.Parse(gamesJson.Replace("1740787200", "1746057600"))[0];
        await CommitAsync([], [skippedUpdate with { Title = games[0].Title, ExternalId = games[0].ExternalId }]);
        await CommitAsync([games[1] with { Title = games[0].Title, ExternalId = games[0].ExternalId }]);

        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var saved = (await db.LoadAllMediaItemsAsync()).OfType<VideoGame>()
            .Where(item => item.Title.StartsWith(prefix, StringComparison.Ordinal)).ToArray();
        saved.Should().HaveCount(3);
        foreach (var item in saved)
        {
            item.FinishedAt.Should().BeNull();
            item.LastActivityAt = new DateTime(2026, 1, 1, 0, 0, 0, DateTimeKind.Utc);
            await db.UpdateMediaItemAsync(item);
        }

        using var page = JsonDocument.Parse(await _client.GetStringAsync(url));
        var rows = page.RootElement.EnumerateArray().ToArray();
        rows.Select(row => row.GetProperty("title").GetString()).Should().Equal(games.Select(item => item.Title));
        var lastPlayed = rows[0].GetProperty("steamLastPlayedAt").GetDateTime();
        lastPlayed.Should().Be(new DateTime(2025, 5, 1, 0, 0, 0, DateTimeKind.Utc));
        lastPlayed.Kind.Should().Be(DateTimeKind.Utc);
        foreach (var row in rows.Skip(1))
            (row.TryGetProperty("steamLastPlayedAt", out var date) && date.ValueKind != JsonValueKind.Null).Should().BeFalse();
    }

    [Fact]
    public void SteamMissingCollectionGames_RecoverFromLocalConfigAndManifestAndPrioritizeStatusCollections()
    {
        // App 3862670 is in BOTH "Избранное" (listed first) and "Пройдено":
        // "Пройдено" must win so completed games aren't stolen by "Избранное".
        // App 1426210 (It Takes Two Friend's Pass) is missing from GetOwnedGames.
        const string cloudJson = """
        [
          ["user-collections.favorite", { "value": "{\"id\":\"favorite\",\"name\":\"Избранное\",\"added\":[3862670,72850]}" }],
          ["user-collections.from-tag-Пройдено", { "value": "{\"id\":\"from-tag-Пройдено\",\"name\":\"Пройдено\",\"added\":[3862670,1426210]}" }],
          ["user-collections.uc-deleted", { "is_deleted": true, "value": "{\"id\":\"uc-deleted\",\"name\":\"Удалённая\",\"added\":[999]}" }]
        ]
        """;

        var collections = SteamCollectionReader.ParseCloudStorageJson(cloudJson);
        collections.Should().ContainKey("3862670").WhoseValue.Should().Be("Пройдено");
        collections.Should().ContainKey("72850").WhoseValue.Should().Be("Избранное");
        collections.Should().ContainKey("1426210").WhoseValue.Should().Be("Пройдено");
        collections.Should().NotContainKey("999");

        const string localConfigVdf = """
        "UserLocalConfigStore"
        {
            "Software"
            {
                "Valve"
                {
                    "Steam"
                    {
                        "apps"
                        {
                            "1426210"
                            {
                                "LastPlayed"		"1795972831"
                                "Playtime2wks"		"680"
                                "Playtime"		"818"
                            }
                            "3862670"
                            {
                                "LastPlayed"		"1773184069"
                                "Playtime"		"186"
                            }
                        }
                    }
                }
            }
            "apps"
            {
                "1426210"
                {
                    "Playtime"		"999999"
                }
            }
        }
        """;

        var localStats = SteamCollectionReader.ParseLocalConfigVdf(localConfigVdf);
        localStats.Should().ContainKey("1426210");
        localStats["1426210"].PlaytimeMinutes.Should().Be(818);
        localStats["1426210"].Playtime2WeeksMinutes.Should().Be(680);
        localStats["1426210"].LastPlayedUtc.Should().Be(DateTimeOffset.FromUnixTimeSeconds(1795972831).UtcDateTime);

        const string manifestAcf = """
        "AppState"
        {
            "appid"		"1426210"
            "name"		"It Takes Two Friend's Pass"
        }
        """;
        SteamCollectionReader.ParseAppManifestName(manifestAcf).Should().Be("It Takes Two Friend's Pass");

        const string libraryFoldersVdf = """
        "libraryfolders"
        {
            "0"
            {
                "path"		"C:\\Program Files (x86)\\Steam"
            }
            "1"
            {
                "path"		"H:\\SteamLibrary"
            }
        }
        """;
        SteamCollectionReader.ParseLibraryFoldersVdf(libraryFoldersVdf).Should().BeEquivalentTo(
            [@"C:\Program Files (x86)\Steam", @"H:\SteamLibrary"]);

        const string ownedGamesJson = """
        {
          "response": {
            "games": [
              { "appid": 3862670, "name": "Shelldiver", "playtime_forever": 186 },
              { "appid": 72850, "name": "Skyrim", "playtime_forever": 3600 }
            ]
          }
        }
        """;

        var resolvedNames = new Dictionary<string, string>
        {
            ["1426210"] = "It Takes Two Friend's Pass"
        };

        var games = SteamLibraryParser.Parse(
            ownedGamesJson,
            minPlaytimeMinutes: 0,
            collectionsByAppId: collections,
            localAppStats: localStats,
            resolvedNamesByAppId: resolvedNames,
            includeMissingCollectionApps: true);

        games.Should().HaveCount(3);
        var itTakesTwo = games.Single(g => g.ExternalId == "1426210");
        itTakesTwo.Title.Should().Be("It Takes Two Friend's Pass");
        itTakesTwo.SourceListName.Should().Be("Пройдено");
        itTakesTwo.Status.Should().Be(MediaStatus.Completed);
        itTakesTwo.PlaytimeMinutes.Should().Be(818);
        itTakesTwo.CurrentProgress.Should().Be(14);
        itTakesTwo.UpdatedAt.Should().Be(DateTimeOffset.FromUnixTimeSeconds(1795972831).UtcDateTime);
        itTakesTwo.CoverUrl.Should().Be("https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/1426210/library_600x900.jpg");

        var shelldiver = games.Single(g => g.ExternalId == "3862670");
        shelldiver.SourceListName.Should().Be("Пройдено");
        shelldiver.Status.Should().Be(MediaStatus.Completed);
    }

    [Fact]
    public void SteamLocalFiles_KeepEveryCompletedGameIncludingItTakesTwo()
    {
        const string steamId64 = "76561197960265729";
        var root = Directory.CreateTempSubdirectory("tsundoku-steam-test-");
        try
        {
            var config = Path.Combine(root.FullName, "userdata", "1", "config");
            var cloud = Directory.CreateDirectory(Path.Combine(config, "cloudstorage"));
            var appIds = Enumerable.Range(100, 64).Concat([1426210, 3862670]).ToArray();
            var collection = JsonSerializer.Serialize(new { id = "completed", name = "Пройдено", added = appIds });
            var storedCollections = new object[][] { ["user-collections.completed", new { value = collection }] };
            File.WriteAllText(Path.Combine(cloud.FullName, "cloud-storage-namespace-1.json"),
                JsonSerializer.Serialize(storedCollections));
            File.WriteAllText(Path.Combine(config, "localconfig.vdf"), """
                "UserLocalConfigStore"
                {
                    "Software" { "Valve" { "Steam" { "apps" { "1426210" { "Playtime" "818" } } } } }
                }
                """);

            var localData = SteamCollectionReader.ReadLocalAccountData(root.FullName, steamId64);
            var completedIds = localData.CollectionsByAppId
                .Where(entry => entry.Value == "Пройдено")
                .Select(entry => int.Parse(entry.Key));
            completedIds.Should().BeEquivalentTo(appIds);
            localData.AppStatsByAppId.Should().ContainKey("1426210");
            localData.AppStatsByAppId["1426210"].PlaytimeMinutes.Should().Be(818);
        }
        finally
        {
            root.Delete(recursive: true);
        }
    }
}
