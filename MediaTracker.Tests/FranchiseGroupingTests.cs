using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

public sealed class FranchiseGroupingTests
{
    [Fact]
    public async Task SeededSuggestionsKeepUnseededBridgesAndAnimeAcrossStorageTypes()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var first = new Book { Title = "First Road", Author = "Author A", SeriesTitle = "Northern Cycle, Volume 1" };
        var second = new Book { Title = "Last Road", Author = "Author B", SeriesTitle = "Northern Cycle, Volume 2" };
        var show = new TvShow { Title = "Beginning", IsAnime = true, ExternalId = "44", ExternalSource = "anilist" };
        var bridge = new Movie { Title = "Interlude", IsAnime = true, ExternalId = "45", ExternalSource = "anilist" };
        var film = new Movie { Title = "Resolution", IsAnime = true, ExternalId = "46", ExternalSource = "anilist" };
        show.RelatedMediaJson = RelatedMediaCache.Serialize([
            new("SEQUEL", new ExternalMediaDto { Title = bridge.Title, Type = "anime", ExternalId = "45", ExternalSource = "anilist" })]);
        bridge.RelatedMediaJson = RelatedMediaCache.Serialize([
            new("SEQUEL", new ExternalMediaDto { Title = film.Title, Type = "anime", ExternalId = "46", ExternalSource = "anilist" })]);
        foreach (var item in new MediaItem[] { first, second, show, bridge, film }) await db.InsertMediaItemAsync(item);
        var service = new FranchiseGroupingService(db);

        await service.SuggestForAsync([film.Id], default);
        var anime = Assert.Single((await service.GetSuggestionsAsync(default)).Suggestions);
        Assert.Equal("anime", anime.MediaType);
        Assert.Equal(new[] { show.Id, bridge.Id, film.Id }.Order(), anime.MemberItemIds);

        await service.SuggestForAsync([Guid.NewGuid(), second.Id], default);
        var book = Assert.Single((await service.GetSuggestionsAsync(default)).Suggestions, row => row.MediaType == "book");
        Assert.Equal(new[] { first.Id, second.Id }.Order(), book.MemberItemIds);
    }

    [Fact]
    public async Task ScanSuggestsThirteenBooksAndLeavesMembershipForExplicitAcceptance()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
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
        (await db.GetAllFranchisesAsync()).Single(group => group.Id == result.Value).IsUserConfirmed.Should().BeTrue();
        var members = (await db.LoadAllMediaItemsAsync()).Where(item => item.FranchiseId == result.Value);
        members.OrderBy(item => item.FranchiseOrder).Select(item => item.Title)
            .Should().Equal(books.Reverse().Select(book => book.Title));
    }

    [Fact]
    public async Task BlacklistBlocksTransitiveSuggestionsAndRejectsStaleAcceptance()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var first = new Book { Id = Guid.Parse("00000003-0000-0000-0000-000000000000"), Title = "Northern Cycle: Volume 1", Author = "Author A" };
        var second = new Book { Id = Guid.Parse("00000004-0000-0000-0000-000000000000"), Title = "Northern Cycle: Volume 2", Author = "Author A" };
        var third = new Book { Id = Guid.Parse("00000001-0000-0000-0000-000000000000"), Title = "Northern Cycle: Volume 3", Author = "Author A" };
        var blocked = new Book { Id = Guid.Parse("00000002-0000-0000-0000-000000000000"), Title = "Northern Cycle: Volume 4", Author = "Author A" };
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
        await db.EnsureSchemaAsync();
        var movie = new Movie { Title = "Unexpected Journey", CreatedAt = DateTime.UnixEpoch };
        var sequel = new Movie { Title = "Desolation", CreatedAt = DateTime.UnixEpoch };
        movie.RelatedMediaJson = RelatedMediaCache.Serialize(
        [
            new("COLLECTION", new ExternalMediaDto { ExternalId = "22", Title = sequel.Title, Type = "movie", ExternalSource = "tmdb" }),
            new("ADAPTATION", new ExternalMediaDto { ExternalId = "23", Title = "Adaptation", Type = "book" }),
        ]);
        movie.RelatedSource = "tmdb";
        var game = new VideoGame
        {
            Title = "One Game",
            Platform = "PC",
            RelatedSource = "rawg",
            CreatedAt = DateTime.UnixEpoch,
            RelatedMediaJson = """[{"id":"19","title":"The Other Game","type":"game","rawRelationType":"GAME_SERIES"}]"""
        };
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
    public async Task MigrationKeepsLegacyMembersAsIndividualCardsUntilExplicitConfirmation()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var legacy = new Franchise { Id = Guid.NewGuid(), Name = "Siren", MediaType = "manga" };
        await db.CreateFranchiseAsync(legacy);
        var titles = new[]
        {
            "Соблазнить отца злодея", "Я вошла в семью злодея по контракту", "Меня растят злодеи",
        };
        var members = titles.Select((title, index) => new Manga
        {
            Title = title,
            FranchiseId = legacy.Id,
            FranchiseOrder = index + 1,
            CurrentChapter = index + 5,
            Notes = "kept",
        }).ToArray();
        foreach (var item in members) await db.InsertMediaItemAsync(item);
        using (var command = db.Connection.CreateCommand())
        {
            command.CommandText = "ALTER TABLE Franchises DROP COLUMN IsUserConfirmed; PRAGMA user_version = 4;";
            await command.ExecuteNonQueryAsync();
        }

        await db.EnsureSchemaAsync();
        (await db.GetAllFranchisesAsync()).Should().ContainSingle()
            .Which.IsUserConfirmed.Should().BeFalse();
        var list = new GetMediaListHandler(db);
        var cards = (await list.HandleAsync(new(Type: "manga"), default)).Value;
        cards.Select(card => card.Id).Should().BeEquivalentTo(members.Select(item => item.Id));
        cards.Should().OnlyContain(card => !card.IsGroup && card.FranchiseId == null);
        foreach (var original in members)
        {
            var stored = (Manga)(await db.LoadMediaItemAsync(original.Id))!;
            stored.FranchiseId.Should().BeNull();
            stored.FranchiseOrder.Should().BeNull();
            stored.Notes.Should().Be(original.Notes);
            stored.CurrentChapter.Should().Be(original.CurrentChapter);
        }

        var service = new FranchiseGroupingService(db);
        (await service.DetailsAsync(legacy.Id, default)).IsSuccess.Should().BeFalse();
        (await service.ScanAsync(default)).SuggestionsCreated.Should().Be(0);
        var explicitGroup = await service.CreateAsync(new(members.Select(item => item.Id).ToArray()), default);
        explicitGroup.IsSuccess.Should().BeTrue();
        explicitGroup.Value.Should().Be(legacy.Id);
        foreach (var original in members)
        {
            var confirmed = await db.LoadMediaItemAsync(original.Id);
            confirmed!.FranchiseId.Should().Be(legacy.Id);
            confirmed.FranchiseOrder.Should().Be(original.FranchiseOrder);
        }
        await db.EnsureSchemaAsync();
        (await db.GetAllFranchisesAsync()).Single(group => group.Id == explicitGroup.Value)
            .IsUserConfirmed.Should().BeTrue();
        (await list.HandleAsync(new(Type: "manga"), default)).Value.Should().ContainSingle()
            .Which.IsGroup.Should().BeTrue();
    }

    [Fact]
    public async Task UnconfirmedMembershipDoesNotHideCardsOrLockThemOutOfManualGrouping()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var legacy = new Franchise { Id = Guid.NewGuid(), Name = "Dites", MediaType = "manga" };
        await db.CreateFranchiseAsync(legacy);
        var first = new Manga { Title = "Однажды я стала принцессой", FranchiseId = legacy.Id, FranchiseOrder = 1 };
        var second = new Manga { Title = "Ответьте мне, мой принц", FranchiseId = legacy.Id, FranchiseOrder = 2 };
        var third = new Manga { Title = "Northern Cycle: Part 1" };
        var fourth = new Manga { Title = "Northern Cycle: Part 2" };
        foreach (var item in new[] { first, second, third, fourth }) await db.InsertMediaItemAsync(item);
        var service = new FranchiseGroupingService(db);
        var confirmed = await service.CreateAsync(new([third.Id, fourth.Id]), default);
        confirmed.IsSuccess.Should().BeTrue();

        var list = new GetMediaListHandler(db);
        var (cards, count) = await list.HandleWithCountAsync(new(Type: "manga"), default);
        count.Should().Be(3);
        cards.Where(card => !card.IsGroup).Select(card => card.Id).Should().BeEquivalentTo(new[] { first.Id, second.Id });
        cards.Where(card => !card.IsGroup).Should().OnlyContain(card => card.FranchiseId == null);
        cards.Where(card => card.IsGroup).Should().ContainSingle().Which.Id.Should().Be(confirmed.Value);
        (await db.LoadMediaItemsByIdsAsync([first.Id, second.Id])).Values.Should()
            .OnlyContain(item => item.FranchiseId == null && item.FranchiseOrder == null);
        (await service.CreateAsync(new([first.Id, second.Id]), default)).IsSuccess.Should().BeTrue();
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
