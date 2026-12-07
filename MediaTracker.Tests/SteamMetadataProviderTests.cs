using System.Net;
using System.Text;
using FluentAssertions;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Media.Import.Parsers;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.Steam;
using Xunit;

namespace MediaTracker.Tests;

public sealed class SteamMetadataProviderTests
{
    [Theory]
    [InlineData("Dishonored RHCP", "Dishonored")]
    [InlineData("Dishonored [RU/CIS] (Low Violence) ROW", "Dishonored")]
    [InlineData("Dishonored (RU)", "Dishonored")]
    [InlineData("Dishonored - [RU]", "Dishonored")]
    [InlineData("Dishonored - JP", "Dishonored")]
    [InlineData("Dishonored DE", "Dishonored")]
    [InlineData("It Takes Two Friend's Pass", "It Takes Two")]
    [InlineData("It Takes Two - Friend’s Pass", "It Takes Two")]
    [InlineData("It Takes Two Friends Pass", "It Takes Two")]
    [InlineData("Saints Row", "Saints Row")]
    [InlineData("CIS Operations", "CIS Operations")]
    public void CleanSteamTitle_StripsTechnicalSuffixes(string title, string expected) =>
        SteamTitleRules.CleanSteamTitle(title).Should().Be(expected);

    [Fact]
    public async Task GetDetails_UsesHashedHeaderWhenLibraryCoverIsMissing()
    {
        const string header = "https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/3862670/hash/header.jpg";
        using var handler = new StubHandler((path, _) => path switch
        {
            "/api/appdetails" => $$$$"""{"3862670":{"success":true,"data":{"name":"Shelldiver","header_image":"{{{{header}}}}"}}}""",
            "/appreviews/3862670" => """{}""",
            _ => throw new InvalidOperationException($"Unexpected path {path}"),
        }, libraryCoverExists: false);
        using var client = CreateClient(handler);

        var dto = await new SteamMetadataProvider(new StubFactory(client))
            .GetDetailsAsync("3862670", "Shelldiver", CancellationToken.None);

        dto!.CoverUrl.Should().Be(header);
    }

    [Fact]
    public void SteamImport_KeepsOwnedTitleAndAddsCleanedAlternative()
    {
        var item = SteamLibraryParser.Parse(
            """{"games":[{"appid":217980,"name":"Dishonored RHCP"}]}""").Should().ContainSingle().Subject;

        item.Title.Should().Be("Dishonored RHCP");
        item.ExternalId.Should().Be("217980");
        item.AlternativeTitles.Should().ContainSingle().Which.Should().Be("Dishonored");
    }

    [Fact]
    public async Task GetDetails_RetriesOwnedAppInRussianRegion()
    {
        using var handler = new StubHandler((path, query) => (path, query) switch
        {
            ("/api/appdetails", "?appids=217980&l=russian&cc=US") => Missing,
            ("/api/appdetails", "?appids=217980&l=russian&cc=ru") =>
                """{"217980":{"success":true,"data":{"name":"Dishonored RHCP","short_description":"Regional description"}}}""",
            ("/appreviews/217980", _) => """{}""",
            _ => throw new InvalidOperationException($"Unexpected request {path}{query}"),
        });
        using var client = CreateClient(handler);

        var dto = await new SteamMetadataProvider(new StubFactory(client))
            .GetDetailsAsync("217980", "Dishonored RHCP", CancellationToken.None);

        dto.Should().NotBeNull();
        dto!.ExternalId.Should().Be("217980");
        dto.SteamAppId.Should().Be("217980");
        dto.Description.Should().Be("Regional description");
        dto.Synonyms.Should().Contain("Dishonored");
        handler.Requests.Should().HaveCount(4);
    }

    [Fact]
    public async Task GetDetails_UsesExactBaseStoreMatchAndKeepsOwnedAppId()
    {
        using var handler = new StubHandler((path, query) => (path, query) switch
        {
            ("/api/appdetails", "?appids=217980&l=russian&cc=US" or "?appids=217980&l=russian&cc=ru") => Missing,
            ("/api/storesearch/", "?term=Dishonored&l=english&cc=US") =>
                """{"items":[{"id":403640,"name":"Dishonored 2"},{"id":217980,"name":"Dishonored RHCP"},{"id":205100,"name":"Dishonored"}]}""",
            ("/api/appdetails", "?appids=205100&l=russian&cc=US") =>
                """
                {"205100":{"success":true,"data":{"name":"Dishonored","short_description":"Base description",
                  "developers":["Arkane Studios"],"genres":[{"description":"Action"}],"release_date":{"date":"Oct 9, 2012"}}}}
                """,
            ("/appreviews/205100", _) => """{"query_summary":{"total_reviews":100,"total_positive":96}}""",
            _ => throw new InvalidOperationException($"Unexpected request {path}{query}"),
        });
        using var client = CreateClient(handler);

        var dto = await new SteamMetadataProvider(new StubFactory(client))
            .GetDetailsAsync("217980", "Dishonored RHCP", CancellationToken.None);

        dto.Should().NotBeNull();
        dto!.ExternalId.Should().Be("217980");
        dto.SteamAppId.Should().Be("217980");
        dto.Description.Should().Be("Base description");
        dto.Studio.Should().Be("Arkane Studios");
        dto.Genres.Should().ContainSingle().Which.Should().Be("Action");
        dto.ReleaseYear.Should().Be(2012);
        dto.CoverUrl.Should().Contain("/205100/");
        dto.Synonyms.Should().Contain("Dishonored");
        dto.Rating.Should().Be(9.6);
        handler.Requests.Should().HaveCount(6);
    }

    [Fact]
    public async Task GetDetails_DoesNotUseSequelWhenExactBaseTitleIsAbsent()
    {
        using var handler = new StubHandler((path, _) => path switch
        {
            "/api/appdetails" => Missing,
            "/api/storesearch/" => """{"items":[{"id":403640,"name":"Dishonored 2"}]}""",
            _ => throw new InvalidOperationException($"Unexpected path {path}"),
        });
        using var client = CreateClient(handler);

        var dto = await new SteamMetadataProvider(new StubFactory(client))
            .GetDetailsAsync("217980", "Dishonored RHCP", CancellationToken.None);

        dto.Should().BeNull();
        handler.Requests.Should().HaveCount(3);
    }

    private const string Missing = """{"217980":{"success":false}}""";

    private static HttpClient CreateClient(HttpMessageHandler handler) =>
        new(handler, disposeHandler: false) { BaseAddress = new Uri(SteamMetadataProvider.Source.BaseAddress) };

    private sealed class StubFactory(HttpClient client) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => client;
    }

    private sealed class StubHandler(Func<string, string, string> respond, bool libraryCoverExists = true) : HttpMessageHandler
    {
        public List<Uri> Requests { get; } = [];

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            var uri = request.RequestUri!;
            Requests.Add(uri);
            if (request.Method == HttpMethod.Head && uri.AbsolutePath.EndsWith("/library_600x900.jpg", StringComparison.Ordinal))
            {
                return Task.FromResult(new HttpResponseMessage(libraryCoverExists ? HttpStatusCode.OK : HttpStatusCode.NotFound));
            }
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(respond(uri.AbsolutePath, uri.Query), Encoding.UTF8, "application/json")
            });
        }
    }
}
