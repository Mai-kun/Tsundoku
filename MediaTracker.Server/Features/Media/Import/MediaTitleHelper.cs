using System.Text.RegularExpressions;

namespace MediaTracker.Server.Features.Media.Import;

public static partial class MediaTitleHelper
{
    [GeneratedRegex(@"\(([^)]*[a-zA-Z]{2,}[^)]*)\)")]
    private static partial Regex ParenthesesLatinRegex();

    [GeneratedRegex(@"^([^\(]+)\s*\([^)]*[a-zA-Z][^)]*\)")]
    private static partial Regex CleanCyrillicPrefixRegex();

    [GeneratedRegex(@"\s*[\(\[](?:новелла|манхва|манга|сборник|ранобэ)[\)\]]", RegexOptions.IgnoreCase)]
    private static partial Regex GarbageSuffixesRegex();

    public static string StripGarbageSuffixes(string? title)
    {
        if (string.IsNullOrWhiteSpace(title)) return string.Empty;
        return GarbageSuffixesRegex().Replace(title, string.Empty).Trim();
    }

    public static bool IsLatin(string? value) =>
        !string.IsNullOrWhiteSpace(value)
        && value.Any(char.IsLetter)
        && !value.Any(c => char.IsBetween(c, '\u0400', '\u04FF'));

    public static bool IsCyrillic(string? value) =>
        !string.IsNullOrWhiteSpace(value)
        && value.Any(c => char.IsBetween(c, '\u0400', '\u04FF'));

    public static string? ExtractLatinFromTitle(string? title)
    {
        if (string.IsNullOrWhiteSpace(title)) return null;
        if (IsLatin(title)) return title.Trim();

        var match = ParenthesesLatinRegex().Match(title);
        if (match.Success)
        {
            var candidate = match.Groups[1].Value.Trim();
            if (IsLatin(candidate)) return candidate;
        }

        var parts = title.Split(new[] { " / ", " | ", " — ", " - " }, StringSplitOptions.RemoveEmptyEntries);
        foreach (var part in parts)
        {
            var trimmed = part.Trim();
            if (IsLatin(trimmed)) return trimmed;
        }

        return null;
    }

    public static string CleanRussianTitle(string? title)
    {
        if (string.IsNullOrWhiteSpace(title)) return string.Empty;
        var match = CleanCyrillicPrefixRegex().Match(title);
        if (match.Success)
        {
            var candidate = match.Groups[1].Value.Trim();
            if (IsCyrillic(candidate)) return candidate;
        }

        var parts = title.Split(new[] { " / ", " | " }, StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length > 1 && IsCyrillic(parts[0]))
        {
            return parts[0].Trim();
        }

        return title.Trim();
    }

    public static IReadOnlyList<string>? CollectAlternativeTitles(string? mainTitle, params string?[] candidates)
    {
        var main = mainTitle?.Trim();
        var list = new List<string>();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (!string.IsNullOrWhiteSpace(main))
        {
            seen.Add(main);
        }

        foreach (var raw in candidates)
        {
            var trimmed = raw?.Trim();
            if (string.IsNullOrWhiteSpace(trimmed)) continue;
            if (seen.Add(trimmed))
            {
                list.Add(trimmed);
            }
        }

        return list.Count > 0 ? list : null;
    }
}
