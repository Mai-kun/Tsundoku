using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.Persistence;
using Xunit;

namespace MediaTracker.Tests;

public sealed class MediaRelationCheckPersistenceTests
{
    [Fact]
    public async Task UpgradeFromV5PreservesRelationCacheAndConfirmedMembership()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();

        var franchise = new Franchise
        {
            Id = Guid.NewGuid(),
            Name = "A book cycle",
            MediaType = "book",
            IsUserConfirmed = true,
        };
        await db.CreateFranchiseAsync(franchise);
        var book = new Book
        {
            Title = "A book",
            Author = "Author",
            FranchiseId = franchise.Id,
            FranchiseOrder = 1,
            RelatedMediaJson = "[]",
            RelatedSource = "openlibrary",
        };
        await db.InsertMediaItemAsync(book);

        using var command = db.Connection.CreateCommand();
        command.CommandText = "ALTER TABLE MediaItems DROP COLUMN RelationsCheckedAt; PRAGMA user_version = 5;";
        await command.ExecuteNonQueryAsync();
        await db.EnsureSchemaAsync();

        command.CommandText = "PRAGMA user_version;";
        Assert.Equal(SqliteSchemaInitializer.CurrentSchemaVersion, Convert.ToInt32(await command.ExecuteScalarAsync()));
        var migrated = Assert.IsType<Book>(await db.LoadMediaItemAsync(book.Id));
        Assert.Null(migrated.RelationsCheckedAt);
        Assert.Equal(book.RelatedMediaJson, migrated.RelatedMediaJson);
        Assert.Equal(book.RelatedSource, migrated.RelatedSource);
        Assert.Equal(franchise.Id, migrated.FranchiseId);
        Assert.Equal(1, migrated.FranchiseOrder);
        Assert.True(Assert.Single(await db.GetAllFranchisesAsync(confirmedOnly: true)).IsUserConfirmed);
    }

    [Fact]
    public async Task TimestampRoundTripsAsUtcThroughInsertUpdateAndLibraryReads()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var checkedAt = new DateTime(2026, 12, 10, 4, 25, 12, DateTimeKind.Utc).AddTicks(123);
        var book = new Book { Title = "A book", Author = "Author", RelationsCheckedAt = checkedAt };
        await db.InsertMediaItemAsync(book);

        var firstRead = Assert.IsType<Book>(await db.LoadMediaItemAsync(book.Id));
        Assert.Equal(checkedAt, firstRead.RelationsCheckedAt);
        Assert.Equal(DateTimeKind.Utc, firstRead.RelationsCheckedAt?.Kind);

        book.RelationsCheckedAt = checkedAt.AddMinutes(2);
        await db.UpdateMediaItemAsync(book, writeRelationCache: true);
        var listItem = Assert.Single(await db.LoadAllMediaItemsAsync(includeDetailBlobs: false));
        Assert.Equal(book.RelationsCheckedAt, listItem.RelationsCheckedAt);

        book.RelationsCheckedAt = null;
        await db.UpdateMediaItemAsync(book, writeRelationCache: true);
        var itemsById = await db.LoadMediaItemsByIdsAsync([book.Id]);
        Assert.Null(itemsById[book.Id].RelationsCheckedAt);
    }

    [Fact]
    public async Task AnUnrelatedEditDoesNotOverwriteAConcurrentRelationCheck()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var book = new Book { Title = "A book", Author = "Author", ExternalSource = "anilist", ExternalId = "1" };
        await db.InsertMediaItemAsync(book);
        var edited = (await db.LoadMediaItemAsync(book.Id))!;

        book.RelatedMediaJson = "[]";
        book.RelatedSource = "anilist";
        book.RelationsCheckedAt = DateTime.UtcNow;
        await db.UpdateMediaItemAsync(book, writeRelationCache: true);

        edited.Notes = "New note";
        await db.UpdateMediaItemAsync(edited);
        var saved = (await db.LoadMediaItemAsync(book.Id))!;
        Assert.Equal(edited.Notes, saved.Notes);
        Assert.Equal("[]", saved.RelatedMediaJson);
        Assert.Equal("anilist", saved.RelatedSource);
        Assert.Equal(book.RelationsCheckedAt, saved.RelationsCheckedAt);

        saved.ExternalId = "2";
        await db.UpdateMediaItemAsync(saved);
        saved = (await db.LoadMediaItemAsync(book.Id))!;
        Assert.Null(saved.RelatedMediaJson);
        Assert.Null(saved.RelatedSource);
        Assert.Null(saved.RelationsCheckedAt);
    }
}
