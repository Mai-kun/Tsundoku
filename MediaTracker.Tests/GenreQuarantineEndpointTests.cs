using System.Net;
using System.Net.Http.Json;
using FluentAssertions;
using MediaTracker.Server.Features.Settings.GenreQuarantine;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

/// <summary>
/// Эндпоинт карантина жанров: GET /api/settings/genres/quarantine отдаёт топ-теги,
/// отфильтрованные резолвером, DELETE очищает таблицу.
/// </summary>
public class GenreQuarantineEndpointTests : IClassFixture<CustomWebApplicationFactory>
{
    private readonly CustomWebApplicationFactory _factory;
    private readonly HttpClient _client;

    public GenreQuarantineEndpointTests(CustomWebApplicationFactory factory)
    {
        _factory = factory;
        _client = factory.CreateClient();
    }

    private async Task ResetQuarantineAsync()
    {
        using var scope = _factory.Services.CreateScope();
        await scope.ServiceProvider.GetRequiredService<UnknownGenreTagStore>().ClearAsync();
    }

    [Fact]
    public async Task Quarantine_ReturnsSeededTagsOrderedByHits_AndDeleteClears()
    {
        try
        {
            var storeSeed = await SeedAsync();
            storeSeed.Record(null, "космическая корзина", "Космическая корзина");
            storeSeed.Record(null, "космическая корзина", "Космическая корзина");
            storeSeed.Record("tmdb", "junk id", "Junk ID");

            var response = await _client.GetAsync("/api/settings/genres/quarantine");
            response.StatusCode.Should().Be(HttpStatusCode.OK);

            var tags = (await response.Content.ReadFromJsonAsync<UnknownGenreTagDto[]>(JsonOpts))!;
            tags.Should().Contain(t => t.NormalizedTag == "космическая корзина" && t.HitCount == 2 && t.Provider == "");
            tags.Should().Contain(t => t.NormalizedTag == "junk id" && t.Provider == "tmdb");
            // Топ-тег с двумя хитами идёт первым.
            tags[0].NormalizedTag.Should().Be("космическая корзина");

            var delete = await _client.DeleteAsync("/api/settings/genres/quarantine");
            delete.StatusCode.Should().Be(HttpStatusCode.NoContent);

            var after = await _client.GetFromJsonAsync<UnknownGenreTagDto[]>("/api/settings/genres/quarantine", JsonOpts);
            after.Should().BeEmpty();
        }
        finally
        {
            await ResetQuarantineAsync();
        }
    }

    private async Task<UnknownGenreTagStore> SeedAsync()
    {
        using var scope = _factory.Services.CreateScope();
        var store = scope.ServiceProvider.GetRequiredService<UnknownGenreTagStore>();
        await store.ClearAsync();
        return store;
    }

    private static readonly System.Text.Json.JsonSerializerOptions JsonOpts = new(System.Text.Json.JsonSerializerDefaults.Web);
}
