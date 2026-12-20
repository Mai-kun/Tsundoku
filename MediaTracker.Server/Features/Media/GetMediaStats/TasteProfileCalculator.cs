using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Features.Media.GetMediaStats;

/// <summary>
/// Pure calculator of the taste profile psychological analytics shown on the Stats "Taste Profile" tab.
/// Persona icon doubles as a stable identifier: the UI resolves titles, descriptions and traits via i18n.
/// </summary>
public static class TasteProfileCalculator
{
    public const string CacheKey = "stats:taste_profile";
    public const string CacheKeyCompleted = "stats:taste_profile:completed";
    public const string CacheKeyAll = "stats:taste_profile:all";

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

    private static readonly string[] EraKeys = ["pre-1980", "1980s", "1990s", "2000s", "2010s", "2020s"];

    public static TasteProfileDto Calculate(
        IReadOnlyCollection<MediaItem> items,
        AdvancedStatsDto advancedStats,
        double bookPageMinutes = 1.5,
        double mangaChapterMinutes = 6.0,
        bool onlyCompleted = true,
        IReadOnlyCollection<MediaItem>? countedTitles = null)
    {
        var titles = countedTitles ?? items;
        var (genreItems, allTrackedGenreItems) = BuildGenreIndices(titles, onlyCompleted);

        return new TasteProfileDto
        {
            Persona = BuildPersona(titles, advancedStats, genreItems, onlyCompleted),
            SunkCost = CalculateSunkCost(items, titles, advancedStats, bookPageMinutes, mangaChapterMinutes, onlyCompleted),
            Divergence = CalculateDivergence(titles, onlyCompleted),
            GenreParadox = BuildGenreParadox(allTrackedGenreItems),
            EraAffinity = BuildEraAffinity(titles, onlyCompleted),
            GenreRadar = BuildGenreRadar(genreItems),
            DropAnalytics = CalculateDropAnalytics(titles),
        };
    }

    private static (Dictionary<string, List<MediaItem>> ScopeItems, Dictionary<string, List<MediaItem>> AllTrackedItems)
        BuildGenreIndices(IReadOnlyCollection<MediaItem> items, bool onlyCompleted)
    {
        var allTracked = new Dictionary<string, List<MediaItem>>(StringComparer.OrdinalIgnoreCase);
        var scopeOnly = onlyCompleted ? new Dictionary<string, List<MediaItem>>(StringComparer.OrdinalIgnoreCase) : allTracked;

        foreach (var item in items)
        {
            if (item.Status == MediaStatus.Planned || string.IsNullOrWhiteSpace(item.Genres))
            {
                continue;
            }

            var isCompleted = item.Status == MediaStatus.Completed;
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var rawGenre in GenreNormalizer.EnumerateGenreSpans(item.Genres))
            {
                // Широкая статистика вкуса: поджанр засчитывается и своим слагом, и родителям
                // (киберпанк подпитывает sci_fi, махо-сёдзё — fantasy).
                foreach (var slug in GenreResolver.WithParents(GenreResolver.Resolve(rawGenre.Span)))
                {
                    if (!seen.Add(slug)) continue;
                    if (!allTracked.TryGetValue(slug, out var trackedAll))
                    {
                        trackedAll = [];
                        allTracked[slug] = trackedAll;
                    }
                    trackedAll.Add(item);

                    if (onlyCompleted && isCompleted)
                    {
                        if (!scopeOnly.TryGetValue(slug, out var trackedCompleted))
                        {
                            trackedCompleted = [];
                            scopeOnly[slug] = trackedCompleted;
                        }
                        trackedCompleted.Add(item);
                    }
                }
            }
        }

        return (scopeOnly, allTracked);
    }

    /// <summary>"Lost time syndrome": hours sunk into titles rated ≤5 or dropped outright.</summary>
    private static SunkCostDto CalculateSunkCost(
        IReadOnlyCollection<MediaItem> items,
        IReadOnlyCollection<MediaItem> titles,
        AdvancedStatsDto advancedStats,
        double bookPageMinutes,
        double mangaChapterMinutes,
        bool onlyCompleted)
    {
        var breakdown = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
        double lowScoreHours = 0;
        var lowScoreCount = titles.Count(item => IsLowScoreOrDropped(item, onlyCompleted));

        foreach (var item in items)
        {
            if (!IsLowScoreOrDropped(item, onlyCompleted)) continue;
            var hours = CalculateItemHours(item, bookPageMinutes, mangaChapterMinutes, onlyCompleted);
            if (hours > 0)
            {
                lowScoreHours += hours;
                var type = AdvancedStatsCalculator.GetMediaTypeName(item);
                breakdown[type] = breakdown.GetValueOrDefault(type) + hours;
            }
        }

        var percentage = advancedStats.TotalHours > 0
            ? Math.Round(lowScoreHours / advancedStats.TotalHours * 100.0, 1, MidpointRounding.AwayFromZero)
            : 0.0;

        var roundedBreakdown = new Dictionary<string, double>(breakdown.Count, StringComparer.OrdinalIgnoreCase);
        foreach (var kv in breakdown)
        {
            if (kv.Value > 0) roundedBreakdown[kv.Key] = Math.Round(kv.Value, 1, MidpointRounding.AwayFromZero);
        }

        return new SunkCostDto(
            Math.Round(lowScoreHours, 1, MidpointRounding.AwayFromZero),
            percentage,
            lowScoreCount,
            roundedBreakdown);
    }

    private static bool IsLowScoreOrDropped(MediaItem item, bool onlyCompleted) =>
        onlyCompleted
            ? item.Status == MediaStatus.Completed && item.Score is <= 5
            : (item.Score is <= 5 && item.Status != MediaStatus.Planned) || item.Status == MediaStatus.Dropped;

    // Mirrors the AdvancedStatsCalculator hour formulas so the sunk cost share is consistent with
    // the totals shown on the "Summary" tab: games (raw hours unless planned), movies (duration with
    // a 90-minute fallback once completed), shows (watched episodes × episode duration, 24/45-minute
    // fallbacks), books (pages × page minutes) and manga (chapters × chapter minutes / volume ≈ 50 min).
    private static double CalculateItemHours(MediaItem item, double bookPageMinutes, double mangaChapterMinutes, bool onlyCompleted) => item switch
    {
        VideoGame game => (onlyCompleted ? game.Status == MediaStatus.Completed : game.Status != MediaStatus.Planned) ? game.HoursPlayed ?? 0 : 0,
        Movie movie => (onlyCompleted ? movie.Status == MediaStatus.Completed : movie.Status != MediaStatus.Planned)
            ? (movie.DurationMinutes > 0 ? movie.DurationMinutes : (movie.Status == MediaStatus.Completed ? 90 : 0)) / 60.0
            : 0,
        TvShow show => CalculateShowHours(show, onlyCompleted),
        Book book => (onlyCompleted ? book.Status == MediaStatus.Completed : book.Status != MediaStatus.Planned)
            ? AdvancedStatsCalculator.GetBookVolume(book, bookPageMinutes, mangaChapterMinutes).Minutes / 60.0
            : 0,
        Manga manga => CalculateMangaChapters(manga, mangaChapterMinutes, onlyCompleted),
        _ => 0,
    };

    private static double CalculateShowHours(TvShow show, bool onlyCompleted)
    {
        if (onlyCompleted && show.Status != MediaStatus.Completed)
        {
            return 0;
        }

        var episodesWatched = show.Status == MediaStatus.Planned ? 0 : show.TotalEpisodesWatched;
        if (show.Status == MediaStatus.Completed && episodesWatched == 0)
        {
            episodesWatched = show.TotalEpisodesCount;
        }

        var duration = show.EpisodeDurationMinutes is > 0 ? show.EpisodeDurationMinutes.Value : show.IsAnime ? 24 : 45;
        return episodesWatched * duration / 60.0;
    }

    private static double CalculateMangaChapters(Manga manga, double mangaChapterMinutes, bool onlyCompleted)
    {
        if (onlyCompleted ? manga.Status != MediaStatus.Completed : manga.Status == MediaStatus.Planned)
        {
            return 0;
        }

        if (manga.Status == MediaStatus.Completed)
        {
            return manga.TotalChapters is > 0
                ? manga.TotalChapters.Value * mangaChapterMinutes / 60.0
                : manga.TotalVolumes is > 0 ? manga.TotalVolumes.Value * 50.0 / 60.0 : 0;
        }

        return manga.CurrentChapter > 0
            ? manga.CurrentChapter * mangaChapterMinutes / 60.0
            : manga.CurrentVolume > 0 ? manga.CurrentVolume * 50.0 / 60.0 : 0;
    }

    /// <summary>"Me against the world": the biggest positive and negative gaps between the user's score and the world rating.</summary>
    private static CriticalDivergenceDto CalculateDivergence(IReadOnlyCollection<MediaItem> items, bool onlyCompleted)
    {
        MediaItem? bestGem = null;
        double bestGemDelta = double.NegativeInfinity;
        MediaItem? bestDisappointment = null;
        double bestDisappointmentGap = double.NegativeInfinity;

        foreach (var item in items)
        {
            if (item.Score is not >= 1 || item.ExternalRating is not > 0) continue;
            if (onlyCompleted ? item.Status != MediaStatus.Completed : item.Status == MediaStatus.Planned) continue;

            var userScore = (double)item.Score.Value;
            var worldRating = item.ExternalRating.Value;
            var delta = Math.Round(userScore - worldRating, 1, MidpointRounding.AwayFromZero);

            // Hidden gem: my score is higher than the world's by a full point and mine deserved it (8+).
            if (userScore >= 8 && delta >= 1.0 && delta > bestGemDelta)
            {
                bestGemDelta = delta;
                bestGem = item;
            }

            // Disappointment: the world loved it (7.5+), I couldn't stand it (5 or lower).
            var gap = worldRating - userScore;
            if (worldRating >= 7.5 && userScore <= 5 && gap > bestDisappointmentGap)
            {
                bestDisappointmentGap = gap;
                bestDisappointment = item;
            }
        }

        var gem = bestGem is not null
            ? ToDivergenceItem(bestGem, bestGem.Score!.Value, bestGem.ExternalRating!.Value, bestGemDelta)
            : null;
        var disappointment = bestDisappointment is not null
            ? ToDivergenceItem(
                bestDisappointment,
                bestDisappointment.Score!.Value,
                bestDisappointment.ExternalRating!.Value,
                Math.Round(bestDisappointment.Score.Value - bestDisappointment.ExternalRating.Value, 1, MidpointRounding.AwayFromZero))
            : null;

        return new CriticalDivergenceDto(gem, disappointment);
    }

    private static DivergenceItemDto ToDivergenceItem(MediaItem item, double userScore, double worldRating, double delta) => new(
        item.Id,
        item.Title,
        AdvancedStatsCalculator.GetMediaTypeName(item),
        item.CoverUrl,
        Math.Round(userScore, 1, MidpointRounding.AwayFromZero),
        Math.Round(worldRating, 1, MidpointRounding.AwayFromZero),
        delta);

    /// <summary>"Genre paradox": where the user finishes nearly everything and where they abandon ship.</summary>
    private static List<GenreCompletionStatDto> BuildGenreParadox(Dictionary<string, List<MediaItem>> genreItems)
    {
        var raw = new List<(string Genre, int TrackedCount, int Completed, int Dropped)>(genreItems.Count);
        var multiCount = 0;

        foreach (var kv in genreItems)
        {
            var trackedCount = 0;
            var completed = 0;
            var dropped = 0;
            foreach (var item in kv.Value)
            {
                if (item.Status == MediaStatus.Planned) continue;
                trackedCount++;
                if (item.Status == MediaStatus.Completed) completed++;
                else if (item.Status == MediaStatus.Dropped) dropped++;
            }
            if (trackedCount >= 1)
            {
                if (trackedCount >= 2) multiCount++;
                raw.Add((kv.Key, trackedCount, completed, dropped));
            }
        }

        raw.Sort(static (a, b) =>
        {
            var cmp = b.TrackedCount.CompareTo(a.TrackedCount);
            return cmp != 0 ? cmp : string.Compare(a.Genre, b.Genre, StringComparison.OrdinalIgnoreCase);
        });

        var requireMultiple = multiCount >= 2;
        var result = new List<GenreCompletionStatDto>(6);
        foreach (var x in raw)
        {
            if (requireMultiple && x.TrackedCount < 2) continue;
            result.Add(new GenreCompletionStatDto(
                x.Genre,
                x.TrackedCount,
                x.Completed,
                x.Dropped,
                Math.Round((double)x.Completed / x.TrackedCount * 100.0, 1, MidpointRounding.AwayFromZero),
                Math.Round((double)x.Dropped / x.TrackedCount * 100.0, 1, MidpointRounding.AwayFromZero)));
            if (result.Count == 6) break;
        }
        return result;
    }

    /// <summary>"Golden era": decades of the user's favorite titles (rated 8+ or completed).</summary>
    private static List<EraAffinityStatDto> BuildEraAffinity(IReadOnlyCollection<MediaItem> items, bool onlyCompleted)
    {
        var counts = new Dictionary<string, int>(6, StringComparer.OrdinalIgnoreCase);
        var total = 0;
        foreach (var item in items)
        {
            var isFav = onlyCompleted
                ? item.Status == MediaStatus.Completed
                : (item.Status == MediaStatus.Completed || (item.Status != MediaStatus.Planned && item.Score >= 8));
            if (!isFav) continue;

            var era = GetEra(ExtractYear(item));
            if (era is null) continue;

            counts[era] = counts.GetValueOrDefault(era) + 1;
            total++;
        }

        var result = new List<EraAffinityStatDto>(EraKeys.Length);
        foreach (var key in EraKeys)
        {
            if (counts.TryGetValue(key, out var count))
            {
                result.Add(new EraAffinityStatDto(
                    key,
                    count,
                    total > 0 ? Math.Round(count / (double)total * 100.0, 1, MidpointRounding.AwayFromZero) : 0.0));
            }
        }
        return result;
    }

    private static int? ExtractYear(MediaItem item)
    {
        if (item.ReleaseYear is > 0)
        {
            return item.ReleaseYear.Value;
        }

        if (item.ReleaseDate.HasValue)
        {
            return item.ReleaseDate.Value.Year;
        }

        if (item.FinishedAt.HasValue)
        {
            return item.FinishedAt.Value.Year;
        }

        if (item.CreatedAt != default)
        {
            return item.CreatedAt.Year;
        }

        return null;
    }

    private static string? GetEra(int? year) => year switch
    {
        null => null,
        < 1980 => "pre-1980",
        < 1990 => "1980s",
        < 2000 => "1990s",
        < 2010 => "2000s",
        < 2020 => "2010s",
        _ => "2020s",
    };

    /// <summary>Taste radar: the six dominant genres with a normalized volume share and the average personal score.</summary>
    private static List<RadarAxisDto> BuildGenreRadar(Dictionary<string, List<MediaItem>> genreItems)
    {
        if (genreItems.Count == 0) return [];

        var ranked = new List<KeyValuePair<string, List<MediaItem>>>(genreItems);
        ranked.Sort(static (a, b) =>
        {
            var cmp = b.Value.Count.CompareTo(a.Value.Count);
            return cmp != 0 ? cmp : string.Compare(a.Key, b.Key, StringComparison.OrdinalIgnoreCase);
        });

        var take = Math.Min(6, ranked.Count);
        var maxCount = ranked[0].Value.Count;
        var result = new List<RadarAxisDto>(take);
        for (var i = 0; i < take; i++)
        {
            var kv = ranked[i];
            result.Add(new RadarAxisDto(
                kv.Key,
                maxCount > 0 ? Math.Round(kv.Value.Count / (double)maxCount * 100.0, 1, MidpointRounding.AwayFromZero) : 0.0,
                CalculateAverageScore(kv.Value)));
        }
        return result;
    }

    private static double CalculateAverageScore(List<MediaItem> items)
    {
        var sum = 0;
        var count = 0;
        foreach (var item in items)
        {
            if (item.Score is >= 1 and var score)
            {
                sum += score;
                count++;
            }
        }
        return count > 0
            ? Math.Round((double)sum / count, 1, MidpointRounding.AwayFromZero)
            : 0.0;
    }

    private static TastePersonaDto BuildPersona(
        IReadOnlyCollection<MediaItem> items,
        AdvancedStatsDto advancedStats,
        Dictionary<string, List<MediaItem>> genreItems,
        bool onlyCompleted)
    {
        var activeTypeSet = new HashSet<string>(6, StringComparer.OrdinalIgnoreCase);
        var mangaCount = 0;
        var animeCount = 0;
        var bookCount = 0;
        var movieCount = 0;
        var seriesCount = 0;

        foreach (var item in items)
        {
            if (onlyCompleted ? item.Status != MediaStatus.Completed : item.Status == MediaStatus.Planned)
                continue;

            var typeName = AdvancedStatsCalculator.GetMediaTypeName(item);
            if (typeName != "other") activeTypeSet.Add(typeName);

            switch (item)
            {
                case Manga: mangaCount++; break;
                case Book: bookCount++; break;
                case Movie m:
                    if (m.IsAnime) animeCount++;
                    else movieCount++;
                    break;
                case TvShow s:
                    if (s.IsAnime) animeCount++;
                    else seriesCount++;
                    break;
            }
        }

        var activeTypes = activeTypeSet.Count;
        var scoredCount = 0;
        if (advancedStats.ScoreDistribution is { } dist)
        {
            foreach (var v in dist.Values) scoredCount += v;
        }
        var totalHours = advancedStats.TotalHours;

        // Genre-agnostic type counts already computed in single pass above.
        // 1. Rating Extremes (Score psychology)
        if (scoredCount >= 10 && advancedStats.AverageScore <= 6.5)
        {
            return new TastePersonaDto(
                "Strict Critic",
                "You hold your library to sky-high standards: few titles manage to impress you, and even the world's favorites earn a skeptical squint.",
                "critic",
                ["high_standards", "honest_reviews", "uncompromising_taste"]);
        }

        if (scoredCount >= 10 && advancedStats.AverageScore >= 8.5)
        {
            return new TastePersonaDto(
                "Generous Enthusiast",
                "You fall in love with stories whole-heartedly and hand out top scores with infectious joy. Media is a source of pure delight.",
                "enthusiast",
                ["pure_enthusiasm", "generous_marks", "open_heart"]);
        }

        // 2. Discipline Extremes (Completion discipline)
        if (advancedStats.TotalTitles >= 20 && advancedStats.CompletionRatePercent >= 80.0)
        {
            return new TastePersonaDto(
                "Perfectionist Completer",
                "You never leave a story half-read: if you start something, you finish it. Dropping a title is a defeat you almost never allow yourself.",
                "perfectionist",
                ["finisher", "no_dnf", "iron_focus"]);
        }

        if (advancedStats.TotalTitles >= 50 && advancedStats.CompletionRatePercent <= 25.0)
        {
            return new TastePersonaDto(
                "Tsundoku Master",
                "The thrill of discovery outpaces the clock: your backlog is a grand treasury of endless possibilities waiting to be explored.",
                "tsundoku_master",
                ["infinite_backlog", "treasure_hunter", "dreamer"]);
        }

        // 3. Format Dominance (Specific media types)
        var isMangaDominant = (totalHours > 0 && advancedStats.MangaHours > totalHours * 0.4)
            || (mangaCount > 0 && advancedStats.MangaChaptersRead >= 100)
            || (mangaCount >= 15 && mangaCount >= animeCount * 2);

        if (isMangaDominant)
        {
            return new TastePersonaDto(
                "Manga Digger",
                "Ink, panels, and dynamic pacing define your media life. You devour hundreds of chapters in a single sitting and live for weekly cliffhangers.",
                "manga_reader",
                ["chapter_hunter", "manhwa_connoisseur", "visual_pacing"]);
        }

        if (totalHours > 0 && advancedStats.AnimeHours > totalHours * 0.4 && animeCount >= 15)
        {
            return new TastePersonaDto(
                "Anime Cinephile",
                "Anime claims the crown in your free time: you track visionary directors, celebrate sakuga animation, and recognize favorite voice actors instantly.",
                "otaku",
                ["anime_focus", "studio_connoisseur", "sakuga_lover"]);
        }

        if (totalHours > 0 && advancedStats.GameHours > totalHours * 0.4 && advancedStats.GameHours >= 50.0)
        {
            return new TastePersonaDto(
                "Hardcore Gamer",
                "Interactive experiences trump passive watching every time. You dive into complex mechanics and spend dozens of hours exploring virtual worlds.",
                "gamer",
                ["deep_immersion", "mechanics_master", "interactive_focus"]);
        }

        if ((bookCount > 0 && advancedStats.BookChaptersRead >= 100)
            || (totalHours > 0 && (advancedStats.BookHours > totalHours * 0.4
                || (advancedStats.TotalPagesRead >= 1000 && bookCount >= 5))))
        {
            return new TastePersonaDto(
                "Literary Bookworm",
                "You revere the written word, deep character monologues, and narrative depth. Amidst rapid-fire media, you stay true to great literature.",
                "bookworm",
                ["power_of_prose", "mindful_reading", "rich_imagination"]);
        }

        if (totalHours > 0 && advancedStats.MovieHours > totalHours * 0.4 && movieCount >= 15)
        {
            return new TastePersonaDto(
                "Cinephile Connoisseur",
                "Cinema is the purest stage for your dramatic sensibilities. You appreciate framing, lighting, and directorial vision in focused feature films.",
                "cinephile",
                ["visual_language", "auteur_cinema", "directorial_style"]);
        }

        if (totalHours > 0 && (advancedStats.SeriesHours > totalHours * 0.4 || advancedStats.SeriesEpisodesWatched >= 50) && seriesCount >= 5)
        {
            return new TastePersonaDto(
                "Serial Binger",
                "You love sprawling narrative arcs that unfold across multiple seasons. The 'Next Episode' prompt is an irresistible reflex.",
                "serial_binger",
                ["season_binger", "complex_plotlines", "serial_enthusiast"]);
        }

        // 4. Genre Atmosphere Dominance
        var totalGenreOccurrences = genreItems.Values.Sum(v => v.Count);
        if (totalGenreOccurrences >= 5)
        {
            var darkCount = genreItems
                .Where(kv => kv.Key is "psychological" or "seinen" or "mystery" or "dark_fantasy" or "philosophical")
                .Sum(kv => kv.Value.Count);
            if ((double)darkCount / totalGenreOccurrences >= 0.25)
            {
                return new TastePersonaDto(
                    "Seinen Philosopher",
                    "You gravitate toward psychological tension, morally grey antiheroes, and dark suspense, exploring the shadows of the human condition.",
                    "dark_philosopher",
                    ["grim_realism", "psychological_depth", "philosophical_nuance"]);
            }

            var cozyCount = genreItems
                .Where(kv => kv.Key is "slice_of_life" or "comedy" or "romance")
                .Sum(kv => kv.Value.Count);
            if ((double)cozyCount / totalGenreOccurrences >= 0.30)
            {
                return new TastePersonaDto(
                    "Cozy Hedonist",
                    "Slice of life, warm humor, and gentle romance are your sanctuary. You cherish comforting atmospheres and heartwarming tales.",
                    "cozy_hedonist",
                    ["cozy_vibes", "warmhearted_tales", "stress_free_comfort"]);
            }

            var actionCount = genreItems
                .Where(kv => kv.Key is "action" or "shounen" or "thriller")
                .Sum(kv => kv.Value.Count);
            if ((double)actionCount / totalGenreOccurrences >= 0.30)
            {
                return new TastePersonaDto(
                    "Action Junkie",
                    "You live for breathtaking spectacles, pulsing adrenaline, and climactic showdowns where stakes and tempo are pushed to the limit.",
                    "action_junkie",
                    ["high_tempo", "kinetic_spectacle", "fighting_spirit"]);
            }

            var sciFiCount = genreItems
                .Where(kv => kv.Key is "sci_fi" or "cyberpunk")
                .Sum(kv => kv.Value.Count);
            if ((double)sciFiCount / totalGenreOccurrences >= 0.25)
            {
                return new TastePersonaDto(
                    "Futurist Visionary",
                    "Science fiction and cyberpunk lead your collection: you gravitate to worlds where future technology and human nature collide.",
                    "visionary",
                    ["future_genres", "tech_and_space", "expansive_horizons"]);
            }
        }

        // 5. Broad Media Omnivore
        if (activeTypes >= 3 && advancedStats.TotalTitles >= 15)
        {
            return new TastePersonaDto(
                "Cultural Omnivore",
                "You taste everything the culture industry serves: games, cinema, series, books, and manga share your time in harmonic balance.",
                "omnivore",
                ["all_formats", "no_genre_limits", "eclectic_appetite"]);
        }

        // 6. Base / Default
        return new TastePersonaDto(
            "Thoughtful Archivist",
            "You move at your own pace: slower, deeper, without chasing trends. Your library grows drop by drop, chosen mindfully.",
            "archivist",
            ["mindful_pace", "depth_over_speed", "intentional_curation"]);
    }

    private static DropAnalyticsDto CalculateDropAnalytics(IReadOnlyCollection<MediaItem> items)
    {
        var droppedCount = 0;
        var earlyCount = 0;
        var midCount = 0;
        var lateCount = 0;
        double progressSum = 0;
        Dictionary<string, int>? reasonCounts = null;

        foreach (var item in items)
        {
            if (item.Status != MediaStatus.Dropped) continue;
            droppedCount++;

            if (CalculateItemProgressPercent(item) is { } progress)
            {
                progressSum += progress;
                if (progress < 20.0) earlyCount++;
                else if (progress <= 70.0) midCount++;
                else lateCount++;
            }

            var reason = string.IsNullOrWhiteSpace(item.DropReason) ? "unspecified" : item.DropReason.Trim();
            reasonCounts ??= new Dictionary<string, int>(StringComparer.Ordinal);
            reasonCounts[reason] = reasonCounts.GetValueOrDefault(reason) + 1;
        }

        if (droppedCount == 0)
        {
            return new DropAnalyticsDto(
                TotalDropped: 0,
                AverageDropProgressPercent: 0.0,
                EarlyDropCount: 0,
                MidDropCount: 0,
                LateDropCount: 0,
                TopReasons: []);
        }

        var measured = earlyCount + midCount + lateCount;
        var avgProgress = measured == 0 ? 0 : Math.Round(progressSum / measured, 1, MidpointRounding.AwayFromZero);
        var topReasons = new List<DropReasonStatDto>(reasonCounts!.Count);
        foreach (var kv in reasonCounts)
        {
            var percentage = Math.Round((double)kv.Value / droppedCount * 100.0, 1, MidpointRounding.AwayFromZero);
            topReasons.Add(new DropReasonStatDto(kv.Key, kv.Value, percentage));
        }
        topReasons.Sort(static (a, b) =>
        {
            var cmp = b.Count.CompareTo(a.Count);
            return cmp != 0 ? cmp : string.Compare(a.Reason, b.Reason, StringComparison.OrdinalIgnoreCase);
        });

        return new DropAnalyticsDto(
            TotalDropped: droppedCount,
            AverageDropProgressPercent: avgProgress,
            EarlyDropCount: earlyCount,
            MidDropCount: midCount,
            LateDropCount: lateCount,
            TopReasons: topReasons);
    }

    private static double? CalculateItemProgressPercent(MediaItem item) => item switch
    {
        Book { Format: "light_novel" or "web_novel" } novel =>
            Percent(novel.CurrentChapter, novel.TotalChapters),
        Book book => Percent(book.CurrentPage, book.TotalPages),
        Manga manga => Percent(manga.CurrentChapter, manga.TotalChapters),
        TvShow show when show.Seasons.All(season => season.TotalEpisodes > 0) =>
            Percent(show.TotalEpisodesWatched, show.TotalEpisodesCount),
        _ => null,
    };

    private static double? Percent(int? current, int? total) =>
        current is { } value && total is > 0
            ? Math.Clamp((double)value / total.Value * 100.0, 0.0, 100.0)
            : null;
}
