using System.Net.Http.Json;
using FluentAssertions;
using MediaTracker.Server.Common.Endpoints;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Features.Settings.UnifiedConfig;
using Microsoft.Extensions.DependencyInjection;
using MediaTracker.Server.Features.Settings.ApiTokens;
using MediaTracker.Server.Features.Settings.SaveSourceKey;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Options;
using Xunit;

namespace MediaTracker.Tests;

public class SettingsPersistenceTests
{
    [Fact]
    public async Task ProviderAliases_RollBackTogether_AndRetryPublishesBothAfterCommit()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var live = new ExternalApiOptions();
        var handler = new SaveSourceKeyHandler(db, new TestCipher(), Options.Create(live), []);
        await handler.HandleAsync(new("mangalib", "first"), default);

        using var command = db.Connection.CreateCommand();
        command.CommandText = """
            CREATE TRIGGER reject_alias BEFORE UPDATE ON Settings WHEN NEW.Key = 'ApiKey_sociallib'
            BEGIN SELECT RAISE(ABORT, 'alias unavailable'); END;
            """;
        await command.ExecuteNonQueryAsync();
        var failed = () => handler.HandleAsync(new("mangalib", "next"), default);
        await failed.Should().ThrowAsync<SqliteException>();
        await AssertAliases("first");

        command.CommandText = "DROP TRIGGER reject_alias;";
        await command.ExecuteNonQueryAsync();
        (await handler.HandleAsync(new("mangalib", "next"), default)).IsSuccess.Should().BeTrue();
        await AssertAliases("next");

        async Task AssertAliases(string expected)
        {
            foreach (var id in new[] { "mangalib", "sociallib" })
            {
                (await AppSettingStore.ReadAsync(db, $"ApiKey_{id}")).Should().Be($"wrapped-{expected}");
                live.GetKey(id).Should().Be(expected);
            }
        }
    }

    [Fact]
    public async Task RelatedPreferences_RejectSecondRowWithoutOverwritingFirst()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        await AppSettingStore.SetAsync(db, "a", "initial");
        using var command = db.Connection.CreateCommand();
        command.CommandText = """
            CREATE TRIGGER reject_b BEFORE INSERT ON Settings WHEN NEW.Key = 'b'
            BEGIN SELECT RAISE(ABORT, 'injected failure'); END;
            """;
        await command.ExecuteNonQueryAsync();
        var write = () => AppSettingStore.SetManyAsync(db, new() { ["a"] = "new", ["b"] = "other" }, default);
        await write.Should().ThrowAsync<SqliteException>();
        var values = await AppSettingStore.ReadManyAsync(db, default, "a", "b");
        values.Should().Equal(new Dictionary<string, string> { ["a"] = "initial" });
    }

    [Fact]
    public async Task TokenEdit_CannotReportSuccessWhenRevokedAtTheWriteBoundary()
    {
        using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var token = await new CreateApiTokenHandler(db).HandleAsync(new("test", null), default);
        var id = token.Value!.Id;
        using var command = db.Connection.CreateCommand();
        command.CommandText = """
            CREATE TRIGGER revoke_before_edit BEFORE UPDATE OF Name ON ApiTokens
            BEGIN DELETE FROM ApiTokens WHERE Id = OLD.Id; SELECT RAISE(IGNORE); END;
            """;
        await command.ExecuteNonQueryAsync();

        var edit = await new UpdateApiTokenHandler(db).HandleAsync(id, new("edited"), default);

        edit.IsFailure.Should().BeTrue();
        (await db.GetApiTokenByIdAsync(id)).Should().BeNull();
    }

    [Fact]
    public async Task AppSettings_ConcurrentPutsReturnOnlyCompleteCommittedTuples()
    {
        using var factory = new IsolatedAuthWebApplicationFactory();
        using var client = factory.CreateClient();
        var store = factory.Services.GetRequiredService<IUnifiedSettingsService>();
        var app = AppJsonSerializerContext.Default.AppSettingsDto;
        var first = new AppSettingsDto("app_window", "minimize_to_tray", "CountMembers");
        var second = new AppSettingsDto("browser_tab", "exit_all", "GroupAsOne");
        const string path = "/api/settings/app";
        var requests = new[] { first, second };
        var results = await Task.WhenAll(requests.Select(async request =>
        {
            using var response = await client.PutAsJsonAsync(path, request, app);
            response.EnsureSuccessStatusCode();
            return await response.Content.ReadFromJsonAsync(app);
        }));
        foreach (var result in results) requests.Should().Contain(result!);
        var final = await client.GetFromJsonAsync(path, app);
        requests.Should().Contain(final!);
        store.Current.Window.CloseBehavior.Should().Be(final == first ? "tray" : "exit");
    }

    private sealed class TestCipher : IEncryptionService
    {
        public string Encrypt(string plainText) => $"wrapped-{plainText}";
        public string? Decrypt(string cipherText) => throw new NotSupportedException();
    }
}
