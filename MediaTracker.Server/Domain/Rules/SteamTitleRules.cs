using System.Text.RegularExpressions;

namespace MediaTracker.Server.Domain.Rules;

public static partial class SteamTitleRules
{
    public static string CleanSteamTitle(string? title)
    {
        var trimmed = title?.Trim() ?? string.Empty;
        return TechnicalSuffixes().Replace(trimmed, string.Empty);
    }

    // Bare regional codes are capitalized. Keep words like "Row" in ordinary titles.
    [GeneratedRegex("""(?:(?:\s*[-–—:]\s*|\s+|(?=[(\[]))(?:RHCP|RU/CIS|RU|CIS|ROW|JP|DE|(?i:Friend['’]?s\s+Pass)|\((?i:RHCP|RU/CIS|RU|CIS|ROW|JP|DE|Low\s+Violence)\)|\[(?i:RHCP|RU/CIS|RU|CIS|ROW|JP|DE)\]))+$""")]
    private static partial Regex TechnicalSuffixes();
}
