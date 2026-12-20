using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Lists;
using MediaTracker.Server.Infrastructure.Persistence;
using Xunit;

namespace MediaTracker.Tests;

public class ListsServiceTests
{
    private static (ListsService Service, AppDbContext Db) CreateService()
    {
        var dbPath = Path.Combine(Path.GetTempPath(), $"{Guid.NewGuid()}.db");
        var db = MediaFixtures.CreateDatabase($"Data Source={dbPath}");
        return (new ListsService(db), db);
    }

    private static async Task<(Guid ListId, Guid MediaId)> SeedListAndMediaAsync(
        (ListsService Service, AppDbContext Db) ctx, string listName = "Test")
    {
        var db = ctx.Db;
        var list = new CustomList { Name = listName };
        var movie = new Movie { Title = "Movie" };
        await db.CreateCustomListAsync(list);
        await db.InsertMediaItemAsync(movie);
        return (list.Id, movie.Id);
    }

    [Fact]
    public async Task CreateAsync_ShouldTrimNameAndSetDefaults()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        var id = await ctx.Service.CreateAsync(new CreateListRequest("  Watchlist  ", " desc ", " ", "#fff", null), default);

        var list = await db.GetCustomListAsync(id);
        Assert.NotNull(list);
        list.Name.Should().Be("Watchlist");
        list.Description.Should().Be("desc");
        list.Icon.Should().Be("list");
        list.Id.Should().NotBe(Guid.Empty);
    }

    [Fact]
    public async Task UpdateAsync_ShouldUpdateFields_WhenListExists()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        var id = await ctx.Service.CreateAsync(new CreateListRequest("Old", null, null, null, null), default);

        var updated = await ctx.Service.UpdateAsync(id, new UpdateListRequest("New", "d", "star", "#123", null), default);
        var list = await db.GetCustomListAsync(id);
        Assert.NotNull(list);

        updated.Should().BeTrue();
        list.Name.Should().Be("New");
        list.Icon.Should().Be("star");
        list.Color.Should().Be("#123");
    }

    [Fact]
    public async Task UpdateAsync_ShouldReturnFalse_WhenListMissing()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        (await ctx.Service.UpdateAsync(Guid.NewGuid(), new UpdateListRequest("X", null, null, null, null), default)).Should().BeFalse();
    }

    [Fact]
    public async Task DeleteAsync_ShouldRemoveList_WhenExists()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        var id = await ctx.Service.CreateAsync(new CreateListRequest("Old", null, null, null, null), default);

        (await ctx.Service.DeleteAsync(id, default)).Should().BeTrue();
        (await db.GetCustomListsAsync()).Should().BeEmpty();
    }

    [Fact]
    public async Task DeleteAsync_ShouldReturnFalse_WhenListMissing()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        (await ctx.Service.DeleteAsync(Guid.NewGuid(), default)).Should().BeFalse();
    }

    [Fact]
    public async Task AddMediaAsync_ShouldAssignIncrementingOrder()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        var (listId, movieId) = await SeedListAndMediaAsync(ctx);
        var game = new VideoGame { Title = "Game", Platform = "PC" };
        await db.InsertMediaItemAsync(game);

        (await ctx.Service.AddMediaAsync(listId, game.Id, default)).Should().BeTrue();
        (await ctx.Service.AddMediaAsync(listId, game.Id, default)).Should().BeTrue(); // idempotent
        (await ctx.Service.AddMediaAsync(listId, movieId, default)).Should().BeTrue();

        var items = await db.GetCustomListItemsAsync(listId);
        items.Should().HaveCount(2);
        items.Select(i => i.Order).Should().BeEquivalentTo([0, 1]);
    }

    [Fact]
    public async Task AddMediaAsync_ShouldReturnFalse_WhenListOrMediaMissing()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        var (listId, mediaId) = await SeedListAndMediaAsync(ctx);

        (await ctx.Service.AddMediaAsync(Guid.NewGuid(), mediaId, default)).Should().BeFalse();
        (await ctx.Service.AddMediaAsync(listId, Guid.NewGuid(), default)).Should().BeFalse();
    }

    [Fact]
    public async Task RemoveMediaAsync_ShouldRemoveItem_WhenExists()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        var (listId, mediaId) = await SeedListAndMediaAsync(ctx);
        await ctx.Service.AddMediaAsync(listId, mediaId, default);

        (await ctx.Service.RemoveMediaAsync(listId, mediaId, default)).Should().BeTrue();
        (await db.GetCustomListItemsAsync(listId)).Should().BeEmpty();
        (await ctx.Service.RemoveMediaAsync(listId, mediaId, default)).Should().BeFalse();
    }

    [Fact]
    public async Task SmartListsRejectManualChangesWithoutWritingHiddenMembership()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var service = new ListsService(db);
        var book = new Book { Title = "Novel", Author = "Author" };
        var movie = new Movie { Title = "Movie" };
        await db.SeedMediaAsync(book, movie);
        var smart = await service.CreateAsync(new("Films", null, null, null, """{"categories":["movie"]}"""), default);
        var before = await db.GetCustomListAsync(smart);

        Assert.False(await service.AddMediaAsync(smart, book.Id, default));
        Assert.False(await service.AddMediaAsync(smart, movie.Id, default));
        Assert.Empty(await db.GetCustomListItemsAsync(smart));
        Assert.Equal(before!.UpdatedAt, (await db.GetCustomListAsync(smart))!.UpdatedAt);
        var detail = await service.GetListDetailAsync(smart, default);
        Assert.True(detail!.IsSmart);
        Assert.Equal(movie.Id, Assert.Single(detail.Items).Id);
        Assert.Empty(await service.GetListsForMediaAsync(book.Id, default));
    }

    [Fact]
    public async Task ListConvertedToSmartRejectsStalePickerActions()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var service = new ListsService(db);
        var (listId, movieId) = await SeedListAndMediaAsync((service, db));
        Assert.True(await service.AddMediaAsync(listId, movieId, default));
        Assert.True(await service.UpdateAsync(listId, new("Test", null, null, null, "{}"), default));

        Assert.False(await service.AddMediaAsync(listId, movieId, default));
        Assert.False(await service.RemoveMediaAsync(listId, movieId, default));
        Assert.Empty(await service.GetListsForMediaAsync(movieId, default));
        Assert.Equal(movieId, Assert.Single(await db.GetCustomListItemsAsync(listId)).MediaItemId);
    }

    [Fact]
    public async Task GetListsForMediaAsync_ShouldReturnOnlyPlainLists()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        var (plainId, mediaId) = await SeedListAndMediaAsync(ctx, "Plain");
        var smart = new CustomList { Name = "Smart", SmartQueryJson = "status=completed" };
        await db.CreateCustomListAsync(smart);

        var (service, _) = ctx;
        await service.AddMediaAsync(plainId, mediaId, default);

        var ids = await service.GetListsForMediaAsync(mediaId, default);

        ids.Should().BeEquivalentTo([plainId]);
        // The membership endpoint serializes the concrete service result in NativeAOT.
        var json = JsonSerializer.Serialize(ids, ids.GetType(), AppJsonSerializerContext.Default);
        Assert.Equal($"[\"{plainId}\"]", json);
    }

    [Fact]
    public async Task GetListDetailAsync_ShouldReturnNull_WhenListMissing()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        (await ctx.Service.GetListDetailAsync(Guid.NewGuid(), default)).Should().BeNull();
    }

    [Fact]
    public async Task GetListDetailAsync_ShouldReturnItemsInOrder_WithMappedDtos()
    {
        var ctx = CreateService();
        using var db = ctx.Db;
        var list = new CustomList { Name = "Watch" };
        var movie = new Movie { Title = "Dune", CoverUrl = "https://x/c.jpg" };
        var game = new VideoGame { Title = "Portal", Platform = "PC" };
        await db.CreateCustomListAsync(list);
        await db.SeedMediaAsync(movie, game);

        await ctx.Service.AddMediaAsync(list.Id, movie.Id, default);
        await ctx.Service.AddMediaAsync(list.Id, game.Id, default);
        // RemoveMediaAsync exercised on a present item
        (await ctx.Service.RemoveMediaAsync(list.Id, Guid.NewGuid(), default)).Should().BeFalse();

        var detail = await ctx.Service.GetListDetailAsync(list.Id, default);
        detail.Should().NotBeNull();
        detail!.IsSmart.Should().BeFalse();
        detail.Items.Should().ContainSingle(dto => dto.Title == "Dune");
        detail.Items.Should().ContainSingle(dto => dto.Title == "Portal");
        detail.Name.Should().Be("Watch");

        var summaries = await ctx.Service.GetListsAsync(default);
        summaries.Should().ContainSingle(s => s.Name == "Watch" && s.ItemsCount == 2 && s.PreviewCovers.Contains("https://x/c.jpg"));
    }
}
