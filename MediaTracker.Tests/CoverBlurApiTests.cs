using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CoverBlurApiTests(CustomWebApplicationFactory factory)
    : IClassFixture<CustomWebApplicationFactory>
{
    private readonly HttpClient _client = factory.CreateClient();

    [Fact]
    public async Task MediaCoverInheritsSourceUntilAnOverrideIsSetAndCanBeReset()
    {
        var id = await AddMovieAsync("Cover blur settings test", "AniList");
        var path = $"/api/media/{id}";
        // Warm both caches before changing the source settings.
        Assert.False((await ReadAsync(path)).GetProperty("isCoverBlurred").GetBoolean());
        Assert.False((await ReadCardAsync(id)).GetProperty("isCoverBlurred").GetBoolean());

        var update = await _client.PutAsJsonAsync("/api/settings", new
        {
            blurredCoverSources = new[] { " AniList ", "ANILIST" },
        });
        Assert.Equal(HttpStatusCode.OK, update.StatusCode);
        var settings = await update.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal("anilist", settings.GetProperty("blurredCoverSources")[0].GetString());
        Assert.Equal(1, settings.GetProperty("blurredCoverSources").GetArrayLength());
        Assert.True((await ReadAsync(path)).GetProperty("isCoverBlurred").GetBoolean());
        Assert.True((await ReadCardAsync(id)).GetProperty("isCoverBlurred").GetBoolean());

        await SetOverrideAsync(id, false);
        Assert.False((await ReadCardAsync(id)).GetProperty("isCoverBlurred").GetBoolean());
        Assert.False((await ReadAsync(path)).GetProperty("coverBlurOverride").GetBoolean());

        Assert.Equal(HttpStatusCode.BadRequest, (await _client.PatchAsJsonAsync($"{path}/cover-blur", new { })).StatusCode);
        Assert.False((await ReadAsync(path)).GetProperty("isCoverBlurred").GetBoolean());

        await SetOverrideAsync(id, null, inheritedBlur: true);
        Assert.True((await ReadCardAsync(id)).GetProperty("isCoverBlurred").GetBoolean());
        await SetOverrideAsync(id, true);

        update = await _client.PutAsJsonAsync("/api/settings", new { blurredCoverSources = Array.Empty<string>() });
        Assert.Equal(HttpStatusCode.OK, update.StatusCode);
        Assert.True((await ReadAsync(path)).GetProperty("isCoverBlurred").GetBoolean());
        Assert.True((await ReadCardAsync(id)).GetProperty("coverBlurOverride").GetBoolean());
    }

    [Theory]
    [InlineData("animelib")]
    [InlineData("hentailib")]
    [InlineData("mangalib")]
    [InlineData("ranobelib")]
    [InlineData("slashlib")]
    [InlineData("sociallib")]
    public async Task BlurDefaultsKeepSocialLibSitesSeparate(string selectedSource)
    {
        var sourceNames = new[] { "AnimeLib", "HentaiLib", "MangaLib", "RanobeLib", "SlashLib", "SocialLib" };
        var ids = new Dictionary<string, Guid>();
        foreach (var source in sourceNames)
            ids[source.ToLowerInvariant()] = await AddMovieAsync($"Cover blur {source} test", source);

        try
        {
            using var update = await _client.PutAsJsonAsync("/api/settings", new
            {
                blurredCoverSources = new[] { selectedSource },
            });
            Assert.Equal(HttpStatusCode.OK, update.StatusCode);
            var settings = await ReadAsync("/api/settings");
            Assert.Equal(selectedSource, settings.GetProperty("blurredCoverSources").EnumerateArray().Single().GetString());
            foreach (var (source, id) in ids)
            {
                var media = await ReadAsync($"/api/media/{id}");
                Assert.Equal(source == selectedSource, media.GetProperty("isCoverBlurred").GetBoolean());
            }
        }
        finally
        {
            using var update = await _client.PutAsJsonAsync("/api/settings", new { blurredCoverSources = Array.Empty<string>() });
            update.EnsureSuccessStatusCode();
        }
    }

    [Fact]
    public async Task BlurDefaultsRejectUnknownSource()
    {
        using var update = await _client.PutAsJsonAsync("/api/settings", new
        {
            blurredCoverSources = new[] { "unknown-provider" },
        });
        Assert.Equal(HttpStatusCode.BadRequest, update.StatusCode);
    }

    [Fact]
    public async Task FranchiseUsesActualDisplayedMemberCoverAndPooledBlurStates()
    {
        var firstId = await AddMovieAsync("Cover blur group 1", "AniList");
        var secondId = await AddMovieAsync("Cover blur group 2", "Steam");
        await SetOverrideAsync(firstId, true);
        await SetOverrideAsync(secondId, false);

        var created = await _client.PostAsJsonAsync("/api/franchises", new
        {
            mediaItemIds = new[] { firstId, secondId },
            title = "Cover blur group",
        });
        created.EnsureSuccessStatusCode();
        var id = (await created.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
        var summary = (await ReadAsync($"/api/franchises/{id}/details")).GetProperty("summary");
        Assert.True(summary.GetProperty("isCoverBlurred").GetBoolean());
        Assert.Equal(firstId, summary.GetProperty("coverMediaId").GetGuid());

        var update = await _client.PutAsJsonAsync($"/api/franchises/{id}", new { primaryCoverMediaId = secondId });
        update.EnsureSuccessStatusCode();
        var details = await ReadAsync($"/api/franchises/{id}/details");
        summary = details.GetProperty("summary");
        Assert.False(summary.GetProperty("isCoverBlurred").GetBoolean());
        Assert.Equal(secondId, summary.GetProperty("coverMediaId").GetGuid());
        var pooled = details.GetProperty("pooledCovers").EnumerateArray().ToArray();
        Assert.True(pooled.Single(cover => cover.GetProperty("mediaId").GetGuid() == firstId)
            .GetProperty("isCoverBlurred").GetBoolean());
        Assert.False(pooled.Single(cover => cover.GetProperty("mediaId").GetGuid() == secondId)
            .GetProperty("isCoverBlurred").GetBoolean());

        var groupCard = await ReadCardAsync(id);
        Assert.Equal(secondId, groupCard.GetProperty("coverMediaId").GetGuid());
        Assert.False(groupCard.GetProperty("isCoverBlurred").GetBoolean());

        update = await _client.PutAsJsonAsync($"/api/franchises/{id}", new { customCoverUrl = "/covers/custom" });
        update.EnsureSuccessStatusCode();
        summary = (await ReadAsync($"/api/franchises/{id}/details")).GetProperty("summary");
        Assert.Equal("/covers/custom", summary.GetProperty("coverUrl").GetString());
        if (summary.TryGetProperty("coverMediaId", out var customCoverMediaId))
            Assert.Equal(JsonValueKind.Null, customCoverMediaId.ValueKind);
        Assert.False(summary.GetProperty("isCoverBlurred").GetBoolean());
    }

    private async Task<Guid> AddMovieAsync(string title, string externalSource)
    {
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var movie = new Movie { Title = title, ExternalSource = externalSource, CoverUrl = $"/covers/{Guid.NewGuid():N}" };
        await db.InsertMediaItemAsync(movie);
        return movie.Id;
    }

    private async Task SetOverrideAsync(Guid id, bool? isCoverBlurred, bool inheritedBlur = false)
    {
        var update = await _client.PatchAsJsonAsync($"/api/media/{id}/cover-blur", new { isCoverBlurred });
        Assert.Equal(HttpStatusCode.OK, update.StatusCode);
        var result = await update.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(isCoverBlurred ?? inheritedBlur, result.GetProperty("isCoverBlurred").GetBoolean());
        var savedOverride = result.GetProperty("coverBlurOverride");
        if (isCoverBlurred is { } value)
            Assert.Equal(value, savedOverride.GetBoolean());
        else
            Assert.Equal(JsonValueKind.Null, savedOverride.ValueKind);
    }

    private async Task<JsonElement> ReadAsync(string path) => await _client.GetFromJsonAsync<JsonElement>(path);

    private async Task<JsonElement> ReadCardAsync(Guid id) =>
        (await ReadAsync("/api/media?type=movie")).EnumerateArray()
        .Single(card => card.GetProperty("id").GetGuid() == id);
}
