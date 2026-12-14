using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class LogicalCardStatisticsTests
{
    [Fact]
    public async Task EveryMemberStatusCombinationHasTheSameClassificationInListsAndStatistics()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var handler = new GetMediaStatsHandler(db, cache);
        Assert.Equal(new MediaStatsDto(), (await handler.HandleAsync(default)).Value);
        var statuses = Enum.GetValues<MediaStatus>();
        for (var mask = 1; mask < 1 << statuses.Length; mask++)
        {
            var id = Guid.NewGuid();
            await db.CreateFranchiseAsync(new Franchise { Id = id, Name = $"Group {mask}", IsUserConfirmed = true });
            foreach (var status in statuses.Where(value => (mask & (1 << (int)value)) != 0))
            {
                await db.InsertMediaItemAsync(new Movie { Title = $"Member {status}", Status = status, FranchiseId = id });
            }
        }

        // The entity-based reference still drives advanced statistics and franchise details.
        var reference = FranchiseStatistics.ProjectTitles(
            await db.LoadAllMediaItemsAsync(), await db.GetAllFranchisesAsync(confirmedOnly: true));
        var lists = new GetMediaListHandler(db, cache);
        foreach (var status in statuses)
        {
            var matching = reference.Where(title => title.Status == status).Select(title => title.Id).Order().ToArray();
            var (items, total) = await lists.HandleWithCountAsync(new(Status: status), default);
            Assert.Equal(matching.Length, total);
            Assert.Equal(matching, items.Select(title => title.Id).Order());
            Assert.All(items, item => Assert.Equal(status, item.Status));
        }
        int Count(MediaStatus status) => reference.Count(item => item.Status == status);
        Assert.Equal(new MediaStatsDto
        {
            TotalItems = reference.Count,
            PlannedItems = Count(MediaStatus.Planned),
            InProgressItems = Count(MediaStatus.InProgress),
            CompletedItems = Count(MediaStatus.Completed),
            DroppedItems = Count(MediaStatus.Dropped),
            OnHoldItems = Count(MediaStatus.OnHold),
            CompletedMoviesCount = Count(MediaStatus.Completed),
        }, (await handler.HandleAsync(default)).Value);
    }

    [Fact]
    public async Task MixedFranchisesPreserveRepresentativeTypePromotionsAndRawProgressInBothModes()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var categories = new NavigationCategoriesService();
        categories.Update([new("comics", "Comics", "book", "Book", PromotedMatchKind.Format, "comics")]);
        var handler = new GetMediaStatsHandler(db, cache, categories);
        var group = Guid.NewGuid();
        var proposal = Guid.NewGuid();
        await db.CreateFranchiseAsync(new Franchise { Id = group, Name = "Mixed", IsUserConfirmed = true });
        await db.CreateFranchiseAsync(new Franchise { Id = proposal, Name = "Unconfirmed" });
        var day = DateTime.UnixEpoch;
        var completed = MediaStatus.Completed;
        await db.SeedMediaAsync(
            new Movie { Title = "Film", CreatedAt = day, FranchiseId = group, Status = completed },
            new Book
            {
                Title = "Comic",
                Format = "comics",
                Author = "Author",
                CurrentPage = 7,
                CreatedAt = day.AddDays(2),
                Status = completed,
                FranchiseId = group,
            },
            new Book
            {
                Title = "Novel",
                Author = "Author",
                CurrentChapter = 5,
                CurrentPage = 4,
                CreatedAt = day.AddDays(1),
                Status = completed,
                FranchiseId = group,
            },
            new Book { Title = "Stand-alone comic", Format = "comics", Author = "Author", Status = completed },
            new VideoGame { Title = "Game", Platform = "PC", HoursPlayed = 8, Status = completed, FranchiseId = proposal },
            new Manga { Title = "Manga", CurrentChapter = 6, Status = MediaStatus.OnHold, FranchiseId = proposal },
            new TvShow
            {
                Title = "Episodes",
                Status = completed,
                FranchiseId = group,
                CreatedAt = day,
                Seasons = [new TvSeason { Title = "First", CurrentEpisode = 8, TotalEpisodes = 8 }],
            },
            new Book
            {
                Title = "Hidden conflict",
                Author = "Author",
                CurrentPage = 3,
                Status = MediaStatus.Planned,
                SyncStatus = SyncStatus.NeedsReview,
                PendingMatchesJson = "{}",
                FranchiseId = group,
            });

        var expected = new MediaStatsDto
        {
            TotalItems = 4,
            CompletedItems = 3,
            OnHoldItems = 1,
            CompletedBooksCount = 1,
            CompletedGamesCount = 1,
            TotalPagesRead = 14,
            TotalChaptersRead = 11,
            TotalHoursPlayed = 8,
            TotalEpisodesWatched = 8,
        };
        Assert.Equal(expected, (await handler.HandleAsync(default)).Value);

        await AppSettingStore.SetAsync(db, FranchiseCountingSettings.Key, FranchiseCountingSettings.CountMembers);
        Assert.Equal(expected with { TotalItems = 8, CompletedItems = 6, CompletedMoviesCount = 1, PlannedItems = 1 },
            (await handler.HandleAsync(default)).Value);
        await AppSettingStore.SetAsync(db, FranchiseCountingSettings.Key, FranchiseCountingSettings.GroupAsOne);
        await db.SeedMediaAsync(new Movie
        {
            Title = "Newest",
            Status = completed,
            CreatedAt = day.AddDays(3),
            FranchiseId = group,
        });
        Assert.Equal(expected with { CompletedBooksCount = 0, CompletedMoviesCount = 1 },
            (await handler.HandleAsync(default)).Value);
    }
}
