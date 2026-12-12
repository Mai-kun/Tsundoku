using System.Net;
using System.Net.Http.Headers;

internal static class Phase33ReleaseFixture
{
    internal static void Configure(WebApplicationBuilder builder)
    {
        if (Environment.GetEnvironmentVariable("TSUNDOKU_PHASE33_FIXTURE_ROOT") is not { Length: > 0 } directory)
            return;
        if (!Path.IsPathFullyQualified(directory) || directory.Split(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar)
                .Any(part => part.Equals("Databases", StringComparison.OrdinalIgnoreCase)))
            throw new InvalidOperationException("The update fixture needs an isolated directory.");
        builder.Services.AddHttpClient("GitHubUpdater").ConfigurePrimaryHttpMessageHandler(
            () => new FixtureHandler(directory, metadata: true));
        builder.Services.AddHttpClient("GitHubDownloader").ConfigurePrimaryHttpMessageHandler(
            () => new FixtureHandler(directory, metadata: false));
    }

    private sealed class FixtureHandler(string root, bool metadata) : HttpMessageHandler
    {
        private const string Repository = "phase33-fixture/tsundoku";

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            ct.ThrowIfCancellationRequested();
            var uri = request.RequestUri!;
            if (request.Method != HttpMethod.Get) throw new InvalidOperationException("Unexpected fixture method.");
            if (metadata)
            {
                if (uri.Host != "api.github.com" || !uri.AbsolutePath.StartsWith($"/repos/{Repository}/releases", StringComparison.Ordinal))
                    throw new InvalidOperationException("Unexpected fixture metadata URI.");
                var release = File.ReadAllText(Path.Combine(root, "release.json"));
                if (uri.AbsolutePath.EndsWith("/releases", StringComparison.Ordinal)) release = $"[{release}]";
                return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent(release, null, "application/json"),
                });
            }

            var expectedPrefix = $"/{Repository}/releases/download/";
            if (uri.Host != "github.com" || !uri.AbsolutePath.StartsWith(expectedPrefix, StringComparison.Ordinal))
                throw new InvalidOperationException("Unexpected fixture asset URI.");
            var segments = uri.AbsolutePath[expectedPrefix.Length..].Split('/');
            if (segments is not [_, var name] || name is not
                ("Tsundoku.AppImage" or "Tsundoku.AppImage.sig" or "Tsundoku-Windows-x64.zip" or
                "Tsundoku-Windows-x64.zip.sig" or "Tsundoku-Linux-x64.zip" or "Tsundoku-Linux-x64.zip.sig"))
                throw new InvalidOperationException("Unexpected fixture asset name.");
            var path = Path.Combine(root, name);
            FileStream file = !name.EndsWith(".sig", StringComparison.Ordinal) &&
                File.Exists(Path.Combine(root, "pause-transfer"))
                ? new PausedTransfer(path) : File.OpenRead(path);
            var body = new StreamContent(file);
            body.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
            body.Headers.ContentLength = file.Length;
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = body });
        }
    }

    private sealed class PausedTransfer(string path) : FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read)
    {
        private bool _delivered;

        public override async ValueTask<int> ReadAsync(Memory<byte> buffer, CancellationToken cancellationToken = default)
        {
            if (_delivered) await Task.Delay(TimeSpan.FromMinutes(2), cancellationToken);
            _delivered = true;
            return await base.ReadAsync(buffer, cancellationToken);
        }
    }
}
