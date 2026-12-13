using System.Diagnostics;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;
using Xunit;
using Xunit.Abstractions;

namespace MediaTracker.Tests;

public sealed class Load5000BenchmarkTests(ITestOutputHelper output)
{
    private static readonly string[] GenrePool =
    [
        "Action", "Adventure", "Comedy", "Drama", "Fantasy", "Horror",
        "Mystery", "Romance", "Sci-Fi", "Slice of Life", "Sports", "Psychological",
    ];

    private static async Task<List<Guid>> Seed5000ItemsAsync(AppDbContext db)
    {
        var ids = new List<Guid>(5000);
        var items = new List<MediaItem>(5000);
        var events = new List<MediaEvent>(500);
        var baseDate = DateTime.UtcNow.AddDays(-300);

        for (var i = 0; i < 5000; i++)
        {
            var id = Guid.NewGuid();
            ids.Add(id);
            var status = (MediaStatus)(i % 5);
            var score = (i % 3 == 0) ? (int?)null : 4 + (i % 7);
            var genres = $"{GenrePool[i % GenrePool.Length]},{GenrePool[(i + 3) % GenrePool.Length]}";
            var year = 1970 + (i % 55);
            var stamp = baseDate.AddHours(i * 2);

            MediaItem item = (i % 5) switch
            {
                0 => new Movie
                {
                    Id = id,
                    Title = $"Bench Movie {i}",
                    Genres = genres,
                    ReleaseYear = year,
                    DurationMinutes = 90 + (i % 90),
                    Director = $"Director {i % 40}",
                    Status = status,
                    Score = score,
                    ExternalRating = 5.0 + (i % 45) / 10.0,
                    CreatedAt = stamp,
                    UpdatedAt = stamp,
                    LastActivityAt = stamp,
                    FinishedAt = status == MediaStatus.Completed ? stamp.AddDays(1) : null,
                },
                1 => new TvShow
                {
                    Id = id,
                    Title = $"Bench Series {i}",
                    IsAnime = i % 2 == 1,
                    Genres = genres,
                    ReleaseYear = year,
                    Network = $"Network {i % 20}",
                    Status = status,
                    Score = score,
                    ExternalRating = 5.0 + (i % 45) / 10.0,
                    CreatedAt = stamp,
                    UpdatedAt = stamp,
                    LastActivityAt = stamp,
                    FinishedAt = status == MediaStatus.Completed ? stamp.AddDays(2) : null,
                },
                2 => new VideoGame
                {
                    Id = id,
                    Title = $"Bench Game {i}",
                    Genres = genres,
                    ReleaseYear = year,
                    Platform = i % 2 == 0 ? "PC" : "PlayStation 5",
                    HoursPlayed = 10 + (i % 80),
                    Status = status,
                    Score = score,
                    ExternalRating = 5.0 + (i % 45) / 10.0,
                    CreatedAt = stamp,
                    UpdatedAt = stamp,
                    LastActivityAt = stamp,
                    FinishedAt = status == MediaStatus.Completed ? stamp.AddDays(3) : null,
                },
                3 => new Book
                {
                    Id = id,
                    Title = $"Bench Book {i}",
                    Author = $"Author {i % 60}",
                    Genres = genres,
                    ReleaseYear = year,
                    TotalPages = 200 + (i % 400),
                    CurrentPage = status == MediaStatus.Completed ? 200 + (i % 400) : (i % 150),
                    Status = status,
                    Score = score,
                    ExternalRating = 5.0 + (i % 45) / 10.0,
                    CreatedAt = stamp,
                    UpdatedAt = stamp,
                    LastActivityAt = stamp,
                    FinishedAt = status == MediaStatus.Completed ? stamp.AddDays(4) : null,
                },
                _ => new Manga
                {
                    Id = id,
                    Title = $"Bench Manga {i}",
                    Author = $"Mangaka {i % 60}",
                    Genres = genres,
                    ReleaseYear = year,
                    TotalChapters = 50 + (i % 200),
                    CurrentChapter = i % 50,
                    TotalVolumes = 10,
                    Status = status,
                    Score = score,
                    ExternalRating = 5.0 + (i % 45) / 10.0,
                    CreatedAt = stamp,
                    UpdatedAt = stamp,
                    LastActivityAt = stamp,
                    FinishedAt = status == MediaStatus.Completed ? stamp.AddDays(5) : null,
                },
            };
            items.Add(item);

            if (i < 500)
            {
                events.Add(new MediaEvent
                {
                    Id = Guid.NewGuid(),
                    MediaId = id,
                    Type = MediaEventType.StatusChanged,
                    OldValue = "0",
                    NewValue = "2",
                    CreatedAt = DateTime.UtcNow.AddDays(-(i % 180)),
                });
            }
        }

        using var transaction = await db.BeginWriteTransactionAsync(default);
        foreach (var item in items)
            await db.InsertMediaItemAsync(item, transaction: transaction);
        foreach (var entry in events)
            await db.InsertMediaEventAsync(entry, transaction: transaction);
        await transaction.CommitAsync();
        return ids;
    }

    [Fact]
    public async Task Measure_5000_Items_Sqlite_Queries_And_Stats()
    {
        var dbPath = Path.Combine(Path.GetTempPath(), $"tsundoku_load5000_{Guid.NewGuid():N}.db");
        try
        {
            await using var db = new AppDbContext($"Data Source={dbPath}");
            await db.EnsureSchemaAsync();
            await db.EnsureSchemaAsync();

            var seedSw = Stopwatch.StartNew();
            var ids = await Seed5000ItemsAsync(db);
            seedSw.Stop();

            // 1. LoadAllMediaItemsAsync (5000 rows, no blobs) - 3 iterations
            var loadAllTimes = new List<double>();
            List<MediaItem> loadedAll = [];
            for (var i = 0; i < 3; i++)
            {
                var sw = Stopwatch.StartNew();
                loadedAll = await db.LoadAllMediaItemsAsync(CancellationToken.None, includeDetailBlobs: false);
                sw.Stop();
                loadAllTimes.Add(sw.Elapsed.TotalMilliseconds);
            }
            Assert.Equal(5000, loadedAll.Count);

            // 2. Category query: LoadMediaItemsAsync("movie", ...) - 5 iterations
            var catMovieTimes = new List<double>();
            List<MediaItem> loadedMovies = [];
            for (var i = 0; i < 5; i++)
            {
                var sw = Stopwatch.StartNew();
                loadedMovies = await db.LoadMediaItemsAsync("movie", null, null, null, "createdAt", "desc", CancellationToken.None, 2000, 0, includeDetailBlobs: false);
                sw.Stop();
                catMovieTimes.Add(sw.Elapsed.TotalMilliseconds);
            }
            Assert.Equal(1000, loadedMovies.Count);

            // 3. Stats + Taste Profile cold (empty cache) & concurrent arrival simulation (new cache each iter)
            var statsColdTimes = new List<double>();
            var tasteColdTimes = new List<double>();
            var statsDualColdTimes = new List<double>();
            for (var i = 0; i < 3; i++)
            {
                using var memCache = new MemoryCache(new MemoryCacheOptions());
                var handler = new GetMediaStatsHandler(db, memCache);

                var sw1 = Stopwatch.StartNew();
                var adv = await handler.HandleAdvancedAsync("completed", CancellationToken.None);
                sw1.Stop();
                Assert.True(adv.IsSuccess);
                statsColdTimes.Add(sw1.Elapsed.TotalMilliseconds);

                var sw2 = Stopwatch.StartNew();
                var tp = await handler.HandleTasteProfileAsync("completed", CancellationToken.None);
                sw2.Stop();
                Assert.True(tp.IsSuccess);
                tasteColdTimes.Add(sw2.Elapsed.TotalMilliseconds);

                using var memCache2 = new MemoryCache(new MemoryCacheOptions());
                var handler2 = new GetMediaStatsHandler(db, memCache2);
                var swDual = Stopwatch.StartNew();
                var advTask = handler2.HandleAdvancedAsync("all", CancellationToken.None);
                var tpTask = handler2.HandleTasteProfileAsync("all", CancellationToken.None);
                await Task.WhenAll(advTask, tpTask);
                swDual.Stop();
                Assert.True(advTask.Result.IsSuccess);
                Assert.True(tpTask.Result.IsSuccess);
                statsDualColdTimes.Add(swDual.Elapsed.TotalMilliseconds);
            }

            // 4. Single item detail lookup under 5000 items
            var detailTimes = new List<double>();
            for (var i = 0; i < 10; i++)
            {
                var targetId = ids[(i * 499) % ids.Count];
                var sw = Stopwatch.StartNew();
                var item = await db.LoadMediaItemAsync(targetId, CancellationToken.None);
                sw.Stop();
                Assert.NotNull(item);
                detailTimes.Add(sw.Elapsed.TotalMilliseconds);
            }

            output.WriteLine($"[DB-5000] Seed={seedSw.Elapsed.TotalMilliseconds:F1}ms");
            output.WriteLine($"[DB-5000] LoadAll5000: avg={loadAllTimes.Average():F2}ms min={loadAllTimes.Min():F2}ms max={loadAllTimes.Max():F2}ms");
            output.WriteLine($"[DB-5000] CategoryMovie(1000/5000): avg={catMovieTimes.Average():F2}ms min={catMovieTimes.Min():F2}ms max={catMovieTimes.Max():F2}ms");
            output.WriteLine($"[DB-5000] StatsAdvancedCold(5000): avg={statsColdTimes.Average():F2}ms");
            output.WriteLine($"[DB-5000] TasteProfileAfterAdv(5000): avg={tasteColdTimes.Average():F2}ms");
            output.WriteLine($"[DB-5000] StatsDualAllCold(5000): avg={statsDualColdTimes.Average():F2}ms");
            output.WriteLine($"[DB-5000] SingleDetail(5000): avg={detailTimes.Average():F2}ms");
        }
        finally
        {
            if (File.Exists(dbPath))
            {
                try { File.Delete(dbPath); } catch { }
            }
        }
    }
}
