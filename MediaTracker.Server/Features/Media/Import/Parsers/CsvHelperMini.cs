using System.Buffers;
using System.Text;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

public static class CsvHelperMini
{
    private static readonly SearchValues<char> UnquotedStopChars = SearchValues.Create(",\r\n");
    private static readonly string[] WrapperKeys = ["data", "items", "list", "entries"];

    public static IReadOnlyList<string[]> Parse(string text, CancellationToken ct = default) =>
        Parse(text, keepEmptyRecords: false, ct);

    internal static IReadOnlyList<string[]> Parse(string text, bool keepEmptyRecords, CancellationToken ct)
    {
        var rows = new List<string[]>();
        var row = new List<string>();
        StringBuilder? quotedBuffer = null;
        var span = text.AsSpan();
        var i = 0;

        // Cap references even for a delimiter-only row or a sparse matrix.
        var remainingFields = ImportInput.MaximumInputBytes / sizeof(long);
        while (i < span.Length)
        {
            ct.ThrowIfCancellationRequested();
            if (--remainingFields < 0) throw new FormatException("Too many CSV fields.");
            if (span[i] == '"')
            {
                i++;
                var start = i;
                while (i < span.Length)
                {
                    var nextQuote = span[i..].IndexOf('"');
                    if (nextQuote < 0)
                    {
                        i = span.Length;
                        break;
                    }
                    i += nextQuote;
                    if (i + 1 < span.Length && span[i + 1] == '"')
                    {
                        quotedBuffer ??= new StringBuilder();
                        quotedBuffer.Append(span[start..i]);
                        quotedBuffer.Append('"');
                        i += 2;
                        start = i;
                    }
                    else
                    {
                        break;
                    }
                }

                string value;
                if (quotedBuffer is not null && quotedBuffer.Length > 0)
                {
                    quotedBuffer.Append(span[start..i]);
                    value = quotedBuffer.ToString();
                    quotedBuffer.Clear();
                }
                else
                {
                    value = span[start..i].ToString();
                }

                if (i < span.Length && span[i] == '"') i++;

                // Skip any trailing characters up to delimiter/newline (matches original behavior).
                while (i < span.Length && span[i] != ',' && span[i] != '\r' && span[i] != '\n')
                {
                    i++;
                }

                row.Add(value);
                if (i < span.Length && span[i] == ',')
                {
                    i++;
                    if (i == span.Length) row.Add(string.Empty);
                }
                else if (i < span.Length && (span[i] == '\r' || span[i] == '\n'))
                {
                    if (span[i] == '\r' && i + 1 < span.Length && span[i + 1] == '\n') i++;
                    i++;
                    CommitRow(rows, row, keepEmptyRecords);
                }
            }
            else
            {
                var relIdx = span[i..].IndexOfAny(UnquotedStopChars);
                if (relIdx < 0)
                {
                    row.Add(span[i..].ToString());
                    i = span.Length;
                }
                else
                {
                    row.Add(span.Slice(i, relIdx).ToString());
                    i += relIdx;
                    if (span[i] == ',')
                    {
                        i++;
                        if (i == span.Length) row.Add(string.Empty);
                    }
                    else
                    {
                        if (span[i] == '\r' && i + 1 < span.Length && span[i + 1] == '\n') i++;
                        i++;
                        CommitRow(rows, row, keepEmptyRecords && row.Count > 1);
                    }
                }
            }
        }

        if (row.Count > 0)
        {
            rows.Add(row.ToArray());
        }

        return rows;
    }

    private static void CommitRow(List<string[]> rows, List<string> row, bool keepEmpty)
    {
        var hasContent = keepEmpty;
        for (var j = 0; j < row.Count; j++)
        {
            if (row[j].Length > 0)
            {
                hasContent = true;
                break;
            }
        }
        if (hasContent) rows.Add(row.ToArray());
        row.Clear();
    }

    public static IEnumerable<Dictionary<string, string>> ReadRecords(string text, CancellationToken ct = default) => ReadRecords(Parse(text, ct), ct);

    internal static IReadOnlyList<Dictionary<string, string>> ReadRecords(IReadOnlyList<string[]> rows, CancellationToken ct = default)
    {
        if (rows.Count < 2) return [];

        var headerRow = rows[0];
        var headerKeys = new List<string>(headerRow.Length);
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var headerIndices = new List<int>(headerRow.Length);

        for (var i = 0; i < headerRow.Length; i++)
        {
            var key = headerRow[i].Trim().TrimStart('\uFEFF');
            if (seen.Add(key))
            {
                headerKeys.Add(key);
                headerIndices.Add(i);
            }
            else
            {
                var existing = headerKeys.FindIndex(k => string.Equals(k, key, StringComparison.OrdinalIgnoreCase));
                headerIndices[existing] = i;
            }
        }

        if ((long)headerKeys.Count * (rows.Count - 1) > ImportInput.MaximumInputBytes / sizeof(long))
            throw new FormatException("Too many CSV fields.");
        var result = new List<Dictionary<string, string>>(rows.Count - 1);
        for (var r = 1; r < rows.Count; r++)
        {
            ct.ThrowIfCancellationRequested();
            var row = rows[r];
            var dict = new Dictionary<string, string>(headerKeys.Count, StringComparer.OrdinalIgnoreCase);
            for (var h = 0; h < headerKeys.Count; h++)
            {
                var colIdx = headerIndices[h];
                dict[headerKeys[h]] = colIdx < row.Length ? row[colIdx].Trim() : "";
            }
            result.Add(dict);
        }
        return result;
    }

    /// <summary>
    /// Script exports come as whichever the author felt like writing: a JSON array of flat objects or
    /// a CSV with a header row. Both reduce to the same case-insensitive row dictionaries so the
    /// callers don't branch on the format.
    /// </summary>
    public static IReadOnlyList<Dictionary<string, string>> ReadAnyRecords(string text, CancellationToken ct = default)
    {
        var trimmed = text.TrimStart();
        return trimmed.StartsWith('[') || trimmed.StartsWith('{')
            ? ReadJsonRecords(trimmed, ct).OfType<Dictionary<string, string>>().ToArray()
            : (IReadOnlyList<Dictionary<string, string>>)ReadRecords(text, ct);
    }

    internal static IEnumerable<Dictionary<string, string>?> ReadJsonRecords(string text, CancellationToken ct)
    {
        using var document = global::System.Text.Json.JsonDocument.Parse(text);
        var root = document.RootElement;
        if (root.ValueKind == global::System.Text.Json.JsonValueKind.Object)
        {
            // Common wrappers used by export scripts; an unwrapped single object becomes one row.
            foreach (var wrapper in WrapperKeys)
            {
                if (root.TryGetProperty(wrapper, out var nested) && nested.ValueKind == global::System.Text.Json.JsonValueKind.Array)
                {
                    root = nested;
                    break;
                }
            }
            if (root.ValueKind != global::System.Text.Json.JsonValueKind.Array)
            {
                yield return Flatten(root);
                yield break;
            }
        }
        if (root.ValueKind != global::System.Text.Json.JsonValueKind.Array)
            throw new FormatException("JSON must contain an array of records.");

        foreach (var item in root.EnumerateArray())
        {
            ct.ThrowIfCancellationRequested();
            yield return item.ValueKind == global::System.Text.Json.JsonValueKind.Object ? Flatten(item) : null;
        }
    }

    private static Dictionary<string, string> Flatten(global::System.Text.Json.JsonElement item)
    {
        var row = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var property in item.EnumerateObject())
            row[property.Name] = property.Value.ValueKind == global::System.Text.Json.JsonValueKind.String
                ? property.Value.GetString() ?? ""
                : property.Value.ToString();
        return row;
    }
}
