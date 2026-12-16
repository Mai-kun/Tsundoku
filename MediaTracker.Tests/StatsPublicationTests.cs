using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class StatsPublicationTests
{
    [Theory]
    [InlineData("completed", FranchiseCountingSettings.GroupAsOne)]
    [InlineData("all", FranchiseCountingSettings.GroupAsOne)]
    [InlineData("completed", FranchiseCountingSettings.CountMembers)]
    [InlineData("all", FranchiseCountingSettings.CountMembers)]
    public async Task InvalidatedProjectionCannotRepopulateEitherScopeAfterItsRead(string scope, string counting)
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        await AppSettingStore.SetAsync(db, FranchiseCountingSettings.Key, counting);
        await db.InsertMediaItemAsync(new Book { Title = "Original", Author = "Author" });
        using var cache = new PublishingCache();
        var stats = new GetMediaStatsHandler(db, cache);
        cache.BeforeFirstWrite = () =>
        {
            // Complete the mutation precisely between the original read and cache publication.
            using var command = db.Connection.CreateCommand();
            command.CommandText = "DELETE FROM MediaItems;";
            Assert.Equal(1, command.ExecuteNonQuery());
            AdvancedStatsCalculator.InvalidateCache(cache);
            TasteProfileCalculator.InvalidateCache(cache);
        };

        var old = (await stats.HandleTasteProfileAsync(scope)).Value;

        var current = (await stats.HandleAdvancedAsync(scope)).Value;
        Assert.Equal(0, current.TotalTitles);
        Assert.NotSame(old, (await stats.HandleTasteProfileAsync(scope)).Value);
        Assert.Same(current, (await stats.HandleAdvancedAsync(scope)).Value);
    }

    private sealed class PublishingCache : IMemoryCache
    {
        private readonly MemoryCache _inner = new(new MemoryCacheOptions());
        public Action? BeforeFirstWrite { get; set; }
        public bool TryGetValue(object key, out object? value) => _inner.TryGetValue(key, out value);
        public void Remove(object key) => _inner.Remove(key);
        public void Dispose() => _inner.Dispose();

        public ICacheEntry CreateEntry(object key)
        {
            var callback = BeforeFirstWrite;
            BeforeFirstWrite = null;
            callback?.Invoke();
            return _inner.CreateEntry(key);
        }
    }
}
