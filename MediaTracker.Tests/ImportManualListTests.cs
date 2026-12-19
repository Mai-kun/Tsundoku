using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class ImportManualListTests
{
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task RejectSmartDestinationWithoutPersistingPartialImport(bool byFolderName)
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var smart = new CustomList { Name = "Movies", SmartQueryJson = """{"categories":["movie"]}""" };
        await db.CreateCustomListAsync(smart);
        var row = new ParsedMediaItemDto("Novel", "book", MediaStatus.Planned,
            FolderName: "MOVIES", IsCustomFolder: true);
        var handler = new ImportMediaHandler(db, null!, new ConfigurationBuilder().Build(), Options.Create(new ExternalApiOptions()));
        var request = new ImportCommitRequest([row], TargetListId: byFolderName ? null : smart.Id,
            CreateCustomLists: byFolderName);

        await Assert.ThrowsAsync<FormatException>(() => handler.CommitAsync(request, default));

        Assert.Empty(await db.GetCustomListItemsAsync(smart.Id));
        Assert.Empty(await db.LoadAllMediaItemsAsync());
        Assert.Single(await db.GetCustomListsAsync());
    }
}
