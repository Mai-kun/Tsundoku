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

            foreach (var slug in GenreResolver.Resolve(raw))
            {
                seen ??= new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                if (!seen.Add(slug))
                {
                    continue;
                }

                result ??= [];
                result.Add(slug);
            }
        }

        return result ?? [];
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

        return NormalizeToCommaString(ExtractGenres(rawCommaSeparated));
    }
}
