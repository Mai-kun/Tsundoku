using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.Calendar;
using MediaTracker.Server.Features.Seasons.UpdateSeasonProgress;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

/// <summary>
/// Thin-payload endpoints that unit tests cannot reach: calendar aggregation, season progress,
/// creator summary, reading settings and media list filtering surface.
/// </summary>
public class EndpointsIntegrationTests : IClassFixture<CustomWebApplicationFactory>
{
    private readonly CustomWebApplicationFactory _factory;
    private readonly HttpClient _client;
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public EndpointsIntegrationTests(CustomWebApplicationFactory factory)
    {
        _factory = factory;
        _client = factory.CreateClient();
    }

    private static TvShow SeedShow(string title, int totalEpisodes, int currentEpisode)
    {
        var show = new TvShow { Title = title, Status = MediaStatus.InProgress };
        show.Seasons.Add(new TvSeason { SeasonNumber = 1, Title = title + " S1", TotalEpisodes = totalEpisodes, CurrentEpisode = currentEpisode, EpisodesData = "[]" });
        return show;
    }

    [Fact]
    public async Task Calendar_ShouldRejectInvertedRange()
    {
        var response = await _client.GetAsync("/api/media/calendar?from=2026-01-10&to=2026-01-01");

        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task Calendar_ShouldReturnAirDatesAndPlannedReleases()
    {
        // seed through the scope: a show with a dated episode in the current month and a planned title
        var showId = Guid.NewGuid();
        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var show = SeedShow("Seasonal Show", totalEpisodes: 12, currentEpisode: 2);
            show.Id = showId;
            show.Seasons.Single().EpisodesData = $$"""[{"Number":1,"Title":"Ep","AirDate":"{{DateTime.UtcNow:yyyy-MM-dd}}"}]""";
            db.MediaItems.Add(show);
            db.MediaItems.Add(new Movie { Title = "Upcoming Films", Status = MediaStatus.Planned, ReleaseDate = DateTime.UtcNow });
            await db.SaveChangesAsync();
        }

        var response = await _client.GetAsync("/api/media/calendar");
        response.StatusCode.Should().Be(HttpStatusCode.OK);

        var schedule = await response.Content.ReadFromJsonAsync<CalendarScheduleDto>(JsonOptions);
        schedule.Should().NotBeNull();
        var kinds = schedule!.Days.SelectMany(d => d.Items).Select(i => i.Kind).ToList();
        kinds.Should().Contain("air_date");
        kinds.Should().Contain("release");
        schedule.Days.SelectMany(d => d.Items).Should().Contain(i => i.MediaId == showId && i.Kind == "air_date");
    }

    [Fact]
    public async Task CalendarAndIcs_ShouldExcludeLegacyGameChecksAndKeepGameReleases()
    {
        var date = new DateTime(2030, 12, 17, 12, 0, 0, DateTimeKind.Utc);
        var game = new VideoGame { Title = "Planned game", Platform = "PC", Status = MediaStatus.Planned, ReleaseDate = date };
        var manga = new Manga { Title = "Ongoing manga", ReleaseStatus = "RELEASING", NextAutoRefreshAt = date, AutoRefreshIntervalDays = 10 };
        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            await db.InsertMediaItemAsync(game);
            await db.InsertMediaItemAsync(manga);
            using var command = db.Connection.CreateCommand();
            command.CommandText = "UPDATE MediaItems SET NextAutoRefreshAt = @date, AutoRefreshIntervalDays = 10 WHERE Id = @id;";
            command.Parameters.AddWithValue("@id", game.Id);
            command.Parameters.AddWithValue("@date", date);
            Assert.Equal(1, await command.ExecuteNonQueryAsync());
        }

        const string range = "?from=2030-12-17&to=2030-12-17";
        var schedule = await _client.GetFromJsonAsync<CalendarScheduleDto>($"/api/media/calendar{range}", JsonOptions);
        var events = schedule!.Days.SelectMany(day => day.Items).ToList();
        Assert.Equal("release", Assert.Single(events, e => e.MediaId == game.Id).Kind);
        var check = Assert.Single(events, e => e.MediaId == manga.Id);
        Assert.Equal("auto_refresh", check.Kind);
        Assert.Contains("10", check.Details);

        var ics = await _client.GetStringAsync($"/api/media/calendar/ics{range}");
        Assert.Contains($"UID:{game.Id:D}-release-", ics);
        Assert.DoesNotContain($"UID:{game.Id:D}-auto_refresh-", ics);

        var detail = await _client.GetFromJsonAsync<JsonElement>($"/api/media/{game.Id}");
        Assert.False(detail.TryGetProperty("nextAutoRefreshAt", out var nextCheck) && nextCheck.ValueKind != JsonValueKind.Null);
        using var trigger = await _client.PostAsync($"/api/media/{game.Id}/auto-refresh/trigger", null);
        Assert.Equal(HttpStatusCode.BadRequest, trigger.StatusCode);
    }

    [Fact]
    public async Task AutoRefreshOverride_ShouldPersistAndExcludeChecksWithoutRemovingReleaseDates()
    {
        var today = DateTime.UtcNow.Date;
        var date = today.AddDays(3);
        var show = SeedShow("Scheduled show", totalEpisodes: 12, currentEpisode: 0);
        show.Status = MediaStatus.Planned;
        show.ReleaseDate = date;
        show.NextAutoRefreshAt = date;
        show.Seasons.Single().TvShowId = show.Id;
        show.Seasons.Single().EpisodesData = $$"""[{"Number":1,"Title":"Episode","AirDate":"{{date:yyyy-MM-dd}}"}]""";
        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        await db.InsertMediaItemAsync(show);
        await db.InsertTvSeasonAsync(show.Seasons.Single());

        var path = $"/api/media/{show.Id}/auto-refresh";
        var stale = await db.LoadMediaItemAsync(show.Id);
        var before = DateTime.UtcNow;
        using var fixedResponse = await _client.PutAsJsonAsync(path, new SetAutoRefreshRequest(3));
        fixedResponse.EnsureSuccessStatusCode();
        var fixedDetail = await fixedResponse.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(3, fixedDetail.GetProperty("autoRefreshOverrideDays").GetInt32());
        var fixedDate = fixedDetail.GetProperty("nextAutoRefreshAt").GetDateTime();
        Assert.InRange(fixedDate, before.AddDays(3), DateTime.UtcNow.AddDays(3));

        using var repeated = await _client.PutAsJsonAsync(path, new SetAutoRefreshRequest(3));
        repeated.EnsureSuccessStatusCode();
        var repeatedDetail = await repeated.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(fixedDate, repeatedDetail.GetProperty("nextAutoRefreshAt").GetDateTime());

        var range = $"?from={today:yyyy-MM-dd}&to={today.AddDays(10):yyyy-MM-dd}";
        var enabled = await _client.GetFromJsonAsync<CalendarScheduleDto>($"/api/media/calendar{range}", JsonOptions);
        Assert.Contains(enabled!.Days.SelectMany(day => day.Items), e => e.MediaId == show.Id && e.Kind == "auto_refresh");

        using var disabledResponse = await _client.PutAsJsonAsync(path, new SetAutoRefreshRequest(0));
        disabledResponse.EnsureSuccessStatusCode();
        var disabledDetail = await disabledResponse.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(0, disabledDetail.GetProperty("autoRefreshOverrideDays").GetInt32());
        Assert.False(disabledDetail.TryGetProperty("nextAutoRefreshAt", out var check) && check.ValueKind != JsonValueKind.Null);

        stale!.Notes = "Concurrent note";
        await db.UpdateMediaItemAsync(stale);
        var saved = await db.LoadMediaItemAsync(show.Id);
        Assert.Equal(0, saved!.AutoRefreshOverrideDays);
        Assert.Null(saved.NextAutoRefreshAt);
        Assert.Equal("Concurrent note", saved.Notes);

        // Even a stale date present in the database must stay out of public calendars.
        using var staleDate = db.Connection.CreateCommand();
        staleDate.CommandText = "UPDATE MediaItems SET NextAutoRefreshAt = @date WHERE Id = @id;";
        staleDate.Parameters.AddWithValue("@date", date);
        staleDate.Parameters.AddWithValue("@id", show.Id);
        Assert.Equal(1, await staleDate.ExecuteNonQueryAsync());
        var disabled = await _client.GetFromJsonAsync<CalendarScheduleDto>($"/api/media/calendar{range}", JsonOptions);
        var kinds = disabled!.Days.SelectMany(day => day.Items).Where(e => e.MediaId == show.Id).Select(e => e.Kind);
        kinds.Should().BeEquivalentTo(new[] { "air_date", "release" });
        var ics = await _client.GetStringAsync($"/api/media/calendar/ics{range}");
        Assert.Contains($"UID:{show.Id:D}-air_date-", ics);
        Assert.Contains($"UID:{show.Id:D}-release-", ics);
        Assert.DoesNotContain($"UID:{show.Id:D}-auto_refresh-", ics);

        using var reset = await _client.PutAsJsonAsync(path, new SetAutoRefreshRequest(null));
        reset.EnsureSuccessStatusCode();
        var restored = await db.LoadMediaItemAsync(show.Id);
        Assert.Null(restored!.AutoRefreshOverrideDays);
        Assert.Equal(7, restored.AutoRefreshIntervalDays);
        Assert.NotNull(restored.NextAutoRefreshAt);
    }

    [Fact]
    public async Task AutoRefreshOverride_ShouldRejectUnsupportedIntervalsAndGames()
    {
        using var scope = _factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var game = new VideoGame { Title = "Game", Platform = "PC" };
        var manga = new Manga { Title = "Series" };
        await db.InsertMediaItemAsync(game);
        await db.InsertMediaItemAsync(manga);

        using var invalidInterval = await _client.PutAsJsonAsync($"/api/media/{manga.Id}/auto-refresh", new SetAutoRefreshRequest(2));
        Assert.Equal(HttpStatusCode.BadRequest, invalidInterval.StatusCode);
        using var gameResponse = await _client.PutAsJsonAsync($"/api/media/{game.Id}/auto-refresh", new SetAutoRefreshRequest(3));
        Assert.Equal(HttpStatusCode.BadRequest, gameResponse.StatusCode);
        using var missingInterval = await _client.PutAsJsonAsync($"/api/media/{manga.Id}/auto-refresh", new { });
        Assert.Equal(HttpStatusCode.BadRequest, missingInterval.StatusCode);
    }

    [Fact]
    public async Task SeasonProgress_ShouldClamp_AndPromoteShowOnlyOnZeroToOne()
    {
        var seasonId = Guid.NewGuid();
        var showId = Guid.NewGuid();
        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var show = SeedShow("Show", totalEpisodes: 12, currentEpisode: 0);
            show.Id = showId;
            show.Status = MediaStatus.Planned;
            show.Seasons.Single().Id = seasonId;
            db.MediaItems.Add(show);
            await db.SaveChangesAsync();
        }

        // 0 -> 99: the season clamps to its length, but the step is not 0 -> 1, so neither the
        // season nor the show changes status.
        var response = await _client.PutAsJsonAsync($"/api/seasons/{seasonId}/progress", new UpdateSeasonProgressRequest { CurrentEpisode = 99 });
        response.StatusCode.Should().Be(HttpStatusCode.NoContent);

        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var reloaded = db.TvShows.AsNoTracking().Include(s => s.Seasons).Single(s => s.Id == showId);
            reloaded.Seasons.Single().CurrentEpisode.Should().Be(12);
            reloaded.Seasons.Single().Status.Should().Be(MediaStatus.Planned);
            reloaded.Status.Should().Be(MediaStatus.Planned);
        }

        // Back to 0, then the exact 0 -> 1 step promotes the season and the show to InProgress.
        await _client.PutAsJsonAsync($"/api/seasons/{seasonId}/progress", new UpdateSeasonProgressRequest { CurrentEpisode = 0 });
        await _client.PutAsJsonAsync($"/api/seasons/{seasonId}/progress", new UpdateSeasonProgressRequest { CurrentEpisode = 1 });

        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var reloaded = db.TvShows.AsNoTracking().Include(s => s.Seasons).Single(s => s.Id == showId);
            reloaded.Seasons.Single().CurrentEpisode.Should().Be(1);
            reloaded.Seasons.Single().Status.Should().Be(MediaStatus.InProgress);
            reloaded.Status.Should().Be(MediaStatus.InProgress);
            reloaded.StartedAt.Should().NotBeNull();
            reloaded.FinishedAt.Should().BeNull();
        }

        // unknown season -> 404 problem detail
        var missing = await _client.PutAsJsonAsync($"/api/seasons/{Guid.NewGuid()}/progress", new UpdateSeasonProgressRequest { CurrentEpisode = 1 });
        missing.StatusCode.Should().Be(HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task MediaList_ShouldFilterSearchSortThroughHttp()
    {
        var response = await _client.GetAsync("/api/media/?type=movie&sortBy=title&sortOrder=asc&search=NoMatchAtAll");
        response.StatusCode.Should().Be(HttpStatusCode.OK);

        // unknown type degrades to an empty list, not a 500
        var bad = await _client.GetAsync("/api/media/?type=banana");
        bad.StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public async Task UpdateMedia_ShouldPersistMetadataEdits()
    {
        Guid id;
        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var item = new VideoGame { Title = "Portal", Platform = "PC", Score = 6 };
            db.MediaItems.Add(item);
            await db.SaveChangesAsync();
            id = item.Id;
        }

        var put = await _client.PutAsJsonAsync($"/api/media/{id}", new { Title = "Portal (edited)", Score = 9, Notes = "cake" });
        put.StatusCode.Should().Be(HttpStatusCode.OK);

        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var reloaded = db.MediaItems.AsNoTracking().Single(m => m.Id == id);
            reloaded.Title.Should().Be("Portal (edited)");
            reloaded.Score.Should().Be(9);
            reloaded.Notes.Should().Be("cake");
        }
    }

    [Fact]
    public async Task ResetAndSourcesAndOtherEndpoints_ShouldRespond()
    {
        (await _client.GetAsync("/api/media/creator-summary?name=Rothfuss&role=author")).StatusCode
            .Should().Be(HttpStatusCode.OK);
        (await _client.GetAsync("/api/media/stats/taste-profile")).StatusCode
            .Should().Be(HttpStatusCode.OK);
        (await _client.GetAsync("/api/media/pending-matches")).StatusCode
            .Should().Be(HttpStatusCode.OK);
        (await _client.PostAsync($"/api/media/dismiss-all-matches", null)).StatusCode
            .Should().Be(HttpStatusCode.OK);
        (await _client.PostAsync($"/api/media/resolve-all-by-priority", null)).StatusCode
            .Should().NotBe(HttpStatusCode.InternalServerError);
    }
}
