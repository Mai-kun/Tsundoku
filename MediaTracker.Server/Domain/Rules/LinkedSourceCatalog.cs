using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;

namespace MediaTracker.Server.Domain.Rules;

/// <summary>One external source bound to a media item.</summary>
public sealed record LinkedSourceDto(
    string Source,
    string ExternalId,
    string? Url,
    bool IsPrimary,
    string? Title,
    List<string>? ProvidedFields);

/// <summary>Payload of POST /api/media/{id}/linked-sources.</summary>
public sealed record LinkSourceRequest(
    string Source,
    string ExternalId,
    string? Url,
    string? Title,
    List<string>? ProvidedFields,
    bool? IsPrimary);

/// <summary>
/// Parses, seeds and mutates the <c>LinkedSourcesJson</c> blob of a <see cref="MediaItem"/>.
/// The stored shape is a JSON array of <see cref="LinkedSourceDto"/>; an empty blob seeds itself
/// from the item's own ExternalSource/ExternalId so the panel is never blank for existing rows.
/// </summary>
public static class LinkedSourceCatalog
{
    private static string NormalizeKey(string source) => source.Trim().ToLowerInvariant();

    public static List<LinkedSourceDto> Parse(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return [];
        try
        {
            var parsed = JsonSerializer.Deserialize(json, AppJsonSerializerContext.Default.ListLinkedSourceDto);
            return parsed is null ? [] : [.. parsed];
        }
        catch (JsonException)
        {
            return [];
        }
    }

    public static string Serialize(IReadOnlyList<LinkedSourceDto> sources) =>
        JsonSerializer.Serialize(new List<LinkedSourceDto>(sources), AppJsonSerializerContext.Default.ListLinkedSourceDto);

    /// <summary>
    /// The item's sources, seeded with its own primary source when the blob is empty. The stored
    /// <c>IsPrimary</c> flag is authoritative: the crown decides the left "Источник данных" field,
    /// so forcing it onto <c>ExternalSource</c> every read made a user-switched primary impossible.
    /// Legacy blobs with no flag fall back to the item's own source, then to the first row. The
    /// primary row's field list is recomputed from what the entity actually holds.
    /// </summary>
    public static List<LinkedSourceDto> GetFor(MediaItem item)
    {
        var list = Parse(item.LinkedSourcesJson);
        if (list.Count == 0 && !string.IsNullOrWhiteSpace(item.ExternalSource))
        {
            list.Add(new LinkedSourceDto(
                item.ExternalSource,
                item.ExternalId ?? string.Empty,
                BuildSourcePageUrl(item.ExternalSource, item.ExternalId, item),
                true,
                item.Title,
                null));
        }

        if (list.Count > 0)
        {
            var primaryIndex = list.FindIndex(source => source.IsPrimary);
            if (primaryIndex < 0)
            {
                var ownKey = NormalizeSourceKey(item.ExternalSource);
                primaryIndex = ownKey.Length > 0
                    ? list.FindIndex(source => NormalizeSourceKey(source.Source) == ownKey)
                    : -1;
                if (primaryIndex < 0)
                {
                    primaryIndex = 0;
                }
            }

            for (var i = 0; i < list.Count; i++)
            {
                var isPrimary = i == primaryIndex;
                var normalizedId = NormalizeExternalId(list[i].Source, list[i].ExternalId);
                var resolvedUrl = ShouldRebuildPageUrl(list[i].Source)
                    ? BuildSourcePageUrl(list[i].Source, normalizedId, item) ?? list[i].Url
                    : (!string.IsNullOrWhiteSpace(list[i].Url)
                        ? list[i].Url
                        : BuildSourcePageUrl(list[i].Source, normalizedId, item));

                list[i] = list[i] with
                {
                    ExternalId = normalizedId,
                    IsPrimary = isPrimary,
                    Url = resolvedUrl,
                    ProvidedFields = isPrimary ? CollectItemFields(item) : list[i].ProvidedFields,
                };
            }
        }

        AddRatingOnlySources(item, list);
        return list;
    }

    /// <summary>
    /// A source that only contributed a score never reaches <see cref="AppendFromExternal"/> with an
    /// external id, so it used to vanish from the panel. Any stored rating whose source is missing
    /// (or is present without the tag) gets a "Рейтинг" row, keeping the provenance honest.
    /// </summary>
    private static void AddRatingOnlySources(MediaItem item, List<LinkedSourceDto> list)
    {
        foreach (var rating in MediaMetadataApplier.ReadStoredRatings(item.ExternalRatingsJson))
        {
            if (string.IsNullOrWhiteSpace(rating.Source))
            {
                continue;
            }

            var key = NormalizeSourceKey(rating.Source);
            var index = list.FindIndex(source => NormalizeSourceKey(source.Source) == key);
            if (index >= 0)
            {
                var row = list[index];
                if (row.ProvidedFields?.Contains("Рейтинг", StringComparer.OrdinalIgnoreCase) == true)
                {
                    continue;
                }

                list[index] = row with { ProvidedFields = MergeFields(row.ProvidedFields, ["Рейтинг"]) };
                continue;
            }

            list.Add(new LinkedSourceDto(rating.Source, string.Empty, null, false, null, ["Рейтинг"]));
        }

        if (item.ExternalRating is > 0 && !string.IsNullOrWhiteSpace(item.ExternalSource))
        {
            var key = NormalizeSourceKey(item.ExternalSource);
            var index = list.FindIndex(source => NormalizeSourceKey(source.Source) == key);
            if (index >= 0)
            {
                var row = list[index];
                if (row.ProvidedFields?.Contains("Рейтинг", StringComparer.OrdinalIgnoreCase) != true)
                {
                    list[index] = row with { ProvidedFields = MergeFields(row.ProvidedFields, ["Рейтинг"]) };
                }
            }
            else
            {
                list.Add(new LinkedSourceDto(item.ExternalSource, item.ExternalId ?? string.Empty, null, false, null, ["Рейтинг"]));
            }
        }
    }

    /// <summary>Alias-tolerant comparison: blobs store display names ("MangaLib"), the row may carry the provider id.</summary>
    private static string NormalizeSourceKey(string? source) =>
        string.IsNullOrWhiteSpace(source) ? string.Empty : MediaMerger.NormalizeSourceKey(source);

    private static bool ShouldRebuildPageUrl(string? source)
    {
        var key = NormalizeSourceKey(source);
        return key.Contains("shikimori", StringComparison.OrdinalIgnoreCase)
            || key.Contains("animelib", StringComparison.OrdinalIgnoreCase);
    }

    public static string NormalizeExternalId(string? source, string? externalId)
    {
        var trimmed = externalId?.Trim() ?? string.Empty;
        if (trimmed.Length == 0 || string.IsNullOrWhiteSpace(source))
        {
            return trimmed;
        }

        var key = MediaMerger.NormalizeSourceKey(source);
        if (key == "anilist"
            && Infrastructure.ExternalApis.Providers.AniList.AniListMetadataProvider.TryParseAniListId(trimmed, out var aniId))
        {
            return aniId.ToString();
        }

        if (key == "mangaupdates")
        {
            return Infrastructure.ExternalApis.Providers.MangaUpdates.MangaUpdatesMetadataProvider.NormalizeSeriesId(trimmed);
        }

        if (!Uri.TryCreate(trimmed, UriKind.Absolute, out var uri))
        {
            return trimmed;
        }

        var segments = uri.AbsolutePath.Trim('/').Split('/', StringSplitOptions.RemoveEmptyEntries);
        if (segments.Length == 0)
        {
            return trimmed;
        }

        if (key is "mangalib" or "ranobelib" or "animelib" or "slashlib" or "hentailib" or "sociallib"
            || source.Contains("lib", StringComparison.OrdinalIgnoreCase))
        {
            var idx = Array.FindIndex(segments, s =>
                !s.Equals("ru", StringComparison.OrdinalIgnoreCase)
                && !s.Equals("manga", StringComparison.OrdinalIgnoreCase)
                && !s.Equals("anime", StringComparison.OrdinalIgnoreCase)
                && !s.Equals("ranobe", StringComparison.OrdinalIgnoreCase));
            if (idx >= 0) return segments[idx];
        }

        if (key is "shikimori" or "mal" or "kitsu" or "tmdb" or "mangadex" or "imdb" or "kinopoisk" or "rawg" or "igdb" or "livelib")
        {
            return segments.LastOrDefault(s => !string.IsNullOrWhiteSpace(s)) ?? trimmed;
        }

        if (key == "steam")
        {
            var appIdx = Array.FindIndex(segments, s => s.Equals("app", StringComparison.OrdinalIgnoreCase));
            if (appIdx >= 0 && appIdx + 1 < segments.Length) return segments[appIdx + 1];
        }

        return trimmed;
    }

    /// <summary>
    /// Resolves the canonical web page URL for a bound source record. Dynamic mirror hosts
    /// (Shikimori, AnimeLib) are rebuilt on read; every other source falls back here when no stored
    /// URL exists so legacy rows still show external links.
    /// </summary>
    public static string? BuildSourcePageUrl(string? source, string? externalId, MediaItem item)
    {
        if (string.IsNullOrWhiteSpace(source) || string.IsNullOrWhiteSpace(externalId))
        {
            return null;
        }

        var cleanId = NormalizeExternalId(source, externalId);
        if (string.IsNullOrWhiteSpace(cleanId))
        {
            return null;
        }

        var key = MediaMerger.NormalizeSourceKey(source);
        var rawSource = source.Trim().ToLowerInvariant();
        var isAnime = item is TvShow { IsAnime: true } or Movie { IsAnime: true };
        var encodedId = Uri.EscapeDataString(cleanId);

        if (rawSource.Contains("livelib", StringComparison.Ordinal) || key == "livelib")
        {
            // The numeric book id resolves to the full slug on the site itself.
            return $"https://www.livelib.ru/book/{encodedId}";
        }

        if (rawSource.Contains("shikimori", StringComparison.Ordinal) || key == "shikimori")
        {
            var section = isAnime ? "animes" : "mangas";
            return $"https://{ShikimoriMirrors.ActiveDomain}/{section}/{encodedId}";
        }

        if (rawSource.Contains("animelib", StringComparison.Ordinal))
        {
            return BuildAnimelibUrl(cleanId);
        }

        if (rawSource.Contains("mangalib", StringComparison.Ordinal))
        {
            return $"https://mangalib.me/ru/manga/{encodedId}";
        }

        if (rawSource.Contains("ranobelib", StringComparison.Ordinal))
        {
            return $"https://ranobelib.me/ru/{encodedId}";
        }

        if (rawSource.Contains("slashlib", StringComparison.Ordinal))
        {
            return $"https://slashlib.me/ru/{encodedId}";
        }

        if (rawSource.Contains("hentailib", StringComparison.Ordinal))
        {
            return $"https://hentailib.me/ru/{encodedId}";
        }

        if (key == "sociallib")
        {
            if (isAnime) return BuildAnimelibUrl(cleanId);
            if (item is Book) return $"https://ranobelib.me/ru/{encodedId}";
            return $"https://mangalib.me/ru/manga/{encodedId}";
        }

        if (key == "mangaupdates")
        {
            return long.TryParse(cleanId, out _)
                ? $"https://www.mangaupdates.com/series.html?id={encodedId}"
                : $"https://www.mangaupdates.com/series/{encodedId}";
        }

        if (key == "anilist")
        {
            if (!int.TryParse(cleanId, out _)) return null;
            return $"https://anilist.co/{(isAnime ? "anime" : "manga")}/{encodedId}";
        }

        if (key is "mal" or "myanimelist" or "jikan")
        {
            return $"https://myanimelist.net/{(isAnime ? "anime" : "manga")}/{encodedId}";
        }

        if (key == "mangadex")
        {
            return $"https://mangadex.org/title/{encodedId}";
        }

        if (key == "kitsu")
        {
            return $"https://kitsu.io/{(isAnime ? "anime" : "manga")}/{encodedId}";
        }

        if (key == "steam")
        {
            return $"https://store.steampowered.com/app/{encodedId}";
        }

        if (key is "tmdb")
        {
            return $"https://www.themoviedb.org/{(item is TvShow ? "tv" : "movie")}/{encodedId}";
        }

        if (key == "kinopoisk")
        {
            return $"https://www.kinopoisk.ru/film/{encodedId}/";
        }

        if (key == "rawg")
        {
            return $"https://rawg.io/games/{encodedId}";
        }

        if (key == "imdb")
        {
            return $"https://www.imdb.com/title/{encodedId}/";
        }

        if (key == "openlibrary")
        {
            return $"https://openlibrary.org{(cleanId.StartsWith('/') ? cleanId : $"/{cleanId}")}";
        }

        if (key == "googlebooks")
        {
            return $"https://books.google.com/books?id={encodedId}";
        }

        if (key == "vndb")
        {
            return $"https://vndb.org/{(cleanId.StartsWith("v", StringComparison.OrdinalIgnoreCase) ? cleanId : $"v{cleanId}")}";
        }

        if (key == "igdb")
        {
            return $"https://www.igdb.com/games/{encodedId}";
        }

        if (key == "simkl")
        {
            return $"https://simkl.com/{encodedId}";
        }

        return null;
    }

    private static string BuildAnimelibUrl(string externalId)
    {
        var slug = externalId.Trim();
        // A slug may arrive with the site's own prefixes already on ("ru/anime/8231--x");
        // both are stripped so the canonical shape is never doubled.
        foreach (var prefix in (string[])["ru/", "anime/"])
        {
            if (slug.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
            {
                slug = slug[prefix.Length..];
            }
        }

        return $"https://v5.animelib.org/ru/anime/{Uri.EscapeDataString(slug)}";
    }

    /// <summary>Writes the list back; a single primary source is enforced when any is flagged.</summary>
    public static void SaveFor(MediaItem item, IReadOnlyList<LinkedSourceDto> sources)
    {
        var primaryCount = sources.Count(s => s.IsPrimary);
        if (primaryCount > 1)
        {
            var primarySeen = false;
            sources =
            [
                .. sources.Select(s =>
                {
                    if (!s.IsPrimary || primarySeen) return s with { IsPrimary = false };
                    primarySeen = true;
                    return s;
                }),
            ];
        }

        item.LinkedSourcesJson = sources.Count > 0 ? Serialize(sources) : null;

        // The left "Источник данных" field follows the crown: the base record is whichever source
        // the user marked primary, so refresh and the aggregator query it by its own id next time.
        var primary = sources.FirstOrDefault(source => source.IsPrimary);
        if (primary is not null && !string.IsNullOrWhiteSpace(primary.Source))
        {
            item.ExternalSource = primary.Source;
            if (!string.IsNullOrWhiteSpace(primary.ExternalId))
            {
                item.ExternalId = primary.ExternalId;
            }
        }

        item.MarkUpdated();
    }

    /// <summary>
    /// Registers a source answered by an enrichment/import: appends when the source is not bound
    /// yet, refreshes the external id of an existing binding, never steals the primary flag. The
    /// contributed field list grows by union, so a second enrichment that adds a trailer on top of
    /// the genres a source already supplied keeps both entries.
    /// </summary>
    public static void AppendFromExternal(
        MediaItem item,
        string? source,
        string? externalId,
        string? title,
        List<string>? providedFields = null,
        string? url = null)
    {
        if (string.IsNullOrWhiteSpace(source)
            || source.Equals("offline", StringComparison.OrdinalIgnoreCase)
            || source.StartsWith("offline", StringComparison.OrdinalIgnoreCase))
        {
            return;
        }

        var hasFields = providedFields is { Count: > 0 };
        // A rating-only contribution has no external id: it is still a real source, and dropping it
        // was why AniList/AnimeLib disappeared from the panel after a score-only enrichment.
        if (string.IsNullOrWhiteSpace(externalId) && !hasFields)
        {
            return;
        }

        var normalizedId = NormalizeExternalId(source, externalId);
        var list = Parse(item.LinkedSourcesJson);
        var existing = list.FirstOrDefault(s => NormalizeKey(s.Source) == NormalizeKey(source));
        if (existing is not null)
        {
            var mergedFields = MergeFields(existing.ProvidedFields, providedFields);
            // A provider that answers without an id must not erase the id already bound.
            var nextId = string.IsNullOrWhiteSpace(normalizedId) ? NormalizeExternalId(existing.Source, existing.ExternalId) : normalizedId;
            var resolvedUrl = !string.IsNullOrWhiteSpace(url) ? url.Trim() : BuildSourcePageUrl(existing.Source, nextId, item);
            var nextUrl = string.IsNullOrWhiteSpace(existing.Url) ? resolvedUrl : existing.Url;
            if (existing.ExternalId == nextId
                && existing.Url == nextUrl
                && (mergedFields ?? []).SequenceEqual(existing.ProvidedFields ?? [], StringComparer.Ordinal))
            {
                return;
            }

            var updated = existing with
            {
                ExternalId = nextId,
                Url = nextUrl,
                Title = string.IsNullOrWhiteSpace(existing.Title) ? title : existing.Title,
                ProvidedFields = mergedFields,
            };
            list[list.IndexOf(existing)] = updated;
        }
        else
        {
            var resolvedUrl = !string.IsNullOrWhiteSpace(url) ? url.Trim() : BuildSourcePageUrl(source, normalizedId, item);
            list.Add(new LinkedSourceDto(source, normalizedId, resolvedUrl, false, title, providedFields));
        }

        item.LinkedSourcesJson = Serialize(list);
    }

    /// <summary>
    /// Updates the primary linked-source row with a freshly resolved external ID/URL and optionally
    /// clears stale secondary field lists so a full overwrite refresh can recalculate them honestly.
    /// </summary>
    public static void SyncPrimaryAfterRefresh(
        MediaItem item,
        string? externalId,
        string? externalUrl,
        string? title,
        bool resetSecondaryProvidedFields)
    {
        var list = Parse(item.LinkedSourcesJson);
        if (list.Count == 0)
        {
            return;
        }

        var primaryIdx = list.FindIndex(s => s.IsPrimary);
        for (var i = 0; i < list.Count; i++)
        {
            var entry = list[i];
            if (i == primaryIdx)
            {
                var nextId = !string.IsNullOrWhiteSpace(externalId)
                    ? NormalizeExternalId(entry.Source, externalId)
                    : NormalizeExternalId(entry.Source, entry.ExternalId);
                var nextUrl = !string.IsNullOrWhiteSpace(externalUrl)
                    ? externalUrl.Trim()
                    : (!string.IsNullOrWhiteSpace(entry.Url) ? entry.Url : BuildSourcePageUrl(entry.Source, nextId, item));
                list[i] = entry with
                {
                    ExternalId = nextId,
                    Url = nextUrl,
                    Title = !string.IsNullOrWhiteSpace(title) ? title.Trim() : entry.Title,
                };
            }
            else if (resetSecondaryProvidedFields)
            {
                list[i] = entry with { ProvidedFields = null };
            }
        }

        item.LinkedSourcesJson = Serialize(list);
    }

    /// <summary>
    /// Seeds the primary source if LinkedSourcesJson is still empty, appends every contributing
    /// secondary source from an enrichment result, and persists the normalized catalog.
    /// </summary>
    public static void ApplyContributions(MediaItem item, IReadOnlyList<SourceContributionDto>? contributions)
    {
        var initial = GetFor(item);
        if (string.IsNullOrWhiteSpace(item.LinkedSourcesJson) && initial.Count > 0)
        {
            SaveFor(item, initial);
        }

        if (contributions is { Count: > 0 })
        {
            foreach (var contribution in contributions)
            {
                AppendFromExternal(
                    item,
                    contribution.Source,
                    contribution.ExternalId,
                    contribution.Title,
                    [.. contribution.Fields],
                    contribution.Url);
            }
        }

        var finalSources = GetFor(item);
        if (finalSources.Count > 0)
        {
            SaveFor(item, finalSources);
        }
    }

    internal static void PromoteMatch(MediaItem item, string source, string externalId, string title, string? url)
    {
        var sourceKey = NormalizeSourceKey(source);
        var normalizedId = NormalizeExternalId(source, externalId);
        var sources = GetFor(item);
        var index = sources.FindIndex(entry => NormalizeSourceKey(entry.Source) == sourceKey);
        var previous = index < 0 ? null : sources[index];
        var sameBinding = previous?.ExternalId == normalizedId;
        var primary = new LinkedSourceDto(
            source, normalizedId, url ?? (sameBinding ? previous?.Url : null) ??
                BuildSourcePageUrl(source, normalizedId, item),
            true, title, CollectItemFields(item));

        for (var i = 0; i < sources.Count; i++)
        {
            sources[i] = i == index ? primary : sources[i] with { IsPrimary = false };
        }
        if (index < 0)
        {
            sources.Add(primary);
        }

        SaveFor(item, sources);
    }

    private static List<string>? MergeFields(List<string>? current, List<string>? incoming)
    {
        if (incoming is not { Count: > 0 }) return current;
        if (current is not { Count: > 0 }) return incoming;

        var merged = new List<string>(current);
        foreach (var field in incoming)
        {
            if (!merged.Contains(field, StringComparer.OrdinalIgnoreCase))
            {
                merged.Add(field);
            }
        }

        return merged;
    }

    /// <summary>
    /// What the item actually holds, as the provenance of the source that supplied the base record:
    /// every entry below is backed by a present value on the row, never by a static assumption. The
    /// labels follow the media type's vocabulary — voice cast for anime, actors for films, characters
    /// and authors/artists for manga and books.
    /// </summary>
    private static List<string> CollectItemFields(MediaItem item)
    {
        var fields = new List<string>();

        if (!string.IsNullOrWhiteSpace(item.Title)) fields.Add("Название");
        if (!string.IsNullOrWhiteSpace(item.ReleaseStatus)) fields.Add("Статус");
        if (item.AltTitles is not null) fields.Add("Альт. названия");

        switch (item)
        {
            case TvShow show when show.Seasons.Count > 0:
                fields.Add("Серии");
                break;
            case Manga manga:
                if (manga.TotalChapters is > 0) fields.Add("Главы");
                if (manga.TotalVolumes is > 0) fields.Add("Тома");
                break;
            case Book book:
                if (book.TotalChapters is > 0) fields.Add("Главы");
                if (book.TotalPages > 0) fields.Add("Страницы");
                break;
        }

        if (item.ReleaseDate is not null || item.EndDate is not null || item.ReleaseYear is not null)
        {
            fields.Add("Даты выхода");
        }

        if (item.CoverUrl is not null || item.CoversJson is not null) fields.Add("Постер");

        var isAnime = item is TvShow { IsAnime: true } or Movie { IsAnime: true };
        var isPrint = item is Manga or Book;
        if (item.CastJson is not null)
        {
            fields.Add(isAnime ? "Сэйю (каст)" : isPrint ? "Персонажи" : "Актёры");
        }

        if (item.StaffJson is not null)
        {
            fields.Add(isPrint ? "Авторы/Художники" : "Съёмочная группа");
        }

        switch (item)
        {
            case Movie movie:
                if (movie.DurationMinutes > 0) fields.Add("Хронометраж");
                if (!string.IsNullOrWhiteSpace(movie.Studio)) fields.Add("Студия");
                if (!string.IsNullOrWhiteSpace(movie.Director)) fields.Add("Режиссёр");
                break;
            case TvShow tv when !string.IsNullOrWhiteSpace(tv.Studio):
                if (tv.EpisodeDurationMinutes is > 0) fields.Add("Хронометраж");
                fields.Add("Студия");
                break;
            case Manga manga when !string.IsNullOrWhiteSpace(manga.Author):
                fields.Add("Автор");
                break;
            case Book book when !string.IsNullOrWhiteSpace(book.Author):
                fields.Add("Автор");
                break;
            case VideoGame game:
                if (!string.IsNullOrWhiteSpace(game.Studio)) fields.Add("Студия");
                if (!string.IsNullOrWhiteSpace(game.Platform)) fields.Add("Платформа");
                break;
        }

        if (!string.IsNullOrWhiteSpace(item.Genres)) fields.Add("Жанры");
        if (!string.IsNullOrWhiteSpace(item.TrailerVideoId)) fields.Add("Трейлер");
        if (item.ExternalRating is > 0 || item.ExternalRatingsJson is not null) fields.Add("Рейтинг");
        if (!string.IsNullOrWhiteSpace(item.Description)) fields.Add("Синопсис");

        return fields;
    }
}
