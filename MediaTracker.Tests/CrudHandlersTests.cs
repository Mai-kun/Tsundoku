using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Infrastructure.Persistence;
using Xunit;

namespace MediaTracker.Tests;

public class CrudHandlersTests
{
    private static AppDbContext CreateDbContext()
    {
        var dbPath = Path.Combine(Path.GetTempPath(), $"{Guid.NewGuid()}.db");
        return MediaFixtures.CreateDatabase($"Data Source={dbPath}");
    }

    [Fact]
    public async Task SeedingMedia_ShouldKeepForeignKeysEnforced()
    {
        using var db = CreateDbContext();
        await db.SeedMediaAsync(new Movie { Title = "Seed" });

        var error = await Assert.ThrowsAsync<Microsoft.Data.Sqlite.SqliteException>(() =>
            db.InsertMediaEventAsync(new MediaEvent { MediaId = Guid.NewGuid(), Type = MediaEventType.Added }));
        Assert.Equal(787, error.SqliteExtendedErrorCode); // SQLITE_CONSTRAINT_FOREIGNKEY
    }

    [Fact]
    public async Task CreateMediaHandlerTests_ShouldCreateMediaAndDefaults()
    {
        using var db = CreateDbContext();
        var movie = new Movie { Title = "Test Movie", Status = MediaStatus.Planned };
        await db.InsertMediaItemAsync(movie);

        var created = await db.LoadMediaItemAsync(movie.Id);
        created.Should().NotBeNull();
        created!.Title.Should().Be("Test Movie");
    }

    [Fact]
    public async Task DeleteMediaHandlerTests_ShouldCascadeDelete()
    {
        using var db = CreateDbContext();
        var movie = new Movie { Title = "Delete Me" };
        await db.InsertMediaItemAsync(movie);

        await db.InsertMediaEventAsync(new MediaEvent { MediaId = movie.Id, Type = MediaEventType.StatusChanged, CreatedAt = DateTime.UtcNow });

        await db.DeleteMediaItemAsync(movie.Id);

        (await db.LoadMediaItemAsync(movie.Id)).Should().BeNull();
        (await db.GetMediaEventsAsync()).Should().HaveCount(0);
    }

    [Fact]
    public async Task UpdateStatusHandlerTests_ShouldUpdateStatusAndNotes()
    {
        using var db = CreateDbContext();
        var movie = new Movie { Title = "Test Movie", Status = MediaStatus.InProgress };
        await db.InsertMediaItemAsync(movie);

        movie.ChangeStatus(MediaStatus.Dropped);
        movie.DropReason = "Bored";
        await db.UpdateMediaItemAsync(movie);

        var updated = await db.LoadMediaItemAsync(movie.Id);
        updated!.Status.Should().Be(MediaStatus.Dropped);
        updated.DropReason.Should().Be("Bored");
    }

    [Fact]
    public async Task UpdateProgressHandlerTests_ShouldTrackProgress()
    {
        using var db = CreateDbContext();
        var book = new Book { Title = "Test Book", Status = MediaStatus.InProgress, Author = "Test" };
        await db.InsertMediaItemAsync(book);

        book.CurrentPage = 10;
        await db.UpdateMediaItemAsync(book);

        var updated = Assert.IsType<Book>(await db.LoadMediaItemAsync(book.Id));
        updated!.CurrentPage.Should().Be(10);
    }
}
