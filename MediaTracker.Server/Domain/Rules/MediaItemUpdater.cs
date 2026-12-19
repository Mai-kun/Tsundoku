using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.UpdateMedia;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.MediaContract;

namespace MediaTracker.Server.Domain.Rules;

/// <summary>
/// Copies an <see cref="UpdateMediaRequest"/> onto a tracked entity. Almost every field is nullable
/// in the request, so "not supplied" and "explicitly null" are indistinguishable — the established
/// behaviour is to leave the stored value alone, which is what the null-coalescing preserves.
/// </summary>
public static class MediaItemUpdater
{
    public static bool Apply(MediaItem item, UpdateMediaRequest request)
    {
        var hadManualEdits = item.IsCustomEdited;

        // Snapshot before the writes: comparing against the entity afterwards would always find the
        // requested value already stored and never detect a change at all.
        var before = Snapshot(item);

        item.Title = request.Title ?? item.Title;
        item.Score = request.ClearScore ? null : request.Score ?? item.Score;
        item.DetailedScoreJson = request.ClearDetailedScore ? null : request.DetailedScoreJson ?? item.DetailedScoreJson;
        item.Notes = request.Notes ?? item.Notes;
        item.QuotesJson = request.QuotesJson ?? item.QuotesJson;
        item.CoverUrl = request.CoverUrl ?? item.CoverUrl;
        item.StartedAt = request.ClearStartedAt ? null : request.StartedAt ?? item.StartedAt;
        item.FinishedAt = request.ClearFinishedAt ? null : request.FinishedAt ?? item.FinishedAt;
        if (request.LastActivityAt is { } lastActivity)
        {
            item.LastActivityAt = lastActivity;
        }
        item.TranslatedSynopsis = request.TranslatedSynopsis ?? item.TranslatedSynopsis;
        item.TranslationLanguage = request.TranslationLanguage ?? item.TranslationLanguage;
        // Alt titles live on the base entity, so the request list applies to every category, not just
        // manga. An explicit list — including an empty one — is the user's intent and replaces what
        // is stored; a missing list (null) means "not supplied" and leaves the row untouched.
        if (request.AltTitles is not null)
        {
            item.AltTitles = request.AltTitles.Count > 0
                ? MediaMetadataApplier.SerializeAltTitles(request.AltTitles)
                : null;
        }
        if (request.Genres is not null)
        {
            item.Genres = GenreNormalizer.StoreLibraryGenres(request.Genres) ?? item.Genres;
        }
        item.Tags = request.Tags ?? item.Tags;
        item.UnlockedAchievements = request.UnlockedAchievements ?? item.UnlockedAchievements;
        item.WatchedOn = request.ClearWatchedOn ? null : request.WatchedOn ?? item.WatchedOn;
        item.UserPlatform = request.ClearUserPlatform ? null : request.UserPlatform ?? item.UserPlatform;
        // Older clients send flat Related entries. Keep the saved cache in the provider DTO shape.
        var updatesRelations = RelatedMediaCache.TryDeserialize(
            request.RelatedMediaJson, request.RelatedSource ?? item.RelatedSource, out var related);
        if (updatesRelations)
        {
            item.RelatedMediaJson = RelatedMediaCache.Serialize(related);
            item.RelatedSource = request.RelatedSource ?? item.RelatedSource;
            item.RelationsCheckedAt = null;
        }
        item.LinkedSourcesJson = request.LinkedSourcesJson ?? item.LinkedSourcesJson;
        // Written once, on the first successful provider fetch; a later refresh replaces them.
        item.AchievementsJson = request.AchievementsJson ?? item.AchievementsJson;
        item.RecommendationsJson = request.RecommendationsJson ?? item.RecommendationsJson;

        if (request.ClearDropReason)
        {
            item.DropReason = null;
            item.DropNotes = null;
        }
        else
        {
            if (request.DropReason is not null)
            {
                item.DropReason = string.IsNullOrWhiteSpace(request.DropReason) ? null : request.DropReason;
            }

            if (request.DropNotes is not null)
            {
                item.DropNotes = string.IsNullOrWhiteSpace(request.DropNotes) ? null : request.DropNotes;
            }
        }

        if (request.Status is { } status)
        {
            // Rule 2 is the only automatic progress change: leaving "Completed" resets the counters;
            // every other status change keeps the progress. Explicit progress fields carried by the
            // same request are re-applied afterwards by ApplyTypeSpecific.
            var previousStatus = item.Status;
            item.SetStatus(status);
            if (previousStatus == MediaStatus.Completed && status != MediaStatus.Completed)
            {
                item.ResetProgress();
            }
            if (status != MediaStatus.Dropped)
            {
                item.DropReason = null;
                item.DropNotes = null;
            }
        }

        ApplyTypeSpecific(item, request);

        // Compared against what the request carried rather than flagged by the caller: the same endpoint
        // also backs the progress, platform and cache writes, which are not manual field edits and
        // must not arm the overwrite prompt.
        if (!hadManualEdits && CarriesManualEdit(before, request))
        {
            item.IsCustomEdited = true;
        }
        return updatesRelations;
    }

    private readonly record struct ManualFields(
        string Title,
        int? Score,
        string? Notes,
        DateTime? StartedAt,
        DateTime? FinishedAt);

    private static ManualFields Snapshot(MediaItem item) =>
        new(item.Title, item.Score, item.Notes, item.StartedAt, item.FinishedAt);

    /// <summary>The fields a person types into the edit form; a provider never writes them.</summary>
    private static bool CarriesManualEdit(ManualFields before, UpdateMediaRequest request) =>
        (request.Title is { Length: > 0 } title && title != before.Title)
        || (request.Score is { } score && score != before.Score)
        || (request.ClearScore && before.Score is not null)
        || (request.Notes is { Length: > 0 } notes && notes != before.Notes)
        || (request.ClearStartedAt && before.StartedAt is not null)
        || (request.ClearFinishedAt && before.FinishedAt is not null)
        || (request.StartedAt is { } startedAt && startedAt != before.StartedAt)
        || (request.FinishedAt is { } finishedAt && finishedAt != before.FinishedAt);

    private static void ApplyTypeSpecific(MediaItem item, UpdateMediaRequest request)
    {
        switch (item)
        {
            case VideoGame game:
                game.HoursPlayed = request.ClearHoursPlayed ? null : request.HoursPlayed ?? game.HoursPlayed;
                game.Platform = request.Platform ?? game.Platform;
                game.UserPlatform = request.UserPlatform ?? game.UserPlatform;
                break;
            case Movie movie:
                var originalMovie = (movie.DurationMinutes, movie.Studio, movie.IsAnime);
                movie.DurationMinutes = request.DurationMinutes ?? movie.DurationMinutes;
                movie.Studio = request.Studio ?? movie.Studio;
                movie.IsAnime = request.IsAnime ?? movie.IsAnime;
                movie.IsCustomEdited |= originalMovie != (movie.DurationMinutes, movie.Studio, movie.IsAnime);
                break;
            case TvShow show:
                var originalShow = (show.Studio, show.Network, show.IsAnime);
                show.Studio = request.Studio ?? show.Studio;
                show.Network = request.Network ?? show.Network;
                show.IsAnime = request.IsAnime ?? show.IsAnime;
                show.IsCustomEdited |= originalShow != (show.Studio, show.Network, show.IsAnime);
                break;
            case Book book:
                book.Author = request.Author ?? book.Author;
                book.Isbn = request.Isbn ?? book.Isbn;
                book.TotalPages = request.TotalPages ?? book.TotalPages;
                book.CurrentPage = request.CurrentPage ?? book.CurrentPage;
                book.Format = request.Format ?? book.Format;
                book.CurrentChapter = request.CurrentChapter ?? book.CurrentChapter;
                book.TotalChapters = request.ClearTotalChapters ? null : request.TotalChapters ?? book.TotalChapters;
                book.CurrentVolume = request.CurrentVolume ?? book.CurrentVolume;
                book.TotalVolumes = request.ClearTotalVolumes ? null : request.TotalVolumes ?? book.TotalVolumes;
                break;
            case Manga manga:
                manga.Author = request.Author ?? manga.Author;
                manga.RomajiTitle = request.RomajiTitle ?? manga.RomajiTitle;
                manga.TotalVolumes = request.ClearTotalVolumes ? null : request.TotalVolumes ?? manga.TotalVolumes;
                manga.CurrentVolume = request.CurrentVolume ?? manga.CurrentVolume;
                manga.TotalChapters = request.ClearTotalChapters ? null : request.TotalChapters ?? manga.TotalChapters;
                manga.CurrentChapter = request.CurrentChapter ?? manga.CurrentChapter;
                break;
        }
    }
}
