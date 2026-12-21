using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.CreateMedia;
using MediaTracker.Server.Features.Settings.ApiTokens;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using MediaTracker.Server.Features.Settings.UnifiedConfig;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class IsolatedAuthWebApplicationFactory : CustomWebApplicationFactory
{
    private readonly string _settingsDir = Path.Combine(
        Path.GetTempPath(), $"tsundoku_auth_settings_{Guid.NewGuid():N}");

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        base.ConfigureWebHost(builder);
        Directory.CreateDirectory(_settingsDir);

        builder.ConfigureServices(services =>
        {
            services.RemoveAll<IUnifiedSettingsService>();
            services.AddSingleton<IUnifiedSettingsService>(sp => new SettingsJsoncStore(
                sp.GetRequiredService<AppPaths>(),
                sp.GetRequiredService<IServiceScopeFactory>(),
                sp.GetRequiredService<IEncryptionService>(),
                sp.GetRequiredService<IProxySettingsService>(),
                sp.GetRequiredService<INavigationCategoriesService>(),
                sp.GetRequiredService<ISourcePriorityService>(),
                sp.GetRequiredService<IMemoryCache>(),
                appDirectoryOverride: _settingsDir));
        });
    }

    protected override void Dispose(bool disposing)
    {
        base.Dispose(disposing);
        if (disposing && Directory.Exists(_settingsDir))
        {
            try
            {
                Directory.Delete(_settingsDir, recursive: true);
            }
            catch (IOException)
            {
            }
        }
    }
}

public class ApiTokenAuthTests : IClassFixture<IsolatedAuthWebApplicationFactory>
{
    private readonly IsolatedAuthWebApplicationFactory _factory;
    private readonly HttpClient _client;

    public ApiTokenAuthTests(IsolatedAuthWebApplicationFactory factory)
    {
        _factory = factory;
        _client = factory.CreateClient();
    }

    [Fact]
    public async Task AuthRequirementMode_ClassifiesIpAndForwardedHeadersCorrectly()
    {
        try
        {
            // 1. disabled: allows all IPs without token
            await SetAuthPolicyAsync("disabled");
            (await SendProbeAsync("127.0.0.1")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("192.168.1.50")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("8.8.8.8")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("127.0.0.1", forwardedFor: "8.8.8.8")).Should().Be(HttpStatusCode.OK);

            // 2. public_ip_only: allows loopback & private/LAN/link-local, blocks public IPs & public X-Forwarded-For
            await SetAuthPolicyAsync("public_ip_only");
            (await SendProbeAsync("127.0.0.1")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("::1")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("192.168.1.50")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("10.0.0.5")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("172.16.0.10")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("169.254.1.10")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("fc00::1")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("fe80::1")).Should().Be(HttpStatusCode.OK);

            var publicRes = await SendProbeWithResponseAsync("8.8.8.8");
            publicRes.StatusCode.Should().Be(HttpStatusCode.Unauthorized);
            var publicProblem = await publicRes.Content.ReadFromJsonAsync<ProblemDetails>(AppJsonSerializerContext.Default.ProblemDetails);
            publicProblem!.Status.Should().Be(401);

            (await SendProbeAsync("127.0.0.1", forwardedFor: "8.8.8.8")).Should().Be(HttpStatusCode.Unauthorized);
            (await SendProbeAsync("127.0.0.1", realIp: "8.8.8.8")).Should().Be(HttpStatusCode.Unauthorized);

            // 3. external_only: allows loopback only, blocks LAN and public IPs
            await SetAuthPolicyAsync("external_only");
            (await SendProbeAsync("127.0.0.1")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("::1")).Should().Be(HttpStatusCode.OK);
            (await SendProbeAsync("192.168.1.50")).Should().Be(HttpStatusCode.Unauthorized);
            (await SendProbeAsync("8.8.8.8")).Should().Be(HttpStatusCode.Unauthorized);
            (await SendProbeAsync("127.0.0.1", forwardedFor: "192.168.1.50")).Should().Be(HttpStatusCode.Unauthorized);

            // 4. always: blocks even 127.0.0.1 without token
            var adminToken = await CreateTokenAsync(new CreateApiTokenRequest(
                Name: "Admin Reset",
                ExpiresInDays: null,
                CanRead: true,
                CanWrite: true,
                CanDelete: true,
                EndpointRuleMode: "all"));

            await SetAuthPolicyAsync("always", adminToken.RawToken);
            (await SendProbeAsync("127.0.0.1")).Should().Be(HttpStatusCode.Unauthorized);
            (await SendProbeAsync("192.168.1.50")).Should().Be(HttpStatusCode.Unauthorized);
            (await SendProbeAsync("8.8.8.8")).Should().Be(HttpStatusCode.Unauthorized);

            // Reset back to public_ip_only using admin token
            await SetAuthPolicyAsync("public_ip_only", adminToken.RawToken);
        }
        finally
        {
            var settings = _factory.Services.GetRequiredService<IUnifiedSettingsService>();
            if (!string.Equals(settings.Current.Network.AuthRequirementMode, "public_ip_only", StringComparison.OrdinalIgnoreCase))
            {
                var reset = settings.Current.Clone();
                reset.Network.AuthRequirementMode = "public_ip_only";
                await settings.SaveAsync(reset);
            }
        }
    }

    [Fact]
    public async Task GranularTokenPermissions_EnforceMethodsScopesAndEscalation()
    {
        await SetAuthPolicyAsync("public_ip_only");

        // 1. Read-only token: GET /api/media -> 200, POST /api/media -> 403, DELETE /api/media/{id} -> 403
        var readOnly = await CreateTokenAsync(new CreateApiTokenRequest(
            Name: "Read Only",
            ExpiresInDays: null,
            CanRead: true,
            CanWrite: false,
            CanDelete: false,
            EndpointRuleMode: "all"));

        (await SendAsync(HttpMethod.Get, "/api/media", readOnly.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.OK);

        var postMedia = await SendAsync(
            HttpMethod.Post,
            "/api/media",
            readOnly.RawToken,
            "8.8.8.8",
            JsonContent.Create(new CreateMediaRequest { Type = "Book", Title = "Test Book" }, AppJsonSerializerContext.Default.CreateMediaRequest));
        postMedia.StatusCode.Should().Be(HttpStatusCode.Forbidden);
        var postProblem = await postMedia.Content.ReadFromJsonAsync<ProblemDetails>(AppJsonSerializerContext.Default.ProblemDetails);
        postProblem!.Status.Should().Be(403);
        postProblem.Detail.Should().Contain("canWrite");

        var deleteMedia = await SendAsync(HttpMethod.Delete, $"/api/media/{Guid.NewGuid()}", readOnly.RawToken, "8.8.8.8");
        deleteMedia.StatusCode.Should().Be(HttpStatusCode.Forbidden);
        var deleteProblem = await deleteMedia.Content.ReadFromJsonAsync<ProblemDetails>(AppJsonSerializerContext.Default.ProblemDetails);
        deleteProblem!.Detail.Should().Contain("canDelete");

        // Privilege escalation guard: read-only token cannot access token/auth/unified settings
        (await SendAsync(HttpMethod.Get, "/api/settings/api-tokens", readOnly.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await SendAsync(HttpMethod.Get, "/api/settings/auth-policy", readOnly.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await SendAsync(HttpMethod.Get, "/api/settings/unified", readOnly.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.Forbidden);

        // Even when authRequirementMode == "disabled", presenting a token enforces its permissions!
        try
        {
            await SetAuthPolicyAsync("disabled");
            var postDisabled = await SendAsync(
                HttpMethod.Post,
                "/api/media",
                readOnly.RawToken,
                "127.0.0.1",
                JsonContent.Create(new CreateMediaRequest { Type = "Book", Title = "Test Book 2" }, AppJsonSerializerContext.Default.CreateMediaRequest));
            postDisabled.StatusCode.Should().Be(HttpStatusCode.Forbidden);
        }
        finally
        {
            await SetAuthPolicyAsync("public_ip_only");
        }

        // 2. allow_list: ["media"] -> GET /api/media -> 200, GET /api/lists -> 403, GET /api/settings/unified -> 403
        var mediaOnly = await CreateTokenAsync(new CreateApiTokenRequest(
            Name: "Media Only",
            ExpiresInDays: null,
            CanRead: true,
            CanWrite: true,
            CanDelete: true,
            EndpointRuleMode: "allow_list",
            EndpointScopes: ["media"]));

        (await SendAsync(HttpMethod.Get, "/api/media", mediaOnly.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.OK);
        (await SendAsync(HttpMethod.Get, "/api/lists", mediaOnly.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await SendAsync(HttpMethod.Get, "/api/settings/unified", mediaOnly.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.Forbidden);

        // 3. deny_list: ["settings"] -> works on media/lists, blocked on /api/settings/**
        var noSettings = await CreateTokenAsync(new CreateApiTokenRequest(
            Name: "No Settings",
            ExpiresInDays: null,
            CanRead: true,
            CanWrite: true,
            CanDelete: true,
            EndpointRuleMode: "deny_list",
            EndpointScopes: ["settings"]));

        (await SendAsync(HttpMethod.Get, "/api/media", noSettings.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.OK);
        (await SendAsync(HttpMethod.Get, "/api/lists", noSettings.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.OK);
        (await SendAsync(HttpMethod.Get, "/api/settings/sources", noSettings.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await SendAsync(HttpMethod.Get, "/api/settings/api-tokens", noSettings.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.Forbidden);

        // 4. PUT /api/settings/api-tokens/{id} updates permissions live without changing secret key
        var updateRes = await _client.PutAsJsonAsync(
            $"/api/settings/api-tokens/{mediaOnly.Id}",
            new UpdateApiTokenRequest(
                Name: "Media + Lists",
                CanRead: true,
                CanWrite: false,
                CanDelete: false,
                EndpointRuleMode: "allow_list",
                EndpointScopes: ["media", "lists"]),
            AppJsonSerializerContext.Default.UpdateApiTokenRequest);
        updateRes.StatusCode.Should().Be(HttpStatusCode.OK);

        var updatedDto = await updateRes.Content.ReadFromJsonAsync<ApiTokenDto>(AppJsonSerializerContext.Default.ApiTokenDto);
        updatedDto!.Name.Should().Be("Media + Lists");
        updatedDto.CanWrite.Should().BeFalse();
        updatedDto.EndpointScopes.Should().Equal("media", "lists");

        // Same raw token now succeeds on /api/lists!
        (await SendAsync(HttpMethod.Get, "/api/lists", mediaOnly.RawToken, "8.8.8.8"))
            .StatusCode.Should().Be(HttpStatusCode.OK);

        // GET /api/settings/api-tokens returns tokens with permissions + authRequirementMode
        var listRes = await _client.GetFromJsonAsync<ApiTokensResponse>(
            "/api/settings/api-tokens",
            AppJsonSerializerContext.Default.ApiTokensResponse);
        listRes.Should().NotBeNull();
        listRes!.AuthRequirementMode.Should().Be("public_ip_only");
        listRes.Tokens.Should().Contain(t => t.Id == mediaOnly.Id && t.Name == "Media + Lists" && !t.CanWrite);
    }

    [Fact]
    public async Task SqliteSchemaMigration_V2ToV3_AddsApiTokenPermissionColumns()
    {
        var dbPath = Path.Combine(Path.GetTempPath(), $"tsundoku_v2_migration_{Guid.NewGuid():N}.db");
        try
        {
            await using var conn = new SqliteConnection($"Data Source={dbPath}");
            await conn.OpenAsync();

            using (var cmd = conn.CreateCommand())
            {
                cmd.CommandText = """
                    CREATE TABLE ApiTokens (
                        Id TEXT NOT NULL PRIMARY KEY,
                        Name TEXT NOT NULL,
                        TokenHash TEXT NOT NULL,
                        TokenPrefix TEXT NOT NULL,
                        CreatedAt TEXT NOT NULL,
                        LastUsedAt TEXT,
                        ExpiresAt TEXT
                    );
                    INSERT INTO ApiTokens (Id, Name, TokenHash, TokenPrefix, CreatedAt)
                    VALUES ('11111111-1111-1111-1111-111111111111', 'Legacy Token', 'abc', 'tsk_live_abc', '2026-01-01T00:00:00Z');
                    PRAGMA user_version = 2;
                    """;
                await cmd.ExecuteNonQueryAsync();
            }

            await SqliteSchemaInitializer.InitializeAsync(conn);

            using (var versionCmd = conn.CreateCommand())
            {
                versionCmd.CommandText = "PRAGMA user_version;";
                Convert.ToInt32(await versionCmd.ExecuteScalarAsync()).Should().Be(SqliteSchemaInitializer.CurrentSchemaVersion);
            }

            using var selectCmd = conn.CreateCommand();
            selectCmd.CommandText = "SELECT CanRead, CanWrite, CanDelete, EndpointRuleMode, EndpointScopesJson FROM ApiTokens WHERE Name = 'Legacy Token';";
            using var reader = await selectCmd.ExecuteReaderAsync();
            (await reader.ReadAsync()).Should().BeTrue();
            reader.GetInt64(0).Should().Be(1);
            reader.GetInt64(1).Should().Be(1);
            reader.GetInt64(2).Should().Be(1);
            reader.GetString(3).Should().Be("all");
            reader.GetString(4).Should().Be("[]");
        }
        finally
        {
            SqliteConnection.ClearAllPools();
            if (File.Exists(dbPath))
            {
                File.Delete(dbPath);
            }
        }
    }

    [Fact]
    public async Task CategoryResetBatch_RequiresResetWriteScope()
    {
        await SetAuthPolicyAsync("public_ip_only");
        const string reset = "/api/settings/reset";
        const string counts = reset + "/categories";
        const string selection = reset + "/selected-categories";
        const string remoteIp = "8.8.8.8";
        var countsToken = await CreateTokenAsync(new CreateApiTokenRequest(
            Name: "Counts", ExpiresInDays: null, CanRead: true, CanWrite: true,
            EndpointRuleMode: "allow_list", EndpointScopes: [counts, "media"]));
        var resetToken = await CreateTokenAsync(new CreateApiTokenRequest(
            Name: "Reset", ExpiresInDays: null, CanRead: true, CanWrite: true, CanDelete: true,
            EndpointRuleMode: "allow_list", EndpointScopes: [reset]));
        var staleCounts = new Dictionary<string, int> { ["game"] = int.MaxValue, ["book"] = int.MaxValue };

        using var get = await SendAsync(HttpMethod.Get, counts, countsToken.RawToken, remoteIp);
        get.StatusCode.Should().Be(HttpStatusCode.OK);
        using var countsPost = await SendAsync(HttpMethod.Post, counts, countsToken.RawToken, remoteIp, JsonContent.Create(staleCounts));
        countsPost.StatusCode.Should().Be(HttpStatusCode.MethodNotAllowed);
        using var denied = await SendAsync(HttpMethod.Post, selection, countsToken.RawToken, remoteIp, JsonContent.Create(staleCounts));
        denied.StatusCode.Should().Be(HttpStatusCode.Forbidden);
        using var allowed = await SendAsync(HttpMethod.Post, selection, resetToken.RawToken, remoteIp, JsonContent.Create(staleCounts));
        allowed.StatusCode.Should().Be(HttpStatusCode.Conflict);
    }

    private async Task SetAuthPolicyAsync(string mode, string? rawToken = null)
    {
        using var putReq = new HttpRequestMessage(HttpMethod.Put, "/api/settings/auth-policy");
        putReq.Content = JsonContent.Create(new AuthPolicyDto(mode), AppJsonSerializerContext.Default.AuthPolicyDto);
        if (rawToken is not null) putReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", rawToken);
        var res = await _client.SendAsync(putReq);
        res.StatusCode.Should().Be(HttpStatusCode.OK);

        using var getReq = new HttpRequestMessage(HttpMethod.Get, "/api/settings/auth-policy");
        if (rawToken is not null) getReq.Headers.Authorization = new AuthenticationHeaderValue("Bearer", rawToken);
        var getRes = await _client.SendAsync(getReq);
        getRes.StatusCode.Should().Be(HttpStatusCode.OK);
        var fetched = await getRes.Content.ReadFromJsonAsync<AuthPolicyDto>(AppJsonSerializerContext.Default.AuthPolicyDto);
        fetched!.AuthRequirementMode.Should().Be(mode);
    }

    private async Task<CreatedApiTokenResponse> CreateTokenAsync(CreateApiTokenRequest request)
    {
        var res = await _client.PostAsJsonAsync(
            "/api/settings/api-tokens",
            request,
            AppJsonSerializerContext.Default.CreateApiTokenRequest);
        res.StatusCode.Should().Be(HttpStatusCode.Created);
        return (await res.Content.ReadFromJsonAsync<CreatedApiTokenResponse>(
            AppJsonSerializerContext.Default.CreatedApiTokenResponse))!;
    }

    private async Task<HttpStatusCode> SendProbeAsync(string remoteIp, string? forwardedFor = null, string? realIp = null)
    {
        using var res = await SendProbeWithResponseAsync(remoteIp, forwardedFor, realIp);
        return res.StatusCode;
    }

    private async Task<HttpResponseMessage> SendProbeWithResponseAsync(string remoteIp, string? forwardedFor = null, string? realIp = null)
    {
        using var req = new HttpRequestMessage(HttpMethod.Get, "/api/media");
        req.Headers.Add("X-Test-Remote-IP", remoteIp);
        if (forwardedFor is not null) req.Headers.Add("X-Forwarded-For", forwardedFor);
        if (realIp is not null) req.Headers.Add("X-Real-IP", realIp);
        return await _client.SendAsync(req);
    }

    private async Task<HttpResponseMessage> SendAsync(
        HttpMethod method,
        string url,
        string rawToken,
        string remoteIp,
        HttpContent? content = null)
    {
        using var req = new HttpRequestMessage(method, url);
        req.Headers.Add("X-Test-Remote-IP", remoteIp);
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", rawToken);
        req.Content = content;
        return await _client.SendAsync(req);
    }
}
