using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using FluentAssertions;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.System.Updates;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using MediaTracker.Server.Infrastructure.Security;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class OperationalBudgetTests
{
    [Theory]
    [InlineData(3)]
    [InlineData(65536)]
    public void ZipPreflightPermitsOrdinaryAndZip64Directories(int entries)
    {
        using var backing = new MemoryStream();
        using (var zip = new ZipArchive(backing, ZipArchiveMode.Create, leaveOpen: true))
        {
            for (var index = 0; index < entries; index++) zip.CreateEntry($"media/{index}.webp");
        }

        backing.Position = Math.Min(17, backing.Length);
        ZipDirectoryBudget.Validate(backing, entries);
        backing.Position.Should().Be(17);
        var overBudget = () => ZipDirectoryBudget.Validate(backing, entries - 1);
        overBudget.Should().Throw<InvalidDataException>();
    }

    [Theory]
    [InlineData(4000, 6000, true)]
    [InlineData(16384, 1000, true)]
    [InlineData(16385, 1000, false)]
    [InlineData(10000, 10000, false)]
    [InlineData(8000, 8000, true)]
    [InlineData(0, 1000, false)]
    public void ImageDimensionsRespectBothAxisAndPixelLimits(int width, int height, bool allowed) =>
        ImageStorageService.AllowsImageDimensions(width, height).Should().Be(allowed);

    [Fact]
    public async Task OutboundResponseBudgetAlsoAppliesToStreamingCallers()
    {
        using var direct = new ResponseHandler();
        using var proxy = new ResponseHandler();
        using var client = new HttpClient(new PublicHttpTransport(new ProxySettingsService(), null, direct, proxy, responseLimit: 16));
        using var allowed = await client.GetAsync("https://fixture.example.test/at-limit", HttpCompletionOption.ResponseHeadersRead);
        (await allowed.Content.ReadAsByteArrayAsync()).Should().HaveCount(16);
        var excessive = () => client.GetAsync("https://fixture.example.test/above-limit", HttpCompletionOption.ResponseHeadersRead);
        await excessive.Should().ThrowAsync<HttpRequestException>();
    }

    [Fact]
    public void RemoteIngressOnlyAcceptsHttpsOnTheConfiguredHostOrDirectLocalBootstrap()
    {
        var policy = new RemoteIngressPolicy("library.example.test");
        var request = new DefaultHttpContext();
        request.Connection.RemoteIpAddress = IPAddress.Parse("192.0.2.10");
        request.Request.Host = new HostString("library.example.test");
        request.Request.Scheme = "http";
        policy.Allows(request).Should().BeFalse();
        request.Request.Scheme = "https";
        policy.Allows(request).Should().BeTrue();
        request.Request.Host = new HostString("different.example.test");
        policy.Allows(request).Should().BeFalse();
        request.Request.Host = new HostString("localhost");
        request.Connection.RemoteIpAddress = IPAddress.Loopback;
        request.Request.Scheme = "http";
        policy.Allows(request).Should().BeTrue();
        request.Request.Headers["Forwarded"] = "for=192.0.2.10";
        policy.Allows(request).Should().BeFalse();
    }

    [Fact]
    public void ReleaseProvisioningRequiresOneIndependentPublicTrustSource()
    {
        using var first = RSA.Create(3072);
        using var other = RSA.Create(3072);
        using var weak = RSA.Create(2048);
        var key = first.ExportSubjectPublicKeyInfoPem();
        var directory = Directory.CreateTempSubdirectory("tsundoku-public-fixture-");
        try
        {
            var file = Path.Combine(directory.FullName, "trusted.pem");
            File.WriteAllText(file, key);
            ReleaseSignature.ReadTrustedKey(null, file).Should().Be(key);
            ReleaseSignature.ReadTrustedKey(key, file).Should().BeNull();
            ReleaseSignature.ReadTrustedKey(null, "relative.pem").Should().BeNull();
            ReleaseSignature.ReadTrustedKey(weak.ExportSubjectPublicKeyInfoPem(), null).Should().BeNull();
            ReleaseSignature.ReadTrustedKey(first.ExportPkcs8PrivateKeyPem(), null).Should().BeNull();
            ReleaseSignature.ReadTrustedKey("invalid fixture", null).Should().BeNull();

            var release = new ReleaseSignature("fixture/tsundoku", "v99.1.0", "Tsundoku-Linux-x64.zip",
                new Uri("https://github.com/fixture/tsundoku/releases/download/v99.1.0/Tsundoku-Linux-x64.zip.sig"), key);
            var hash = SHA256.HashData("signed fixture"u8);
            var signature = first.SignData(ReleaseSignature.SignedMessage(release.Repository, release.Tag, release.Asset, hash),
                HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
            (release with { PublicKey = other.ExportSubjectPublicKeyInfoPem() }).Verify(hash, signature).Should().BeFalse();
        }
        finally
        {
            directory.Delete(recursive: true);
        }
    }

    [Fact]
    public async Task StatisticsRejectExcessConcurrencyAndRecoverWhenRequestsFinish()
    {
        using var factory = new StatsFactory();
        using var client = factory.CreateClient();
        var first = client.GetAsync("/api/media/stats");
        var second = client.GetAsync("/api/media/stats");
        try
        {
            await factory.Handler.Entered.Task.WaitAsync(TimeSpan.FromSeconds(10));
            using var busy = await client.GetAsync("/api/media/stats");
            busy.StatusCode.Should().Be(HttpStatusCode.TooManyRequests);
        }
        finally
        {
            factory.Handler.Release.TrySetResult();
            using var firstResponse = await first;
            using var secondResponse = await second;
            firstResponse.StatusCode.Should().Be(HttpStatusCode.OK);
            secondResponse.StatusCode.Should().Be(HttpStatusCode.OK);
        }
        using var available = await client.GetAsync("/api/media/stats");
        available.StatusCode.Should().Be(HttpStatusCode.OK);
    }

    private sealed class ResponseHandler : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StreamContent(new MemoryStream(new byte[request.RequestUri!.AbsolutePath == "/at-limit" ? 16 : 17])),
            });
    }

    private sealed class StatsFactory : CustomWebApplicationFactory
    {
        internal BlockingStats Handler { get; } = new();

        protected override void ConfigureWebHost(IWebHostBuilder builder)
        {
            base.ConfigureWebHost(builder);
            builder.ConfigureServices(services =>
            {
                services.RemoveAll<IGetMediaStatsHandler>();
                services.AddSingleton<IGetMediaStatsHandler>(Handler);
            });
        }
    }

    private sealed class BlockingStats : IGetMediaStatsHandler
    {
        private int _calls;
        internal TaskCompletionSource Entered { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
        internal TaskCompletionSource Release { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);

        public async Task<Result<MediaStatsDto>> HandleAsync(CancellationToken ct)
        {
            if (Interlocked.Increment(ref _calls) == 2) Entered.TrySetResult();
            await Release.Task.WaitAsync(ct);
            return Result<MediaStatsDto>.Success(new MediaStatsDto());
        }

        public Task<Result<AdvancedStatsDto>> HandleAdvancedAsync(string? scope, CancellationToken ct) =>
            throw new NotSupportedException();

        public Task<Result<TasteProfileDto>> HandleTasteProfileAsync(string? scope, CancellationToken ct) =>
            throw new NotSupportedException();
    }
}
