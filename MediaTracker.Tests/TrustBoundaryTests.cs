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

    private sealed class TestDirectory : IDisposable
    {
        public string Path { get; } = Directory.CreateTempSubdirectory("tsundoku-security-test-").FullName;

        public void Dispose() => Directory.Delete(Path, recursive: true);
    }
}
