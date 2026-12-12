using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Logs.ClientLog;
using MediaTracker.Server.Features.System.Updates;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using MediaTracker.Server.Infrastructure.Security;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Logging;
using Xunit;

namespace MediaTracker.Tests;

public sealed class TrustBoundaryTests
{
    [Theory]
    [InlineData("127.0.0.1")]
    [InlineData("::ffff:10.1.1.1")]
    [InlineData("169.254.169.254")]
    [InlineData("100.64.0.1")]
    [InlineData("::")]
    [InlineData("ff02::1")]
    [InlineData("fc00::1")]
    [InlineData("fe80::1")]
    public void EgressRejectsMixedPublicAndPrivateAddressSets(string local)
    {
        PublicHttpTransport.AllPublic([IPAddress.Parse("8.8.8.8"), IPAddress.Parse(local)]).Should().BeFalse();
    }

    [Theory]
    [InlineData("https://cdn.example.test/image.png", true)]
    [InlineData("https://localhost/image.png", false)]
    [InlineData("https://cdn.example.test:8443/image.png", false)]
    [InlineData("https://user:password@cdn.example.test/image.png", false)]
    [InlineData("file:///image.png", false)]
    public void EgressChecksUriBeforeOpeningConnection(string url, bool allowed) =>
        PublicHttpTransport.Allows(new Uri(url)).Should().Be(allowed);

    [Theory]
    [InlineData("http://localhost/example", false)]
    [InlineData("https://cdn.example.test/image.png", true)]
    public async Task RedirectRevalidatesTheDestinationAndRetainsSameOriginAccess(string location, bool allowed)
    {
        using var direct = new RedirectTransport(location);
        using var proxy = new RedirectTransport(location);
        using var client = new HttpClient(new PublicHttpTransport(new ProxySettingsService(), null, direct, proxy));
        if (allowed)
        {
            using var response = await client.GetAsync("https://cdn.example.test/source");
            response.StatusCode.Should().Be(HttpStatusCode.OK);
            direct.Calls.Should().Be(2);
        }
        else
        {
            var send = () => client.GetAsync("https://cdn.example.test/source");
            await send.Should().ThrowAsync<HttpRequestException>();
            direct.Calls.Should().Be(1);
        }
        proxy.Calls.Should().Be(0);
    }

    [Fact]
    public async Task AnAuthenticatedProviderRequestDoesNotFollowACrossOriginRedirect()
    {
        using var direct = new RedirectTransport("https://other.example.test/image.png");
        using var proxy = new RedirectTransport("https://other.example.test/image.png");
        using var client = new HttpClient(new PublicHttpTransport(new ProxySettingsService(), null, direct, proxy));
        using var request = new HttpRequestMessage(HttpMethod.Get, "https://cdn.example.test/source");
        request.Headers.Add("X-Api-Key", "fixture-key");
        var send = () => client.SendAsync(request);
        await send.Should().ThrowAsync<HttpRequestException>();
        direct.Calls.Should().Be(1);
    }

    [Fact]
    public void UnrestrictedAdministratorPermissionCannotBeDelegatedByAWriteToken()
    {
        var token = new ApiToken
        {
            Name = "Fixture",
            TokenPrefix = "fixture",
            TokenHash = "fixture",
            CanRead = true,
            CanWrite = true,
            CanDelete = false,
            EndpointRuleMode = "all",
        };
        ApiEndpointScopes.IsTokenAllowed(token, "POST", "/api/settings/tokens", out _).Should().BeFalse();
        ApiEndpointScopes.IsTokenAllowed(token, "GET", "/api/settings/backup/export", out _).Should().BeFalse();
        ApiEndpointScopes.IsTokenAllowed(token, "POST", "/api/settings/reset/selected-categories", out _).Should().BeFalse();
        ApiEndpointScopes.IsTokenAllowed(token, "POST", "/api/media", out _).Should().BeTrue();
        token.CanDelete = true;
        ApiEndpointScopes.IsTokenAllowed(token, "POST", "/api/settings/tokens", out _).Should().BeTrue();
        token.EndpointRuleMode = "allow_list";
        token.EndpointScopesJson = "[\"settings\"]";
        ApiEndpointScopes.IsTokenAllowed(token, "POST", "/api/settings/tokens", out _).Should().BeFalse();
    }

    [Fact]
    public void KeyLoadFailurePreservesTheExistingKeyFile()
    {
        using var directory = new TestDirectory();
        using var paths = new AppPaths(directory.Path, isDevSandbox: false);
        var file = Path.Combine(paths.DataDirectory, ".secret.key");
        var original = "damaged key"u8.ToArray();
        File.WriteAllBytes(file, original);
        var create = () => new EncryptionService(paths);
        create.Should().Throw<InvalidDataException>();
        File.ReadAllBytes(file).Should().Equal(original);
    }

    [Fact]
    public void PublicDiagnosticsKeepOnlyTheOrigin()
    {
        var uri = new Uri("https://fixture-user:fixture-password@example.test/private?token=fixture-token#details");
        ExternalHttpLoggingHandler.BuildSafeUrl(uri).Should().Be("https://example.test");
    }

    [Fact]
    public void StorageResolutionKeepsExistingFilesInsideTheChosenRoot()
    {
        using var directory = new TestDirectory();
        var root = Directory.CreateDirectory(Path.Combine(directory.Path, "media")).FullName;
        var cover = Path.Combine(root, "cover.webp");
        var outside = Path.Combine(directory.Path, "outside.webp");
        File.WriteAllText(cover, "fixture");
        File.WriteAllText(outside, "unrelated");

        StoragePathGuard.ResolveExisting(root, "cover.webp").Should().Be(cover);
        StoragePathGuard.ResolveExisting(root, "../outside.webp").Should().BeNull();
        StoragePathGuard.ResolveExisting(root, outside).Should().BeNull();
        StoragePathGuard.IsRasterImage("active.html").Should().BeFalse();
    }

    [Fact]
    public void ClientDiagnosticsDoNotPersistUntrustedText()
    {
        var logger = new RecordingLogger<ClientLogHandler>();
        var handler = new ClientLogHandler(logger);
        handler.Handle(new ClientLogRequest("fixture-message", "fixture-stack", "https://example.test/fixture-url"));
        handler.Handle(new ClientLogRequest("platform_error"));

        logger.Messages.Should().Equal("[Frontend Error] unspecified", "[Frontend Error] platform");
    }

    private sealed class RecordingLogger<T> : ILogger<T>
    {
        internal List<string> Messages { get; } = [];

        public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;
        public bool IsEnabled(LogLevel logLevel) => true;
        public void Log<TState>(LogLevel logLevel, EventId eventId, TState state, Exception? exception,
            Func<TState, Exception?, string> formatter) => Messages.Add(formatter(state, exception));
    }

    private sealed class RedirectTransport(string location) : HttpMessageHandler
    {
        public int Calls { get; private set; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            if (++Calls > 1) return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK));
            var redirect = new HttpResponseMessage(HttpStatusCode.Redirect);
            redirect.Headers.Location = new Uri(location);
            return Task.FromResult(redirect);
        }
    }

    private sealed class TestDirectory : IDisposable
    {
        public string Path { get; } = Directory.CreateTempSubdirectory("tsundoku-security-test-").FullName;

        public void Dispose() => Directory.Delete(Path, recursive: true);
    }
}
