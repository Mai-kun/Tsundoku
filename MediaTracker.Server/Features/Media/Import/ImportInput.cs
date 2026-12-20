using System.IO.Compression;
using System.Text.Json;
using System.Xml;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Import.Parsers;

namespace MediaTracker.Server.Features.Media.Import;

internal sealed record ParsedImportFile(IReadOnlyList<ParsedMediaItemDto> Items, ImportFileReportDto? Report = null);

/// <summary>Shared upload boundary for preview and direct import. Provider parsers own their formats.</summary>
internal static class ImportInput
{
    internal const int MaximumInputBytes = 25 * 1024 * 1024;

    internal static async Task<ParsedImportFile> ParseFileAsync(
        ImportFileRequest request, string provider, CancellationToken ct)
    {
        var content = await ReadImportFileAsync(request.File, provider, ct);
        return ParseFileContent(provider, content, request.File.FileName, request.CustomFolderStatus, request.CreateCustomLists, ct);
    }

    private static async Task<string> ReadImportFileAsync(IFormFile file, string provider, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        if (file.Length == 0) throw new FormatException("The uploaded file is empty.");
        if (file.Length > MaximumInputBytes) throw new FormatException("The file must be smaller than 25 MB.");

        using var upload = file.OpenReadStream();
        using var bounded = new LimitedReadStream(upload, "The file must be smaller than 25 MB.");
        try
        {
            var compressed = provider == "mal" && file.FileName.EndsWith(".gz", StringComparison.OrdinalIgnoreCase);
            using var gzip = compressed ? new GZipStream(bounded, CompressionMode.Decompress) : null;
            using var decoded = gzip is null ? bounded : new LimitedReadStream(gzip, "The decompressed file must be smaller than 25 MB.");
            using var reader = new StreamReader(decoded);
            return await reader.ReadToEndAsync(ct);
        }
        catch (InvalidDataException error)
        {
            throw new FormatException("The compressed MyAnimeList export is invalid.", error);
        }
    }

    // Count bytes, not UTF-16 characters or the uploader's declared length. The
    // caller owns the source stream. Gzip output never needs a second full buffer.
    private sealed class LimitedReadStream(Stream source, string error) : Stream
    {
        private int _remaining = MaximumInputBytes;

        private int Count(int bytes)
        {
            _remaining -= bytes;
            if (_remaining < 0) throw new FormatException(error);
            return bytes;
        }

        public override int Read(byte[] buffer, int offset, int count) =>
            Count(source.Read(buffer, offset, Math.Min(_remaining + 1, count)));

        public override async ValueTask<int> ReadAsync(Memory<byte> buffer, CancellationToken cancellationToken = default) =>
            Count(await source.ReadAsync(buffer[..Math.Min(_remaining + 1, buffer.Length)], cancellationToken));

        public override bool CanRead => true;
        public override bool CanSeek => false;
        public override bool CanWrite => false;
        public override long Length => throw new NotSupportedException();
        public override long Position { get => throw new NotSupportedException(); set => throw new NotSupportedException(); }
        public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();
        public override void Flush() => throw new NotSupportedException();
        public override void SetLength(long value) => throw new NotSupportedException();
        public override void Write(byte[] buffer, int offset, int count) => throw new NotSupportedException();
    }

    internal static string NormalizeProvider(string? provider) =>
        (provider ?? string.Empty).Trim().ToLowerInvariant() switch
        {
            "sociallib" or "animelib" or "ranobelib" or "slashlib" or "hentailib" => "mangalib",
            var p => p,
        };

    internal static ParsedImportFile ParseFileContent(
        string provider,
        string content,
        string fileName,
        MediaStatus? customFolderStatus,
        bool createCustomLists,
        CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        try
        {
            var isMangaFile = fileName.Contains("manga", StringComparison.OrdinalIgnoreCase);
            if (provider == "custom") return CustomImportParser.ParseFile(content, ct);
            return new ParsedImportFile(provider switch
            {
                "mal" => content.TrimStart().StartsWith('<')
                    ? MalXmlParser.Parse(content, isMangaFile, ct)
                    : MalJsonParser.Parse(content, isMangaFile, ct),
                "shikimori" => content.TrimStart().StartsWith('<')
                    ? MalXmlParser.Parse(content, isMangaFile, ct)
                        .Select(item => item with { ExternalSource = "shikimori", SourceProvider = "shikimori", SourceSiteName = "Shikimori" }).ToArray()
                    : ShikimoriImportParser.Parse(content, ct),
                "letterboxd" => LetterboxdCsvParser.ParseFile(content, fileName, ct),
                "goodreads" => GoodreadsCsvParser.Parse(content, ct),
                "steam" => SteamLibraryParser.Parse(content, collectionsByAppId: SteamCollectionReader.ReadLocalCollections()),
                "anilist" => AniListImportParser.Parse(content, isMangaFile),
                "mangalib" => MangalibParser.Parse(content),
                "anixart" => AnixartCsvParser.Parse(content, customFolderStatus, createCustomLists, ct),
                _ => throw new FormatException("Unsupported import provider.")
            });
        }
        catch (XmlException error) { throw new FormatException("The XML file is malformed.", error); }
        catch (JsonException error) { throw new FormatException("The JSON file is malformed.", error); }
    }
}
