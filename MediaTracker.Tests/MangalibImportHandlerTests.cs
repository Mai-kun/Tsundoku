using System.Collections.Concurrent;
using System.Net;
using System.Text;
using FluentAssertions;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Settings.GetSourceKeyStatus;
using MediaTracker.Server.Features.System.GetSources;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.SocialLib;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public class MangalibImportHandlerTests : IDisposable
{
    private readonly string _tempDir;

    public MangalibImportHandlerTests()
    {
        _tempDir = Path.Combine(Path.GetTempPath(), $"tsundoku_ml_import_{Guid.NewGuid():N}");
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
        return MediaFixtures.CreateDatabase($"Data Source={dbPath}");
    }

    private static string MakeJwt(string payloadJson)
    {
        var header = Convert.ToBase64String(Encoding.UTF8.GetBytes("""{"alg":"HS256","typ":"JWT"}"""))
            .TrimEnd('=').Replace('+', '-').Replace('/', '_');
        var payload = Convert.ToBase64String(Encoding.UTF8.GetBytes(payloadJson))
            .TrimEnd('=').Replace('+', '-').Replace('/', '_');
        return $"{header}.{payload}.sig";
    }

    [Fact]
    public void ExtractSocialLibUserId_RejectsZeroAndNegativeValues()
    {
        SocialLibAcquisition.ExtractSocialLibUserId("0").Should().BeNull();
        SocialLibAcquisition.ExtractSocialLibUserId("https://mangalib.me/ru/users/0").Should().BeNull();
        SocialLibAcquisition.ExtractSocialLibUserId("").Should().BeNull();
        SocialLibAcquisition.ExtractSocialLibUserId("123456").Should().Be("123456");
        SocialLibAcquisition.ExtractSocialLibUserId("https://mangalib.me/ru/users/654321").Should().Be("654321");
    }

    [Fact]
    public async Task AcquisitionUsesSelectedFolderAndRequestScopedAuthorization()
    {
        var requests = new List<(string? Authorization, string Query)>();
        using var client = new HttpClient(new StubMessageHandler(req =>
        {
            var url = req.RequestUri!;
            requests.Add((req.Headers.Authorization?.ToString(), url.Query));
            var body = url.AbsolutePath.Contains("/bookmarks/folder/")
                ? """{"data":[{"id":1,"name":"Reading","count":1},{"id":4,"name":"Completed","count":1}]}"""
                : """{"data":[{"rus_name":"Sample","slug_url":"sample","site_id":1,"status":1}],"meta":{"next_page_url":null}}""";
            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(body) };
        }));

        var request = new MangaLibProfileRequest(ProfileUrlOrId: "123", SiteIds: [1]);
        var result = await SocialLibAcquisition.FetchAsync(
            client, request, ["Reading"], "Bearer test-only", null, CancellationToken.None);

        result.IsSuccess.Should().BeTrue();
        result.Value!.Should().ContainSingle().Which.SourceListName.Should().Be("Reading");
        requests.Should().HaveCount(2);
        requests.Should().OnlyContain(r => r.Authorization == "Bearer test-only");
        requests[1].Query.Should().Contain("status=1");
        client.DefaultRequestHeaders.Authorization.Should().BeNull();
    }

    [Fact]
    public async Task AcquisitionPropagatesCancellationDuringFolderDiscovery()
    {
        using var cancellation = new CancellationTokenSource();
        using var client = new HttpClient(new StubMessageHandler(_ =>
        {
            cancellation.Cancel();
            throw new OperationCanceledException(cancellation.Token);
        }));

        var request = new MangaLibProfileRequest(ProfileUrlOrId: "123", SiteIds: [1]);
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() =>
            SocialLibAcquisition.FetchAsync(client, request, null, null, null, cancellation.Token));
    }

    [Fact]
    public async Task ImportMangaLibProfileAsync_ZeroOrEmptyUserId_ExtractsFromSavedJwtToken()
    {
        using var db = CreateDbContext();
        var jwt = MakeJwt("""{"sub":"424242"}""");
        var options = Options.Create(new ExternalApiOptions());
        options.Value.SetKey("sociallib", jwt);

        var requestedUrls = new ConcurrentBag<string>();
        var factory = new StubHttpClientFactory(req =>
        {
            var url = req.RequestUri!.ToString();
            requestedUrls.Add(url);

            if (url.Contains("/bookmarks/folder/"))
                return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[]}""") };

            if (url.Contains("status=1") && url.Contains("page=1"))
            {
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""{"data":[{"rus_name":"Берсерк","slug_url":"berserk","site_id":1,"status":1}]}""")
                };
            }

            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[]}""") };
        });

        var handler = new ImportMediaHandler(db, factory, new ConfigurationBuilder().Build(), options);
        var result = await handler.ImportMangaLibProfileAsync(
            new MangaLibProfileRequest(ProfileUrlOrId: "0", SiteIds: [1], StatusIds: [1], IncludeCustomFolders: false),
            CancellationToken.None);

        result.IsSuccess.Should().BeTrue();
        result.Value!.ImportedCount.Should().Be(1);
        requestedUrls.Should().Contain(u => u.Contains("user_id=424242"));
        requestedUrls.Should().NotContain(u => u.Contains("user_id=0"));
    }

    [Fact]
    public async Task ImportMangaLibProfileAsync_NonJwtToken_ResolvesUserIdViaAuthMe()
    {
        using var db = CreateDbContext();
        var options = Options.Create(new ExternalApiOptions());
        options.Value.SetKey(ImportOnlyKeySources.MangaLib, "opaque_social_lib_token_1234567890");

        var requestedUrls = new ConcurrentBag<string>();
        var factory = new StubHttpClientFactory(req =>
        {
            var url = req.RequestUri!.ToString();
            requestedUrls.Add(url);

            if (url.EndsWith("/api/auth/me"))
            {
                req.Headers.Authorization?.Parameter.Should().Be("opaque_social_lib_token_1234567890");
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""{"data":{"id":777888,"username":"otaku"}}""")
                };
            }

            if (url.Contains("/bookmarks/folder/"))
                return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[]}""") };

            if (url.Contains("status=1") && url.Contains("page=1"))
            {
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""{"data":[{"rus_name":"Монстр","slug_url":"monster","site_id":1,"status":1}]}""")
                };
            }

            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[]}""") };
        });

        var handler = new ImportMediaHandler(db, factory, new ConfigurationBuilder().Build(), options);
        var result = await handler.ImportMangaLibProfileAsync(
            new MangaLibProfileRequest(ProfileUrlOrId: "", SiteIds: [1], StatusIds: [1], IncludeCustomFolders: false),
            CancellationToken.None);

        result.IsSuccess.Should().BeTrue();
        result.Value!.ImportedCount.Should().Be(1);
        requestedUrls.Should().Contain(u => u.EndsWith("/api/auth/me"));
        requestedUrls.Should().Contain(u => u.Contains("user_id=777888"));
    }

    [Fact]
    public async Task ImportMangaLibProfileAsync_MultipleSites_ParallelImportToleratesSingleSiteError()
    {
        using var db = CreateDbContext();
        var options = Options.Create(new ExternalApiOptions());
        var factory = new StubHttpClientFactory(req =>
        {
            var url = req.RequestUri!.ToString();
            if (url.Contains("site_id=5"))
            {
                throw new HttpRequestException("Simulated AnimeLib mirror timeout");
            }

            if (url.Contains("/bookmarks/folder/"))
                return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[]}""") };

            if (url.Contains("site_id=1") && url.Contains("status=1"))
            {
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""{"data":[{"rus_name":"Ван Пис","slug_url":"one-piece","site_id":1,"status":1}]}""")
                };
            }

            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[]}""") };
        });

        var handler = new ImportMediaHandler(db, factory, new ConfigurationBuilder().Build(), options);
        var result = await handler.ImportMangaLibProfileAsync(
            new MangaLibProfileRequest(ProfileUrlOrId: "123456", SiteIds: [1, 5], StatusIds: [1], IncludeCustomFolders: false),
            CancellationToken.None);

        result.IsSuccess.Should().BeTrue();
        result.Value!.ImportedCount.Should().Be(1);
    }

    [Theory]
    [InlineData("""{"sub":"7654321"}""")]
    [InlineData("""{"sub":7654321}""")]
    public async Task ImportMangaLibProfileAsync_ExtractsUserIdFromStringOrNumericSub(string payloadJson)
    {
        using var db = CreateDbContext();
        var jwt = MakeJwt(payloadJson);
        var options = Options.Create(new ExternalApiOptions());
        options.Value.SetKey(ImportOnlyKeySources.MangaLib, jwt);

        var requestedUrls = new ConcurrentBag<string>();
        var factory = new StubHttpClientFactory(req =>
        {
            var url = req.RequestUri!.ToString();
            requestedUrls.Add(url);

            if (url.Contains("/bookmarks/folder/"))
                return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[]}""") };

            if (url.Contains("status=1") && url.Contains("page=1"))
            {
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""{"data":[{"rus_name":"Блич","slug_url":"bleach","site_id":1,"status":1}]}""")
                };
            }

            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[]}""") };
        });

        var handler = new ImportMediaHandler(db, factory, new ConfigurationBuilder().Build(), options);
        var result = await handler.ImportMangaLibProfileAsync(
            new MangaLibProfileRequest(ProfileUrlOrId: "", SiteIds: [1], StatusIds: [1], IncludeCustomFolders: false),
            CancellationToken.None);

        result.IsSuccess.Should().BeTrue();
        requestedUrls.Should().Contain(u => u.Contains("user_id=7654321"));
        requestedUrls.Should().NotContain(u => u.EndsWith("/api/auth/me"));
    }

    [Fact]
    public async Task ImportMangaLibProfileAsync_AuthMeFallsBackToMangalibMeWithHeaders()
    {
        using var db = CreateDbContext();
        var options = Options.Create(new ExternalApiOptions());
        options.Value.SetKey("sociallib", "opaque_token_without_jwt_sub_123456");

        var requestedUrls = new ConcurrentBag<string>();
        var factory = new StubHttpClientFactory(req =>
        {
            var url = req.RequestUri!.ToString();
            requestedUrls.Add(url);

            if (url == "https://api.cdnlibs.org/api/auth/me")
            {
                return new HttpResponseMessage(HttpStatusCode.BadGateway);
            }

            if (url == "https://api.mangalib.me/api/auth/me")
            {
                req.Headers.Authorization?.Scheme.Should().Be("Bearer");
                req.Headers.Authorization?.Parameter.Should().Be("opaque_token_without_jwt_sub_123456");
                req.Headers.GetValues("Site-Id").Should().Contain("1");
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""{"data":{"id":909090,"username":"fallback_user"}}""")
                };
            }

            if (url.Contains("/bookmarks/folder/"))
                return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[]}""") };

            if (url.Contains("status=1") && url.Contains("page=1"))
            {
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""{"data":[{"rus_name":"Клеймор","slug_url":"claymore","site_id":1,"status":1}]}""")
                };
            }

            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[]}""") };
        });

        var handler = new ImportMediaHandler(db, factory, new ConfigurationBuilder().Build(), options);
        var result = await handler.ImportMangaLibProfileAsync(
            new MangaLibProfileRequest(ProfileUrlOrId: "", SiteIds: [1], StatusIds: [1], IncludeCustomFolders: false),
            CancellationToken.None);

        result.IsSuccess.Should().BeTrue();
        requestedUrls.Should().Contain("https://api.cdnlibs.org/api/auth/me");
        requestedUrls.Should().Contain("https://api.mangalib.me/api/auth/me");
        requestedUrls.Should().Contain(u => u.Contains("user_id=909090"));
    }

    [Fact]
    public async Task SourceStatusHandlers_ExposeServerExtractedUserIdFromRawToken()
    {
        var jwt = MakeJwt("""{"sub":"7654321"}""");
        var options = Options.Create(new ExternalApiOptions());
        options.Value.SetKey(ImportOnlyKeySources.MangaLib, jwt);

        var keyStatusHandler = new GetSourceKeyStatusHandler(options);
        var keyStatus = await keyStatusHandler.HandleAsync(new GetSourceKeyStatusQuery("mangalib"), CancellationToken.None);

        keyStatus.IsSuccess.Should().BeTrue();
        keyStatus.Value!.HasKey.Should().BeTrue();
        keyStatus.Value.UserId.Should().Be(7654321);
        keyStatus.Value.MaskedKey.Should().Contain("•");

        var sourcesHandler = new GetSourcesHandler(
            [new SocialLibMetadataProvider(new StubHttpClientFactory(_ => new HttpResponseMessage(HttpStatusCode.OK)), options)],
            options,
            new StubPriorityService(),
            new ProxySettingsService());
        var sourcesResult = await sourcesHandler.HandleAsync(CancellationToken.None);

        sourcesResult.IsSuccess.Should().BeTrue();
        var socialLib = sourcesResult.Value!.Single(s => s.Id == "sociallib");
        socialLib.HasSession.Should().BeTrue();
        socialLib.UserId.Should().Be(7654321);
        socialLib.MaskedSession.Should().Contain("•");
    }

    [Fact]
    public async Task SourceStatusHandlers_FallbackToAuthMe_WhenTokenHasNoEmbeddedUserId()
    {
        var opaqueToken = "opaque_social_lib_token_no_jwt_sub_987654";
        var options = Options.Create(new ExternalApiOptions());
        options.Value.SetKey(ImportOnlyKeySources.MangaLib, opaqueToken);

        var factory = new StubHttpClientFactory(req =>
        {
            if (req.RequestUri!.ToString() == "https://api.cdnlibs.org/api/auth/me")
            {
                req.Headers.Authorization?.Scheme.Should().Be("Bearer");
                req.Headers.Authorization?.Parameter.Should().Be(opaqueToken);
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""{"data":{"id":3915258,"username":"4svFox"}}""")
                };
            }
            return new HttpResponseMessage(HttpStatusCode.OK);
        });

        var keyStatusHandler = new GetSourceKeyStatusHandler(options, httpClientFactory: factory);
        var keyStatus = await keyStatusHandler.HandleAsync(new GetSourceKeyStatusQuery("mangalib"), CancellationToken.None);

        keyStatus.IsSuccess.Should().BeTrue();
        keyStatus.Value!.UserId.Should().Be(3915258);

        var sourcesHandler = new GetSourcesHandler(
            [new SocialLibMetadataProvider(factory, options)],
            options,
            new StubPriorityService(),
            new ProxySettingsService(),
            dbManager: null,
            httpClientFactory: factory);
        var sourcesResult = await sourcesHandler.HandleAsync(CancellationToken.None);

        sourcesResult.IsSuccess.Should().BeTrue();
        sourcesResult.Value!.Single(s => s.Id == "sociallib").UserId.Should().Be(3915258);
    }

    [Fact]
    public async Task ImportMangaLibProfileAsync_PaginatesAllPagesWhenPerPage24_AndFiltersStrictFolder()
    {
        using var db = CreateDbContext();
        var options = Options.Create(new ExternalApiOptions());
        var page1Called = false;
        var page2Called = false;

        var factory = new StubHttpClientFactory(req =>
        {
            var url = req.RequestUri!.ToString();
            if (url.Contains("/bookmarks/folder/"))
            {
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""
                    {
                      "data": [
                        { "id": 1, "name": "Читаю", "count": 5 },
                        { "id": 4, "name": "Прочитано", "count": 26 },
                        { "id": 24, "name": "Просмотрено", "count": 1 },
                        { "id": 2487340, "name": "Жду", "count": 3 }
                      ]
                    }
                    """)
                };
            }

            // Custom folder or other folders must NEVER be queried when StatusIds=[4]
            if (url.Contains("status=1") || url.Contains("status=2487340"))
                throw new InvalidOperationException($"Unexpected folder query: {url}");

            if (url.Contains("site_id=1") && url.Contains("status=4") && url.Contains("page=1"))
            {
                page1Called = true;
                var items = Enumerable.Range(1, 24).Select(i =>
                    $$$"""{"status":4,"media":{"id":{{{i}}},"rus_name":"Тайтл {{{i}}}","slug_url":"{{{i}}}--title-{{{i}}}","site":1}}""");
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent($$$"""{"data":[{{{string.Join(",", items)}}}],"meta":{"current_page":1,"next_page_url":true}}""")
                };
            }

            if (url.Contains("site_id=1") && url.Contains("status=4") && url.Contains("page=2"))
            {
                page2Called = true;
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""
                    {
                      "data": [
                        {"status":4,"media":{"id":25,"rus_name":"Тайтл 25","slug_url":"25--title-25","site":1}},
                        {"status":4,"media":{"id":26,"rus_name":"Тайтл 26","slug_url":"26--title-26","site":1}},
                        {"status":2,"media":{"id":999,"rus_name":"Утечка В планах","slug_url":"999--leak","site":1}}
                      ],
                      "meta": {"current_page":2,"next_page_url":false}
                    }
                    """)
                };
            }

            if (url.Contains("site_id=5") && url.Contains("status=24") && url.Contains("page=1"))
            {
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent("""
                    {
                      "data": [{"status":24,"media":{"id":500,"rus_name":"Аниме Просмотрено","slug_url":"500--anime","site":5}}],
                      "meta": {"current_page":1,"next_page_url":false}
                    }
                    """)
                };
            }

            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"data":[],"meta":{"next_page_url":false}}""") };
        });

        var handler = new ImportMediaHandler(db, factory, new ConfigurationBuilder().Build(), options);
        var preview = await handler.PreviewAsync(new ImportPreviewRequest(
            Provider: "mangalib",
            ProfileUrlOrId: "123456",
            SiteIds: [1, 5],
            StatusIds: [4],
            IncludeCustomFolders: true), CancellationToken.None);

        preview.IsSuccess.Should().BeTrue();
        page1Called.Should().BeTrue();
        page2Called.Should().BeTrue();
        preview.Value!.TotalCount.Should().Be(27);
        preview.Value.Items.Should().OnlyContain(i => i.Status == MediaTracker.Server.Domain.Entities.MediaStatus.Completed);
        preview.Value.Items.Should().NotContain(i => i.Title == "Утечка В планах");
        preview.Value.CountsBySite.Should().ContainKey("MangaLib").WhoseValue.Should().Be(26);
        preview.Value.CountsBySite.Should().ContainKey("AnimeLib").WhoseValue.Should().Be(1);
    }

    [Fact]
    public async Task Import_DoesNotCollapseSameTitleAcrossMangaBookAndAnime()
    {
        using var db = CreateDbContext();
        var options = Options.Create(new ExternalApiOptions());
        var handler = new ImportMediaHandler(
            db,
            new StubHttpClientFactory(_ => new HttpResponseMessage(HttpStatusCode.OK)),
            new ConfigurationBuilder().Build(),
            options);

        var items = new List<ParsedMediaItemDto>
        {
            new("Поднятие уровня в одиночку", "manga", MediaTracker.Server.Domain.Entities.MediaStatus.Completed, ExternalId: "100--solo", ExternalSource: "MangaLib"),
            new("Поднятие уровня в одиночку", "book", MediaTracker.Server.Domain.Entities.MediaStatus.Completed, ExternalId: "100--solo", ExternalSource: "RanobeLib"),
            new("Поднятие уровня в одиночку", "anime", MediaTracker.Server.Domain.Entities.MediaStatus.Completed, ExternalId: "100--solo", ExternalSource: "AnimeLib"),
        };

        var commitResult = await handler.CommitAsync(new ImportCommitRequest(items, SkipDuplicates: true), CancellationToken.None);
        commitResult.ImportedCount.Should().Be(3);
        commitResult.SkippedDuplicates.Should().Be(0);

        var saved = await db.LoadAllMediaItemsAsync();
        saved.Should().HaveCount(3);
        saved.OfType<MediaTracker.Server.Domain.Entities.Manga>().Should().ContainSingle();
        saved.OfType<MediaTracker.Server.Domain.Entities.Book>().Should().ContainSingle();
        saved.OfType<MediaTracker.Server.Domain.Entities.TvShow>().Should().ContainSingle();
    }

    [Fact]
    public async Task ImportMangaLib_WithoutCompletedDate_LeavesFinishedAtNull_AndParsesBookmarkDatesWhenPresent()
    {
        using var db = CreateDbContext();
        var options = Options.Create(new ExternalApiOptions());
        var handler = new ImportMediaHandler(
            db,
            new StubHttpClientFactory(_ => new HttpResponseMessage(HttpStatusCode.OK)),
            new ConfigurationBuilder().Build(),
            options);

        var json = """
        [
          {
            "rus_name": "Берсерк (HentaiLib)",
            "slug_url": "101--no-dates",
            "site_id": 4,
            "status": 4,
            "media": { "id": 101, "updated_at": "2025-12-01T00:00:00Z" }
          },
          {
            "rus_name": "Клинок с датой закладки",
            "slug_url": "102--with-dates",
            "site_id": 1,
            "status": 4,
            "created_at": "2023-04-10T08:00:00Z",
            "updated_at": "2024-06-15T14:30:00Z"
          }
        ]
        """;

        var parsed = MediaTracker.Server.Features.Media.Import.Parsers.MangalibParser.Parse(json);
        parsed.Should().HaveCount(2);

        parsed[0].CompletedAt.Should().BeNull("MangaLib/HentaiLib without completion date must not fabricate UtcNow");
        parsed[0].UpdatedAt.Should().BeNull("catalog media.updated_at must not be mistaken for user bookmark activity");
        parsed[0].CreatedAt.Should().BeNull();

        parsed[1].CompletedAt.Should().BeNull("MangaLib bookmark without explicit completed_at leaves CompletedAt null");
        parsed[1].CreatedAt.Should().Be(new DateTime(2023, 4, 10, 8, 0, 0, DateTimeKind.Utc));
        parsed[1].UpdatedAt.Should().Be(new DateTime(2024, 6, 15, 14, 30, 0, DateTimeKind.Utc));

        var commitResult = await handler.CommitAsync(new ImportCommitRequest([.. parsed], SkipDuplicates: true), CancellationToken.None);
        commitResult.ImportedCount.Should().Be(2);

        var all = await db.LoadAllMediaItemsAsync();
        var noDates = all.Single(x => x.Title == "Берсерк (HentaiLib)");
        noDates.FinishedAt.Should().BeNull();
        noDates.LastActivityAt.Should().BeNull();

        var withDates = all.Single(x => x.Title == "Клинок с датой закладки");
        withDates.FinishedAt.Should().BeNull();
        withDates.CreatedAt.Should().Be(new DateTime(2023, 4, 10, 8, 0, 0, DateTimeKind.Utc));
        withDates.LastActivityAt.Should().Be(new DateTime(2024, 6, 15, 14, 30, 0, DateTimeKind.Utc));
    }

    private sealed class StubPriorityService : ISourcePriorityService
    {
        public int Version => 1;
        public ValueTask<IReadOnlyList<string>> GetPrioritiesAsync(string type, CancellationToken ct) =>
            ValueTask.FromResult<IReadOnlyList<string>>(Array.Empty<string>());
        public Task<IReadOnlySet<string>> GetDisabledSourcesAsync(CancellationToken ct) =>
            Task.FromResult<IReadOnlySet<string>>(new HashSet<string>());
        public Task SetSourceEnabledAsync(string sourceId, bool enabled, CancellationToken ct) =>
            Task.CompletedTask;
        public void InvalidateCache() { }
    }
}
