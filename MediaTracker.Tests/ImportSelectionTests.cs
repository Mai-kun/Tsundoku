using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Import;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public sealed class ImportSelectionTests
{
    [Theory]
    [InlineData(DuplicateStatusNames.ProbableDuplicate, true)]
    [InlineData(DuplicateStatusNames.ExactMatch, true)]
    [InlineData(DuplicateStatusNames.ProbableDuplicate, false)]
    public async Task SkippedPreviewRowDoesNotChangeTheExistingRecord(string match, bool inSkippedItems)
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var original = new Book
        {
            Title = "Original",
            Author = "Author",
            CurrentPage = 23,
            TotalPages = 93,
            ExternalSource = "goodreads",
            ExternalId = "42",
            Notes = "Personal",
            Score = 7,
        };
        await db.InsertMediaItemAsync(original);
        var before = await Snapshot();
        var rejected = new ParsedMediaItemDto("Different edition", "book", MediaStatus.Completed,
            Score: 9, CurrentProgress: 93, TotalCount: 93, Author: "Author",
            ExternalSource: match == DuplicateStatusNames.ExactMatch ? "goodreads" : "openlibrary",
            ExternalId: match == DuplicateStatusNames.ExactMatch ? "42" : "other",
            AlternativeTitles: ["Rejected alias"], DuplicateStatus: match,
            MatchedLibraryItemId: original.Id, ResolutionAction: DuplicateResolutionActions.Skip);
        var accepted = new ParsedMediaItemDto("Other book", "book", MediaStatus.Planned, Author: "Someone");
        var handler = new ImportMediaHandler(db, null!, new ConfigurationBuilder().Build(), Options.Create(new ExternalApiOptions()));

        var result = await handler.CommitAsync(new(inSkippedItems ? [accepted] : [accepted, rejected],
            SkippedItems: inSkippedItems ? [rejected] : null), default);

        Assert.Equal(1, result.ImportedCount);
        Assert.Equal(1, result.SkippedDuplicates);
        Assert.Equal(original.Id, Assert.Single(result.Items!, i => i.ResultKind == ImportResultKinds.SkippedDuplicate).MatchedLibraryItemId);
        Assert.Equal(before, await Snapshot());

        async Task<object[]> Snapshot()
        {
            using var command = db.Connection.CreateCommand();
            command.CommandText = "SELECT * FROM MediaItems WHERE Id = $id;";
            command.Parameters.AddWithValue("$id", original.Id.ToString().ToUpperInvariant());
            using var reader = await command.ExecuteReaderAsync();
            Assert.True(await reader.ReadAsync());
            var row = new object[reader.FieldCount];
            reader.GetValues(row);
            return row;
        }
    }

    [Theory]
    [InlineData("Steam", "42", DuplicateStatusNames.ExactMatch, true)]
    [InlineData("Steam", "42", DuplicateStatusNames.ProbableDuplicate, false)]
    [InlineData("Steam", "43", DuplicateStatusNames.ExactMatch, false)]
    [InlineData("rawg", "42", DuplicateStatusNames.ExactMatch, false)]
    public async Task OnlyVerifiedSteamIdentitySynchronizesSkippedLastPlayed(
        string source, string externalId, string match, bool updatesDate)
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var original = new VideoGame
        {
            Title = "Original",
            Platform = "PC",
            ExternalSource = "steam",
            ExternalId = "42",
            HoursPlayed = 8,
            SteamLastPlayedAt = DateTime.UnixEpoch,
        };
        await db.InsertMediaItemAsync(original);
        var later = DateTime.UnixEpoch.AddDays(1);
        var skipped = new ParsedMediaItemDto("Other title", "game", MediaStatus.Completed,
            CurrentProgress: 50, ExternalSource: source, ExternalId: externalId,
            SteamLastPlayedAt: later, DuplicateStatus: match,
            MatchedLibraryItemId: original.Id, ResolutionAction: DuplicateResolutionActions.Skip);
        var handler = new ImportMediaHandler(db, null!, new ConfigurationBuilder().Build(), Options.Create(new ExternalApiOptions()));

        await handler.CommitAsync(new([], SkippedItems: [skipped]), default);

        var stored = Assert.IsType<VideoGame>(Assert.Single(await db.LoadAllMediaItemsAsync()));
        Assert.Equal(updatesDate ? later : original.SteamLastPlayedAt, stored.SteamLastPlayedAt);
        Assert.Equal(original.HoursPlayed, stored.HoursPlayed);
        Assert.Equal(original.AltTitles, stored.AltTitles);
        Assert.Equal(original.LinkedSourcesJson, stored.LinkedSourcesJson);
    }
}
