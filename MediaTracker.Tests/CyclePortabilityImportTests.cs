using System.Text.Json;
using Dapper;
using MediaTracker.Server.Common.Endpoints;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Features.Media.UpdateProgress;
using MediaTracker.Server.Features.Seasons.UpdateSeasonProgress;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CyclePortabilityImportTests
{
    [Theory]
    [InlineData("json", true)]
    [InlineData("csv", true)]
    [InlineData("json", false)]
    [InlineData("csv", false)]
    public async Task EarlierFlatExportCanNeitherReplaceActiveProgressNorDuplicateHistory(string format, bool isBook)
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var season = new TvSeason { Title = "First", SeasonNumber = 1, TotalEpisodes = 12 };
        season.SetEpisode(12);
        MediaItem work = isBook
            ? new Book { Title = "Novel", Author = "Writer", CurrentPage = 220, TotalPages = 220 }
            : new TvShow { Title = "Series", Seasons = [season] };
        work.SetStatus(MediaStatus.Completed);
        work.ExternalSource = isBook ? "goodreads" : "tmdb";
        work.ExternalId = "42";
        work.Score = 8;
        work.Notes = "Private note";
        work.FinishedAt = new DateTime(2023, 5, 6);
        await db.SeedMediaAsync(work);

        // A table exported before the repeat still says Completed and has higher
        // progress. Even an explicit metadata merge is not a request to finish it.
        var export = LibraryExportMapper.ToExportDto(work);
        var content = format == "csv"
            ? LibraryExportMapper.ToCsv([export])
            : JsonSerializer.Serialize(new[] { export }, JsonSerializerOptions.Web);
        var cycles = new CycleService(db, cache);
        var first = await ReadAsync();
        var started = await cycles.StartAsync(work.Id, new(work.Id, first.Revision, new DateTime(2024, 1, 1)), default);
        var token = Assert.IsType<CyclePage>(started.Value).Token;
        if (isBook)
        {
            var update = new UpdateProgressHandler(db, new UpdateProgressRequestValidator(), cache);
            Assert.True((await update.HandleAsync(new(work.Id, 5, CycleToken: token), default)).IsSuccess);
        }
        else
        {
            var update = new UpdateSeasonProgressHandler(db, new UpdateSeasonProgressRequestValidator(), cache);
            Assert.True((await update.HandleAsync(new(season.Id, 5, token), default)).IsSuccess);
        }

        var before = JsonSerializer.Serialize(await ReadAsync());
        var events = await db.Connection.ExecuteScalarAsync<int>("SELECT COUNT(*) FROM Events");
        var handler = new ImportMediaHandler(db, null!, new ConfigurationBuilder().Build(), Options.Create(new ExternalApiOptions()));
        foreach (var action in new[] { DuplicateResolutionActions.Skip, DuplicateResolutionActions.Merge, DuplicateResolutionActions.Merge })
        {
            var preview = await handler.PreviewAsync(new("custom", Content: content, FileName: $"titles.{format}"), default);
            var row = Assert.Single(Assert.IsType<ImportPreviewResponseDto>(preview.Value).Items);
            Assert.Equal(isBook ? 220 : 12, row.CurrentProgress);
            var selected = row with
            {
                ResolutionAction = action,
                MatchedLibraryItemId = work.Id,
                AlternativeTitles = ["Imported alias"],
            };
            var result = await handler.CommitAsync(new([selected]), default);
            var skipped = action == DuplicateResolutionActions.Skip;
            Assert.Equal(0, result.ImportedCount);
            Assert.Equal(skipped ? 1 : 0, result.SkippedDuplicates);
            Assert.Equal(skipped ? 0 : 1, result.MergedCount);
            var stored = Assert.Single(await db.LoadAllMediaItemsAsync());
            Assert.Equal(work.Id, stored.Id);
            Assert.Equal(8, stored.Score);
            Assert.Equal("Private note", stored.Notes);
            Assert.Equal(!skipped, stored.AltTitles?.Contains("Imported alias", StringComparison.Ordinal) == true);
            Assert.Equal(MediaStatus.InProgress, stored.Status);
            Assert.Equal(5, LibraryExportMapper.ToExportDto(stored).Progress);
            Assert.Equal(before, JsonSerializer.Serialize(await ReadAsync()));
            Assert.Equal(events, await db.Connection.ExecuteScalarAsync<int>("SELECT COUNT(*) FROM Events"));
        }

        async Task<CyclePage> ReadAsync() =>
            Assert.IsType<CyclePage>((await cycles.ReadAsync(work.Id, 0, 20, default)).Value);
    }
}
