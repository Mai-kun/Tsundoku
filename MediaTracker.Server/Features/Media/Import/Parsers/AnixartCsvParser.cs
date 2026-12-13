using System.Globalization;
using System.Text.RegularExpressions;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.Import.Parsers;

public static class AnixartCsvParser
{
    public static IReadOnlyList<ParsedMediaItemDto> Parse(
        string csv,
        MediaStatus? unwatchingStatus = MediaStatus.Planned,
        bool createFavoritesList = true,
        CancellationToken ct = default)
    {
        var rows = CsvHelperMini.Parse(csv, ct);
        if (rows.Count < 2) return [];

        RestoreExportMetadata(rows);
        var records = CsvHelperMini.ReadRecords(rows, ct);

        var rawScores = new List<int>();
        var anyExplicit5Scale = false;
        foreach (var r in records)
        {
            var s = ParseScore(Get(r, "Моя оценка"), out var is5);
            if (is5) anyExplicit5Scale = true;
            if (s.HasValue) rawScores.Add(s.Value);
        }

        var is5Scale = anyExplicit5Scale || (rawScores.Count > 0 && rawScores.Max() <= 5);
        var items = new List<ParsedMediaItemDto>(records.Count);

        foreach (var row in records)
        {
            ct.ThrowIfCancellationRequested();
            var ruTitle = Get(row, "Русское название");
            var origTitle = Get(row, "Оригинальное название");
            var altTitle = Get(row, "Альтернативные названия");

            var title = !string.IsNullOrWhiteSpace(ruTitle) ? ruTitle : origTitle;
            if (string.IsNullOrWhiteSpace(title)) continue;

            var (realStatus, isUnwatching) = ParseStatus(Get(row, "Статус просмотра"));
            MediaStatus itemStatus;
            if (isUnwatching)
            {
                if (!unwatchingStatus.HasValue)
                {
                    continue;
                }
                itemStatus = unwatchingStatus.Value;
            }
            else
            {
                itemStatus = realStatus ?? MediaStatus.Planned;
            }

            var romajiTitle = CleanUnspecified(origTitle);
            var originalTitle = CleanUnspecified(altTitle);

            if (string.IsNullOrWhiteSpace(romajiTitle) && !string.IsNullOrWhiteSpace(originalTitle))
            {
                romajiTitle = MediaTitleHelper.ExtractLatinFromTitle(originalTitle);
            }
            if (string.IsNullOrWhiteSpace(romajiTitle))
            {
                romajiTitle = MediaTitleHelper.ExtractLatinFromTitle(title);
            }

            var rawScore = ParseScore(Get(row, "Моя оценка"), out _);
            int? score = null;
            if (rawScore.HasValue)
            {
                score = is5Scale ? rawScore.Value * 2 : rawScore.Value;
            }

            var favVal = Get(row, "Добавлено в избранное");
            var isFavorite = favVal.Equals("Добавлено", StringComparison.OrdinalIgnoreCase) ||
                             favVal.Equals("Да", StringComparison.OrdinalIgnoreCase);

            string? folderName = null;
            bool? isCustomFolder = null;
            if (isFavorite && createFavoritesList)
            {
                folderName = "Избранное";
                isCustomFolder = true;
            }

            var rawStatusLabel = Get(row, "Статус просмотра");
            var sourceListName = !string.IsNullOrWhiteSpace(rawStatusLabel) && !isUnwatching
                ? rawStatusLabel.Trim()
                : MangalibParser.DefaultListNameForStatus(itemStatus, "anime");

            var altCandidates = new List<string?> { ruTitle, CleanUnspecified(origTitle), romajiTitle, originalTitle };
            if (!string.IsNullOrWhiteSpace(originalTitle))
            {
                altCandidates.AddRange(originalTitle.Split([';', '|', '/'], StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries));
            }
            var alternativeTitles = MediaTitleHelper.CollectAlternativeTitles(title, [.. altCandidates]);
            var releaseYear = ParseOptionalInt(Get(row, "Год выпуска"), Get(row, "Год"));
            var totalEpisodes = ParseOptionalInt(Get(row, "Эпизоды"), Get(row, "Всего серий"), Get(row, "Серии"));
            var currentEpisodes = ParseOptionalInt(Get(row, "Просмотрено серий"));
            var externalUrl = CleanUnspecified(Get(row, "Ссылка"));
            var externalId = CleanUnspecified(Get(row, "ID"))
                ?? (LibraryDuplicateDetector.LooksLikeUrl(externalUrl) ? externalUrl : null);

            items.Add(new ParsedMediaItemDto(
                Title: title,
                Type: "anime",
                Status: itemStatus,
                Score: score,
                CurrentProgress: currentEpisodes,
                TotalCount: totalEpisodes,
                ReleaseYear: releaseYear,
                ExternalId: externalId,
                ExternalSource: "Anixart",
                RomajiTitle: romajiTitle,
                OriginalTitle: originalTitle,
                FolderName: folderName,
                IsCustomFolder: isCustomFolder,
                SourceProvider: "anixart",
                SourceSiteName: "Anixart",
                SourceListName: sourceListName,
                AlternativeTitles: alternativeTitles,
                ExternalUrl: externalUrl));
        }

        return items;
    }

    private static void RestoreExportMetadata(IReadOnlyList<string[]> rows)
    {
        if (rows[0] is not [_, _, _, "Альтернативные названия", "Добавлено в избранное", "Статус просмотра", "Моя оценка"])
            return;

        // Anixart can leave quotes unescaped in title columns, splitting them into extra cells.
        // Its full export always ends each record with the favorite flag, viewing status and score.
        for (var index = 1; index < rows.Count; index++)
        {
            var row = rows[index];
            if (row.Length <= rows[0].Length || row[^3].Trim() is not ("Добавлено" or "Не добавлено"))
                continue;

            row.AsSpan(row.Length - 3).CopyTo(row.AsSpan(4, 3));
        }
    }

    private static string Get(Dictionary<string, string> row, string key)
    {
        if (row.TryGetValue(key, out var val)) return val.Trim();
        var match = row.FirstOrDefault(kvp => string.Equals(kvp.Key.Trim(), key, StringComparison.OrdinalIgnoreCase));
        return match.Value?.Trim() ?? "";
    }

    private static string? CleanUnspecified(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return null;
        var trimmed = value.Trim();
        if (trimmed.Equals("Не указано", StringComparison.OrdinalIgnoreCase) ||
            trimmed.Equals("Не указаны", StringComparison.OrdinalIgnoreCase) ||
            trimmed.Equals("-", StringComparison.OrdinalIgnoreCase))
        {
            return null;
        }
        return trimmed;
    }

    private static int? ParseOptionalInt(params string[] rawValues)
    {
        foreach (var raw in rawValues)
        {
            var cleaned = CleanUnspecified(raw);
            if (!string.IsNullOrWhiteSpace(cleaned) &&
                int.TryParse(cleaned, NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsed) &&
                parsed > 0)
            {
                return parsed;
            }
        }
        return null;
    }

    private static int? ParseScore(string? value, out bool explicit5Scale)
    {
        explicit5Scale = false;
        if (string.IsNullOrWhiteSpace(value)) return null;
        var trimmed = value.Trim();
        if (trimmed.Equals("Не оценено", StringComparison.OrdinalIgnoreCase) ||
            trimmed.Equals("-", StringComparison.OrdinalIgnoreCase))
        {
            return null;
        }
        if (int.TryParse(trimmed, NumberStyles.Integer, CultureInfo.InvariantCulture, out var score))
        {
            return score > 0 ? score : null;
        }
        // Handle formats like "3 из 5" or "8 из 10" or "4/5"
        var match = Regex.Match(
            trimmed,
            @"^(\d+)\s*(?:из|/)\s*(\d+)$",
            RegexOptions.IgnoreCase);
        if (match.Success &&
            int.TryParse(match.Groups[1].Value, NumberStyles.Integer, CultureInfo.InvariantCulture, out var parsed) &&
            int.TryParse(match.Groups[2].Value, NumberStyles.Integer, CultureInfo.InvariantCulture, out var scale))
        {
            explicit5Scale = scale == 5;
            return parsed > 0 ? parsed : null;
        }
        return null;
    }

    private static (MediaStatus? Status, bool IsUnwatching) ParseStatus(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return (null, true);
        var trimmed = value.Trim().ToLowerInvariant();
        return trimmed switch
        {
            "смотрю" => (MediaStatus.InProgress, false),
            "просмотрено" => (MediaStatus.Completed, false),
            "в планах" => (MediaStatus.Planned, false),
            "отложено" => (MediaStatus.OnHold, false),
            "брошено" => (MediaStatus.Dropped, false),
            "не смотрю" => (null, true),
            _ => (null, true),
        };
    }
}
