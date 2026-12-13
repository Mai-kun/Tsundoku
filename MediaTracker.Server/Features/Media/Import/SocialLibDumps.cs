using System.Text.Json;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Import;

/// <summary>Downloadable bookmark copies are private, re-importable data. Never archive raw API bodies or uploads.</summary>
internal static class SocialLibDumps
{
    internal const int Limit = 7; // Up to one week of daily snapshots.
    private const string Prefix = "tsundoku-sociallib-";
    private const string ManagedDirectory = "sociallib-v1";
    private static readonly Lock Gate = new();

    internal static string? Save(string root, IReadOnlyList<ParsedMediaItemDto> items, CancellationToken ct)
    {
        if (items.Count == 0 || ct.IsCancellationRequested) return null;
        lock (Gate)
        {
            try
            {
                var imports = new DirectoryInfo(Path.Combine(root, "imports"));
                var managed = new DirectoryInfo(Path.Combine(imports.FullName, ManagedDirectory));
                if (!SafeDirectory(imports) || !SafeDirectory(managed)) return null;

                Prune(managed);
                var name = $"{Prefix}{Guid.NewGuid():N}.json";
                var path = Path.Combine(managed.FullName, name);
                var staging = path + ".tmp";
                var stream = new FileStream(staging, FileMode.CreateNew, FileAccess.Write, FileShare.None);
                try
                {
                    using (stream)
                    using (var writer = new Utf8JsonWriter(stream))
                    {
                        writer.WriteStartArray();
                        foreach (var item in items)
                        {
                            ct.ThrowIfCancellationRequested();
                            WriteBookmark(writer, item);
                            if (writer.BytesCommitted + writer.BytesPending >= ImportInput.MaximumInputBytes) return null;
                            if (writer.BytesPending >= 8192) writer.Flush();
                        }
                        writer.WriteEndArray();
                    }
                    ct.ThrowIfCancellationRequested();
                    File.Move(staging, path);
                }
                finally
                {
                    File.Delete(staging);
                }

                Prune(managed, name);
                return name;
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                // Publication is optional and may follow an already committed import.
                return null;
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException)
            {
                Serilog.Log.Warning("Could not save SocialLib bookmarks ({Failure})", ex.GetType().Name);
                return null;
            }
        }
    }

    private static bool SafeDirectory(DirectoryInfo directory)
    {
        directory.Create();
        directory.Refresh();
        return !directory.Attributes.HasFlag(FileAttributes.ReparsePoint);
    }

    private static bool Owned(string name) =>
        name.Length == Prefix.Length + 32 + 5 && name.StartsWith(Prefix, StringComparison.Ordinal) && name.EndsWith(".json", StringComparison.Ordinal)
        && Guid.TryParseExact(name.AsSpan(Prefix.Length, name.Length - Prefix.Length - 5), "N", out _);

    private static bool Regular(FileInfo file) => file.Exists && !file.Attributes.HasFlag(FileAttributes.ReparsePoint);

    private static IEnumerable<FileInfo> Prune(DirectoryInfo managed, string? newest = null)
    {
        var cutoff = DateTime.UtcNow.AddDays(-7);
        var retained = new List<FileInfo>();
        foreach (var file in managed.EnumerateFiles(Prefix + "*").Where(Regular)
                     .OrderByDescending(f => f.Name == newest).ThenByDescending(f => f.LastWriteTimeUtc))
        {
            if (Owned(file.Name))
            {
                if (retained.Count < Limit && file.LastWriteTimeUtc >= cutoff)
                {
                    retained.Add(file);
                    continue;
                }
            }
            else if (!file.Name.EndsWith(".tmp", StringComparison.Ordinal) || !Owned(file.Name[..^4]))
            {
                continue;
            }

            try { file.Delete(); }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                Serilog.Log.Warning("Could not expire a SocialLib bookmark copy ({Failure})", ex.GetType().Name);
            }
        }
        return retained;
    }

    internal static FileInfo? Find(string root, string? name = null)
    {
        if (name != null && (Path.GetFileName(name) != name || !name.EndsWith(".json", StringComparison.OrdinalIgnoreCase)))
            return null;

        lock (Gate)
        {
            var imports = new DirectoryInfo(Path.Combine(root, "imports"));
            if (!imports.Exists || imports.Attributes.HasFlag(FileAttributes.ReparsePoint)) return null;
            var managed = new DirectoryInfo(Path.Combine(imports.FullName, ManagedDirectory));
            var recent = managed.Exists && !managed.Attributes.HasFlag(FileAttributes.ReparsePoint)
                ? Prune(managed)
                : [];

            // Older versions wrote at the top level. These files are never pruned.
            if (name is null)
                return recent.Concat(imports.EnumerateFiles(Prefix + "*.json").Where(Regular))
                    .MaxBy(file => file.LastWriteTimeUtc);
            var legacy = new FileInfo(Path.Combine(imports.FullName, name));
            return recent.FirstOrDefault(file => file.Name == name) ?? (Regular(legacy) ? legacy : null);
        }
    }

    private static void WriteBookmark(Utf8JsonWriter writer, ParsedMediaItemDto item)
    {
        // Allow only fields understood by the flat SocialLib parser. Exclude credentials,
        // personal profile data, free-form notes, signed URLs and unknown provider fields.
        writer.WriteStartObject();
        writer.WriteString("rus_name", item.Title);
        writer.WriteString("eng_name", item.RomajiTitle);
        if (item.ExternalId is { } id && id.IndexOfAny(['?', '#', '@']) < 0)
            writer.WriteString("slug_url", id);
        writer.WriteString("type", item.Type);
        writer.WriteNumber("site_id", item.ExternalSource switch
        {
            "AnimeLib" => 5,
            "HentaiLib" => 4,
            "RanobeLib" => 3,
            "SlashLib" => 2,
            _ => 1,
        });
        writer.WriteNumber("status_id", item.Status switch
        {
            MediaStatus.InProgress => 1,
            MediaStatus.Dropped => 3,
            MediaStatus.Completed => 4,
            MediaStatus.OnHold => 6,
            _ => 2,
        });
        writer.WriteString("folder_name", item.FolderName ?? item.SourceListName);
        if (item.IsCustomFolder is { } custom) writer.WriteBoolean("is_custom_folder", custom);
        if (item.Score is { } score) writer.WriteNumber("score", score);
        if (item.CurrentProgress is { } progress) writer.WriteNumber("progress", progress);
        if (item.TotalCount is { } total) writer.WriteNumber("chap_count", total);
        if (item.CurrentVolumes is { } volume) writer.WriteNumber("volume", volume);
        if (item.TotalVolumes is { } volumes) writer.WriteNumber("total_volumes", volumes);
        if (item.CreatedAt is { } created) writer.WriteString("created_at", created);
        if (item.UpdatedAt is { } updated) writer.WriteString("updated_at", updated);
        if (item.CompletedAt is { } completed) writer.WriteString("completed_at", completed);
        if (Uri.TryCreate(item.CoverUrl, UriKind.Absolute, out var cover)
            && cover.Scheme is "http" or "https" && string.IsNullOrEmpty(cover.UserInfo))
            writer.WriteString("cover_url", cover.GetLeftPart(UriPartial.Path));
        writer.WriteString("author", item.Author);
        writer.WriteString("genres", item.Genres);
        writer.WriteString("release_date", item.ReleaseDate);
        if (item.ReleaseYear is { } year) writer.WriteNumber("release_year", year);
        if (item.AlternativeTitles is { Count: > 0 } titles)
        {
            writer.WriteStartArray("other_names");
            foreach (var title in titles) writer.WriteStringValue(title);
            writer.WriteEndArray();
        }
        writer.WriteEndObject();
    }
}
