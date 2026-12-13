using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.Persistence;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CoverBlurPersistenceTests
{
    [Fact]
    public async Task UpgradeFromV6PreservesCoverAndAnUnrelatedWriteCannotRevertTheOverride()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var item = new Movie { Title = "Older media", CoverUrl = "/covers/older" };
        await db.InsertMediaItemAsync(item);

        using var command = db.Connection.CreateCommand();
        command.CommandText = "ALTER TABLE MediaItems DROP COLUMN IsCoverBlurred; PRAGMA user_version = 6;";
        await command.ExecuteNonQueryAsync();
        await db.EnsureSchemaAsync();

        var stale = Assert.IsType<Movie>(await db.LoadMediaItemAsync(item.Id));
        Assert.Equal("/covers/older", stale.CoverUrl);
        Assert.Null(stale.IsCoverBlurred);

        Assert.True((await db.SetMediaCoverBlurAsync(item.Id, true)).Updated);
        stale.Notes = "An unrelated update";
        await db.UpdateMediaItemAsync(stale);

        var saved = Assert.IsType<Movie>(await db.LoadMediaItemAsync(item.Id));
        Assert.True(saved.IsCoverBlurred);
        Assert.Equal(stale.Notes, saved.Notes);
    }
}
