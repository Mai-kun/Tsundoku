using System.Text;
using System.Text.RegularExpressions;

namespace MediaTracker.Server.Infrastructure.Persistence.Franchises;

public interface IFranchiseService
{
    string? InferFranchiseName(string? title);
    string? ExtractBaseTitle(string? title);
}

/// <summary>Shared title normalization for franchise and duplicate matching.</summary>
public sealed partial class FranchiseService : IFranchiseService
{
    /// <summary>Season/part suffixes one pass of <see cref="SeasonSuffixRegex"/> peels off.</summary>
    [GeneratedRegex(@"\s+(season\s+\d+|\d+(st|nd|rd|th)\s+season|final\s+season|part\s+\d+|tv\s*\d+|ova|movie|фильм|сезон\s+\d+|[IVXLCDM]+)$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex SeasonSuffixRegex();

    /// <summary>
    /// Display-name variant of <see cref="ExtractBaseTitle"/>: "Naruto: Shippuden" → "Naruto".
    /// Kept for callers that want a human-readable franchise name candidate.
    /// </summary>
    public string? InferFranchiseName(string? title)
    {
        if (string.IsNullOrWhiteSpace(title)) return null;

        var clean = title.Trim();
        var colonIdx = clean.IndexOfAny([':', '-', '/']);
        if (colonIdx > 2)
        {
            var prefix = clean[..colonIdx].Trim();
            if (prefix.Length >= 3)
            {
                return prefix;
            }
        }

        var match = SeasonSuffixRegex().Replace(clean, "").Trim();
        if (match.Length >= 3 && match != clean)
        {
            return match;
        }

        return null;
    }

    /// <summary>
    /// Strips season suffixes ("2nd Season", "Season 3", "II") and subtitles after a separator,
    /// then normalizes to lowercase letters and digits: the comparison key for franchise roots.
    /// </summary>
    public string? ExtractBaseTitle(string? title) => ComputeBaseTitle(title);

    private static string? ComputeBaseTitle(string? title)
    {
        var clean = CleanBaseTitle(title);
        if (clean is null) return null;
        var normalized = NormalizeTitle(clean);
        return normalized.Length == 0 ? null : normalized;
    }

    /// <summary>
    /// Same stripping as <see cref="ExtractBaseTitle"/> but keeps the original casing and spaces,
    /// so the result can serve as a display name ("Noragami: Aragoto" → "Noragami").
    /// </summary>
    private static string? CleanBaseTitle(string? title)
    {
        if (string.IsNullOrWhiteSpace(title)) return null;

        var clean = title.Trim();

        // Peel stacked suffixes ("... 2nd Season Part 2") one layer at a time. A strip that leaves
        // less than three characters was a false hit on a roman-numeral lookalike word ("Mix"),
        // so the original title wins back.
        for (var i = 0; i < 3; i++)
        {
            var stripped = SeasonSuffixRegex().Replace(clean, "").Trim();
            if (stripped == clean || stripped.Length < 3) break;
            clean = stripped;
        }

        // Subtitle cut: "Noragami: Aragoto" → "Noragami". Only split when what remains before the
        // separator is a real title, not a one-letter prefix like the "Re" of "Re:Zero".
        var sepIdx = clean.IndexOfAny([':', '-', '/']);
        if (sepIdx > 2)
        {
            clean = clean[..sepIdx].Trim();
        }

        return clean.Length >= 3 ? clean : title.Trim();
    }

    /// <summary>
    /// Lowercase, letters and digits only — the Unicode-aware comparison key, shared with the
    /// duplicate-check flow so both features ask the same question about two titles.
    /// </summary>
    public static string NormalizeKey(string? value) => NormalizeTitle(value);

    /// <summary>Lowercase, letters and digits only — the Unicode-aware comparison key.</summary>
    private static string NormalizeTitle(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return string.Empty;

        var sb = new StringBuilder(value.Length);
        foreach (var ch in value.ToLowerInvariant())
        {
            if (char.IsLetterOrDigit(ch))
            {
                sb.Append(ch);
            }
        }

        return sb.ToString();
    }
}
