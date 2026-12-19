using System.Text.Json;
using MediaTracker.Server.Common.Endpoints;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class ImportPortableProgressTests
{
    [Theory]
    [InlineData("json", true)]
    [InlineData("csv", true)]
    [InlineData("json", false)]
    [InlineData("csv", false)]
    public async Task ExportPreviewAndRepeatedCommitPreserveProgress(string format, bool isBook)
    {
        var series = new TvShow { Title = "Series" };
        var first = TvSeason.CreateFirst(12, null, MediaStatus.InProgress, series.Id);
        first.SetEpisode(7);
        var second = TvSeason.CreateSeason(2, "Two", 10, null, MediaStatus.InProgress, series.Id);
        second.SetEpisode(3);
        series.Seasons.AddRange([first, second]);
        MediaItem original = isBook
            ? new Book { Title = "Novel", Author = "Writer", CurrentPage = 33, TotalPages = 302 }
            : series;
        original.SetStatus(MediaStatus.InProgress);
        original.Score = 8;
        original.ExternalSource = isBook ? "goodreads" : "tmdb";
        original.ExternalId = "42";
        var export = LibraryExportMapper.ToExportDto(original);
        var content = format == "csv"
            ? LibraryExportMapper.ToCsv([export])
            : JsonSerializer.Serialize(new[] { export }, JsonSerializerOptions.Web);

        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var handler = new ImportMediaHandler(db, null!, new ConfigurationBuilder().Build(), Options.Create(new ExternalApiOptions()));
        for (var attempt = 0; attempt < 2; attempt++)
        {
            var preview = await handler.PreviewAsync(new("custom", Content: content, FileName: $"export.{format}"), default);
            var row = Assert.Single(preview.Value.Items);
            Assert.Equal(export.Progress, row.CurrentProgress);
            Assert.Equal(export.TotalCount, row.TotalCount);
            var result = await handler.CommitAsync(new([row]), default);
            Assert.Equal(attempt, result.SkippedDuplicates);
            var stored = Assert.Single(await db.LoadAllMediaItemsAsync());
            var reread = LibraryExportMapper.ToExportDto(stored);
            Assert.Equal(export.Progress, reread.Progress);
            Assert.Equal(export.TotalCount, reread.TotalCount);
            Assert.Equal(export.Status, reread.Status);
            Assert.Equal(export.Score, reread.Score);
        }
    }

    [Theory]
    [InlineData(null, 12, 12)]
    [InlineData(0, 12, 0)]
    [InlineData(17, 12, 12)]
    [InlineData(7, null, 7)]
    [InlineData(null, null, 0)]
    public async Task CompletedRowsUseKnownTotalOnlyWhenProgressIsOmitted(int? progress, int? total, int expected)
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var handler = new ImportMediaHandler(db, null!, new ConfigurationBuilder().Build(), Options.Create(new ExternalApiOptions()));
        var content = $"title,type,status,progress,totalcount\nNovel,book,completed,{progress},{total}\nSeries,tvshow,completed,{progress},{total}\n";
        var preview = await handler.PreviewAsync(new("custom", Content: content, FileName: "titles.csv"), default);

        await handler.CommitAsync(new([.. preview.Value.Items]), default);

        var stored = await db.LoadAllMediaItemsAsync();
        var book = Assert.Single(stored.OfType<Book>());
        var series = Assert.Single(stored.OfType<TvShow>());
        Assert.Equal(expected, book.CurrentPage);
        Assert.Equal(expected, series.TotalEpisodesWatched);
        Assert.All(stored, item => Assert.Equal(MediaStatus.Completed, item.Status));
        if (progress is null && total is null)
            Assert.Empty(series.Seasons);
        else
            Assert.Single(series.Seasons);
    }
}
