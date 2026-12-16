using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class FlatPageSnapshotTests
{
    [Fact]
    public async Task FilteredTotalIsReusedAcrossOffsetsAndRepeatedPagesSkipSql()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        await db.SeedMediaAsync(
            new Book { Title = "Novel A", Author = "Author" },
            new Book { Title = "Novel B", Author = "Author" });
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var handler = new GetMediaListHandler(db, cache);
        var query = new GetMediaListQuery(Search: "novel", Limit: 1, SortBy: "title", SortOrder: "asc");
        var calls = 0;
        db.Connection.CreateFunction("contains_ci", (string? title, string search) =>
        {
            calls++;
            return title?.Contains(search, StringComparison.OrdinalIgnoreCase) == true;
        });

        var first = await handler.HandleWithCountAsync(query, default);
        Assert.Equal(2, first.TotalCount);
        Assert.Equal("Novel A", Assert.Single(first.Items).Title);
        var cold = calls;

        calls = 0;
        var second = await handler.HandleWithCountAsync(query with { Offset = 1 }, default);
        Assert.Equal(2, second.TotalCount);
        Assert.Equal("Novel B", Assert.Single(second.Items).Title);
        Assert.InRange(calls, 1, cold - 1);

        calls = 0;
        var hit = await handler.HandleWithCountAsync(query, default);
        Assert.Same(first.Items, hit.Items);
        Assert.Equal(2, hit.TotalCount);
        Assert.Equal(0, calls);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task PageAndHeaderObserveTheSameCommitDuringSearch(bool includeMembers)
    {
        var folder = Directory.CreateTempSubdirectory();
        try
        {
            var connectionString = $"Data Source={Path.Combine(folder.FullName, "library.db")};Pooling=False";
            using var db = MediaFixtures.CreateDatabase(connectionString);
            using var writer = new AppDbContext(connectionString);
            await writer.Connection.OpenAsync();
            await db.SeedMediaAsync(new Book { Title = "Novel", Author = "Author" });
            using var cache = new MemoryCache(new MemoryCacheOptions());
            var handler = new GetMediaListHandler(db, cache);
            var query = new GetMediaListQuery(Search: "novel", IncludeGroupMembers: includeMembers);

            // Commit on a separate WAL connection while the page SELECT owns its snapshot.
            var deleted = 0;
            db.Connection.CreateFunction("contains_ci", (string? title, string search) =>
            {
                if (deleted == 0)
                {
                    using var command = writer.Connection.CreateCommand();
                    command.CommandText = "DELETE FROM MediaItems WHERE Title = 'Novel'";
                    deleted = command.ExecuteNonQuery();
                    MediaListCache.Invalidate();
                }
                return title?.Contains(search, StringComparison.OrdinalIgnoreCase) == true;
            });

            var page = await handler.HandleWithCountAsync(query, default);
            Assert.Equal(1, deleted);
            Assert.Equal("Novel", Assert.Single(page.Items).Title);
            Assert.Equal(1, page.TotalCount);

            var next = await handler.HandleWithCountAsync(query, default);
            Assert.Empty(next.Items);
            Assert.Equal(0, next.TotalCount);
        }
        finally
        {
            folder.Delete(recursive: true);
        }
    }
}
