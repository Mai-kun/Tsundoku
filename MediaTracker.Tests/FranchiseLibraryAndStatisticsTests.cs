using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

public sealed class FranchiseLibraryAndStatisticsTests(CustomWebApplicationFactory factory)
    : IClassFixture<CustomWebApplicationFactory>
{
    [Fact]
    public async Task LibrarySearchAndStatisticsPresentGroupsWithoutLosingMemberProgress()
    {
        var title = $"Group-{Guid.NewGuid():N}";
        var franchiseId = await SeedBooksAsync(title);
        using var client = factory.CreateClient();

        using var page = await client.GetAsync("/api/media?type=book&sortBy=title&limit=1");
        using var document = JsonDocument.Parse(await page.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.OK, page.StatusCode);
        Assert.Equal("1", Assert.Single(page.Headers.GetValues("X-Total-Count")));
        var group = Assert.Single(document.RootElement.EnumerateArray());
        Assert.True(group.GetProperty("isGroup").GetBoolean());
        Assert.Equal(franchiseId, group.GetProperty("franchiseId").GetGuid());
        Assert.Equal(2, group.GetProperty("memberCount").GetInt32());

        using var filteredPage = await client.GetAsync($"/api/media?search={title}&includeGroupMembers=false");
        Assert.Equal("1", Assert.Single(filteredPage.Headers.GetValues("X-Total-Count")));

        using var search = await client.GetAsync($"/api/media?search={title}");
        using var searchDocument = JsonDocument.Parse(await search.Content.ReadAsStringAsync());
        Assert.Equal("2", Assert.Single(search.Headers.GetValues("X-Total-Count")));
        Assert.All(searchDocument.RootElement.EnumerateArray(), member =>
        {
            Assert.NotEqual(franchiseId, member.GetProperty("id").GetGuid());
            Assert.Equal(franchiseId, member.GetProperty("franchiseId").GetGuid());
            Assert.Equal(title, member.GetProperty("franchiseTitle").GetString());
        });

        using var settings = JsonDocument.Parse(await client.GetStringAsync("/api/settings"));
        Assert.Equal("GroupAsOne", settings.RootElement.GetProperty("franchiseCountingMode").GetString());
        using var groupedMode = await client.PutAsJsonAsync("/api/settings", new { franchiseCountingMode = "GroupAsOne" });
        groupedMode.EnsureSuccessStatusCode();
        using var grouped = await ReadStatisticsAsync(client);
        Assert.Equal(1, grouped.RootElement.GetProperty("totalTitles").GetInt32());
        Assert.Equal(77, grouped.RootElement.GetProperty("totalPagesRead").GetInt32());
        Assert.Equal(1, CountOfFirst(grouped, "topGenres"));
        Assert.Equal(1, CountOfFirst(grouped, "topAuthors"));
        using var groupBasics = JsonDocument.Parse(await client.GetStringAsync("/api/media/stats"));
        Assert.Equal(1, groupBasics.RootElement.GetProperty("inProgressItems").GetInt32());

        using var membersMode = await client.PutAsJsonAsync("/api/settings", new { franchiseCountingMode = "CountMembers" });
        membersMode.EnsureSuccessStatusCode();
        using var members = await ReadStatisticsAsync(client);
        Assert.Equal(2, members.RootElement.GetProperty("totalTitles").GetInt32());
        Assert.Equal(77, members.RootElement.GetProperty("totalPagesRead").GetInt32());
        Assert.Equal(grouped.RootElement.GetProperty("totalMinutes").GetDouble(), members.RootElement.GetProperty("totalMinutes").GetDouble());
        Assert.Equal(2, CountOfFirst(members, "topGenres"));
        Assert.Equal(2, CountOfFirst(members, "topAuthors"));
        using var memberBasics = JsonDocument.Parse(await client.GetStringAsync("/api/media/stats"));
        Assert.Equal(2, memberBasics.RootElement.GetProperty("inProgressItems").GetInt32());
    }

    private static async Task<JsonDocument> ReadStatisticsAsync(HttpClient client) =>
        JsonDocument.Parse(await client.GetStringAsync("/api/media/stats/advanced?scope=all"));

    private static int CountOfFirst(JsonDocument document, string name) =>
        document.RootElement.GetProperty(name)[0].GetProperty("count").GetInt32();

    private async Task<Guid> SeedBooksAsync(string title)
    {
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var franchise = new Franchise { Id = Guid.NewGuid(), Name = title, MediaType = "book" };
        db.MediaItems.AddRange(
            new Book { Title = $"{title} 1", Author = "Author", Genres = "fantasy", CurrentPage = 36, Status = MediaStatus.InProgress, Franchise = franchise },
            new Book { Title = $"{title} 2", Author = "Author", Genres = "Fantasy", CurrentPage = 41, Status = MediaStatus.InProgress, Franchise = franchise });
        await db.SaveChangesAsync();
        return franchise.Id;
    }
}
