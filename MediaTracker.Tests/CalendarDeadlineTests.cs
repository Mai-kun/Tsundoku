using System.Net.Http.Json;
using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Media.Calendar;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

public class CalendarDeadlineTests(CustomWebApplicationFactory factory) : IClassFixture<CustomWebApplicationFactory>
{
    [Fact]
    public async Task LegacyOrderOnlyCreatesASequelDeadlineAfterConfirmation()
    {
        using var client = factory.CreateClient();
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var franchise = new Franchise { Id = Guid.NewGuid(), Name = "Legacy" };
        await db.CreateFranchiseAsync(franchise);
        var first = new Movie { Title = "Original", FranchiseId = franchise.Id, FranchiseOrder = 3 };
        var sequel = new Movie
        {
            Title = "Sequel",
            FranchiseId = franchise.Id,
            FranchiseOrder = 20,
            Status = MediaStatus.Planned,
            ReleaseDate = DateTime.UtcNow.AddDays(3),
        };
        await db.SeedMediaAsync(first, sequel);
        const string url = "/api/media/calendar/backlog-deadlines";
        var before = await client.GetFromJsonAsync<List<BacklogDeadlineDto>>(url);
        Assert.DoesNotContain(before!, item => item.MediaId == sequel.Id);
        var service = new FranchiseGroupingService(db);
        Assert.Equal(franchise.Id, (await service.CreateAsync(new([first.Id, sequel.Id]), default)).Value);
        var after = await client.GetFromJsonAsync<List<BacklogDeadlineDto>>(url);
        Assert.Contains(after!, item => item.MediaId == sequel.Id);
    }

    [Theory]
    [InlineData(4, 0, 3)]
    [InlineData(16, 1, 2)]
    [InlineData(4, 3, 0)]
    public async Task DeadlineUsesSeasonProgressAndScheduleKeepsShowTotals(int episode, int watched, int behind)
    {
        using var client = factory.CreateClient();
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var date = DateOnly.FromDateTime(DateTime.UtcNow.AddDays(2));
        string Episodes(int number) => JsonSerializer.Serialize(new[] { new { Number = number, Title = "Episode", AirDate = date } });
        var show = new TvShow { Title = $"Season progress {episode}/{watched}", Status = MediaStatus.InProgress };
        show.Seasons.Add(new TvSeason { Title = "Specials", SeasonNumber = 0, TotalEpisodes = 2, EpisodesData = Episodes(2) });
        show.Seasons.Add(new TvSeason { Title = "First", SeasonNumber = 1, TotalEpisodes = 12, CurrentEpisode = 12 });
        show.Seasons.Add(new TvSeason
        {
            Title = "Second",
            SeasonNumber = 2,
            TotalEpisodes = 10,
            CurrentEpisode = watched,
            EpisodesData = Episodes(episode)
        });
        show.Seasons.Add(new TvSeason { Title = "Third", SeasonNumber = 3, TotalEpisodes = 8, CurrentEpisode = 1 });
        await db.SeedMediaAsync(show);

        var deadlines = await client.GetFromJsonAsync<List<BacklogDeadlineDto>>("/api/media/calendar/backlog-deadlines");
        var matches = deadlines!.Where(item => item.MediaId == show.Id);
        if (behind == 0)
        {
            matches.Should().BeEmpty();
        }
        else
        {
            var deadline = matches.Should().ContainSingle().Which;
            deadline.SeasonNumber.Should().Be(2);
            deadline.EpisodeNumber.Should().Be(4);
            deadline.BehindCount.Should().Be(behind);
        }

        var schedule = await client.GetFromJsonAsync<CalendarScheduleDto>(
            $"/api/media/calendar?from={date:yyyy-MM-dd}&to={date:yyyy-MM-dd}");
        var item = schedule!.Days.SelectMany(day => day.Items).Single(i => i.MediaId == show.Id && i.SeasonNumber == 2);
        item.CurrentProgress.Should().Be(13 + watched);
        item.TotalCount.Should().Be(32);
        item.EpisodeNumber.Should().Be(episode);
    }
}
