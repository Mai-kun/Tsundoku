using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Lists;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.Import.Parsers;
using MediaTracker.Server.Features.Media.UpdateProgress;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;
using Xunit;

namespace MediaTracker.Tests;

public sealed class OptimizationVerificationTests
{
    [Fact]
    public void CsvHelperMini_SpanParser_HandlesQuotedEscapesNewlinesAndTrailingEmpty()
    {
        const string csv = "\uFEFFTitle,Notes,Tags\r\n\"Hello, \"\"World\"\"\",\"Line1\nLine2\",action,\r\nPlain,OK,";
        var rows = CsvHelperMini.Parse(csv);

        Assert.Equal(3, rows.Count);
        Assert.Equal(["\uFEFFTitle", "Notes", "Tags"], rows[0]);
        Assert.Equal(["Hello, \"World\"", "Line1\nLine2", "action", ""], rows[1]);
        Assert.Equal(["Plain", "OK", ""], rows[2]);

        var records = CsvHelperMini.ReadRecords(csv).ToList();
        Assert.Equal(2, records.Count);
        Assert.Equal("Hello, \"World\"", records[0]["title"]);
        Assert.Equal("Line1\nLine2", records[0]["NOTES"]);
        Assert.Equal("action", records[0]["tags"]);
        Assert.Equal("Plain", records[1]["title"]);
        Assert.Equal("", records[1]["tags"]);
    }

    [Fact]
    public void SmartListEvaluator_BitmasksAndSpanGenreCache_MatchAndFilterDeterministically()
    {
        var items = new List<MediaItem>
        {
            new TvShow
            {
                Title = "Anime Hit",
                IsAnime = true,
                Status = MediaStatus.Completed,
                Score = 9,
                Genres = "action, sci_fi",
                ReleaseStatus = "Completed",
                ReleaseYear = 2022,
            },
            new TvShow
            {
                Title = "Live Action",
                IsAnime = false,
                Status = MediaStatus.InProgress,
                Score = 8,
                Genres = "drama, action",
                ReleaseStatus = "RELEASING",
                ReleaseYear = 2022,
            },
            new Manga
            {
                Title = "Manga Match",
                Status = MediaStatus.Completed,
                Score = 8,
                Genres = "Sci-Fi; Action",
                ReleaseStatus = "FINISHED",
                ReleaseYear = 2023,
            },
        };

        var query = new SmartListQueryDto
        {
            Categories = ["anime", "manga"],
            Statuses = [MediaStatus.Completed],
            ReleaseStatus = "FINISHED",
            Genres = ["sci_fi"],
            SortBy = "releaseYear",
            SortOrder = "desc",
        };

        var result = SmartListEvaluator.Evaluate(items, query);
        Assert.Equal(2, result.Count);
        Assert.Equal(["Manga Match", "Anime Hit"], [result[0].Title, result[1].Title]);

        var unknownOnly = SmartListEvaluator.Evaluate(items, new SmartListQueryDto
        {
            Categories = ["nonexistent"],
        });
        Assert.Empty(unknownOnly);
    }

    [Fact]
    public async Task DbContext_LightweightListAndBatchIds_AndCombinedListInsert_WorkCorrectly()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.Database.EnsureCreatedAsync();

        var franchise = new Franchise { Name = "Chronicle", Description = "Desc", IsUserConfirmed = true };
        db.Franchises.Add(franchise);

        var show = new TvShow
        {
            Title = "Show A",
            Status = MediaStatus.InProgress,
            FranchiseId = franchise.Id,
            Description = "Heavy description blob",
            DropNotes = "Kept drop note",
            IsAnime = true,
        };
        var book = new Book
        {
            Title = "Book B",
            Author = "Author B",
            Status = MediaStatus.Planned,
            CurrentPage = 0,
            TotalPages = 200,
        };
        db.MediaItems.AddRange(show, book);

        var list = new CustomList { Name = "Favorites" };
        db.CustomLists.Add(list);
        await db.SaveChangesAsync();

        var addedFirst = await db.AddCustomListItemAsync(list.Id, book.Id);
        var addedDup = await db.AddCustomListItemAsync(list.Id, book.Id);
        var addedSecond = await db.AddCustomListItemAsync(list.Id, show.Id);
        var missingList = await db.AddCustomListItemAsync(Guid.NewGuid(), show.Id);
        Assert.True(addedFirst);
        Assert.True(addedDup);
        Assert.True(addedSecond);
        Assert.False(missingList);

        var projected = await db.LoadMediaItemsAsync(
            null, null, null, null, null, null,
            includeDetailBlobs: false);
        var loadedShow = Assert.Single(projected, m => m.Id == show.Id);
        Assert.Equal("Chronicle", loadedShow.Franchise?.Name);
        Assert.Equal("Kept drop note", loadedShow.DropNotes);
        Assert.Null(loadedShow.Description);

        var byIds = await db.LoadMediaItemsByIdsAsync([book.Id, Guid.NewGuid()]);
        Assert.Single(byIds);
        Assert.Equal("Book B", byIds[book.Id].Title);

        // Single-query UpdateProgressHandler should promote book 0 -> 1.
        var handler = new UpdateProgressHandler(db, new UpdateProgressRequestValidator(), new MemoryCache(new MemoryCacheOptions()));
        var res = await handler.HandleAsync(new UpdateProgressCommand(book.Id, 1), CancellationToken.None);
        Assert.True(res.IsSuccess);

        var reloaded = await db.LoadMediaItemAsync(book.Id);
        var reloadedBook = Assert.IsType<Book>(reloaded);
        Assert.Equal(1, reloadedBook.CurrentPage);
        Assert.Equal(MediaStatus.InProgress, reloadedBook.Status);
    }
}
