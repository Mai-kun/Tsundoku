using System.Net;
using System.Net.Http.Json;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.History.GetHistoryEvents;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

public class HistoryDateWindowTests(CustomWebApplicationFactory factory) : IClassFixture<CustomWebApplicationFactory>
{
    [Theory]
    [InlineData(23)]
    [InlineData(24)]
    [InlineData(25)]
    public async Task LocalDayOverridesLegacyDateAndExcludesNextMidnight(int hours)
    {
        using var client = factory.CreateClient();
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var media = new Movie { Title = $"Local day {hours}" };
        await db.InsertMediaItemAsync(media);
        var start = new DateTime(2026, 3, 28, 21, 0, 0, DateTimeKind.Utc);
        var end = start.AddHours(hours);
        async Task<Guid> Insert(DateTime timestamp)
        {
            var entry = new MediaEvent { MediaId = media.Id, Type = MediaEventType.StatusChanged, CreatedAt = timestamp };
            await db.InsertMediaEventAsync(entry);
            return entry.Id;
        }

        await Insert(start.AddTicks(-1));
        var midnight = await Insert(start);
        var night = await Insert(start.AddMinutes(30));
        var last = await Insert(end.AddTicks(-1));
        var next = await Insert(end);
        var url = $"/api/history?mediaId={media.Id}&date=2026-03-29";
        var local = await client.GetFromJsonAsync<List<HistoryEventDto>>($"{url}&fromUtc={start:O}&toUtc={end:O}");
        local!.Select(e => e.Id).Should().Equal(last, night, midnight);
        var legacy = await client.GetFromJsonAsync<List<HistoryEventDto>>(url);
        legacy!.Select(e => e.Id).Should().Equal(next, last);
    }

    [Theory]
    [InlineData("fromUtc=2026-03-29T00:00:00Z")]
    [InlineData("toUtc=2026-03-29T00:00:00Z")]
    [InlineData("fromUtc=2026-03-29T00:00:00Z&toUtc=2026-03-28T00:00:00Z")]
    public async Task InvalidWindowReturnsBadRequest(string query)
    {
        using var client = factory.CreateClient();
        using var response = await client.GetAsync($"/api/history?{query}");
        response.StatusCode.Should().Be(HttpStatusCode.BadRequest);
    }
}
