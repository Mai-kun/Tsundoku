using System.Globalization;
using System.Text.Json;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Media.GetCreatorSummary;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Features.Settings.ReadingSettings;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;

namespace MediaTracker.Server.Features.Franchises;

public sealed record FranchiseSummaryDto(
    Guid FranchiseId,
    string Title,
    string MediaType,
    int MemberCount,
    string? CoverUrl,
    IReadOnlyList<string> CoverUrls,
    Guid? PrimaryCoverMediaId,
    DateTime? StartedAt,
    DateTime? CompletedAt,
    DateTime SortActivityDate,
    MediaStatus CompletionStatus,
    string ReleaseStatus,
    IReadOnlyList<string> Genres,
    IReadOnlyList<string> Formats,
    IReadOnlyList<string> Authors,
    int TotalChapters,
    int TotalPages,
    int TotalEpisodes,
    long SumCurrent,
    long SumTotal,
    double? UserRating)
{
    public bool IsGroup => true;
    public bool IsCoverBlurred { get; init; }
    public Guid? CoverMediaId { get; init; }
}

public sealed record FranchiseDetailsDto(
    FranchiseSummaryDto Summary,
    string? CustomTitle,
    string? CustomCoverUrl,
    double? UserRatingOverride,
    DateTime? UpdatedAt,
    IReadOnlyList<FranchiseCoverDto> PooledCovers,
    IReadOnlyList<FranchiseSynopsisDto> Synopses,
    IReadOnlyList<FranchiseMemberProgressDto> MemberProgress,
    FranchiseProgressDto Progress,
    IReadOnlyList<FranchiseQuoteDto> Quotes,
    IReadOnlyList<FranchiseNoteDto> Notes,
    IReadOnlyList<FranchiseFileDto> Files,
    IReadOnlyList<ExternalStaffMemberDto> Staff,
    IReadOnlyList<CastMemberDto> Cast,
    IReadOnlyList<FranchiseGalleryDto> Gallery,
    IReadOnlyList<FranchiseExternalRatingDto> ExternalRatings,
    IReadOnlyList<MediaListDto> Members,
    IReadOnlyList<FranchiseRecommendationDto> Recommendations);

public sealed record FranchiseCoverDto(Guid MediaId, string Title, string? CoverUrl)
{
    public bool IsCoverBlurred { get; init; }
    public bool? CoverBlurOverride { get; init; }
}
public sealed record FranchiseSynopsisDto(Guid MediaId, string Title, int OrderIndex, string? Synopsis);
public sealed record FranchiseMemberProgressDto(
    Guid MediaId, string Title, int OrderIndex, MediaStatus CompletionStatus,
    long CurrentProgress, long TotalProgress, int? UserRating, string? CoverUrl, double TimeSpentMinutes,
    string ProgressUnit, IReadOnlyList<FranchiseExternalRatingDto> ExternalRatings)
{
    public bool IsCoverBlurred { get; init; }
}
public sealed record FranchiseProgressDto(
    int CompletedMembers, int TotalMembers, long SumCurrent, long SumTotal, double TotalTimeMinutes);
public sealed record FranchiseQuoteDto(Guid MediaId, string MemberTitle, JsonElement Quote);
public sealed record FranchiseNoteDto(Guid MediaId, string MemberTitle, string Notes);
public sealed record FranchiseFileDto(Guid MediaId, string MemberTitle, MediaAttachmentDto File);
public sealed record FranchiseGalleryDto(Guid MediaId, string MemberTitle, MediaGalleryItemDto Image);
public sealed record FranchiseExternalRatingDto(string Source, double Rating, int RatedMembers);
public sealed record FranchiseRecommendationDto(Guid MediaId, string Title, string? CoverUrl, int MatchConfidence, string EvidenceSummary)
{
    public bool IsCoverBlurred { get; init; }
}

public static class FranchiseAggregation
{
    private static readonly StringComparer NaturalTitleOrder = StringComparer.Create(
        CultureInfo.InvariantCulture, CompareOptions.IgnoreCase | CompareOptions.NumericOrdering);

    public static IReadOnlyList<MediaItem> OrderMembers(IEnumerable<MediaItem> members) =>
        members.OrderBy(item => item.FranchiseOrder is > 0 ? item.FranchiseOrder.Value : int.MaxValue)
            .ThenBy(item => item.ReleaseYear is > 0 ? item.ReleaseYear.Value : item.ReleaseDate?.Year ?? int.MaxValue)
            .ThenBy(item => item.ReleaseDate)
            .ThenBy(item => item.Title, NaturalTitleOrder)
            .ThenBy(item => item.Id)
            .ToList();

    public static FranchiseSummaryDto Summarize(
        Franchise franchise, IReadOnlyList<MediaItem> members, IReadOnlyList<string>? blurredSources = null) =>
        SummarizeOrdered(franchise, OrderMembers(members), blurredSources);

    public static FranchiseDetailsDto Build(
        Franchise franchise,
        IReadOnlyList<MediaItem> members,
        IReadOnlyList<FranchiseRecommendationDto>? recommendations = null,
        ReadingSettingsDto? readingSettings = null,
        IReadOnlyList<string>? blurredSources = null)
    {
        var ordered = OrderMembers(members);
        var summary = SummarizeOrdered(franchise, ordered, blurredSources);
        var memberProgress = ordered.Select((item, index) =>
        {
            var (current, total, unit) = ProgressOf(item);
            return new FranchiseMemberProgressDto(
                item.Id, item.Title, index + 1, item.Status, current, total, item.Score, item.CoverUrl,
                TimeSpentMinutes(item, current, readingSettings), unit,
                [.. RatingsOf(item).Select(rating => new FranchiseExternalRatingDto(rating.Source, rating.Score, 1))])
            {
                IsCoverBlurred = CoverBlurSettings.IsBlurred(item, blurredSources),
            };
        }).ToList();

        return new FranchiseDetailsDto(
            summary,
            franchise.CustomTitle,
            franchise.CustomCoverUrl,
            franchise.UserRatingOverride,
            franchise.UpdatedAt,
            [.. ordered.Select(item => new FranchiseCoverDto(item.Id, item.Title, item.CoverUrl)
            {
                IsCoverBlurred = CoverBlurSettings.IsBlurred(item, blurredSources),
                CoverBlurOverride = item.IsCoverBlurred,
            })],
            [.. ordered.Select((item, index) =>
                new FranchiseSynopsisDto(item.Id, item.Title, index + 1, NonBlank(item.TranslatedSynopsis) ?? item.Description))],
            memberProgress,
            new FranchiseProgressDto(
                memberProgress.Count(item => item.CompletionStatus == MediaStatus.Completed),
                memberProgress.Count, summary.SumCurrent, summary.SumTotal,
                memberProgress.Sum(item => item.TimeSpentMinutes)),
            [.. ordered.SelectMany(item => ReadQuotes(item.QuotesJson)
                .Select(quote => new FranchiseQuoteDto(item.Id, item.Title, quote)))],
            [.. ordered.Where(item => !string.IsNullOrWhiteSpace(item.Notes))
                .Select(item => new FranchiseNoteDto(item.Id, item.Title, item.Notes!))],
            [.. ordered.SelectMany(item => MediaAttachmentCollection.ParseAttachments(item.AttachmentsJson)
                .Select(file => new FranchiseFileDto(item.Id, item.Title, file)))],
            [.. ordered.SelectMany(item => MediaJsonCache.Deserialize<ExternalStaffMemberDto>(item.StaffJson))
                .Where(member => !string.IsNullOrWhiteSpace(member.Name))
                .DistinctBy(member => (ComparisonKey(member.Name), ComparisonKey(member.Role)))],
            [.. ordered.SelectMany(item => MediaJsonCache.Deserialize<CastMemberDto>(item.CastJson))
                .Where(member => !string.IsNullOrWhiteSpace(member.Name))
                .DistinctBy(member => (ComparisonKey(member.Name), ComparisonKey(member.Character)))],
            [.. ordered.SelectMany(item => MediaAttachmentCollection.ParseGallery(item.GalleryJson)
                .Select(image => new FranchiseGalleryDto(item.Id, item.Title, image)))
                .DistinctBy(image => image.Image.OriginalUrl, StringComparer.Ordinal)],
            AverageExternalRatings(memberProgress),
            [.. ordered.Select(item => MediaResponseMapper.ToListDto(item, blurredSources) with
            {
                FranchiseId = franchise.Id,
                FranchiseName = summary.Title,
            })],
            recommendations ?? []);
    }

    private static FranchiseSummaryDto SummarizeOrdered(
        Franchise franchise, IReadOnlyList<MediaItem> members, IReadOnlyList<string>? blurredSources)
    {
        var completionStatus = CompletionStatus(members);
        var firstWithCover = members.FirstOrDefault(item => !string.IsNullOrWhiteSpace(item.CoverUrl));
        var primary = members.FirstOrDefault(item => item.Id == franchise.PrimaryCoverMediaId) ?? firstWithCover;
        var customCover = NonBlank(franchise.CustomCoverUrl);
        var coverMember = customCover is not null ? null : NonBlank(primary?.CoverUrl) is not null ? primary : firstWithCover;
        var coverUrl = customCover ?? NonBlank(coverMember?.CoverUrl) ?? NonBlank(franchise.CoverUrl);
        var coverUrls = members.Select(item => item.CoverUrl).Prepend(coverUrl)
            .OfType<string>().Where(url => !string.IsNullOrWhiteSpace(url)).Distinct(StringComparer.Ordinal).ToList();
        var progress = members.Select(ProgressOf).ToList();

        return new FranchiseSummaryDto(
            franchise.Id, NonBlank(franchise.CustomTitle) ?? franchise.Name, franchise.MediaType, members.Count,
            coverUrl, coverUrls, primary?.Id,
            members.Select(item => item.StartedAt).Min(),
            completionStatus == MediaStatus.Completed ? members.Select(CompletionDate).Max() : null,
            members.Select(item => item.FinishedAt ?? item.UpdatedAt)
                .DefaultIfEmpty(franchise.UpdatedAt ?? DateTime.UnixEpoch).Max(),
            completionStatus,
            members.Any(item => ReleaseStatusRules.NormalizeStatus(item.ReleaseStatus) is ReleaseStatusRules.Releasing or ReleaseStatusRules.NotYetReleased)
                ? ReleaseStatusRules.Releasing : ReleaseStatusRules.Finished,
            [.. members.SelectMany(item => GenreNormalizer.ExtractGenres(item.Genres))
                .SelectMany(tag => GenreResolver.Resolve(tag, recordQuarantine: false))
                .Distinct(StringComparer.Ordinal)],
            DistinctText(members.Select(item => item switch { Book book => book.Format, Manga manga => manga.Format, _ => null })),
            [.. members.SelectMany(AuthorsOf).Distinct(StringComparer.OrdinalIgnoreCase)],
            members.Sum(item => item switch { Book book => book.TotalChapters ?? 0, Manga manga => manga.TotalChapters ?? 0, _ => 0 }),
            members.OfType<Book>().Sum(item => item.TotalPages),
            members.OfType<TvShow>().Sum(item => item.TotalEpisodesCount),
            progress.Sum(item => item.Current), progress.Sum(item => item.Total),
            franchise.UserRatingOverride ?? members.Average(item => (double?)item.Score))
        {
            IsCoverBlurred = coverMember is not null && CoverBlurSettings.IsBlurred(coverMember, blurredSources),
            CoverMediaId = coverMember?.Id,
        };
    }

    private static DateTime? CompletionDate(MediaItem item) => item.Status == MediaStatus.Completed ? item.FinishedAt : null;

    internal static IEnumerable<string> AuthorsOf(MediaItem item)
    {
        var authorField = item switch { Book book => book.Author, Manga manga => manga.Author, _ => null };
        return authorField?.Split([", ", ";"], StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries)
            .Where(name => !GetCreatorSummaryHandler.IsPlaceholderName(name)) ?? [];
    }

    private static MediaStatus CompletionStatus(IReadOnlyCollection<MediaItem> members)
    {
        var statuses = members.Select(member => member.Status).ToHashSet();
        if (statuses.Contains(MediaStatus.InProgress)
            || (statuses.Contains(MediaStatus.Completed) && statuses.Contains(MediaStatus.Planned)))
            return MediaStatus.InProgress;

        if (statuses.SetEquals([MediaStatus.Planned])) return MediaStatus.Planned;
        if (statuses.SetEquals([MediaStatus.Dropped])) return MediaStatus.Dropped;
        if (statuses.Contains(MediaStatus.Completed) && !statuses.Contains(MediaStatus.OnHold))
            return MediaStatus.Completed;

        return MediaStatus.OnHold;
    }

    private static (long Current, long Total, string Unit) ProgressOf(MediaItem item)
    {
        var (current, total, unit) = item switch
        {
            Book book when book.TotalPages > 0 || book.CurrentPage > 0 => (book.CurrentPage, book.TotalPages, "pages"),
            Book book when book.TotalChapters is > 0 || book.CurrentChapter is > 0 =>
                (book.CurrentChapter ?? 0, book.TotalChapters ?? 0, "chapters"),
            Book book when book.TotalVolumes is > 0 || book.CurrentVolume is > 0 =>
                (book.CurrentVolume ?? 0, book.TotalVolumes ?? 0, "volumes"),
            Book book when string.Equals(book.Format, "light_novel", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(book.Format, "web_novel", StringComparison.OrdinalIgnoreCase) => (0, 0, "chapters"),
            Book => (0, 0, "pages"),
            Manga manga => (manga.CurrentChapter, manga.TotalChapters ?? 0, "chapters"),
            TvShow show => (show.TotalEpisodesWatched, show.TotalEpisodesCount, "episodes"),
            Movie => (0, 1, "movies"),
            VideoGame game => (game.HoursPlayed ?? 0, 0, "hours"),
            _ => (0, 0, "items"),
        };
        return (item.Status == MediaStatus.Completed && current == 0 ? total : current, total, unit);
    }

    private static double TimeSpentMinutes(MediaItem item, long current, ReadingSettingsDto? readingSettings) => item switch
    {
        Book book when book.TotalPages > 0 || book.CurrentPage > 0 =>
            current * (readingSettings?.BookPageMinutes ?? GetReadingSettingsHandler.DefaultBookPageMinutes),
        Book book when book.CurrentChapter is > 0 || book.TotalChapters is > 0 =>
            current * (readingSettings?.MangaChapterMinutes ?? GetReadingSettingsHandler.DefaultMangaChapterMinutes),
        Book => current * 50.0,
        Manga manga => current > 0
            ? current * (readingSettings?.MangaChapterMinutes ?? GetReadingSettingsHandler.DefaultMangaChapterMinutes)
            : manga.CurrentVolume * 50.0,
        TvShow show => current * (double)(show.EpisodeDurationMinutes is > 0 ? show.EpisodeDurationMinutes.Value : show.IsAnime ? 24 : 45),
        Movie movie when movie.Status is not MediaStatus.Planned
            => movie.DurationMinutes > 0 ? movie.DurationMinutes : current * 90.0,
        VideoGame => current * 60.0,
        _ => 0,
    };

    private static IReadOnlyList<FranchiseExternalRatingDto> AverageExternalRatings(
        IEnumerable<FranchiseMemberProgressDto> members) =>
        [.. members.SelectMany(member => member.ExternalRatings)
            .GroupBy(rating => rating.Source, StringComparer.OrdinalIgnoreCase)
            .Select(provider => new FranchiseExternalRatingDto(provider.Key, provider.Average(rating => rating.Rating), provider.Count()))
            .OrderBy(provider => provider.Source, StringComparer.OrdinalIgnoreCase)];

    private static IEnumerable<MediaMetadataApplier.StoredRating> RatingsOf(MediaItem item)
    {
        var ratings = MediaJsonCache.Deserialize<MediaMetadataApplier.StoredRating>(item.ExternalRatingsJson)
            .Where(rating => !string.IsNullOrWhiteSpace(rating.Source) && double.IsFinite(rating.Score) && rating.Score > 0)
            .Select(rating => rating with { Source = rating.Source.Trim() })
            .ToList();
        if (NonBlank(item.ExternalSource) is { } source && item.ExternalRating is { } score && score > 0 && double.IsFinite(score))
            ratings.Add(new MediaMetadataApplier.StoredRating(source, score, item.ExternalRatingVotes));

        return ratings.DistinctBy(rating => rating.Source, StringComparer.OrdinalIgnoreCase);
    }

    private static IReadOnlyList<JsonElement> ReadQuotes(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return [];

        try
        {
            using var document = JsonDocument.Parse(json);
            return document.RootElement.ValueKind == JsonValueKind.Array
                ? [.. document.RootElement.EnumerateArray().Where(quote => quote.ValueKind == JsonValueKind.Object)
                    .Select(quote => quote.Clone())]
                : [];
        }
        catch (JsonException)
        {
            return [];
        }
    }

    private static IReadOnlyList<string> DistinctText(IEnumerable<string?> values) =>
        [.. values.Where(value => !string.IsNullOrWhiteSpace(value))
            .Select(value => value!.Trim()).Distinct(StringComparer.OrdinalIgnoreCase)];

    private static string ComparisonKey(string? value) => value?.Trim().ToUpperInvariant() ?? string.Empty;

    private static string? NonBlank(string? value) => string.IsNullOrWhiteSpace(value) ? null : value.Trim();
}
