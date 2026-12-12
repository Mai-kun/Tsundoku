using System.Buffers;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Common.Utilities;

namespace MediaTracker.Server.Infrastructure.Storage;

internal sealed record BackupFile(string Path, long Size, string Sha256);

internal sealed record BackupManifest(
    int FormatVersion, string AppVersion, int SchemaVersion, DateTimeOffset CreatedAtUtc, List<BackupFile> Files);

internal static class BackupArchive
{
    public const string Database = "database.db";
    public const string Settings = "settings.jsonc";
    public const string Manifest = "manifest.json";
    public const long MaxArchiveBytes = 32L * 1024 * 1024 * 1024;
    internal const int MaxSettingsBytes = 4 * 1024 * 1024;
    private const int MaxEntries = 100_000;
    private const long MaxFileBytes = 4L * 1024 * 1024 * 1024;

    internal static BackupManifest Describe(int schema, List<BackupFile> files) =>
        new(1, AppVersion.Current, schema, DateTimeOffset.UtcNow, files);

    internal static async Task<List<BackupFile>> FingerprintAsync(
        IEnumerable<(string Name, string Path)> files, CancellationToken ct)
    {
        var records = new List<BackupFile>();
        var total = 0L;
        foreach (var (name, path) in files)
        {
            EnsureRegular(path);
            await using var source = File.OpenRead(path);
            total = CheckSize(name, source.Length, total, records.Count);
            records.Add(await CopyAsync(name, source, Stream.Null, source.Length, expectedCrc: null, ct));
        }
        return records;
    }

    internal static bool Matches(IEnumerable<BackupFile> expected, IEnumerable<BackupFile> actual) =>
        expected.OrderBy(file => file.Path, StringComparer.Ordinal)
            .SequenceEqual(actual.OrderBy(file => file.Path, StringComparer.Ordinal));

    internal static async Task<BackupManifest> WriteAsync(
        Stream target, IEnumerable<(string Name, string Path)> files, int schema, CancellationToken ct)
    {
        using var zip = new ZipArchive(target, ZipArchiveMode.Create, leaveOpen: true);
        var records = new List<BackupFile>();
        var names = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        var payloadBytes = 0L;
        // An empty directory is still a component of a complete backup.
        zip.CreateEntry("media/");
        zip.CreateEntry("covers/");
        foreach (var (name, path) in files)
        {
            RegisterName(name, names);
            EnsureRegular(path);
            await using var source = File.OpenRead(path);
            payloadBytes = CheckSize(name, source.Length, payloadBytes, records.Count);
            var entry = zip.CreateEntry(name, CompressionLevel.Optimal);
            await using var output = entry.Open();
            records.Add(await CopyAsync(name, source, output, source.Length, expectedCrc: null, ct));
        }
        var manifest = Describe(schema, records);
        var manifestBytes = JsonSerializer.SerializeToUtf8Bytes(manifest, AppJsonSerializerContext.Default.BackupManifest);
        CheckSize(Manifest, manifestBytes.Length, payloadBytes, records.Count);
        await using var manifestOutput = zip.CreateEntry(Manifest, CompressionLevel.Optimal).Open();
        await manifestOutput.WriteAsync(manifestBytes, ct);
        return manifest;
    }

    internal static async Task<BackupManifest?> ReadAsync(Stream source, string? destination, CancellationToken ct)
    {
        if (!source.CanSeek || source.Length > MaxArchiveBytes)
        {
            throw Invalid("ZIP exceeds the archive size limit or cannot be read.");
        }

        ZipDirectoryBudget.Validate(source, MaxEntries, ct);
        using var zip = new ZipArchive(source, ZipArchiveMode.Read, leaveOpen: true);
        var names = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var entries = new List<ZipArchiveEntry>();
        var total = 0L;
        if (zip.Entries.Count > MaxEntries) throw Invalid("Too many entries.");
        foreach (var entry in zip.Entries)
        {
            var directory = entry.FullName.EndsWith('/');
            var name = directory ? entry.FullName[..^1] : entry.FullName;
            RegisterName(name, names);
            if (!seen.Add(name)) throw Invalid($"Duplicate entry: {name}");
            var unixType = (entry.ExternalAttributes >> 16) & 0xF000;
            if ((entry.ExternalAttributes & (int)FileAttributes.ReparsePoint) != 0 ||
                (unixType != 0 && unixType != (directory ? 0x4000 : 0x8000)))
            {
                throw Invalid($"Unsupported entry type: {name}");
            }
            if (directory)
            {
                if (entry.Length != 0 || !IsAssetName(name, allowRoot: true)) throw Invalid($"Unexpected directory: {name}");
                continue;
            }
            if (name is not (Database or Settings or Manifest) && !IsAssetName(name))
            {
                throw Invalid($"Unexpected entry: {name}");
            }
            total = CheckSize(name, entry.Length, total, entries.Count);
            entries.Add(entry);
        }
        if (!entries.Any(entry => entry.FullName == Database)) throw Invalid("Missing database.db.");
        if (destination is not null)
        {
            var volume = OperatingSystem.IsWindows() ? Path.GetPathRoot(destination)! : destination;
            if (new DriveInfo(volume).AvailableFreeSpace < total)
            {
                throw new IOException("Недостаточно места для распаковки резервной копии.");
            }
        }

        BackupManifest? manifest = null;
        var actual = new List<BackupFile>();
        foreach (var entry in entries)
        {
            ct.ThrowIfCancellationRequested();
            await using var input = entry.Open();
            if (entry.FullName == Manifest)
            {
                using var buffer = new MemoryStream();
                await CopyAsync(Manifest, input, buffer, entry.Length, entry.Crc32, ct);
                buffer.Position = 0;
                manifest = await JsonSerializer.DeserializeAsync(buffer, AppJsonSerializerContext.Default.BackupManifest, ct)
                    ?? throw Invalid("Empty manifest.");
                if (manifest.FormatVersion != 1) throw Invalid("Unsupported backup version.");
                continue;
            }
            if (destination is null)
            {
                actual.Add(await CopyAsync(entry.FullName, input, Stream.Null, entry.Length, entry.Crc32, ct));
            }
            else
            {
                var path = Path.Combine(destination, entry.FullName);
                Directory.CreateDirectory(Path.GetDirectoryName(path)!);
                await using var output = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None);
                actual.Add(await CopyAsync(entry.FullName, input, output, entry.Length, entry.Crc32, ct));
                output.Flush(flushToDisk: true);
            }
        }

        if (manifest is not null)
        {
            if (manifest.Files is null || !Matches(manifest.Files, actual))
            {
                throw Invalid("Archive files do not match the manifest.");
            }
            if (!seen.Contains("media") || !seen.Contains("covers"))
            {
                throw Invalid("Missing media or covers component.");
            }
        }
        return manifest;
    }

    internal static IEnumerable<(string Name, string Path)> EnumerateAssets(string directory, string prefix)
    {
        EnsureRegular(directory, allowDirectory: true);
        foreach (var path in Directory.EnumerateFileSystemEntries(directory))
        {
            var name = prefix + "/" + Path.GetFileName(path);
            // Validate before descending to avoid following any linked directory.
            ValidateName(name);
            EnsureRegular(path, allowDirectory: true);
            if (Directory.Exists(path))
            {
                foreach (var file in EnumerateAssets(path, name)) yield return file;
            }
            else
            {
                yield return (name, path);
            }
        }
    }

    internal static void EnsureRegular(string path, bool allowDirectory = false)
    {
        var attributes = File.GetAttributes(path);
        if ((attributes & (FileAttributes.ReparsePoint | FileAttributes.Device)) != 0
            || (!allowDirectory && (attributes & FileAttributes.Directory) != 0))
        {
            throw Invalid($"Unsupported file type: {Path.GetFileName(path)}");
        }
    }

    internal static string ValidateName(string name)
    {
        if (name.Length is 0 or > 1024) throw Invalid("Invalid entry name length.");
        foreach (var part in name.Split('/'))
        {
            if (part.Length is 0 or > 255 || part is "." or ".." || part.EndsWith(' ') || part.EndsWith('.')
                || part.Any(c => char.IsControl(c) || "\\:*?\"<>|".Contains(c))
                || IsWindowsDeviceName(part.Split('.')[0]))
            {
                throw Invalid($"Invalid path: {name}");
            }
        }
        return name;
    }

    internal static InvalidDataException Invalid(string detail) =>
        new($"Неверный формат архива бэкапа. {detail}");

    private static bool IsWindowsDeviceName(string name)
    {
        name = name.ToUpperInvariant();
        return name is "CON" or "PRN" or "AUX" or "NUL" or "CONIN$" or "CONOUT$"
            || (name.Length == 4 && (name.StartsWith("COM", StringComparison.Ordinal)
                || name.StartsWith("LPT", StringComparison.Ordinal)) && "0123456789¹²³".Contains(name[3]));
    }

    private static bool IsAssetName(string name, bool allowRoot = false) =>
        name.StartsWith("media/", StringComparison.Ordinal) || name.StartsWith("covers/", StringComparison.Ordinal)
        || (allowRoot && name is "media" or "covers");

    private static void RegisterName(string name, Dictionary<string, string> names)
    {
        ValidateName(name);
        var prefix = name;
        while (true)
        {
            if (names.TryGetValue(prefix, out var existing) && existing != prefix)
            {
                throw Invalid($"Conflicting path casing: {name}");
            }
            names[prefix] = prefix;
            var separator = prefix.LastIndexOf('/');
            if (separator < 0) return;
            prefix = prefix[..separator];
        }
    }

    private static long CheckSize(string name, long size, long total, int count)
    {
        var maximum = name switch
        {
            Settings => MaxSettingsBytes,
            Manifest => 32 * 1024 * 1024,
            _ => MaxFileBytes,
        };
        if (size < 0 || size > maximum || size > MaxArchiveBytes - total || count >= MaxEntries - 2)
        {
            throw Invalid($"Archive size limit exceeded: {name}");
        }
        return total + size;
    }

    private static async Task<BackupFile> CopyAsync(
        string name, Stream input, Stream output, long size, uint? expectedCrc, CancellationToken ct)
    {
        using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
        var crc = uint.MaxValue;
        var buffer = ArrayPool<byte>.Shared.Rent(64 * 1024);
        try
        {
            var copied = 0L;
            int read;
            while ((read = await input.ReadAsync(buffer, ct)) != 0)
            {
                copied += read;
                if (copied > size) throw Invalid($"Incorrect size: {name}");
                hash.AppendData(buffer.AsSpan(0, read));
                if (expectedCrc.HasValue)
                {
                    for (var index = 0; index < read; index++)
                    {
                        crc = CrcTable[(byte)(crc ^ buffer[index])] ^ (crc >> 8);
                    }
                }
                await output.WriteAsync(buffer.AsMemory(0, read), ct);
            }
            if (copied != size || (expectedCrc.HasValue && ~crc != expectedCrc.Value))
            {
                throw Invalid($"Corrupt entry: {name}");
            }
            return new BackupFile(name, size, Convert.ToHexString(hash.GetHashAndReset()));
        }
        finally
        {
            ArrayPool<byte>.Shared.Return(buffer, clearArray: true);
        }
    }

    // The ZIP CRC is also available on legacy archives that predate the SHA-256 manifest.
    private static readonly uint[] CrcTable = BuildCrcTable();

    private static uint[] BuildCrcTable()
    {
        var table = new uint[256];
        for (uint index = 0; index < table.Length; index++)
        {
            var value = index;
            for (var bit = 0; bit < 8; bit++)
            {
                value = (value >> 1) ^ ((value & 1) != 0 ? 0xEDB88320u : 0u);
            }
            table[index] = value;
        }
        return table;
    }
}
