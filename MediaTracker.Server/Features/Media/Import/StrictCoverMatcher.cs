using System.Text.RegularExpressions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;

namespace MediaTracker.Server.Features.Media.Import;

public static partial class StrictCoverMatcher
{
    private const RegexOptions TitleRegexOptions = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;

    [GeneratedRegex(@"\b(?:(?:season|сезон|tv|тв)[\s\p{Pd}]*(?<number>[0-9]+|[ivx]+)|(?<number>[0-9]+)(?:st|nd|rd|th)\s+(?:season|сезон))\b", TitleRegexOptions)]
    private static partial Regex SeasonNumberRegex();

    [GeneratedRegex(@"\b(?:part|часть|cour)[\s\p{Pd}]*(?<number>[0-9]+|[ivx]+)\b", TitleRegexOptions)]
    private static partial Regex PartNumberRegex();

    [GeneratedRegex(@"\b(?<number>[0-9]+|[ivx]+)\b(?=\s*[\])]*\s*(?:$|[:—–]))", TitleRegexOptions)]
    private static partial Regex TrailingNumberRegex();

    [GeneratedRegex(@"\b(ova|oad|ona|specials?|спецвыпуск(?:и)?|movie|фильм|recap|prologue|пролог)\b(?=\s*(?:$|[\[\]():,–—-]|(?:[0-9]+|[ivx]+|episode|эпизод)\b))", TitleRegexOptions)]
    private static partial Regex FormatRegex();

    internal readonly record struct TitleStructure(int? Season, int? Part, string? Format)
    {
        public int? Number => Season ?? Part;

        public bool IsCompatibleWith(TitleStructure other) =>
            (Number ?? 1) == (other.Number ?? 1) &&
            (Part is null || other.Part is null || Part == other.Part) &&
            (Season is null || other.Season is null || (Part ?? 1) == (other.Part ?? 1)) &&
            Format == other.Format;
    }

    public static bool IsStrictMatch(MediaItem item, ExternalMediaDto candidate)
    {
        // 1. General score must be >= 80
        if (ImportMatchScorer.ScoreCandidate(item, candidate) < 80)
        {
            return false;
        }

        // Must have at least one exact title pair hit (TitlePairScore == 60)
        if (!HasExactTitleMatch(item, candidate))
        {
            return false;
        }

        // 2. Season / part markers must match completely
        if (!SeasonMarkersMatch(item, candidate))
        {
            return false;
        }

        // 3. If both have known ReleaseYear, must match year-for-year
        if (item.ReleaseYear is > 0 && candidate.ReleaseYear is > 0)
        {
            if (item.ReleaseYear.Value != candidate.ReleaseYear.Value)
            {
                return false;
            }
        }

        return true;
    }

    private static bool HasExactTitleMatch(MediaItem item, ExternalMediaDto candidate)
    {
        string? itemRomaji = item switch
        {
            Manga m => m.RomajiTitle,
            Movie mov => mov.RomajiTitle,
            TvShow tv => tv.RomajiTitle,
            _ => null
        };

        ReadOnlySpan<string?> itemTitles = [item.Title, itemRomaji, item.OriginalTitle];
        ReadOnlySpan<string?> candTitles = [candidate.Title, candidate.RomajiTitle, candidate.OriginalTitle];

        foreach (var it in itemTitles)
        {
            if (string.IsNullOrWhiteSpace(it)) continue;
            foreach (var ct in candTitles)
            {
                if (string.IsNullOrWhiteSpace(ct)) continue;
                if (ImportMatchScorer.TitlePairScore(it, ct) == 60)
                {
                    return true;
                }
            }
        }

        return false;
    }

    /// <summary>
    /// Same season/part comparison for two library rows — the duplicate guard pairs the title being
    /// added against existing ones. Both sides without a marker count as season 1, mirroring the
    /// provider-candidate overload.
    /// </summary>
    public static bool SeasonMarkersMatch(MediaItem left, MediaItem right)
    {
        var leftMarker = ItemSeasonMarker(left);
        var rightMarker = ItemSeasonMarker(right);
        return (leftMarker ?? 1) == (rightMarker ?? 1);
    }

    /// <summary>First season/part marker found among the row's title variants, if any.</summary>
    public static int? ItemSeasonMarker(MediaItem item)
    {
        string? romaji = item switch
        {
            Manga m => m.RomajiTitle,
            Movie mov => mov.RomajiTitle,
            TvShow tv => tv.RomajiTitle,
            _ => null
        };

        return ExtractSeasonMarker(item.Title)
            ?? ExtractSeasonMarker(romaji)
            ?? ExtractSeasonMarker(item.OriginalTitle);
    }

    public static bool SeasonMarkersMatch(MediaItem item, ExternalMediaDto candidate)
    {
        string? itemRomaji = item switch
        {
            Manga m => m.RomajiTitle,
            Movie mov => mov.RomajiTitle,
            TvShow tv => tv.RomajiTitle,
            _ => null
        };

        var itemMarker = ExtractSeasonMarker(item.Title)
            ?? ExtractSeasonMarker(itemRomaji)
            ?? ExtractSeasonMarker(item.OriginalTitle);

        var candMarker = ExtractSeasonMarker(candidate.Title)
            ?? ExtractSeasonMarker(candidate.RomajiTitle)
            ?? ExtractSeasonMarker(candidate.OriginalTitle);

        var normalizedItemMarker = itemMarker ?? 1;
        var normalizedCandMarker = candMarker ?? 1;

        return normalizedItemMarker == normalizedCandMarker;
    }

    public static int? ExtractSeasonMarker(string? title) => ExtractTitleStructure(title).Number;

    internal static TitleStructure GetTitleStructure(IEnumerable<string?> titles)
    {
        var result = default(TitleStructure);
        foreach (var title in titles)
        {
            var structure = ExtractTitleStructure(title);
            if (result.Number is null && structure.Number is not null)
                result = result with { Season = structure.Season, Part = structure.Part };
            if (result.Format is null && structure.Format is not null)
                result = result with { Format = structure.Format };
            if (result.Number is not null && result.Format is not null)
                break;
        }
        return result;
    }

    private static TitleStructure ExtractTitleStructure(string? title)
    {
        if (string.IsNullOrWhiteSpace(title)) return default;
        title = MediaTitleHelper.StripGarbageSuffixes(title);

        var formatMatch = FormatRegex().Match(title, Math.Min(1, title.Length));
        var format = formatMatch.Value.ToLowerInvariant() switch
        {
            "specials" or "спецвыпуск" or "спецвыпуски" => "special",
            "фильм" => "movie",
            "пролог" => "prologue",
            "" => null,
            var value => value,
        };

        var season = ReadNumber(SeasonNumberRegex().Match(title));
        var partMatch = PartNumberRegex().Match(title);
        var part = ReadNumber(partMatch);
        if (season is null && part is not null)
        {
            season = ReadNumberBeforeQualifier(title, partMatch.Index);
        }
        else if (season is null)
        {
            season = ReadTrailingNumber(title);
            if (season is null && formatMatch.Success)
                season = ReadNumberBeforeQualifier(title, formatMatch.Index);
        }
        return new TitleStructure(season, part, format);
    }

    private static int? ReadNumberBeforeQualifier(string title, int position) =>
        ReadTrailingNumber(title[..position].TrimEnd(' ', '(', '[', ':', '-', '–', '—'));

    private static int? ReadTrailingNumber(string title)
    {
        var match = TrailingNumberRegex().Match(title, Math.Min(1, title.Length));
        var number = ReadNumber(match);
        return number is >= 1 and <= 99 ? number : null;
    }

    private static int? ReadNumber(Match match)
    {
        if (!match.Success) return null;
        var number = match.Groups["number"].ValueSpan;
        if (int.TryParse(number, out var value))
            return value > 0 ? value : null;

        return number.ToString().ToUpperInvariant() switch
        {
            "I" => 1,
            "II" => 2,
            "III" => 3,
            "IV" => 4,
            "V" => 5,
            "VI" => 6,
            "VII" => 7,
            "VIII" => 8,
            "IX" => 9,
            "X" => 10,
            "XI" => 11,
            "XII" => 12,
            "XIII" => 13,
            "XIV" => 14,
            "XV" => 15,
            "XVI" => 16,
            "XVII" => 17,
            "XVIII" => 18,
            "XIX" => 19,
            "XX" => 20,
            _ => null,
        };
    }
}
