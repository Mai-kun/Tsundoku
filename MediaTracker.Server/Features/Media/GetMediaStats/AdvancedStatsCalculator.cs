using System.Globalization;
using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.GetMediaStats;

public static class AdvancedStatsCalculator
{
    public const string CacheKey = "stats:advanced";
    public const string CacheKeyCompleted = "stats:advanced:completed";
    public const string CacheKeyAll = "stats:advanced:all";

    public static void InvalidateCache(Microsoft.Extensions.Caching.Memory.IMemoryCache? cache)
    {
        if (cache is null) return;
        GetMediaStatsHandler.InvalidateInFlight(cache);
        cache.Remove(CacheKey);
        cache.Remove(CacheKeyCompleted);
        cache.Remove(CacheKeyAll);
        cache.Remove(CacheKeyCompleted + ":members");
        cache.Remove(CacheKeyAll + ":members");
    }

    private static readonly string[] MediaTypeKeys = ["game", "movie", "series", "anime", "manga", "book"];

    public static AdvancedStatsDto Calculate(
        IReadOnlyCollection<MediaItem> items,
        DateTime? now = null,
        IEnumerable<MediaEvent>? events = null,
        double bookPageMinutes = 1.5,
        double mangaChapterMinutes = 6.0,
        bool onlyCompleted = true,
        IReadOnlyCollection<MediaItem>? countedTitles = null)
    {
        var refTime = now ?? DateTime.UtcNow;
        var titles = countedTitles ?? items;

        var totalTitles = titles.Count;
        var completedTitles = 0;

        double gameHours = 0;
        double movieHours = 0;
        double animeMovieHours = 0;
        double seriesHours = 0;
        double animeShowHours = 0;
        var seriesEpisodesWatched = 0;
        var animeEpisodesWatched = 0;
        double bookHours = 0;
        var totalPagesRead = 0;
        double mangaHours = 0;
        var totalChaptersRead = 0;

        var scoreDistribution = new Dictionary<int, int>(10);
        for (var i = 1; i <= 10; i++)
        {
            scoreDistribution[i] = 0;
        }
        var totalScoreSum = 0;
        var totalScoredCount = 0;
        var scoreSumByType = new Dictionary<string, (int Sum, int Count)>(6, StringComparer.OrdinalIgnoreCase);

        var activeDates = new HashSet<DateOnly>();

        var monthKeys = new string[12];
        var monthCounts = new int[12];
        var monthBaseYm = refTime.AddMonths(-11).Year * 12 + refTime.AddMonths(-11).Month;
        for (var i = 0; i < 12; i++)
        {
            monthKeys[i] = refTime.AddMonths(i - 11).ToString("yyyy-MM", CultureInfo.InvariantCulture);
        }

        var genreCounts = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        var totalGenreOccurrences = 0;
        var genreCountsByType = new Dictionary<string, Dictionary<string, int>>(6, StringComparer.OrdinalIgnoreCase);

        var dailyActivity = new Dictionary<DateOnly, int>();
        var activityStart = DateOnly.FromDateTime(refTime).AddDays(-364);
        var activityEnd = DateOnly.FromDateTime(refTime);
        foreach (var mediaEvent in events ?? [])
        {
            var date = DateOnly.FromDateTime(mediaEvent.CreatedAt);
            if (date >= activityStart && date <= activityEnd)
            {
                dailyActivity[date] = dailyActivity.GetValueOrDefault(date) + 1;
            }
        }

        Dictionary<DateOnly, int>? fallbackFinishes = null;

        // Reading, viewing and activity volume come from the original items in either counting mode.
        foreach (var item in items)
        {
            var isCompleted = item.Status == MediaStatus.Completed;

            switch (item)
            {
                case VideoGame game:
                    {
                        var isEligible = onlyCompleted ? isCompleted : game.Status != MediaStatus.Planned;
                        if (isEligible) gameHours += game.HoursPlayed ?? 0;
                        break;
                    }
                case Movie movie:
                    {
                        var duration = 0;
                        if (onlyCompleted)
                        {
                            if (isCompleted) duration = movie.DurationMinutes > 0 ? movie.DurationMinutes : 90;
                        }
                        else if (movie.Status != MediaStatus.Planned)
                        {
                            duration = movie.DurationMinutes > 0 ? movie.DurationMinutes : (isCompleted ? 90 : 0);
                        }

                        if (duration > 0)
                        {
                            if (movie.IsAnime) animeMovieHours += duration / 60.0;
                            else movieHours += duration / 60.0;
                        }
                        break;
                    }
                case TvShow show:
                    {
                        if (!onlyCompleted || isCompleted)
                        {
                            var episodesWatched = show.TotalEpisodesWatched;
                            if (isCompleted && episodesWatched == 0) episodesWatched = show.TotalEpisodesCount;

                            if (show.IsAnime)
                            {
                                animeEpisodesWatched += episodesWatched;
                                var duration = show.EpisodeDurationMinutes is > 0 ? show.EpisodeDurationMinutes.Value : 24;
                                animeShowHours += (episodesWatched * duration) / 60.0;
                            }
                            else
                            {
                                seriesEpisodesWatched += episodesWatched;
                                var duration = show.EpisodeDurationMinutes is > 0 ? show.EpisodeDurationMinutes.Value : 45;
                                seriesHours += (episodesWatched * duration) / 60.0;
                            }
                        }
                        break;
                    }
                case Book book:
                    {
                        if (!onlyCompleted || isCompleted)
                        {
                            var volume = GetBookVolume(book, bookPageMinutes, mangaChapterMinutes);
                            totalPagesRead += volume.Pages;
                            totalChaptersRead += volume.Chapters;
                            bookHours += volume.Minutes / 60.0;
                        }
                        break;
                    }
                case Manga manga:
                    {
                        if (!onlyCompleted || isCompleted)
                        {
                            if (isCompleted)
                            {
                                var chapters = manga.TotalChapters is > 0
                                    ? manga.TotalChapters.Value
                                    : (manga.CurrentChapter > 0 ? manga.CurrentChapter : 0);
                                totalChaptersRead += chapters;
                                mangaHours += manga.TotalChapters is > 0
                                    ? (manga.TotalChapters.Value * mangaChapterMinutes) / 60.0
                                    : manga.TotalVolumes is > 0
                                        ? (manga.TotalVolumes.Value * 50.0) / 60.0
                                        : chapters > 0 ? (chapters * mangaChapterMinutes) / 60.0 : 0;
                            }
                            else
                            {
                                totalChaptersRead += manga.CurrentChapter;
                                if (manga.CurrentChapter > 0) mangaHours += (manga.CurrentChapter * mangaChapterMinutes) / 60.0;
                                else if (manga.CurrentVolume > 0) mangaHours += (manga.CurrentVolume * 50.0) / 60.0;
                            }
                        }
                        break;
                    }
            }

            if (item.FinishedAt is { } finishedAt)
            {
                var finishedDate = DateOnly.FromDateTime(finishedAt);
                activeDates.Add(finishedDate);

                if (isCompleted && finishedDate >= activityStart && finishedDate <= activityEnd && !dailyActivity.ContainsKey(finishedDate))
                {
                    fallbackFinishes ??= new Dictionary<DateOnly, int>();
                    fallbackFinishes[finishedDate] = fallbackFinishes.GetValueOrDefault(finishedDate) + 1;
                }
            }

            if (item.UpdatedAt != default)
            {
                activeDates.Add(DateOnly.FromDateTime(item.UpdatedAt));
            }
        }

        foreach (var item in titles)
        {
            var isCompleted = item.Status == MediaStatus.Completed;
            if (isCompleted) completedTitles++;
            if (item.FinishedAt is { } finishedAt)
            {
                var monthIndex = (finishedAt.Year * 12 + finishedAt.Month) - monthBaseYm;
                if ((uint)monthIndex < 12u)
                {
                    monthCounts[monthIndex]++;
                }
            }

            var scopeEligible = !onlyCompleted || isCompleted;
            if (!scopeEligible) continue;

            string? typeName = null;
            if (item.Score is >= 1 and <= 10 and var score)
            {
                scoreDistribution[score]++;
                totalScoreSum += score;
                totalScoredCount++;
                typeName ??= GetMediaTypeName(item);
                scoreSumByType.TryGetValue(typeName, out var acc);
                scoreSumByType[typeName] = (acc.Sum + score, acc.Count + 1);
            }

            if (!string.IsNullOrWhiteSpace(item.Genres))
            {
                typeName ??= GetMediaTypeName(item);
                if (!genreCountsByType.TryGetValue(typeName, out var typeCounts))
                {
                    typeCounts = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
                    genreCountsByType[typeName] = typeCounts;
                }

                // Multiple aliases on a title still contribute only one count for a canonical slug.
                var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                foreach (var genreMem in GenreNormalizer.EnumerateGenreSpans(item.Genres))
                {
                    foreach (var slug in GenreResolver.Resolve(genreMem.Span))
                    {
                        if (!seen.Add(slug)) continue;
                        genreCounts[slug] = genreCounts.GetValueOrDefault(slug) + 1;
                        totalGenreOccurrences++;
                        typeCounts[slug] = typeCounts.GetValueOrDefault(slug) + 1;
                    }
                }
            }
        }

        if (fallbackFinishes is not null)
        {
            foreach (var kv in fallbackFinishes)
            {
                dailyActivity.TryAdd(kv.Key, kv.Value);
            }
        }

        var completionRate = totalTitles > 0
            ? Math.Round((double)completedTitles / totalTitles * 100.0, 1, MidpointRounding.AwayFromZero)
            : 0.0;

        var animeHours = animeMovieHours + animeShowHours;
        var totalEpisodesWatched = seriesEpisodesWatched + animeEpisodesWatched;
        var totalHours = gameHours + movieHours + seriesHours + animeHours + bookHours + mangaHours;
        var totalDays = totalHours / 24.0;

        var averageScore = totalScoredCount > 0
            ? Math.Round((double)totalScoreSum / totalScoredCount, 1, MidpointRounding.AwayFromZero)
            : 0.0;

        var averageScoreByType = new Dictionary<string, double>(scoreSumByType.Count, StringComparer.OrdinalIgnoreCase);
        foreach (var kv in scoreSumByType)
        {
            averageScoreByType[kv.Key] = Math.Round((double)kv.Value.Sum / kv.Value.Count, 1, MidpointRounding.AwayFromZero);
        }

        var todayUtc = DateOnly.FromDateTime(refTime);
        // Derive local today from refTime, not DateTime.Now: the wall clock would leak real time into
        // an otherwise pure calculation and break the streak walk whenever now != today.
        var todayLocal = DateOnly.FromDateTime(refTime.ToLocalTime());

        DateOnly startCheckDate;
        if (activeDates.Contains(todayLocal)) startCheckDate = todayLocal;
        else if (activeDates.Contains(todayUtc)) startCheckDate = todayUtc;
        else if (activeDates.Contains(todayLocal.AddDays(-1))) startCheckDate = todayLocal.AddDays(-1);
        else if (activeDates.Contains(todayUtc.AddDays(-1))) startCheckDate = todayUtc.AddDays(-1);
        else startCheckDate = default;

        var currentStreakDays = 0;
        if (startCheckDate != default)
        {
            var cursor = startCheckDate;
            while (activeDates.Contains(cursor))
            {
                currentStreakDays++;
                cursor = cursor.AddDays(-1);
            }
        }

        var monthlyCompletions = new List<MonthlyActivityDto>(12);
        for (var i = 0; i < 12; i++)
        {
            monthlyCompletions.Add(new MonthlyActivityDto(monthKeys[i], monthCounts[i]));
        }

        var topGenres = BuildTopGenres(genreCounts, totalGenreOccurrences);
        var topGenresByType = new Dictionary<string, List<GenreStatDto>>(7, StringComparer.OrdinalIgnoreCase)
        {
            ["all"] = topGenres,
        };
        foreach (var type in MediaTypeKeys)
        {
            if (genreCountsByType.TryGetValue(type, out var counts) && counts.Count > 0)
            {
                var totalOccurrences = 0;
                foreach (var v in counts.Values) totalOccurrences += v;
                topGenresByType[type] = BuildTopGenres(counts, totalOccurrences);
            }
            else
            {
                topGenresByType[type] = [];
            }
        }

        var dailyActivityDto = new Dictionary<string, int>(dailyActivity.Count);
        foreach (var kv in dailyActivity)
        {
            dailyActivityDto[kv.Key.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)] = kv.Value;
        }

        return new AdvancedStatsDto
        {
            TotalTitles = totalTitles,
            CompletedTitles = completedTitles,
            CompletionRatePercent = completionRate,
            TotalHours = Math.Round(totalHours, 1, MidpointRounding.AwayFromZero),
            TotalMinutes = Math.Round(totalHours * 60, 1, MidpointRounding.AwayFromZero),
            TotalDays = Math.Round(totalDays, 1, MidpointRounding.AwayFromZero),
            GameHours = Math.Round(gameHours, 1, MidpointRounding.AwayFromZero),
            MovieHours = Math.Round(movieHours, 1, MidpointRounding.AwayFromZero),
            SeriesHours = Math.Round(seriesHours, 1, MidpointRounding.AwayFromZero),
            AnimeHours = Math.Round(animeHours, 1, MidpointRounding.AwayFromZero),
            BookHours = Math.Round(bookHours, 1, MidpointRounding.AwayFromZero),
            MangaHours = Math.Round(mangaHours, 1, MidpointRounding.AwayFromZero),
            TotalPagesRead = totalPagesRead,
            TotalChaptersRead = totalChaptersRead,
            TotalEpisodesWatched = totalEpisodesWatched,
            SeriesEpisodesWatched = seriesEpisodesWatched,
            AnimeEpisodesWatched = animeEpisodesWatched,
            AverageScore = averageScore,
            ScoreDistribution = scoreDistribution,
            AverageScoreByType = averageScoreByType,
            CurrentStreakDays = currentStreakDays,
            MonthlyCompletions = monthlyCompletions,
            TopGenres = topGenres,
            TopAuthors = FranchiseStatistics.CountAuthors(items, titles, onlyCompleted),
            TopGenresByType = topGenresByType,
            DailyActivity = dailyActivityDto,
        };
    }

    private static List<GenreStatDto> BuildTopGenres(Dictionary<string, int> counts, int totalOccurrences)
    {
        if (counts.Count == 0) return [];
        var pairs = new List<KeyValuePair<string, int>>(counts);
        pairs.Sort(static (a, b) =>
        {
            var cmp = b.Value.CompareTo(a.Value);
            return cmp != 0 ? cmp : string.Compare(a.Key, b.Key, StringComparison.Ordinal);
        });
        var take = Math.Min(10, pairs.Count);
        var list = new List<GenreStatDto>(take);
        for (var i = 0; i < take; i++)
        {
            var kv = pairs[i];
            list.Add(new GenreStatDto(
                kv.Key,
                kv.Value,
                totalOccurrences > 0 ? Math.Round((double)kv.Value / totalOccurrences * 100.0, 1, MidpointRounding.AwayFromZero) : 0.0));
        }
        return list;
    }

    internal static string GetMediaTypeName(MediaItem item) => item switch
    {
        VideoGame => "game",
        Book => "book",
        Manga => "manga",
        Movie movie => movie.IsAnime ? "anime" : "movie",
        TvShow show => show.IsAnime ? "anime" : "series",
        _ => "other",
    };

    internal static (int Pages, int Chapters, double Minutes) GetBookVolume(
        Book book, double bookPageMinutes, double mangaChapterMinutes)
    {
        var completed = book.Status == MediaStatus.Completed;
        var pages = completed && book.TotalPages > 0 ? book.TotalPages : book.CurrentPage;
        var chapters = completed && book.TotalChapters is > 0 ? book.TotalChapters.Value : book.CurrentChapter ?? 0;
        var volumes = completed && book.TotalVolumes is > 0 ? book.TotalVolumes.Value : book.CurrentVolume ?? 0;
        if (pages > 0) return (pages, chapters, pages * bookPageMinutes);
        if (chapters > 0) return (0, chapters, chapters * mangaChapterMinutes);
        if (volumes > 0) return (0, 0, volumes * 50.0);
        return completed && book.Format is not ("light_novel" or "web_novel")
            ? (300, 0, 300 * bookPageMinutes)
            : (0, 0, 0);
    }
}
