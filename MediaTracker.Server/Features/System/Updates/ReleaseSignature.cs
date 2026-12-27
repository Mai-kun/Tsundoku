using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;

namespace MediaTracker.Server.Features.System.Updates;

internal sealed partial record ReleaseSignature(string Repository, string Tag, string Asset, Uri SignatureUri, string PublicKey)
{
    internal const string OfficialRepository = "mai-kun/tsundoku";
    internal const string OfficialApi = "https://api.github.com";
    private static readonly Lazy<string?> EmbeddedKey = new(() =>
    {
        using var stream = typeof(ReleaseSignature).Assembly.GetManifestResourceStream("Tsundoku.ReleasePublicKey");
        if (stream is null) return null;
        using var reader = new StreamReader(stream);
        return ReadTrustedKey(reader.ReadToEnd(), null);
    });

    internal static string? ResolveTrustedKey(string repository, string apiBase, string? enabled,
        string? publicKey, string? publicKeyFile)
    {
        if (enabled is not (null or "1")) return null;
        var official = repository.Equals(OfficialRepository, StringComparison.OrdinalIgnoreCase) &&
            apiBase.Equals(OfficialApi, StringComparison.OrdinalIgnoreCase);
        // A broken or ambiguous override must never select the built-in identity.
        if (publicKey is not null || publicKeyFile is not null)
        {
            if (!official && enabled != "1") return null;
            if (publicKey is not null && publicKeyFile is not null) return null;
            return ReadTrustedKey(publicKey, publicKeyFile);
        }
        return official ? EmbeddedKey.Value : null;
    }

    internal static string? ReadTrustedKey(string? publicKey, string? publicKeyFile)
    {
        const int maxKeyBytes = 16 * 1024;
        if (!string.IsNullOrWhiteSpace(publicKeyFile))
        {
            if (!string.IsNullOrWhiteSpace(publicKey) || !Path.IsPathFullyQualified(publicKeyFile)) return null;
            try
            {
                using var file = File.OpenRead(publicKeyFile);
                if (file.Length is <= 0 or > maxKeyBytes) return null;
                var bytes = new byte[(int)file.Length];
                file.ReadExactly(bytes);
                publicKey = Encoding.UTF8.GetString(bytes);
            }
            catch (Exception error) when (error is IOException or UnauthorizedAccessException or ArgumentException)
            {
                return null;
            }
        }
        if (string.IsNullOrWhiteSpace(publicKey) || publicKey.Length > maxKeyBytes) return null;
        try
        {
            using var rsa = RSA.Create();
            rsa.ImportFromPem(publicKey);
            // A trust anchor must be public material, even if an operator supplies
            // a key through the environment rather than a mounted file.
            if (!publicKey.TrimStart().StartsWith("-----BEGIN PUBLIC KEY-----", StringComparison.Ordinal) &&
                !publicKey.TrimStart().StartsWith("-----BEGIN RSA PUBLIC KEY-----", StringComparison.Ordinal))
            {
                return null;
            }
            return rsa.KeySize >= 3072 ? publicKey : null;
        }
        catch (Exception error) when (error is CryptographicException or ArgumentException)
        {
            return null;
        }
    }

    internal static ReleaseSignature? Create(string repository, string tag, GitHubAssetDto asset,
        IReadOnlyList<GitHubAssetDto> assets, string? publicKey)
    {
        if (string.IsNullOrWhiteSpace(publicKey) || !RepositoryName().IsMatch(repository) ||
            !ReleaseTag().IsMatch(tag) || !AssetName().IsMatch(asset.name) ||
            !IsReleaseUrl(asset.browser_download_url, repository, tag, asset.name, out _))
        {
            return null;
        }
        var matches = assets.Where(candidate => candidate.name == asset.name + ".sig").ToArray();
        if (matches.Length != 1 || !IsReleaseUrl(matches[0].browser_download_url, repository, tag, matches[0].name, out var signature))
        {
            return null;
        }
        return new ReleaseSignature(repository, tag, asset.name, signature!, publicKey);
    }

    internal static bool IsReleaseUrl(string url, string repository, string tag, string asset, out Uri? uri) =>
        Uri.TryCreate(url, UriKind.Absolute, out uri) && PublicHttpTransport.Allows(uri) &&
        uri.Scheme == "https" && uri.IdnHost.Equals("github.com", StringComparison.OrdinalIgnoreCase) &&
        uri.AbsolutePath.Equals($"/{repository}/releases/download/{tag}/{asset}", StringComparison.OrdinalIgnoreCase) &&
        uri.Query.Length == 0 && uri.Fragment.Length == 0;

    internal static byte[] SignedMessage(string repository, string tag, string name, byte[] hash) =>
        Encoding.UTF8.GetBytes($"tsundoku-release-v1\n{repository.ToLowerInvariant()}\n{tag}\n{name}\n{Convert.ToHexStringLower(hash)}\n");

    internal bool Verify(byte[] hash, byte[] signature)
    {
        using var key = RSA.Create();
        key.ImportFromPem(PublicKey);
        return key.KeySize >= 3072 && key.VerifyData(SignedMessage(Repository, Tag, Asset, hash),
            signature, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
    }

    [GeneratedRegex(@"\A[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\z", RegexOptions.CultureInvariant)]
    private static partial Regex RepositoryName();

    [GeneratedRegex(@"\Av[0-9]+\.[0-9]+\.[0-9]+\z", RegexOptions.CultureInvariant)]
    private static partial Regex ReleaseTag();

    [GeneratedRegex(@"\A[A-Za-z0-9][A-Za-z0-9._-]{0,149}\z", RegexOptions.CultureInvariant)]
    private static partial Regex AssetName();
}
