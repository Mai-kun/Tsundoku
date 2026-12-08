using System.Text.Json;

using MediaTracker.Server.Common.Json;

namespace MediaTracker.Server.Features.Media.GetMediaStats;

/// <summary>
/// Обратно-совместимый фасад жанровой нормализации над <see cref="GenreResolver"/>.
/// Контракт хранения изменился: возвращаются канонические латинские слаги
/// (<c>action</c>, <c>sci_fi</c>, ...), а не отображаемые имена — локализация жанров
/// живёт на клиенте. Неизвестные теги отбрасываются (и карантинятся резолвером):
/// в <c>Genres</c> попадают только распознанные слаги, независимо от языка источника.
/// </summary>
public static class GenreNormalizer
{
    /// <summary>Первый канонический слаг тега; пустая строка, если тег не распознан.</summary>
    public static string Normalize(string rawGenre)
    {
        if (string.IsNullOrWhiteSpace(rawGenre))
        {
            return string.Empty;
        }

        var slugs = GenreResolver.Resolve(rawGenre);
        return slugs.IsEmpty ? string.Empty : slugs[0];
    }

    /// <summary>
    /// True, когда тег — имя формата/типа медиа («Аниме», «Книга», «Манга», «Сериал»,
    /// «Игра» и т.п.), а не жанр: в <c>Genres</c> такие теги не попадают.
    /// </summary>
    public static bool IsMediaType(string? rawGenre)
    {
        if (string.IsNullOrWhiteSpace(rawGenre))
        {
            return false;
        }

        // Слаг формата вырезается из жанрового результата резолвером, поэтому
        // распознанный формат здесь отличаем через ResolveForFilter.
        var slugs = GenreResolver.ResolveForFilter(rawGenre);
        if (slugs.Length == 1 && GenreResolver.KindOf(slugs[0]) == "format")
        {
            return true;
        }

        // Слаги формата, которых нет в taxonomy (movie, сериал, игра...) — в ignored.
        return GenreResolver.IsIgnored(rawGenre);
    }

    /// <summary>True, когда тег распознан и даёт хотя бы один жанровый слаг.</summary>
    public static bool IsKnownGenre(string? rawGenre) => GenreResolver.IsKnownTag(rawGenre);

    /// <summary>
    /// True, когда тег резолвится в жанровый (не форматный) слаг — фильтр, отделяющий
    /// жанры от тегов при офлайн-импортах и чистках офлайн-дампов.
    /// </summary>
    public static bool IsPrimaryGenre(string? rawGenre) => GenreResolver.IsKnownTag(rawGenre);

    public static IEnumerable<string> ExtractGenres(string? genresRaw)
    {
        if (string.IsNullOrWhiteSpace(genresRaw)) yield break;
        var raw = genresRaw.Trim();
        if (raw.StartsWith('[') && raw.EndsWith(']'))
        {
            List<string>? list = null;
            try
            {
                list = JsonSerializer.Deserialize(raw, AppJsonSerializerContext.Default.ListString);
            }
            catch
            {
                // Fall back to delimiter-based splitting if not valid JSON
            }

            if (list != null)
            {
                foreach (var g in list)
                {
                    if (!string.IsNullOrWhiteSpace(g))
                    {
                        var trimmed = g.Trim().Trim('"', '\'');
                        if (!string.IsNullOrWhiteSpace(trimmed))
                        {
                            yield return trimmed;
                        }
                    }
                }
                yield break;
            }
        }

        var parts = raw.Split([',', ';'], StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        foreach (var part in parts)
        {
            var cleaned = part.Trim().Trim('[', ']', '"', '\'', ' ');
            if (!string.IsNullOrWhiteSpace(cleaned))
            {
                yield return cleaned;
            }
        }
    }

    /// <summary>
    /// Резолвит каждый тег в слаги (алиасы «один ко многим» разворачиваются полностью),
    /// отбрасывает нераспознанные и дубликаты, сохраняя порядок.
    /// </summary>
    public static IReadOnlyList<string> NormalizeList(IEnumerable<string>? rawGenres)
    {
        if (rawGenres is null)
        {
            return [];
        }

        List<string>? result = null;
        HashSet<string>? seen = null;
        foreach (var raw in rawGenres)
        {
            if (string.IsNullOrWhiteSpace(raw))
            {
                continue;
            }

            AddResolvedSlugs(GenreResolver.Resolve(raw), ref result, ref seen);
        }

        return result ?? [];
    }

    /// <summary>Normalizes saved user genres while retaining custom tags outside the taxonomy.</summary>
    public static IReadOnlyList<string> NormalizeLibraryGenres(IEnumerable<string> rawGenres)
    {
        var genres = new List<string>();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var raw in rawGenres)
        {
            if (string.IsNullOrWhiteSpace(raw)) continue;
            var tag = raw.Trim();
            var resolved = GenreResolver.Resolve(tag, recordQuarantine: false);
            if (resolved.IsEmpty && !IsMediaType(tag) && seen.Add(tag))
            {
                genres.Add(tag);
            }
            foreach (var slug in resolved)
            {
                if (seen.Add(slug)) genres.Add(slug);
            }
        }
        return genres;
    }

    public static string? StoreLibraryGenres(string? rawGenres)
    {
        var genres = NormalizeLibraryGenres(ExtractGenres(rawGenres));
        if (genres.Count == 0) return null;
        if (genres.All(tag => !GenreResolver.Resolve(tag, recordQuarantine: false).IsEmpty))
        {
            return string.Join(", ", genres);
        }
        return JsonSerializer.Serialize(genres.ToList(), AppJsonSerializerContext.Default.ListString);
    }

    internal static List<string>? NormalizeSpanList(string genresRaw)
    {
        if (string.IsNullOrWhiteSpace(genresRaw))
        {
            return null;
        }

        List<string>? result = null;
        HashSet<string>? seen = null;
        var span = genresRaw.AsSpan().Trim();
        if (span.IsEmpty)
        {
            return null;
        }

        if (span[0] == '[' && span[^1] == ']')
        {
            List<string>? parsed = null;
            try
            {
                parsed = JsonSerializer.Deserialize(genresRaw, AppJsonSerializerContext.Default.ListString);
            }
            catch
            {
                // Fall back to delimiter scanning
            }

            if (parsed is { Count: > 0 })
            {
                foreach (var g in parsed)
                {
                    if (string.IsNullOrWhiteSpace(g)) continue;
                    var trimmed = g.AsSpan().Trim().Trim(['"', '\'']);
                    if (!trimmed.IsEmpty)
                    {
                        AddResolvedSlugs(GenreResolver.Resolve(trimmed), ref result, ref seen);
                    }
                }
                return result;
            }
        }

        var start = 0;
        for (var i = 0; i <= span.Length; i++)
        {
            if (i == span.Length || span[i] is ',' or ';')
            {
                var part = span[start..i].Trim([' ', '[', ']', '"', '\'']);
                if (!part.IsEmpty)
                {
                    AddResolvedSlugs(GenreResolver.Resolve(part), ref result, ref seen);
                }
                start = i + 1;
            }
        }
        return result;
    }

    internal static IEnumerable<ReadOnlyMemory<char>> EnumerateGenreSpans(string genresRaw)
    {
        var span = genresRaw.AsSpan().Trim();
        if (span.IsEmpty)
        {
            return [];
        }

        if (span[0] == '[' && span[^1] == ']')
        {
            try
            {
                var list = JsonSerializer.Deserialize(genresRaw, AppJsonSerializerContext.Default.ListString);
                if (list is { Count: > 0 })
                {
                    var outList = new List<ReadOnlyMemory<char>>(list.Count);
                    foreach (var g in list)
                    {
                        if (string.IsNullOrWhiteSpace(g)) continue;
                        var trimmed = g.Trim().Trim('"', '\'');
                        if (!string.IsNullOrWhiteSpace(trimmed)) outList.Add(trimmed.AsMemory());
                    }
                    return outList;
                }
            }
            catch
            {
                // Fall back
            }
        }

        return SplitMemorySegments(genresRaw);
    }

    private static List<ReadOnlyMemory<char>> SplitMemorySegments(string raw)
    {
        var list = new List<ReadOnlyMemory<char>>(6);
        var mem = raw.AsMemory();
        var span = mem.Span;
        var start = 0;
        for (var i = 0; i <= span.Length; i++)
        {
            if (i == span.Length || span[i] is ',' or ';')
            {
                var seg = mem[start..i];
                var s = seg.Span;
                var l = 0;
                var r = s.Length - 1;
                while (l <= r && (char.IsWhiteSpace(s[l]) || s[l] is '[' or ']' or '"' or '\'')) l++;
                while (r >= l && (char.IsWhiteSpace(s[r]) || s[r] is '[' or ']' or '"' or '\'')) r--;
                if (l <= r) list.Add(seg[l..(r + 1)]);
                start = i + 1;
            }
        }
        return list;
    }

    private static void AddResolvedSlugs(
        global::System.Collections.Immutable.ImmutableArray<string> slugs,
        ref List<string>? result,
        ref HashSet<string>? seen)
    {
        if (slugs.IsEmpty) return;

        foreach (var slug in slugs)
        {
            result ??= new List<string>(4);
            if (seen is not null)
            {
                if (!seen.Add(slug)) continue;
            }
            else if (result.Contains(slug))
            {
                continue;
            }
            else if (result.Count >= 8)
            {
                seen = new HashSet<string>(result, StringComparer.OrdinalIgnoreCase) { slug };
            }

            result.Add(slug);
        }
    }

    /// <summary>Splits, resolves, dedupes and re-joins a genre list; null when nothing remains.</summary>
    public static string? NormalizeToCommaString(IEnumerable<string>? rawGenres)
    {
        var genres = NormalizeList(rawGenres);
        return genres.Count > 0 ? string.Join(", ", genres) : null;
    }

    public static string? NormalizeToCommaString(string? rawCommaSeparated)
    {
        if (string.IsNullOrWhiteSpace(rawCommaSeparated))
        {
            return null;
        }

        var genres = NormalizeSpanList(rawCommaSeparated);
        return genres is { Count: > 0 } ? string.Join(", ", genres) : null;
    }
}
