using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Media.GetCreatorSummary;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class LegacyFranchiseMigrationTests
{
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task SchemaThreeKeepsUnknownGroupsAndExactPositionsAcrossStartupAndRetry(bool interrupt)
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        await SeedGroupsAsync(db);

        // Recreate the v0.9.0 franchise columns and absence of review tables.
        await db.ExecuteFixtureSqlAsync("""
            DROP TABLE FranchisePendingSuggestions;
            DROP TABLE FranchiseSuggestionBlacklist;
            ALTER TABLE Franchises DROP COLUMN MediaType;
            ALTER TABLE Franchises DROP COLUMN CustomTitle;
            ALTER TABLE Franchises DROP COLUMN PrimaryCoverMediaId;
            ALTER TABLE Franchises DROP COLUMN CustomCoverUrl;
            ALTER TABLE Franchises DROP COLUMN UserRatingOverride;
            ALTER TABLE Franchises DROP COLUMN UpdatedAt;
            ALTER TABLE Franchises DROP COLUMN IsUserConfirmed;
            PRAGMA user_version = 3;
            """);
        var before = await RelationshipsAsync(db);
        if (interrupt)
        {
            // Fail the next transaction after the franchise step commits.
            await db.ExecuteFixtureSqlAsync("""
                DROP INDEX IX_MediaItems_CycleId;
                CREATE TABLE IX_MediaItems_CycleId (Collision INTEGER);
                """);
            var error = await Assert.ThrowsAsync<SqliteException>(() => db.EnsureSchemaAsync());
            Assert.Contains("IX_MediaItems_CycleId", error.Message);
            Assert.Equal(3L, await db.FixtureScalarAsync("PRAGMA user_version;"));
            Assert.Equal(before, await RelationshipsAsync(db));
            await db.ExecuteFixtureSqlAsync("DROP TABLE IX_MediaItems_CycleId;");
        }

        for (var pass = 0; pass < 2; pass++)
        {
            await db.EnsureSchemaAsync();
            Assert.Equal((long)SqliteSchemaInitializer.CurrentSchemaVersion,
                await db.FixtureScalarAsync("PRAGMA user_version;"));
            Assert.Equal(before, await RelationshipsAsync(db));
            Assert.All(await db.GetAllFranchisesAsync(), group => Assert.False(group.IsUserConfirmed));
            Assert.Null(await db.FixtureScalarAsync("PRAGMA foreign_key_check;"));
            Assert.Equal("ok", await db.FixtureScalarAsync("PRAGMA integrity_check;"));
        }
    }

    [Fact]
    public async Task SchemaFourKeepsPresentationPendingSuggestionsDismissalsAndRejections()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        await SeedGroupsAsync(db);
        var presentation = Assert.Single(await db.GetAllFranchisesAsync(), group => group.Id == Id(8));
        for (var i = 5; i <= 7; i++)
            await db.InsertMediaItemAsync(new Book { Id = Id(i), Title = $"Northern Cycle, Volume {i}", Author = "North" });

        await db.ExecuteFixtureSqlAsync($"""
            ALTER TABLE Franchises DROP COLUMN IsUserConfirmed;
            INSERT INTO FranchisePendingSuggestions
                (Id, TargetFranchiseId, MediaType, MemberItemIdsJson, MatchConfidence, EvidenceSummary, Status, CreatedAt)
            VALUES
                ('{Id(11)}', NULL, 'book', '["{Id(5)}","{Id(6)}"]', 95, 'Series', 'Pending', '2026-01-01'),
                ('{Id(12)}', '{Id(8)}', 'book', '["{Id(1)}","{Id(2)}","{Id(7)}"]', 85, 'Series', 'Dismissed', '2026-01-01');
            INSERT INTO FranchiseSuggestionBlacklist (Id, MediaType, SourceKey, RejectedItemId, CreatedAt)
            VALUES ('{Id(13)}', 'book', 'franchise:{Id(8)}', '{Id(7)}', '2026-01-02');
            PRAGMA user_version = 4;
            """);
        const string review = """
            SELECT json_array(Id, TargetFranchiseId, MediaType, MemberItemIdsJson, MatchConfidence,
                EvidenceSummary, Status, CreatedAt) FROM FranchisePendingSuggestions ORDER BY Id
            """;
        const string rejection = """
            SELECT json_array(Id, MediaType, SourceKey, RejectedItemId, CreatedAt)
            FROM FranchiseSuggestionBlacklist WHERE SourceKey LIKE 'franchise:%'
            """;
        var before = await RelationshipsAsync(db);
        var suggestions = await RowsAsync(db, review);
        var blacklist = await db.FixtureScalarAsync(rejection);

        await db.EnsureSchemaAsync();

        var pending = await RowsAsync(db, review);
        Assert.Equal(suggestions, pending.Skip(1));
        Assert.Contains("Reading order", pending[0]);
        Assert.Equal(2L, await db.FixtureScalarAsync(
            "SELECT count(*) FROM FranchiseSuggestionBlacklist WHERE SourceKey LIKE 'item:%'"));
        Assert.Equal(blacklist, await db.FixtureScalarAsync(rejection));
        Assert.Equal(before, await RelationshipsAsync(db));
        var migrated = Assert.Single(await db.GetAllFranchisesAsync(), group => group.Id == Id(8));
        Assert.False(migrated.IsUserConfirmed);
        Assert.Equal(presentation.MediaType, migrated.MediaType);
        Assert.Equal(presentation.CustomTitle, migrated.CustomTitle);
        Assert.Equal(presentation.CustomCoverUrl, migrated.CustomCoverUrl);
        Assert.Equal(presentation.PrimaryCoverMediaId, migrated.PrimaryCoverMediaId);
        Assert.Equal(presentation.UserRatingOverride, migrated.UserRatingOverride);
        Assert.Equal(presentation.UpdatedAt, migrated.UpdatedAt);
        var service = new FranchiseGroupingService(db);
        Assert.Contains((await service.GetSuggestionsAsync(default)).Suggestions, suggestion => suggestion.Id == Id(11));
    }

    [Theory]
    [InlineData(9)]
    [InlineData(10)]
    [InlineData(SqliteSchemaInitializer.CurrentSchemaVersion + 1)]
    public async Task ExistingConfirmationFlagsAndRelationshipsAreNeverReinterpreted(int version)
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        await SeedGroupsAsync(db);
        await db.ExecuteFixtureSqlAsync($"PRAGMA user_version = {version};");
        var before = await RelationshipsAsync(db);

        if (version > SqliteSchemaInitializer.CurrentSchemaVersion)
        {
            await Assert.ThrowsAsync<UnsupportedSqliteSchemaVersionException>(() => db.EnsureSchemaAsync());
            Assert.Equal((long)version, await db.FixtureScalarAsync("PRAGMA user_version;"));
        }
        else
        {
            await db.EnsureSchemaAsync();
        }

        Assert.Equal(before, await RelationshipsAsync(db));
        Assert.Equal(Id(8), Assert.Single(await db.GetAllFranchisesAsync(confirmedOnly: true)).Id);
    }

    [Fact]
    public async Task LegacyReviewSurvivesBackupAndConfirmsOnlyTheExactSameCategorySetInPlace()
    {
        using var factory = new BackupTestWebApplicationFactory();
        using var client = factory.CreateClient();
        var paths = factory.Services.GetRequiredService<AppPaths>();
        var connection = new SqliteConnectionStringBuilder { DataSource = paths.DatabaseFilePath, Pooling = false };
        string[] links;
        await using (var source = MediaFixtures.CreateDatabase(connection.ToString()))
        {
            await SeedGroupsAsync(source);
            links = await RelationshipsAsync(source);
            await MigrateAsync(source);
        }

        var bytes = await client.GetByteArrayAsync("/api/settings/backup/export");
        await using (var changed = MediaFixtures.CreateDatabase(connection.ToString()))
            Assert.Equal(1, await changed.DeleteMediaItemAsync(Id(1)));
        using var form = new MultipartFormDataContent { { new ByteArrayContent(bytes), "backupFile", "backup.zip" } };
        using var response = await client.PostAsync("/api/settings/backup/restore", form);
        Assert.Equal(System.Net.HttpStatusCode.Accepted, response.StatusCode);
        var journal = new BackupRestoreTransaction(paths);
        Assert.True(await journal.InstallPendingAsync(NullLogger.Instance));
        journal.Commit();

        await using var db = MediaFixtures.CreateDatabase(connection.ToString());
        Assert.Equal(links, await RelationshipsAsync(db));
        using var cache = new MemoryCache(new MemoryCacheOptions());
        var service = new FranchiseGroupingService(db, cache);
        var stats = new GetMediaStatsHandler(db, cache);
        var list = new GetMediaListHandler(db, cache);
        Assert.Equal(4, (await stats.HandleAsync(default)).Value!.TotalItems);
        Assert.Equal(4, (await list.HandleWithCountAsync(new(), default)).TotalCount);
        Assert.False((await service.CreateAsync(new([Id(3), Id(4)]), default)).IsSuccess);
        var review = Assert.Single((await service.GetSuggestionsAsync(default)).Suggestions);
        Assert.Equal(new[] { Id(1), Id(2) }, review.MemberItemIds.Order());
        Assert.Contains("Reading order", review.EvidenceSummary);
        var accepted = await service.AcceptAsync(review.Id, default);
        Assert.True(accepted.IsSuccess, accepted.Error?.Message);
        Assert.Equal(Id(8), accepted.Value);
        Assert.False((await service.AcceptAsync(review.Id, default)).IsSuccess);
        Assert.Equal(links, await RelationshipsAsync(db));
        var details = Assert.IsType<FranchiseDetailsDto>((await service.DetailsAsync(Id(8), default)).Value);
        Assert.Equal("Reading order", details.Summary.Title);
        Assert.Equal(new[] { Id(2), Id(1) }, details.Members.Select(item => item.Id));
        Assert.Equal(3, (await stats.HandleAsync(default)).Value!.TotalItems);
        var (cards, count) = await list.HandleWithCountAsync(new(), default);
        Assert.Equal(3, count);
        Assert.Equal(Id(8), Assert.Single(cards, card => card.IsGroup).Id);
        Assert.False((await service.UpdateAsync(Id(8), new() { AddMemberIds = [Id(4)] }, default)).IsSuccess);
        Assert.Equal(links, await RelationshipsAsync(db));
        Assert.True((await service.UngroupAsync(Id(8), default)).IsSuccess);
        Assert.Equal(2L, await db.FixtureScalarAsync(
            "SELECT COUNT(*) FROM MediaItems WHERE FranchiseId IS NULL AND FranchiseOrder IS NULL"));
        Assert.Equal(1, await db.DeleteMediaItemAsync(Id(4)));
        Assert.Equal(1L, await db.FixtureScalarAsync(
            "SELECT COUNT(*) FROM MediaItems WHERE FranchiseId IS NOT NULL AND FranchiseOrder = 1"));
    }

    [Fact]
    public async Task DismissAndRescanPreserveLinksUntilExplicitManualConfirmation()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        await SeedGroupsAsync(db);
        var links = await RelationshipsAsync(db);
        await MigrateAsync(db);
        var service = new FranchiseGroupingService(db);
        var review = Assert.Single((await service.GetSuggestionsAsync(default)).Suggestions);
        Assert.True((await service.DismissAsync(review.Id, default)).IsSuccess);
        await service.ScanAsync(default);
        await db.EnsureSchemaAsync();
        Assert.Empty((await service.GetSuggestionsAsync(default)).Suggestions);
        Assert.False((await service.AcceptAsync(review.Id, default)).IsSuccess);
        Assert.Equal(links, await RelationshipsAsync(db));
        Assert.Equal(Id(8), (await service.CreateAsync(new([Id(2), Id(1)]), default)).Value);
        Assert.Equal(links, await RelationshipsAsync(db));
    }

    [Fact]
    public async Task RecheckLegacyReviewAgainstHiddenMembersAndCategoryEdits()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        await SeedGroupsAsync(db);
        await MigrateAsync(db);
        var service = new FranchiseGroupingService(db);
        var review = Assert.Single((await service.GetSuggestionsAsync(default)).Suggestions);
        await db.InsertMediaItemAsync(new Book
        {
            Id = Id(5),
            Title = "Hidden",
            Author = "North",
            FranchiseId = Id(8),
            SyncStatus = SyncStatus.NeedsReview,
            PendingMatchesJson = "{}",
        });
        Assert.False((await service.AcceptAsync(review.Id, default)).IsSuccess);
        Assert.Empty(await db.GetAllFranchisesAsync(confirmedOnly: true));
        var movie = Assert.IsType<Movie>(await db.LoadMediaItemAsync(Id(4)));
        movie.IsAnime = true;
        await db.UpdateMediaItemAsync(movie);
        Assert.True(Assert.IsType<Movie>(await db.LoadMediaItemAsync(Id(4))).IsAnime);
        Assert.Equal(5L, await db.FixtureScalarAsync(
            "SELECT COUNT(*) FROM MediaItems WHERE FranchiseId IS NOT NULL"));
    }

    [Fact]
    public async Task MixedLegacyMembersWithStaleAnimeFlagsRemainSeparateInReviewAndCreatorCards()
    {
        await using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        await SeedGroupsAsync(db);
        await db.ExecuteFixtureSqlAsync($"UPDATE MediaItems SET Movie_IsAnime = 1 WHERE FranchiseId = '{Id(9)}';");
        var before = await RelationshipsAsync(db);
        await MigrateAsync(db);
        var service = new FranchiseGroupingService(db);
        Assert.Equal(Id(8), Assert.Single((await service.GetSuggestionsAsync(default)).Suggestions).Id);
        Assert.False((await service.CreateAsync(new([Id(4), Id(3)]), default)).IsSuccess);
        var creator = new GetCreatorSummaryHandler(db);
        var summary = await creator.HandleAsync("North", "author", null, default);
        Assert.Equal(2, summary.TotalCount);
        Assert.All(summary.OtherItems, item =>
        {
            Assert.Null(item.FranchiseId);
            Assert.Null(item.FranchiseOrder);
        });
        Assert.True((await service.AcceptAsync(Id(8), default)).IsSuccess);
        var grouped = await creator.HandleAsync("North", "author", null, default);
        Assert.Equal(1, grouped.TotalCount);
        Assert.All(grouped.OtherItems, item => Assert.Equal(Id(8), item.FranchiseId));
        Assert.Equal(before, await RelationshipsAsync(db));
    }

    private static async Task MigrateAsync(AppDbContext db)
    {
        await db.ExecuteFixtureSqlAsync("ALTER TABLE Franchises DROP COLUMN IsUserConfirmed; PRAGMA user_version = 4;");
        await db.EnsureSchemaAsync();
    }

    private static Guid Id(int number) => Guid.Parse($"00000000-0000-0000-0000-{number:D12}");

    private static async Task SeedGroupsAsync(AppDbContext db)
    {
        await db.CreateFranchiseAsync(new Franchise
        {
            Id = Id(8),
            Name = "Northern Cycle",
            Description = "Original",
            CoverUrl = "archive.png",
            MediaType = "book",
            CustomTitle = "Reading order",
            PrimaryCoverMediaId = Id(2),
            CustomCoverUrl = "custom.png",
            UserRatingOverride = 8.5,
            UpdatedAt = DateTime.UnixEpoch,
            IsUserConfirmed = true,
        });
        await db.CreateFranchiseAsync(new Franchise { Id = Id(9), Name = "Cross-media collection" });
        await db.InsertMediaItemAsync(new Book { Id = Id(1), Title = "Epilogue", Author = "North", FranchiseId = Id(8), FranchiseOrder = 20 });
        await db.InsertMediaItemAsync(new Book { Id = Id(2), Title = "Journey", Author = "North", FranchiseId = Id(8), FranchiseOrder = 3 });
        await db.InsertMediaItemAsync(new Book { Id = Id(3), Title = "Source", Author = "South", FranchiseId = Id(9), FranchiseOrder = 1 });
        await db.InsertMediaItemAsync(new Movie { Id = Id(4), Title = "Adaptation", FranchiseId = Id(9), FranchiseOrder = null });
    }

    // Public library projections may hide unknown provenance. Inspect the stored links directly.
    private static async Task<string[]> RelationshipsAsync(AppDbContext db) =>
        await RowsAsync(db, """
            SELECT json_array(m.Id, m.MediaType, m.FranchiseId, m.FranchiseOrder, f.Id, f.Name, f.Description, f.CoverUrl)
            FROM MediaItems m LEFT JOIN Franchises f ON f.Id = m.FranchiseId ORDER BY m.Id
            """);

    private static async Task<string[]> RowsAsync(AppDbContext db, string sql)
    {
        using var command = db.Connection.CreateCommand();
        command.CommandText = sql;
        using var reader = await command.ExecuteReaderAsync();
        var rows = new List<string>();
        while (await reader.ReadAsync()) rows.Add(reader.GetString(0));
        return rows.ToArray();
    }
}
