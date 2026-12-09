using System.Net;
using System.Text;
using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.Import.Parsers;
using MediaTracker.Server.Features.Media.PendingMatches;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public class LibraryDuplicateDetectorTests : IDisposable
{
    private readonly string _tempDir;

    public LibraryDuplicateDetectorTests()
    {
        _tempDir = Path.Combine(Path.GetTempPath(), $"tsundoku_dup_{Guid.NewGuid():N}");
        Directory.CreateDirectory(_tempDir);
    }

    public void Dispose()
    {
        try { Directory.Delete(_tempDir, recursive: true); } catch { }
    }

    private sealed class StubHttpClientFactory(Func<HttpRequestMessage, HttpResponseMessage> handler) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(new StubMessageHandler(handler));
    }

    private sealed class StubMessageHandler(Func<HttpRequestMessage, HttpResponseMessage> handler) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(handler(request));
    }

    private AppDbContext CreateDbContext()
    {
        var dbPath = Path.Combine(_tempDir, $"{Guid.NewGuid():N}.db");
        var db = new AppDbContext($"Data Source={dbPath}");
        db.Database.EnsureCreated();
        return db;
    }

    private static ImportMediaHandler CreateHandler(AppDbContext db, Func<HttpRequestMessage, HttpResponseMessage>? httpHandler = null) =>
        new(
            db,
            new StubHttpClientFactory(httpHandler ?? (_ => new HttpResponseMessage(HttpStatusCode.OK))),
            new ConfigurationBuilder().Build(),
            Options.Create(new ExternalApiOptions()));

    [Theory]
    [InlineData("Логин Горизонт 2", "Логин Горизонт")]
    [InlineData("Розовая пора моей школьной жизни сплошной обман 2", "Розовая пора моей школьной жизни сплошной обман")]
    [InlineData("Бездомный Бог 2", "Бездомный Бог")]
    [InlineData("Очень приятно, Бог 2", "Очень приятно, Бог")]
    [InlineData("Sword Art Online II", "Sword Art Online")]
    [InlineData("Attack on Titan Season 3", "Attack on Titan")]
    [InlineData("Abyss Kingdom 2nd Season", "Abyss Kingdom Сезон 3")]
    [InlineData("Abyss Kingdom ТВ-2", "Abyss Kingdom TV-1")]
    [InlineData("Abyss Kingdom Part 2", "Abyss Kingdom Часть 1")]
    [InlineData("Abyss Kingdom Season 2 Cour 2", "Abyss Kingdom Season 2")]
    [InlineData("Abyss Kingdom II Part 2", "Abyss Kingdom II")]
    [InlineData("Abyss Kingdom II", "Abyss Kingdom I")]
    [InlineData("Abyss Kingdom IV", "Abyss Kingdom V")]
    [InlineData("Abyss Kingdom (OVA)", "Abyss Kingdom")]
    [InlineData("Abyss Kingdom OVA II", "Abyss Kingdom II")]
    [InlineData("Abyss Kingdom OAD", "Abyss Kingdom ONA")]
    [InlineData("Abyss Kingdom Special", "Abyss Kingdom")]
    [InlineData("Abyss Kingdom Спецвыпуск", "Abyss Kingdom")]
    [InlineData("Abyss Kingdom: The Movie", "Abyss Kingdom")]
    [InlineData("Abyss Kingdom (Фильм)", "Abyss Kingdom")]
    [InlineData("Abyss Kingdom: Recap", "Abyss Kingdom")]
    [InlineData("Abyss Kingdom: Prologue", "Abyss Kingdom")]
    public void FindMatch_DifferentTitleStructure_IsNotADuplicate(string title, string existingTitle)
    {
        var existing = new TvShow { Title = existingTitle, OriginalTitle = "A shared series alias", IsAnime = true };
        var candidate = new ParsedMediaItemDto(title, "anime", MediaStatus.Completed,
            OriginalTitle: existing.OriginalTitle);

        var index = LibraryDuplicateDetector.BuildIndex([existing]);

        LibraryDuplicateDetector.FindMatch(candidate, index).Should().Be(DuplicateDetectionResult.None());
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void FindMatch_ExactSourceIdentity_TakesPriorityOverDifferentTitleStructure(bool asLinkedSource)
    {
        var existing = new TvShow { Title = "Sword Art Online", IsAnime = true };
        if (asLinkedSource)
            existing.LinkedSourcesJson = LinkedSourceCatalog.Serialize([new("Anixart", "42", null, true, null, null)]);
        else
        {
            existing.ExternalSource = "Anixart";
            existing.ExternalId = "42";
        }
        var candidate = new ParsedMediaItemDto("Sword Art Online II", "anime", MediaStatus.Completed,
            ExternalSource: "Anixart", ExternalId: "42");

        var match = LibraryDuplicateDetector.FindMatch(candidate, LibraryDuplicateDetector.BuildIndex([existing]));

        match.Status.Should().Be(DuplicateStatusNames.ExactMatch);
        match.Confidence.Should().Be(100);
        match.MatchedItem.Should().BeSameAs(existing);
    }

    [Theory]
    [InlineData(null, null)]
    [InlineData("42", "81")]
    public void FindMatch_SimilarAnixartTitlesWithoutSharedId_AreDifferentEntries(string? firstId, string? secondId)
    {
        var existing = new TvShow
        {
            Title = "Abyss Kingdom",
            IsAnime = true,
            ImportSource = "Anixart",
            ExternalSource = "Anixart",
            ExternalId = firstId,
        };
        var candidate = new ParsedMediaItemDto("Abyss Kingdom: The Silent Crown", "anime", MediaStatus.Completed,
            ExternalSource: "Anixart", ExternalId: secondId);

        LibraryDuplicateDetector.FindMatch(candidate, LibraryDuplicateDetector.BuildIndex([existing]))
            .Should().Be(DuplicateDetectionResult.None());
    }

    [Fact]
    public void FindMatch_AnixartKeepsItsImportIdentityAfterEnrichment()
    {
        var existing = new TvShow
        {
            Title = "Log Horizon 2nd Season",
            IsAnime = true,
            ImportSource = "Anixart",
            ExternalSource = "AniList",
            ExternalId = "42",
        };
        var candidate = new ParsedMediaItemDto(existing.Title, "anime", MediaStatus.Completed, SourceProvider: "anixart");
        var library = LibraryDuplicateDetector.BuildIndex([existing]);

        LibraryDuplicateDetector.FindMatch(candidate, library).Status.Should().Be(DuplicateStatusNames.ExactMatch);
        LibraryDuplicateDetector.FindMatch(candidate with { Title = "Log Horizon 2nd Season: Extra Story" }, library)
            .Should().Be(DuplicateDetectionResult.None());
    }

    [Fact]
    public async Task ImportCommit_AnixartCompletedExport_DoesNotCompareRowsFromTheSameExport()
    {
        const string sample = """
            #,Русское название,Оригинальное название,Альтернативные названия,Добавлено в избранное,Статус просмотра,Моя оценка
            1,Логин Горизонт,Log Horizon,,Не добавлено,Просмотрено,Не оценено
            2,Логин Горизонт 2,Log Horizon 2nd Season,,Не добавлено,Просмотрено,Не оценено
            3,Бездомный Бог,Noragami,,Не добавлено,Просмотрено,Не оценено
            4,Бездомный Бог 2,Noragami Aragoto,,Не добавлено,Просмотрено,Не оценено
            5,Abyss Kingdom,,,Не добавлено,Просмотрено,Не оценено
            6,Abyss Kingdom: The Silent Crown,,,Не добавлено,Просмотрено,Не оценено
            """;
        var exportPath = Environment.GetEnvironmentVariable("TSUNDOKU_ANIXART_TEST_EXPORT");
        var csv = exportPath is null ? sample : await File.ReadAllTextAsync(exportPath);
        await using var db = CreateDbContext();
        var handler = CreateHandler(db);

        var preview = await handler.PreviewAsync(
            new ImportPreviewRequest("anixart", Content: csv, FileName: "Anixart_Bookmarks.csv"),
            CancellationToken.None);
        preview.IsSuccess.Should().BeTrue();
        var completed = preview.Value!.Items.Where(item => item.Status == MediaStatus.Completed).ToList();
        completed.Should().HaveCount(exportPath is null ? 6 : 570);

        var result = await handler.CommitAsync(new ImportCommitRequest(completed), CancellationToken.None);

        result.ClarificationCount.Should().Be(0);
        result.Items.Should().NotContain(item => item.ResultKind == ImportResultKinds.NeedsClarification);
        result.Items.Should().OnlyContain(item => item.SourceListName == "Просмотрено");
        result.ImportedCount.Should().Be(exportPath is null ? 6 : 568);
        result.SkippedDuplicates.Should().Be(exportPath is null ? 0 : 2);
    }

    [Theory]
    [InlineData("Anixart")]
    [InlineData("AniList")]
    public async Task ImportCommit_RepeatedSourceIdsAndExactTitles_AreDeduplicatedWithinTheBatch(string source)
    {
        await using var db = CreateDbContext();
        var handler = CreateHandler(db);
        var original = new ParsedMediaItemDto("Abyss Kingdom", "anime", MediaStatus.Completed, ExternalSource: source);
        var sequel = original with { Title = "Abyss Kingdom 2", ExternalId = "42" };

        var result = await handler.CommitAsync(new ImportCommitRequest([
            original,
            original with { Title = " ABYSS KINGDOM ", ExternalId = "17" },
            original with { Title = "Королевство бездны", ExternalId = "17" },
            original with { ExternalId = "18" },
            sequel,
            sequel with { Title = "Королевство бездны II" },
            sequel with { ExternalId = "99" },
            original with { Title = "Abyss Kingdom: The Silent Crown" },
        ]), CancellationToken.None);

        result.ImportedCount.Should().Be(5);
        result.SkippedDuplicates.Should().Be(3);
        result.ClarificationCount.Should().Be(0);
        (await db.LoadAllMediaItemsAsync()).Should().HaveCount(5);
    }

    [Fact]
    public async Task ImportCommit_CreateNew_KeepsExactBatchDuplicateSeparate()
    {
        await using var db = CreateDbContext();
        var handler = CreateHandler(db);
        var original = new ParsedMediaItemDto("Glass Orchard", "anime", MediaStatus.Completed,
            ExternalSource: "AniList", ExternalId: "42");

        var result = await handler.CommitAsync(new ImportCommitRequest([
            original,
            original with { ResolutionAction = DuplicateResolutionActions.CreateNew },
        ]), CancellationToken.None);

        result.Items.Should().HaveCount(2).And.OnlyContain(item => item.ResultKind == ImportResultKinds.Imported);
        (await db.LoadAllMediaItemsAsync()).Should().HaveCount(2);
    }

    [Fact]
    public async Task Case1_BastardViaLinkedSourcesJson_ReturnsExactMatch_PreservesScoreAndCreatesNoDuplicate()
    {
        using var db = CreateDbContext();
        var existing = new Manga
        {
            Title = "Сволочь",
            OriginalTitle = "후레자식",
            Author = "Carnby, Hwang Youngchan",
            TotalChapters = 94,
            ReleaseYear = 2014,
            Score = 10,
            ExternalSource = "sociallib",
            ExternalId = "1274--bastard",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([
                new LinkedSourceDto("sociallib", "1274--bastard", null, true, "Сволочь", null),
                new LinkedSourceDto("anilist", "86964", "https://anilist.co/manga/86964", false, "Bastard", null),
            ]),
        };
        existing.SetStatus(MediaStatus.Completed);
        existing.CurrentChapter = 94;
        await db.InsertMediaItemAsync(existing);

        const string anilistGraphQlResponse = """
        {
          "data": {
            "MediaListCollection": {
              "lists": [
                {
                  "name": "Completed Manga",
                  "isCustomList": false,
                  "entries": [
                    {
                      "status": "PLANNING",
                      "score": 0,
                      "progress": 0,
                      "media": {
                        "id": 86964,
                        "idMal": 111213,
                        "type": "MANGA",
                        "format": "MANGA",
                        "title": { "romaji": "Hurejasik", "english": "Bastard", "native": "후레자식" },
                        "synonyms": ["Swoloch", "Сволочь"],
                        "chapters": 94,
                        "volumes": null,
                        "startDate": { "year": 2014, "month": 7, "day": 4 },
                        "siteUrl": "https://anilist.co/manga/86964",
                        "staff": {
                          "edges": [
                            { "role": "Story", "node": { "name": { "full": "Carnby Kim" } } },
                            { "role": "Art", "node": { "name": { "full": "Youngchan Hwang" } } }
                          ]
                        }
                      }
                    }
                  ]
                }
              ]
            }
          }
        }
        """;

        string? capturedBody = null;
        var handler = CreateHandler(db, req =>
        {
            capturedBody = req.Content!.ReadAsStringAsync().GetAwaiter().GetResult();
            if (capturedBody.Contains("\"MANGA\"", StringComparison.Ordinal))
            {
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent(anilistGraphQlResponse, Encoding.UTF8, "application/json")
                };
            }
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("""{"data":{"MediaListCollection":{"lists":[]}}}""", Encoding.UTF8, "application/json")
            };
        });

        var preview = await handler.PreviewAsync(new ImportPreviewRequest(Provider: "anilist", Username: "testuser"), CancellationToken.None);

        preview.IsSuccess.Should().BeTrue();
        capturedBody.Should().Contain("idMal");
        capturedBody.Should().Contain("synonyms");
        capturedBody.Should().Contain("staff(");

        var dto = preview.Value!.Items.Should().ContainSingle().Subject;
        dto.Title.Should().Be("Bastard");
        dto.MalId.Should().Be("111213");
        dto.Author.Should().Contain("Carnby Kim");
        dto.AlternativeTitles.Should().Contain("Hurejasik");
        dto.AlternativeTitles.Should().Contain("후레자식");
        dto.DuplicateStatus.Should().Be(DuplicateStatusNames.ExactMatch);
        dto.IsExistingInLibrary.Should().BeTrue();
        dto.MatchedLibraryItemId.Should().Be(existing.Id);
        dto.MatchedLibraryTitle.Should().Be("Сволочь");

        // Commit even with SkipDuplicates = false must NEVER create a second card or lose Score = 10
        var commit = await handler.CommitAsync(new ImportCommitRequest([dto], SkipDuplicates: false), CancellationToken.None);
        commit.ImportedCount.Should().Be(0);
        commit.MergedCount.Should().Be(1);

        var all = await db.LoadAllMediaItemsAsync();
        all.Should().ContainSingle();
        var saved = all[0].Should().BeOfType<Manga>().Subject;
        saved.Title.Should().Be("Сволочь");
        saved.Score.Should().Be(10);
        saved.Status.Should().Be(MediaStatus.Completed);
        saved.CurrentChapter.Should().Be(94);
    }

    [Fact]
    public async Task Case2_BastardViaMetadataWithoutLinkedSources_DetectsDuplicate_SafeMergesAndAppendsAniListLink()
    {
        using var db = CreateDbContext();
        var existing = new Manga
        {
            Title = "Сволочь",
            OriginalTitle = "후레자식",
            Author = "Carnby, Hwang Youngchan",
            TotalChapters = 94,
            ReleaseYear = 2014,
            Score = 10,
            ExternalSource = "MangaLib",
            ExternalId = "1274--bastard",
            LinkedSourcesJson = null,
        };
        MediaMetadataApplier.UpdateAltTitles(existing, "Bastard");
        existing.SetStatus(MediaStatus.Completed);
        existing.CurrentChapter = 94;
        await db.InsertMediaItemAsync(existing);

        var candidate = new ParsedMediaItemDto(
            Title: "Bastard",
            Type: "manga",
            Status: MediaStatus.Planned,
            Score: null,
            CurrentProgress: 10,
            TotalCount: 94,
            Author: "Carnby Kim",
            ReleaseYear: 2014,
            ExternalId: "86964",
            ExternalSource: "AniList",
            RomajiTitle: "Hurejasik",
            OriginalTitle: "후레자식",
            SourceProvider: "anilist",
            SourceSiteName: "AniList",
            SourceListName: "Planned",
            AlternativeTitles: ["Hurejasik", "후레자식"],
            ExternalUrl: "https://anilist.co/manga/86964");

        var index = LibraryDuplicateDetector.BuildIndex([existing]);
        var detection = LibraryDuplicateDetector.FindMatch(candidate, index);

        detection.Status.Should().Be(DuplicateStatusNames.ExactMatch);
        detection.MatchedItem!.Id.Should().Be(existing.Id);

        var handler = CreateHandler(db);
        // Even with SkipDuplicates = true, AniList must be silently linked in LinkedSourcesJson without creating a second card
        var commit = await handler.CommitAsync(new ImportCommitRequest([candidate], SkipDuplicates: true), CancellationToken.None);
        commit.ImportedCount.Should().Be(0);
        commit.SkippedDuplicates.Should().Be(1);

        var all = await db.LoadAllMediaItemsAsync();
        all.Should().ContainSingle();
        var saved = all[0].Should().BeOfType<Manga>().Subject;
        saved.Title.Should().Be("Сволочь");
        saved.Score.Should().Be(10);
        saved.Status.Should().Be(MediaStatus.Completed);

        var linked = LinkedSourceCatalog.GetFor(saved);
        linked.Should().Contain(l => l.Source == "MangaLib" && l.ExternalId == "1274--bastard" && l.IsPrimary);
        linked.Should().Contain(l => l.Source == "AniList" && l.ExternalId == "86964");
    }

    [Fact]
    public void Level1_NormalizesAliasesSocialLibSlug_IdMal_AndExternalUrl()
    {
        var mlItem = new Manga
        {
            Title = "Сволочь",
            ExternalSource = "MangaLib",
            ExternalId = "1274--bastard",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([
                new LinkedSourceDto("MangaLib", "1274--bastard", "https://mangalib.me/ru/manga/1274--bastard", true, "Сволочь", null),
                new LinkedSourceDto("shikimori", "111213", "https://shikimori.one/mangas/111213", false, "Bastard", null),
            ]),
        };

        var index = LibraryDuplicateDetector.BuildIndex([mlItem]);

        // 1. SocialLib numeric ID matches full slug "1274--bastard" and alias "sociallib"
        var byNumericSocialLib = new ParsedMediaItemDto("Bastard", "manga", MediaStatus.Planned, ExternalId: "1274", ExternalSource: "sociallib");
        LibraryDuplicateDetector.FindMatch(byNumericSocialLib, index).Status.Should().Be(DuplicateStatusNames.ExactMatch);

        // 2. AniList candidate carrying idMal matches shikimori link in LinkedSourcesJson
        var byIdMal = new ParsedMediaItemDto("Bastard", "manga", MediaStatus.Planned, ExternalId: "86964", ExternalSource: "AniList", MalId: "111213");
        var malRes = LibraryDuplicateDetector.FindMatch(byIdMal, index);
        malRes.Status.Should().Be(DuplicateStatusNames.ExactMatch);
        malRes.MatchedItem!.Id.Should().Be(mlItem.Id);

        // 3. Normalized URL across shikimori mirror domains
        var byMirrorUrl = new ParsedMediaItemDto("Bastard", "manga", MediaStatus.Planned, ExternalUrl: "http://www.shikimori.io/mangas/111213/");
        LibraryDuplicateDetector.FindMatch(byMirrorUrl, index).Status.Should().Be(DuplicateStatusNames.ExactMatch);
    }

    [Fact]
    public void Level2_DistinguishesHomonymsWithDifferentAuthorAndYear_AndFlagsBorderlineAsProbableDuplicate()
    {
        var bast2014 = new Manga
        {
            Title = "Сволочь",
            OriginalTitle = "후레자식",
            Author = "Carnby, Hwang Youngchan",
            TotalChapters = 94,
            ReleaseYear = 2014,
        };
        MediaMetadataApplier.UpdateAltTitles(bast2014, "Bastard");
        var index = LibraryDuplicateDetector.BuildIndex([bast2014]);

        // Different manga named Bastard (1988 by Kazushi Hagiwara) -> NoMatch!
        var bast1988 = new ParsedMediaItemDto(
            Title: "Bastard",
            Type: "manga",
            Status: MediaStatus.Planned,
            TotalCount: 130,
            Author: "Kazushi Hagiwara",
            ReleaseYear: 1988);
        LibraryDuplicateDetector.FindMatch(bast1988, index).Status.Should().Be(DuplicateStatusNames.NoMatch);

        // Title matches, only year matches (missing author & chapters) -> ProbableDuplicate!
        var partialCandidate = new ParsedMediaItemDto(
            Title: "Bastard",
            Type: "manga",
            Status: MediaStatus.Planned,
            ReleaseYear: 2014);
        var partialRes = LibraryDuplicateDetector.FindMatch(partialCandidate, index);
        partialRes.Status.Should().Be(DuplicateStatusNames.ProbableDuplicate);
        partialRes.MatchedItem!.Id.Should().Be(bast2014.Id);
    }

    [Fact]
    public async Task SafeMerge_And_ProbableDuplicateResolutions_WorkCorrectly()
    {
        using var db = CreateDbContext();
        var existing = new Manga
        {
            Title = "Test Work",
            Author = null,
            ReleaseYear = 2020,
            Score = null,
            TotalChapters = null,
            CurrentChapter = 12,
            ExternalSource = "MangaLib",
            ExternalId = "500--test",
        };
        existing.SetStatus(MediaStatus.InProgress);
        await db.InsertMediaItemAsync(existing);

        var handler = CreateHandler(db);

        // Merge: fills missing score (8), author, totalChapters (50), max progress (30 > 12), upgrades to Completed, links AniList
        var mergeCandidate = new ParsedMediaItemDto(
            Title: "Test Work",
            Type: "manga",
            Status: MediaStatus.Completed,
            Score: 8,
            CurrentProgress: 30,
            TotalCount: 50,
            Author: "Author X",
            ReleaseYear: 2020,
            ExternalId: "777",
            ExternalSource: "AniList",
            MatchedLibraryItemId: existing.Id,
            ResolutionAction: DuplicateResolutionActions.Merge);

        var mergeResult = await handler.CommitAsync(new ImportCommitRequest([mergeCandidate], SkipDuplicates: true), CancellationToken.None);
        mergeResult.MergedCount.Should().Be(1);
        mergeResult.ImportedCount.Should().Be(0);

        var merged = (await db.LoadAllMediaItemsAsync()).Single().Should().BeOfType<Manga>().Subject;
        merged.Score.Should().Be(8);
        merged.Status.Should().Be(MediaStatus.Completed);
        merged.CurrentChapter.Should().Be(30);
        merged.TotalChapters.Should().Be(50);
        merged.Author.Should().Be("Author X");
        LinkedSourceCatalog.GetFor(merged).Should().Contain(l => l.Source == "AniList" && l.ExternalId == "777");

        // CreateNew: explicitly forces a separate card
        var createCandidate = mergeCandidate with
        {
            Title = "Test Work (Edition 2)",
            ExternalId = "778",
            ResolutionAction = DuplicateResolutionActions.CreateNew,
        };
        var createResult = await handler.CommitAsync(new ImportCommitRequest([createCandidate], SkipDuplicates: true), CancellationToken.None);
        createResult.ImportedCount.Should().Be(1);
        (await db.LoadAllMediaItemsAsync()).Should().HaveCount(2);
    }

    [Fact]
    public async Task SafeMerge_TransfersAniListReadingAndCompletionDates_OntoExistingMangalibCard()
    {
        using var db = CreateDbContext();
        var importTime = DateTime.UtcNow;
        var existing = new Manga
        {
            Title = "Сволочь",
            OriginalTitle = "후레자식",
            Author = "Carnby",
            TotalChapters = 94,
            ReleaseYear = 2014,
            Score = 10,
            ExternalSource = "MangaLib",
            ExternalId = "1274--bastard",
            StartedAt = null,
            FinishedAt = null,
            LastActivityAt = null,
            CreatedAt = importTime,
            UpdatedAt = importTime,
        };
        MediaMetadataApplier.UpdateAltTitles(existing, "Bastard");
        existing.SetStatus(MediaStatus.Completed);
        existing.CurrentChapter = 94;
        await db.InsertMediaItemAsync(existing);

        var aniStarted = new DateTime(2022, 5, 3, 0, 0, 0, DateTimeKind.Utc);
        var aniCompleted = new DateTime(2022, 6, 18, 0, 0, 0, DateTimeKind.Utc);
        var aniUpdated = new DateTime(2022, 6, 18, 19, 45, 0, DateTimeKind.Utc);
        var aniCreated = new DateTime(2022, 5, 3, 12, 0, 0, DateTimeKind.Utc);

        var aniCandidate = new ParsedMediaItemDto(
            Title: "Bastard",
            Type: "manga",
            Status: MediaStatus.Completed,
            Score: 9,
            CurrentProgress: 94,
            TotalCount: 94,
            ReleaseYear: 2014,
            ExternalId: "86964",
            ExternalSource: "AniList",
            SourceProvider: "anilist",
            StartedAt: aniStarted,
            CompletedAt: aniCompleted,
            UpdatedAt: aniUpdated,
            CreatedAt: aniCreated);

        var handler = CreateHandler(db);
        var commit = await handler.CommitAsync(new ImportCommitRequest([aniCandidate], SkipDuplicates: false), CancellationToken.None);
        commit.MergedCount.Should().Be(1);

        var saved = (await db.LoadAllMediaItemsAsync()).Single();
        saved.Score.Should().Be(10, "existing user rating is preserved");
        saved.StartedAt.Should().Be(aniStarted);
        saved.FinishedAt.Should().Be(aniCompleted);
        saved.LastActivityAt.Should().Be(aniUpdated);
        saved.UpdatedAt.Should().Be(aniUpdated);
    }

    [Fact]
    public void AniListImportParser_ExtractsIdMalSynonymsStaffAndSiteUrl()
    {
        const string json = """
        {
          "data": {
            "MediaListCollection": {
              "lists": [
                {
                  "name": "Completed",
                  "entries": [
                    {
                      "status": "COMPLETED",
                      "score": 85,
                      "progress": 94,
                      "media": {
                        "id": 86964,
                        "idMal": 111213,
                        "type": "MANGA",
                        "format": "MANGA",
                        "title": { "romaji": "Hurejasik", "english": "Bastard", "native": "후레자식" },
                        "synonyms": ["Сволочь", "Swoloch"],
                        "chapters": 94,
                        "startDate": { "year": 2014 },
                        "siteUrl": "https://anilist.co/manga/86964",
                        "staff": {
                          "edges": [
                            { "role": "Story", "node": { "name": { "full": "Carnby Kim" } } },
                            { "role": "Art", "node": { "name": { "full": "Youngchan Hwang" } } }
                          ]
                        }
                      }
                    }
                  ]
                }
              ]
            }
          }
        }
        """;

        var items = AniListImportParser.Parse(json, mangaFile: true);
        var item = items.Should().ContainSingle().Subject;
        item.ExternalId.Should().Be("86964");
        item.MalId.Should().Be("111213");
        item.ExternalUrl.Should().Be("https://anilist.co/manga/86964");
        item.Author.Should().Be("Carnby Kim, Youngchan Hwang");
        item.ReleaseYear.Should().Be(2014);
        item.TotalCount.Should().Be(94);
        item.Score.Should().Be(8);
        item.AlternativeTitles.Should().BeEquivalentTo(["Hurejasik", "후레자식", "Сволочь", "Swoloch"]);
    }

    [Fact]
    public async Task Daphne_AuthorStudioMismatch_AndPostEnrichmentCollision_SentToClarifyWithPercentage()
    {
        using var db = CreateDbContext();
        var existing = new Manga
        {
            Title = "Для Дафны",
            OriginalTitle = "다프네를 위하여",
            Author = "Three legged Island",
            ReleaseYear = 2025,
            TotalChapters = 55,
            ExternalSource = "MangaLib",
            ExternalId = "181668--dapeuneleul-wihayeo",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([
                new LinkedSourceDto("MangaLib", "181668--dapeuneleul-wihayeo", null, true, "Для Дафны", null),
                new LinkedSourceDto("MangaUpdates", "51373304408", null, false, "For the Goddesses: For Daphne", null),
            ]),
        };
        MediaMetadataApplier.UpdateAltTitles(existing, "For Daphne", "dapeuneleul wihayeo");
        await db.InsertMediaItemAsync(existing);

        // 1. Metadata match: shared CJK subtitle + Latin subtitle ("For Daphne" inside "For the Goddesses: For Daphne")
        // + same year (2025), despite studio vs author ("Three legged Island" vs "Yu-Yeon Kim") and chapters (55 vs 46).
        var incoming = new ParsedMediaItemDto(
            Title: "For the Goddesses: For Daphne",
            Type: "manga",
            Status: MediaStatus.Planned,
            TotalCount: 46,
            Author: "Yu-Yeon Kim",
            ReleaseYear: 2025,
            ExternalId: "201733",
            ExternalSource: "AniList",
            RomajiTitle: "Yeosindeureul Wihayeo: Daphne-reul Wihayeo",
            OriginalTitle: "여신들을 위하여 : 다프네를 위하여",
            SourceProvider: "anilist",
            SourceSiteName: "AniList",
            SourceListName: "Planned",
            AlternativeTitles: ["여신들을 위하여 : 다프네를 위하여", "다프네를 위하여"]);

        var index = LibraryDuplicateDetector.BuildIndex([existing]);
        var match = LibraryDuplicateDetector.FindMatch(incoming, index);
        match.Status.Should().Be(DuplicateStatusNames.ProbableDuplicate);
        match.MatchedItem!.Id.Should().Be(existing.Id);
        match.Confidence.Should().BeInRange(60, 95);

        // Committing without explicit Merge/CreateNew must park in NeedsReview ("Уточнить"), not silently create a ready card.
        var handler = CreateHandler(db);
        var commit = await handler.CommitAsync(new ImportCommitRequest([incoming], SkipDuplicates: true), CancellationToken.None);
        commit.ClarificationCount.Should().Be(1);
        commit.ImportedCount.Should().Be(0);

        // Library grid hides pending NeedsReview duplicate-conflict phantoms until resolved.
        var all = await db.LoadAllMediaItemsAsync();
        all.Should().ContainSingle().Which.Id.Should().Be(existing.Id);

        var pending = await new GetPendingMatchesHandler(db).HandleAsync(CancellationToken.None);
        var parkedDto = pending.Should().ContainSingle().Subject;
        parkedDto.Id.Should().NotBe(existing.Id);
        parkedDto.Title.Should().Be("For the Goddesses: For Daphne");
        parkedDto.Duplicate.Should().NotBeNull();
        parkedDto.Duplicate!.ExistingMediaId.Should().Be(existing.Id);
        parkedDto.Duplicate.ExistingTitle.Should().Be("Для Дафны");
        parkedDto.Duplicate.MatchPercentage.Should().Be(match.Confidence);

        // 2. Post-enrichment collision via shared MangaUpdates link detects 100% collision.
        var postEnrichCandidate = new Manga
        {
            Title = "For the Goddesses: For Daphne",
            ExternalSource = "AniList",
            ExternalId = "201733",
            LinkedSourcesJson = LinkedSourceCatalog.Serialize([
                new LinkedSourceDto("AniList", "201733", null, true, "For the Goddesses: For Daphne", null),
                new LinkedSourceDto("MangaUpdates", "51373304408", null, false, "For the Goddesses: For Daphne", null),
            ]),
        };
        var collision = LibraryDuplicateDetector.FindLinkedSourceCollision(postEnrichCandidate, index);
        collision.Should().NotBeNull();
        collision!.Status.Should().Be(DuplicateStatusNames.ExactMatch);
        collision.Confidence.Should().Be(100);
        collision.MatchedItem!.Id.Should().Be(existing.Id);
    }

    [Fact]
    public async Task RateLimitTracker_SafetyReserve5_TriggersWaitAndRestoresQuota()
    {
        var tracker = new RateLimitTracker();

        tracker.Update("anilist", "AniList", remaining: 6, limit: 30, resetSecondsRemaining: 10);
        tracker.GetBackgroundWaitSeconds("anilist").Should().Be(0);
        tracker.GetConstrainedProviders().Should().BeEmpty();

        tracker.Update("anilist", "AniList", remaining: 5, limit: 30, resetSecondsRemaining: 1);
        tracker.GetBackgroundWaitSeconds("anilist").Should().BeGreaterThan(0);
        tracker.GetConstrainedProviders().Should().ContainSingle(c => c.Key == "anilist");

        var waitedSeconds = 0;
        await tracker.WaitForReserveAsync(
            "anilist",
            CancellationToken.None,
            RateLimitTracker.DefaultSafetyReserve,
            (_, sec) =>
            {
                waitedSeconds = sec;
                return Task.CompletedTask;
            });

        waitedSeconds.Should().BeGreaterThan(0);
        tracker.GetStatus("anilist")!.Remaining.Should().BeGreaterThan(RateLimitTracker.DefaultSafetyReserve);
        tracker.GetBackgroundWaitSeconds("anilist").Should().Be(0);
    }

    [Fact]
    public async Task ImportCommit_SkippedItemsAndClarification_ReturnsAccurateCountsAndDetailItems()
    {
        using var db = CreateDbContext();
        var existingExact = new Manga
        {
            Title = "Сволочь",
            OriginalTitle = "후레자식",
            Author = "Carnby Kim",
            ReleaseYear = 2014,
            TotalChapters = 94,
            ExternalSource = "MangaLib",
            ExternalId = "1274--bastard",
        };
        var existingProbable = new Manga
        {
            Title = "Для Дафны",
            OriginalTitle = "다프네를 위하여",
            Author = "Three legged Island",
            ReleaseYear = 2025,
            TotalChapters = 55,
            ExternalSource = "MangaLib",
            ExternalId = "181668--dapeuneleul-wihayeo",
        };
        await db.InsertMediaItemAsync(existingExact);
        await db.InsertMediaItemAsync(existingProbable);

        var skippedExactDto = new ParsedMediaItemDto(
            Title: "Bastard",
            Type: "manga",
            Status: MediaStatus.Completed,
            ExternalId: "86964",
            ExternalSource: "AniList",
            OriginalTitle: "후레자식",
            SourceProvider: "anilist",
            SourceListName: "Completed",
            MatchedLibraryItemId: existingExact.Id,
            MatchedLibraryTitle: existingExact.Title,
            DuplicateConfidence: 100);

        var probableDto = new ParsedMediaItemDto(
            Title: "For the Goddesses: For Daphne",
            Type: "manga",
            Status: MediaStatus.Planned,
            Author: "Yu-Yeon Kim",
            ReleaseYear: 2025,
            TotalCount: 46,
            ExternalId: "201733",
            ExternalSource: "AniList",
            OriginalTitle: "여신들을 위하여 : 다프네를 위하여",
            SourceProvider: "anilist",
            SourceListName: "Planned",
            AlternativeTitles: ["다프네를 위하여"]);

        var newDto = new ParsedMediaItemDto(
            Title: "Brand New Title",
            Type: "manga",
            Status: MediaStatus.InProgress,
            Author: "Some Author",
            ReleaseYear: 2024,
            ExternalId: "999999",
            ExternalSource: "AniList",
            SourceProvider: "anilist",
            SourceListName: "Reading");

        var handler = CreateHandler(db);
        var result = await handler.CommitAsync(
            new ImportCommitRequest(
                Items: [newDto, probableDto],
                SkipDuplicates: true,
                TotalPreviewCount: 3,
                SkippedItems: [skippedExactDto]),
            CancellationToken.None);

        result.TotalFound.Should().Be(3);
        result.ImportedCount.Should().Be(1);
        result.SkippedDuplicates.Should().Be(1);
        result.ClarificationCount.Should().Be(1);
        result.SkippedTitles.Should().ContainSingle().Which.Should().Be("Bastard");

        result.Items.Should().NotBeNull();
        result.Items!.Should().HaveCount(3);
        result.Items.Should().Contain(i =>
            i.ResultKind == ImportResultKinds.Imported &&
            i.Title == "Brand New Title" &&
            i.SourceListName == "Reading");
        result.Items.Should().Contain(i =>
            i.ResultKind == ImportResultKinds.SkippedDuplicate &&
            i.Title == "Bastard" &&
            i.MatchedLibraryTitle == "Сволочь" &&
            i.MatchPercentage == 100);
        result.Items.Should().Contain(i =>
            i.ResultKind == ImportResultKinds.NeedsClarification &&
            i.Title == "For the Goddesses: For Daphne" &&
            i.MatchedLibraryTitle == "Для Дафны" &&
            i.MatchPercentage >= 60);
    }

    [Fact]
    public async Task AniListImports_AreMatchedAgainstSeededMangaLibLibrary()
    {
        await using var db = CreateDbContext();
        (string LibraryTitle, string ImportTitle, string AniListId, string? LinkedAniListId, string ExpectedStatus)[] cases =
        [
            ("Стеклянный сад", "Glass Orchard", "900101", "900101", DuplicateStatusNames.ExactMatch),
            ("Механический риф", "Clockwork Reef", "900102", "900102", DuplicateStatusNames.ExactMatch),
            ("Атлас бумажных фонарей", "Paper Lantern Atlas", "900103", null, DuplicateStatusNames.ProbableDuplicate),
            ("Midnight Weather Archive", "Midnight Weather Archive", "900104", null, DuplicateStatusNames.ProbableDuplicate),
            ("Copper Comet", "Copper Comet", "900105", "900205", DuplicateStatusNames.NoMatch),
            ("Winter Telegraph", "Winter Telegraph", "900106", "900206", DuplicateStatusNames.NoMatch),
        ];

        foreach (var (libraryTitle, importTitle, aniListId, linkedAniListId, _) in cases)
        {
            var existing = new Manga
            {
                Title = libraryTitle,
                ExternalSource = "MangaLib",
                ExternalId = $"1{aniListId}--fixture",
                ImportSource = "MangaLib",
            };
            if (linkedAniListId is not null)
            {
                existing.LinkedSourcesJson = LinkedSourceCatalog.Serialize([
                    new LinkedSourceDto("AniList", linkedAniListId, null, false, importTitle, null),
                ]);
            }
            if (libraryTitle != importTitle)
            {
                MediaMetadataApplier.UpdateAltTitles(existing, importTitle);
            }

            await db.InsertMediaItemAsync(existing);
            await db.InsertMediaItemAsync(new Manga
            {
                Title = importTitle,
                ExternalSource = "AniList",
                ExternalId = aniListId,
                ImportSource = "AniList",
            });
        }

        var allItems = await db.LoadAllMediaItemsAsync();
        var aniListItems = allItems.Where(item => item.ImportSource == "AniList").ToList();
        var baseLibrary = allItems.Where(item => item.ImportSource == "MangaLib").ToList();

        aniListItems.Should().HaveCount(cases.Length);
        baseLibrary.Should().HaveCount(cases.Length);
        var index = LibraryDuplicateDetector.BuildIndex(baseLibrary);

        foreach (var (libraryTitle, importTitle, aniListId, _, expectedStatus) in cases)
        {
            var imported = aniListItems.Single(item => item.ExternalId == aniListId);
            var candidate = new ParsedMediaItemDto(
                Title: imported.Title,
                Type: LibraryDuplicateIndex.GetMediaType(imported),
                Status: imported.Status,
                ExternalId: imported.ExternalId,
                ExternalSource: imported.ExternalSource,
                SourceProvider: "anilist");

            var detection = LibraryDuplicateDetector.FindMatch(candidate, index);
            detection.Status.Should().Be(expectedStatus, "the expected verdict for '{0}'", importTitle);
            if (expectedStatus == DuplicateStatusNames.NoMatch)
            {
                detection.Confidence.Should().Be(0);
                detection.MatchedItem.Should().BeNull();
            }
            else
            {
                var existing = baseLibrary.Single(item => item.Title == libraryTitle);
                (detection.MatchedItem?.Id).Should().Be(existing.Id);
                detection.Confidence.Should().BeGreaterThanOrEqualTo(60);
            }
        }
    }

    [Fact]
    public void LexicalGate_RejectsUnrelatedTitlesFromScreenshots_WithZeroScore()
    {
        var waterGodBride = new Manga
        {
            Title = "Невеста бога воды",
            ReleaseYear = 2006,
            TotalChapters = 46,
            ExternalSource = "sociallib",
            ExternalId = "1001--bride-of-the-water-god",
        };
        var villainessWife = new Manga
        {
            Title = "Выжить в качестве жены героя",
            ReleaseYear = 2019,
            TotalChapters = 118,
            ExternalSource = "sociallib",
            ExternalId = "1002--survive-as-the-heros-wife",
        };
        var killMyLove = new Manga
        {
            Title = "Убей мою любовь",
            ReleaseYear = 2021,
            TotalChapters = 60,
            ExternalSource = "sociallib",
            ExternalId = "1003--kill-my-love",
        };
        var becameRival = new Manga
        {
            Title = "Я стала соперницей главных героев",
            ReleaseYear = 2021,
            TotalChapters = 80,
            ExternalSource = "sociallib",
            ExternalId = "1004--i-became-the-male-leads-rival",
        };

        var index = LibraryDuplicateDetector.BuildIndex([waterGodBride, villainessWife, killMyLove, becameRival]);

        var giselle = new ParsedMediaItemDto(
            Title: "Кровь мадам Жизель",
            Type: "manga",
            Status: MediaStatus.Completed,
            TotalCount: 61,
            ReleaseYear: 2019,
            RomajiTitle: "The Blood Of Madam Giselle",
            AlternativeTitles: ["The Blood Of Madam Giselle"]);

        var promise = new ParsedMediaItemDto(
            Title: "Это не моё обещание",
            Type: "manga",
            Status: MediaStatus.InProgress,
            TotalCount: 75,
            ReleaseYear: 2020,
            RomajiTitle: "The Promise Isn't Mine",
            AlternativeTitles: ["The Promise Isn't Mine"]);

        var killHero = new ParsedMediaItemDto(
            Title: "Убить героя",
            Type: "manga",
            Status: MediaStatus.Planned,
            ReleaseYear: 2021,
            TotalCount: 60);

        var tyrant = new ParsedMediaItemDto(
            Title: "Ох, я не бросала этого тирана",
            Type: "manga",
            Status: MediaStatus.Planned,
            ReleaseYear: 2021,
            TotalCount: 80);

        var roseMansion = new ParsedMediaItemDto(
            Title: "Добро пожаловать в особняк роз",
            Type: "manga",
            Status: MediaStatus.Planned,
            ReleaseYear: 2021,
            TotalCount: 80);

        foreach (var candidate in new[] { giselle, promise, killHero, tyrant, roseMansion })
        {
            var res = LibraryDuplicateDetector.FindMatch(candidate, index);
            res.Status.Should().Be(DuplicateStatusNames.NoMatch, $"'{candidate.Title}' must not false-positive");
            res.Confidence.Should().Be(0);
        }
    }

    [Fact]
    public void SameSourceIdConflict_ReturnsZeroNoMatch_EvenWhenTitlesOverlap()
    {
        var existing = new Manga
        {
            Title = "Title Alpha",
            ReleaseYear = 2022,
            TotalChapters = 50,
            ExternalSource = "sociallib",
            ExternalId = "101--title-a",
        };

        var index = LibraryDuplicateDetector.BuildIndex([existing]);

        var candidate = new ParsedMediaItemDto(
            Title: "Title Alpha",
            Type: "manga",
            Status: MediaStatus.Planned,
            TotalCount: 50,
            ReleaseYear: 2022,
            ExternalId: "202--title-b",
            ExternalSource: "sociallib",
            SourceProvider: "mangalib");

        var res = LibraryDuplicateDetector.FindMatch(candidate, index);
        res.Status.Should().Be(DuplicateStatusNames.NoMatch);
        res.Confidence.Should().Be(0);
    }

    [Fact]
    public void CrossSourceDaphneSubtitle_FromDifferentSources_DetectedAsMatch()
    {
        var existing = new Manga
        {
            Title = "Для Дафны",
            ExternalSource = "sociallib",
            ExternalId = "181668--dapeuneleul-wihayeo",
        };
        MediaMetadataApplier.UpdateAltTitles(existing, "For Daphne");

        var index = LibraryDuplicateDetector.BuildIndex([existing]);

        var incoming = new ParsedMediaItemDto(
            Title: "For the Goddesses: For Daphne",
            Type: "manga",
            Status: MediaStatus.Planned,
            ExternalId: "201733",
            ExternalSource: "anilist",
            SourceProvider: "anilist");

        var res = LibraryDuplicateDetector.FindMatch(incoming, index);
        res.Status.Should().Be(DuplicateStatusNames.ProbableDuplicate);
        res.MatchedItem!.Id.Should().Be(existing.Id);
        res.Confidence.Should().BeGreaterThanOrEqualTo(60);
    }
}
