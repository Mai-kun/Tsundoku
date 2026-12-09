using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

public sealed class FranchiseGroupingTests
{
    [Fact]
    public async Task ScanSuggestsThirteenBooksAndLeavesMembershipForExplicitAcceptance()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.Connection.OpenAsync();
        await db.Database.EnsureCreatedAsync();
        var books = Enumerable.Range(1, 13)
            .Reverse()
            .Select(number => new Book { Title = $"Northern Cycle, Volume {number}", Author = "Author A" })
            .ToArray();
        foreach (var book in books) await db.InsertMediaItemAsync(book);
        await db.InsertMediaItemAsync(new Book { Title = "Northern Cycle, Volume 14", Author = "Author B" });
        await db.InsertMediaItemAsync(new Movie { Title = "Northern Cycle: Part 2" });
        var service = new FranchiseGroupingService(db);

        var scan = await service.ScanAsync(default);
        scan.ScannedCount.Should().Be(15);
        scan.SuggestionsCreated.Should().Be(1);
        (await db.LoadAllMediaItemsAsync()).Should().OnlyContain(item => item.FranchiseId == null);
        var suggestion = (await service.GetSuggestionsAsync(default)).Suggestions.Should().ContainSingle().Subject;
        suggestion.MemberItemIds.Should().BeEquivalentTo(books.Select(book => book.Id));
        (await service.ScanAsync(default)).SuggestionsCreated.Should().Be(0);

        var result = await service.AcceptAsync(suggestion.Id, default);
        result.IsSuccess.Should().BeTrue();
        var members = (await db.LoadAllMediaItemsAsync()).Where(item => item.FranchiseId == result.Value);
        members.OrderBy(item => item.FranchiseOrder).Select(item => item.Title)
            .Should().Equal(books.Reverse().Select(book => book.Title));
    }

    [Fact]
    public async Task BlacklistBlocksTransitiveSuggestionsAndRejectsStaleAcceptance()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.Connection.OpenAsync();
        await db.Database.EnsureCreatedAsync();
        var first = new Book { Title = "Northern Cycle: Volume 1", Author = "Author A" };
        var second = new Book { Title = "Northern Cycle: Volume 2", Author = "Author A" };
        var third = new Book { Title = "Northern Cycle: Volume 3", Author = "Author A" };
        var blocked = new Book { Title = "Northern Cycle: Volume 4", Author = "Author A" };
        foreach (var book in new[] { first, second, third, blocked }) await db.InsertMediaItemAsync(book);
        var service = new FranchiseGroupingService(db);
        var group = (await service.CreateAsync(new([first.Id, second.Id]), default)).Value;
        await service.ScanAsync(default);
        var stale = (await service.GetSuggestionsAsync(default)).Suggestions.Single();

        (await service.SetBlacklistAsync(group, blocked.Id, blocked: true, default)).IsSuccess.Should().BeTrue();
        (await service.AcceptAsync(stale.Id, default)).IsSuccess.Should().BeFalse();
        await service.ScanAsync(default);
        var suggestion = (await service.GetSuggestionsAsync(default)).Suggestions.Should().ContainSingle().Subject;
        suggestion.MemberItemIds.Should().Contain(third.Id).And.NotContain(blocked.Id);
        (await service.AcceptAsync(suggestion.Id, default)).IsSuccess.Should().BeTrue();
        (await db.LoadMediaItemAsync(blocked.Id))!.FranchiseId.Should().BeNull();
        (await service.UngroupAsync(group, default)).IsSuccess.Should().BeTrue();
        await service.ScanAsync(default);
        (await service.GetSuggestionsAsync(default)).Suggestions
            .Should().OnlyContain(pending => !pending.MemberItemIds.Contains(blocked.Id));
    }

    [Fact]
    public async Task ScanUsesBothCacheFormatsBeyondLibraryPageLimitAndRejectsAdaptations()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.Connection.OpenAsync();
        await db.Database.EnsureCreatedAsync();
        var movie = new Movie { Title = "Unexpected Journey", CreatedAt = DateTime.UnixEpoch };
        var sequel = new Movie { Title = "Desolation", CreatedAt = DateTime.UnixEpoch };
        movie.RelatedMediaJson = RelatedMediaCache.Serialize(
        [
            new("COLLECTION", new ExternalMediaDto { ExternalId = "22", Title = sequel.Title, Type = "movie", ExternalSource = "tmdb" }),
            new("ADAPTATION", new ExternalMediaDto { ExternalId = "23", Title = "Adaptation", Type = "book" }),
        ]);
        movie.RelatedSource = "tmdb";
        var game = new VideoGame { Title = "One Game", Platform = "PC", RelatedSource = "rawg", CreatedAt = DateTime.UnixEpoch,
            RelatedMediaJson = """[{"id":"19","title":"The Other Game","type":"game","rawRelationType":"OTHER"}]""" };
        var peer = new VideoGame { Title = "The Other Game", Platform = "PC", CreatedAt = DateTime.UnixEpoch };
        var adaptation = new Book { Title = "Adaptation", Author = "Author A", CreatedAt = DateTime.UnixEpoch };
        foreach (var item in new MediaItem[] { movie, sequel, game, peer, adaptation })
            await db.InsertMediaItemAsync(item);
        for (var index = 0; index < 501; index++)
            await db.InsertMediaItemAsync(new Book { Title = $"Filler {index}", Author = "" });

        var service = new FranchiseGroupingService(db);
        var scan = await service.ScanAsync(default);
        scan.ScannedCount.Should().Be(506);
        scan.SuggestionsCreated.Should().Be(2);
        var suggestions = (await service.GetSuggestionsAsync(default)).Suggestions;
        suggestions.Single(suggestion => suggestion.MediaType == "movie").MemberItemIds
            .Should().BeEquivalentTo(new[] { movie.Id, sequel.Id });
        suggestions.Single(suggestion => suggestion.MediaType == "game").MemberItemIds
            .Should().BeEquivalentTo(new[] { game.Id, peer.Id });
        (await service.CreateAsync(new([movie.Id, adaptation.Id]), default)).IsSuccess.Should().BeFalse();
    }

    [Fact]
    public async Task MigrationSeparatesLegacyMixedCategoriesWithoutDeletingMembers()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.Connection.OpenAsync();
        await db.Database.EnsureCreatedAsync();
        var legacy = new Franchise { Id = Guid.NewGuid(), Name = "Legacy mixed group" };
        await db.CreateFranchiseAsync(legacy);
        var film = new Movie { Title = "Anime Film", IsAnime = true, FranchiseId = legacy.Id };
        var show = new TvShow { Title = "Anime Show", IsAnime = true, FranchiseId = legacy.Id };
        var book = new Book { Title = "Book", Author = "Author A", FranchiseId = legacy.Id };
        foreach (var item in new MediaItem[] { film, show, book }) await db.InsertMediaItemAsync(item);
        using (var command = db.Connection.CreateCommand())
        {
            command.CommandText = "PRAGMA user_version = 3;";
            await command.ExecuteNonQueryAsync();
        }

        await db.Database.EnsureCreatedAsync();
        (await db.GetAllFranchisesAsync()).Select(group => group.MediaType).Should().BeEquivalentTo(new[] { "anime", "book" });
        (await db.LoadMediaItemAsync(film.Id))!.FranchiseId.Should().Be(legacy.Id);
        (await db.LoadMediaItemAsync(show.Id))!.FranchiseId.Should().Be(legacy.Id);
        (await db.LoadMediaItemAsync(book.Id))!.FranchiseId.Should().NotBe(legacy.Id).And.NotBeNull();
    }

    [Fact]
    public async Task GroupEndpointsHideMembersAndUngroupWithoutEditingCards()
    {
        await using var factory = new CustomWebApplicationFactory();
        using var client = factory.CreateClient();
        var first = new Book { Title = "Integration Cycle 1", Author = "Author A", CurrentPage = 22, Notes = "note" };
        var second = new Book { Title = "Integration Cycle 2", Author = "Author A", CurrentPage = 31 };
        var third = new Book { Title = "Integration Cycle 3", Author = "Author A", CurrentPage = 45 };
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        foreach (var book in new[] { first, second, third }) await db.InsertMediaItemAsync(book);

        using var created = await client.PostAsJsonAsync("/api/franchises", new { mediaItemIds = new[] { first.Id, second.Id, third.Id }, title = "Integration Cycle" });
        created.StatusCode.Should().Be(HttpStatusCode.Created);
        using var createdJson = JsonDocument.Parse(await created.Content.ReadAsStringAsync());
        var groupId = createdJson.RootElement.GetProperty("id").GetGuid();
        using var updated = await client.PutAsJsonAsync($"/api/franchises/{groupId}", new
        {
            customTitle = "Renamed Cycle",
            primaryCoverMediaId = second.Id,
            userRatingOverride = 8.5,
            memberIds = new[] { third.Id, second.Id, first.Id },
        });
        updated.StatusCode.Should().Be(HttpStatusCode.NoContent);
        (await client.PutAsJsonAsync($"/api/media/{first.Id}", new { notes = "edited note" })).StatusCode.Should().Be(HttpStatusCode.OK);
        using var details = JsonDocument.Parse(await client.GetStringAsync($"/api/franchises/{groupId}/details"));
        var summary = details.RootElement.GetProperty("summary");
        summary.GetProperty("title").GetString().Should().Be("Renamed Cycle");
        summary.GetProperty("primaryCoverMediaId").GetGuid().Should().Be(second.Id);
        summary.GetProperty("userRating").GetDouble().Should().Be(8.5);
        details.RootElement.GetProperty("members")[0].GetProperty("id").GetGuid().Should().Be(third.Id);
        details.RootElement.GetProperty("notes")[0].GetProperty("notes").GetString().Should().Be("edited note");

        using var edited = await client.PutAsJsonAsync($"/api/franchises/{groupId}", new { removeMemberIds = new[] { first.Id } });
        edited.StatusCode.Should().Be(HttpStatusCode.NoContent);
        (await db.LoadMediaItemAsync(first.Id))!.FranchiseId.Should().BeNull();
        (await db.LoadMediaItemAsync(second.Id))!.FranchiseId.Should().Be(groupId);
        (await client.DeleteAsync($"/api/franchises/{groupId}")).StatusCode.Should().Be(HttpStatusCode.NoContent);

        var restored = await db.LoadMediaItemAsync(first.Id);
        restored!.FranchiseOrder.Should().BeNull();
        restored.Notes.Should().Be("edited note");
        ((Book)restored).CurrentPage.Should().Be(22);
        (await db.LoadMediaItemAsync(second.Id))!.FranchiseId.Should().BeNull();
        ((Book)(await db.LoadMediaItemAsync(third.Id))!).CurrentPage.Should().Be(45);
    }
}
