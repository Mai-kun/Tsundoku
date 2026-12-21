using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Media.MediaContract;

/// <summary>
/// The detail shape: the list projection plus the fields only the detail screen renders. Built from
/// the entity through the shared mapper rather than copied from a list DTO, because the list shape
/// deliberately does not carry notes, the raw ratings JSON, the translated synopsis or achievements.
/// </summary>
public static class MediaDetailProjection
{
    public static async Task<MediaDetailDto> ToDetailDtoAsync(AppDbContext db, MediaItem item, CancellationToken ct) =>
        ToDetailDto(item, await CoverBlurSettings.ReadAsync(db, ct));

    private static MediaDetailDto ToDetailDto(MediaItem item, IReadOnlyList<string> blurredSources) => item switch
    {
        TvShow show => Create(item, blurredSources) with
        {
            Seasons = [.. show.Seasons.OrderBy(season => season.SeasonNumber).Select(ToDto)],
        },
        Manga manga => Create(item, blurredSources) with
        {
            Volumes = [.. manga.Volumes.OrderBy(v => v.VolumeNumber).Select(ToDto)],
        },
        _ => Create(item, blurredSources),
    };

    private static MediaDetailDto Create(MediaItem item, IReadOnlyList<string> blurredSources)
    {
        var listFields = MediaResponseMapper.ToListDto(item, blurredSources);

        return new MediaDetailDto
        {
            Id = listFields.Id,
            Type = listFields.Type,
            Title = listFields.Title,
            Status = listFields.Status,
            SyncStatus = listFields.SyncStatus,
            Score = listFields.Score,
            StartedAt = listFields.StartedAt,
            FinishedAt = listFields.FinishedAt,
            SteamLastPlayedAt = listFields.SteamLastPlayedAt,
            LastActivityAt = listFields.LastActivityAt,
            DropReason = listFields.DropReason,
            DropNotes = listFields.DropNotes,
            ReleaseDate = listFields.ReleaseDate,
            ReleaseYear = listFields.ReleaseYear,
            WatchedOn = listFields.WatchedOn,
            EndDate = listFields.EndDate,
            ReleaseStatus = listFields.ReleaseStatus,
            OriginalLanguage = listFields.OriginalLanguage,
            CountryOfOrigin = listFields.CountryOfOrigin,
            CoverUrl = listFields.CoverUrl,
            IsCoverBlurred = listFields.IsCoverBlurred,
            CoverBlurOverride = listFields.CoverBlurOverride,
            CreatedAt = listFields.CreatedAt,
            UpdatedAt = listFields.UpdatedAt,
            FranchiseId = listFields.FranchiseId,
            FranchiseName = listFields.FranchiseName,
            FranchiseOrder = listFields.FranchiseOrder,
            Platform = listFields.Platform,
            HoursPlayed = listFields.HoursPlayed,
            Author = listFields.Author,
            CurrentPage = listFields.CurrentPage,
            TotalPages = listFields.TotalPages,
            CurrentChapter = listFields.CurrentChapter,
            TotalChapters = listFields.TotalChapters,
            CurrentVolume = listFields.CurrentVolume,
            TotalVolumes = listFields.TotalVolumes,
            DurationMinutes = listFields.DurationMinutes,
            Director = listFields.Director,
            IsAnime = listFields.IsAnime,
            Studio = listFields.Studio,
            RomajiTitle = listFields.RomajiTitle,
            MangaFormat = listFields.MangaFormat,
            Format = listFields.Format,
            // The series-wide total: TvShow.TotalEpisodesCount rolls up Seasons.Sum(s => s.TotalEpisodes),
            // so the detail DTO reports the whole-show count (e.g. 500), not a single season's.
            TotalEpisodesCount = listFields.TotalEpisodesCount,
            Network = listFields.Network,
            TotalEpisodesWatched = listFields.TotalEpisodesWatched,
            SeasonsCount = listFields.SeasonsCount,
            NextAutoRefreshAt = listFields.NextAutoRefreshAt,
            AutoRefreshIntervalDays = listFields.AutoRefreshIntervalDays,
            AutoRefreshOverrideDays = listFields.AutoRefreshOverrideDays,
            LastAutoRefreshedAt = listFields.LastAutoRefreshedAt,
            CycleToken = listFields.CycleToken,
            CycleOrdinal = listFields.CycleOrdinal,
            ExternalId = listFields.ExternalId,
            ExternalSource = listFields.ExternalSource,
            ImportSource = listFields.ImportSource,
            ExternalRating = listFields.ExternalRating,
            ExternalRatingVotes = listFields.ExternalRatingVotes,
            TranslationLanguage = listFields.TranslationLanguage,
            Genres = listFields.Genres,
            Tags = listFields.Tags,
            UserPlatform = listFields.UserPlatform,
            PendingMatchesJson = listFields.PendingMatchesJson,
            PendingMatches = MediaJsonCache.Deserialize<ExternalMediaDto>(item.PendingMatchesJson),
            Notes = item.Notes,
            DetailedScoreJson = item.DetailedScoreJson,
            QuotesJson = item.QuotesJson,
            Description = item.Description,
            TrailerVideoId = item.TrailerVideoId,
            CreatorImageUrl = (item.CreatorImageUrl != null && item.CreatorImageUrl.StartsWith('/')) ? item.CreatorImageUrl : null,
            ExternalRatingsJson = item.ExternalRatingsJson,
            TranslatedSynopsis = item.TranslatedSynopsis,
            UnlockedAchievements = item.UnlockedAchievements,
            RelatedMediaJson = item.RelatedMediaJson,
            LinkedSourcesJson = item.LinkedSourcesJson,
            RelatedSource = item.RelatedSource,
            AchievementsJson = item.AchievementsJson,
            RecommendationsJson = item.RecommendationsJson,
            RecommendationsUpdatedAt = item.RecommendationsUpdatedAt,
            Recommendations = MediaJsonCache.Deserialize<ExternalRecommendationDto>(item.RecommendationsJson),
            IsCustomEdited = item.IsCustomEdited,
            Covers = MediaCoverCollection.Parse(item.CoversJson),
            Attachments = MediaAttachmentCollection.ParseAttachments(item.AttachmentsJson),
            Gallery = MediaAttachmentCollection.ParseGallery(item.GalleryJson),
            Cast = MediaJsonCache.Deserialize<CastMemberDto>(item.CastJson),
            OriginalTitle = item.OriginalTitle,
            AltTitles = MediaMetadataApplier.DeserializeAltTitles(item.AltTitles),
            StaffJson = item.StaffJson,
            Staff = MediaJsonCache.Deserialize<ExternalStaffMemberDto>(item.StaffJson),
            Isbn = (item as Book)?.Isbn,
            LinkedSources = LinkedSourceCatalog.GetFor(item),
        };
    }

    private static TvSeasonDto ToDto(TvSeason season) => new()
    {
        Id = season.Id,
        SeasonNumber = season.SeasonNumber,
        Title = season.Title,
        CoverUrl = season.CoverUrl,
        CurrentEpisode = season.CurrentEpisode,
        TotalEpisodes = season.TotalEpisodes,
        Status = season.Status,
        Score = season.Score,
        Notes = season.Notes,
        AirDate = season.AirDate,
        EpisodesData = season.EpisodesData,
        TvShowId = season.TvShowId,
    };

    private static MangaVolumeDto ToDto(MangaVolume volume) => new()
    {
        Id = volume.Id,
        VolumeNumber = volume.VolumeNumber,
        Title = volume.Title,
        CoverUrl = volume.CoverUrl,
        CurrentPage = volume.CurrentPage,
        TotalPages = volume.TotalPages,
        CurrentChapter = volume.CurrentChapter,
        TotalChapters = volume.TotalChapters,
        Status = volume.Status,
        Score = volume.Score,
        Notes = volume.Notes,
        ReleaseDate = volume.ReleaseDate,
        MangaId = volume.MangaId,
    };
}
