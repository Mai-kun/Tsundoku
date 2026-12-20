using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Media.UpdateMedia;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using Microsoft.Data.Sqlite;
using Xunit;

namespace MediaTracker.Tests;

public class MediaMetadataApplierTests
{
    private class TestMediaItem : MediaItem { public TestMediaItem() { Title = "Test"; } }

    [Theory]
    [InlineData(null, "Old")]
    [InlineData("Old, Personal", "Old, Personal")]
    [InlineData("", "")]
    public async Task LibraryTags_SurviveEnrichmentAndRefresh(string? edit, string expected)
    {
        var movie = new Movie { Title = "Demo", Tags = "Old" };
        var source = new ExternalMediaDto
        {
            Type = "Movie",
            Title = "Demo",
            ExternalId = "42",
            Tags = ["Provider"]
        };

        MediaItemUpdater.Apply(movie, new UpdateMediaRequest { Tags = edit });
        movie.Tags.Should().Be(expected);
        MediaMetadataApplier.ApplyIfMissing(movie, source);
        movie.Tags.Should().Be(expected);
        await MediaMetadataApplier.ApplyOverwriteAsync(movie, source, new StubImageStorage(), CancellationToken.None);
        movie.Tags.Should().Be(expected);
        source.Tags.Should().Equal("Provider");
    }

    [Fact]
    public void RemoveDisabledRatings_ShouldFilterCorrectly()
    {
        var item = new TestMediaItem { Title = "Test", ExternalRatingsJson = "[{\"Source\":\"MAL\",\"Score\":9.0},{\"Source\":\"TMDb\",\"Score\":8.0}]" };
        var disabled = new HashSet<string> { "mal" };

        MediaMetadataApplier.RemoveDisabledRatings(item, disabled);

        item.ExternalRatingsJson.Should().Contain("TMDb");
        item.ExternalRatingsJson.Should().NotContain("MAL");
    }

    [Theory]
    [InlineData(null, false)]
    [InlineData("", false)]
    [InlineData("{\"Source\":", false)] // unreadable payload is left untouched
    [InlineData("[{\"Source\":\"MAL\",\"Score\":9.0}]", true)] //kept rows are re-serialized → normalized payload
    public void RemoveDisabledRatings_ShouldBeStable_WhenNothingChanges(string? json, bool expectedChange)
    {
        var item = new TestMediaItem { Title = "Test", ExternalRatingsJson = json };
        MediaMetadataApplier.RemoveDisabledRatings(item, new HashSet<string> { "anilist" }).Should().Be(expectedChange);
        if (!expectedChange)
        {
            item.ExternalRatingsJson.Should().Be(json);
        }
    }

    [Fact]
    public void RemoveDisabledRatings_ShouldWipePayload_WhenAllSourcesDisabled()
    {
        var item = new TestMediaItem { Title = "Test", ExternalRatingsJson = "[{\"Source\":\"MAL\",\"Score\":9.0}]" };

        MediaMetadataApplier.RemoveDisabledRatings(item, new HashSet<string> { "MAL" }).Should().BeTrue();

        item.ExternalRatingsJson.Should().BeNull();
        item.ExternalRating.Should().BeNull();
        item.ExternalRatingVotes.Should().BeNull();
    }

    [Fact]
    public void RemoveDisabledRatings_ShouldDropRowsWithoutSource()
    {
        var item = new TestMediaItem { Title = "Test", ExternalRatingsJson = "[{\"Score\":9.0},{\"Source\":\"K\u0418n\",\"Score\":7.0}]" };

        MediaMetadataApplier.RemoveDisabledRatings(item, new HashSet<string> { "kinopoisk" }).Should().BeTrue();

        item.ExternalRatingsJson.Should().NotContain("Score\":9");
    }

    [Theory]
    [InlineData(null, false)]
    [InlineData("not-a-url", false)]
    [InlineData("https://example.com/x.png", true)]
    [InlineData("HTTP://EXAMPLE.COM", true)]
    public void IsExternalUrl_ShouldClassifyUrls(string? url, bool expected) =>
        MediaMetadataApplier.IsExternalUrl(url).Should().Be(expected);

    // ---- ApplyIfMissing: fills gaps only ----

    [Fact]
    public void ApplyIfMissing_ShouldFillBlankFields_OnMovie()
    {
        var movie = new Movie { Title = "Dune" };
        var external = new ExternalMediaDto
        {
            ExternalId = "123",
            Title = "Dune (ignored, overwrite never touches user title here)",
            Type = "movie",
            Description = "Space epic",
            RuntimeMinutes = 155,
            Studio = "Warner",
            Director = "Denis Villeneuve",
            OriginalTitle = "Dune Part One",
            Genres = [" Sci-Fi "],
            ReleaseYear = 2021,
            ReleaseStatus = "FINISHED",
            Cast = [new CastMemberDto("Timothee", "Paul", null)],
        };

        MediaMetadataApplier.ApplyIfMissing(movie, external).Should().BeTrue();

        movie.Description.Should().Be("Space epic");
        movie.DurationMinutes.Should().Be(155);
        movie.Studio.Should().Be("Warner");
        movie.Director.Should().Be("Denis Villeneuve");
        movie.RomajiTitle.Should().Be("Dune Part One");
        movie.Genres.Should().Be("sci_fi");
        movie.ReleaseYear.Should().Be(2021);
        movie.ReleaseStatus.Should().Be("FINISHED");
        movie.CastJson.Should().Contain("Paul");
    }

    [Fact]
    public void ApplyIfMissing_ShouldNotOverwriteUserValues()
    {
        var movie = new Movie { Title = "Dune", Description = "User wrote this", DurationMinutes = 999, Studio = "User" };
        var external = new ExternalMediaDto
        {
            ExternalId = "123",
            Title = "Different",
            Type = "movie",
            Description = "Provider text",
            RuntimeMinutes = 155,
            Studio = "Warner",
        };

        MediaMetadataApplier.ApplyIfMissing(movie, external).Should().BeFalse();

        movie.Description.Should().Be("User wrote this");
        movie.DurationMinutes.Should().Be(999);
        movie.Studio.Should().Be("User");
    }

    [Fact]
    public void ApplyIfMissing_ShouldFillBookGaps()
    {
        var book = new Book { Title = "The Hobbit", Author = null! };
        var external = new ExternalMediaDto
        {
            ExternalId = "b1",
            Title = "The Hobbit",
            Type = "book",
            Author = "Tolkien",
            TotalCount = 310,
        };

        MediaMetadataApplier.ApplyIfMissing(book, external).Should().BeTrue();

        book.Author.Should().Be("Tolkien");
        book.TotalPages.Should().Be(310);
    }

    [Fact]
    public void ApplyIfMissing_ShouldStoreBindingLabelOnClassicBook()
    {
        // LiveLib/OpenLibrary books are "classic" — the guard shields the novel taxonomy, but the
        // physical binding must still land on the row so the edition section stops guessing e-book.
        var book = new Book { Title = "Маленький принц", Author = string.Empty, Format = "book" };
        var external = new ExternalMediaDto
        {
            ExternalId = "b2",
            ExternalSource = "LiveLib",
            Title = "Маленький принц",
            Type = "book",
            Format = "Мягкая обложка",
            TotalCount = 288,
        };

        MediaMetadataApplier.ApplyIfMissing(book, external).Should().BeTrue();

        book.Format.Should().Be("Мягкая обложка");
        book.TotalPages.Should().Be(288);
    }

    [Fact]
    public void ApplyIfMissing_ShouldNotClobberNovelTaxonomyWithBinding()
    {
        var book = new Book { Title = "Ранобэ", Author = string.Empty, Format = "light_novel" };
        var external = new ExternalMediaDto
        {
            ExternalId = "b3",
            ExternalSource = "RanobeLib",
            Title = "Ранобэ",
            Type = "book",
            Format = "Мягкая обложка",
        };

        // Nothing to fill on this row, and the novel taxonomy must not be touched by a binding.
        MediaMetadataApplier.ApplyIfMissing(book, external).Should().BeFalse();

        book.Format.Should().Be("light_novel");
    }

    [Fact]
    public void ApplyIfMissing_ShouldFillMangaGaps()
    {
        var manga = new Manga { Title = "One Piece" };
        var external = new ExternalMediaDto
        {
            ExternalId = "m1",
            Title = "One Piece",
            Type = "manga",
            Chapters = 1122,
            Volumes = 105,
            Author = "Oda",
            RomajiTitle = "One Piece",
            MangaFormat = "MANGA",
        };

        MediaMetadataApplier.ApplyIfMissing(manga, external).Should().BeTrue();

        manga.TotalChapters.Should().Be(1122);
        manga.TotalVolumes.Should().Be(105);
        manga.Author.Should().Be("Oda");
        manga.RomajiTitle.Should().Be("One Piece");
        manga.Format.Should().Be("MANGA");
    }

    [Fact]
    public void ApplyIfMissing_ShouldFillGameStudioAndFallbackReleaseStatus()
    {
        var game = new VideoGame { Title = "Portal", Platform = "PC" };
        var external = new ExternalMediaDto
        {
            ExternalId = "g1",
            Title = "Portal",
            Type = "game",
            Studio = "Valve",
            EndDate = "2007-10-10",
        };

        MediaMetadataApplier.ApplyIfMissing(game, external).Should().BeTrue();

        game.Studio.Should().Be("Valve");
        // No explicit release status; the past end date derives one
        game.ReleaseStatus.Should().NotBeNullOrWhiteSpace();
    }

    [Fact]
    public void ApplyIfMissing_ShouldCreateFirstSeason_FromBareEpisodeCount()
    {
        var show = new TvShow { Title = "Severance" };
        var external = new ExternalMediaDto
        {
            ExternalId = "tv1",
            Title = "Severance",
            Type = "tvshow",
            TotalCount = 9,
            RuntimeMinutes = 45,
            Studio = "Apple TV+",
        };

        MediaMetadataApplier.ApplyIfMissing(show, external).Should().BeTrue();

        show.EpisodeDurationMinutes.Should().Be(45);
        show.Studio.Should().Be("Apple TV+");
        show.Network.Should().Be("Apple TV+");
        show.Seasons.Should().ContainSingle(s => s.TotalEpisodes == 9);
    }

    [Fact]
    public void ApplyIfMissing_ShouldCreateSeasons_FromSeasonList_OnlyWhenEmpty()
    {
        var show = new TvShow { Title = "Severance" };
        var external = new ExternalMediaDto
        {
            ExternalId = "tv1",
            Title = "Severance",
            Type = "tvshow",
            Seasons =
            [
                new ExternalSeasonDto { Number = 1, Title = "S1", TotalEpisodes = 9 },
                new ExternalSeasonDto { Number = 2, Title = "S2", TotalEpisodes = 10 },
            ],
        };

        MediaMetadataApplier.ApplyIfMissing(show, external).Should().BeTrue();
        show.Seasons.Should().HaveCount(2);

        // Фиктивно "user data": refresh must not pile up duplicates
        var before = show.Seasons.Count;
        MediaMetadataApplier.ApplyIfMissing(show, external).Should().BeFalse();
        show.Seasons.Should().HaveCount(before);
    }

    [Fact]
    public void ApplyIfMissing_ShouldReportNoChange_WhenNothingToFill()
    {
        var movie = new Movie
        {
            Title = "Complete",
            Description = "d",
            Studio = "s",
            Director = "dir",
            RomajiTitle = "r",
            DurationMinutes = 100,
            Genres = "Sci-Fi",
            ReleaseYear = 2001,
            ReleaseDate = new DateTime(2001, 1, 1),
            ReleaseStatus = "FINISHED",
            CreatorImageUrl = "local/co.jpg",
        };
        var external = new ExternalMediaDto { ExternalId = "x", Title = "Complete", Type = "movie" };

        MediaMetadataApplier.ApplyIfMissing(movie, external).Should().BeFalse();
    }

    // ---- ApplyOverwriteAsync: provider data is authoritative ----

    private sealed class StubImageStorage : MediaTracker.Server.Infrastructure.Storage.IImageStorageService
    {
        public List<string> SavedUrls = [];
        public List<(Guid ItemId, string CoverId)> DeletedVariants = [];

        public Task<string?> SaveCoverAsync(string externalUrl, Guid itemId, CancellationToken ct = default, string folder = "cover")
        {
            SavedUrls.Add(externalUrl);
            return Task.FromResult<string?>($"/media-assets/{itemId}/{folder}/thumb.webp");
        }

        public Task<MediaCoverItemDto?> SaveCoverVariantAsync(
            string externalUrl, Guid itemId, string? source = null, CancellationToken ct = default)
        {
            SavedUrls.Add(externalUrl);
            return Task.FromResult<MediaCoverItemDto?>(new MediaCoverItemDto(
                "v1",
                $"/media-assets/{itemId}/covers/v1/thumb.webp",
                $"/media-assets/{itemId}/covers/v1/original.webp",
                source,
                DateTime.UtcNow));
        }

        public Task<MediaCoverItemDto?> SaveCoverVariantAsync(
            Stream content, Guid itemId, string? source = null, CancellationToken ct = default) =>
            Task.FromResult<MediaCoverItemDto?>(new MediaCoverItemDto(
                "v1",
                $"/media-assets/{itemId}/covers/v1/thumb.webp",
                $"/media-assets/{itemId}/covers/v1/original.webp",
                source,
                DateTime.UtcNow));

        public void DeleteCoverVariant(Guid itemId, string coverId) => DeletedVariants.Add((itemId, coverId));

        public void DeleteCover(string? localCoverUrl) { }

        public void DeleteMediaFolder(Guid mediaId) { }

        public Task<MediaGalleryItemDto?> SaveGalleryImageAsync(Stream content, Guid itemId, string? title = null, CancellationToken ct = default)
        {
            throw new NotImplementedException();
        }

        public void DeleteGalleryImage(Guid itemId, string imgId)
        {
            throw new NotImplementedException();
        }
    }

    [Fact]
    public async Task ApplyOverwrite_ShouldOverwriteAuthoritativeFields()
    {
        var movie = new Movie
        {
            Title = "Old user title",
            Description = "Will be replaced",
            Score = 8,
            Studio = "Gone",
            Director = "Gone",
            DurationMinutes = 1,
            ExternalRatingsJson = "old",
        };
        var external = new ExternalMediaDto
        {
            ExternalId = "123",
            Title = "Dune",
            Type = "movie",
            ExternalSource = "TMDb",
            Description = "Provider synopsis",
            CoverUrl = "https://cdn/dune.jpg",
            RuntimeMinutes = 155,
            Studio = "Warner",
            Director = "Denis Villeneuve",
            OriginalLanguage = "en",
            CountryOfOrigin = "US",
            Rating = 8.4,
            RatingVotes = 1234,
            ReleaseDate = "2021-10-22",
            Genres = ["Sci-Fi"],
            Cast = [new CastMemberDto("Timothee", "Paul", null)],
            Staff = [new ExternalStaffMemberDto("Denis Villeneuve", "Director", null)],
            Ratings = [new ExternalRatingDto { Source = "TMDB", Rating = 8.4, Votes = 1234 }],
        };

        await MediaMetadataApplier.ApplyOverwriteAsync(movie, external, new StubImageStorage(), CancellationToken.None);

        movie.Title.Should().Be("Dune");
        movie.Description.Should().Be("Provider synopsis");
        movie.CoverUrl.Should().Be($"/media-assets/{movie.Id}/cover/thumb.webp");
        movie.CoversJson.Should().NotBeNullOrEmpty();
        movie.ExternalId.Should().Be("123");
        movie.ExternalSource.Should().Be("TMDb");
        movie.ExternalRating.Should().Be(8.4);
        movie.ExternalRatingVotes.Should().Be(1234);
        movie.OriginalLanguage.Should().Be("en");
        movie.CountryOfOrigin.Should().Be("US");
        movie.CastJson.Should().Contain("Paul");
        movie.StaffJson.Should().Contain("Denis Villeneuve");
        movie.ReleaseDate.Should().Be(new DateTime(2021, 10, 22));
        movie.Genres.Should().Be("sci_fi");
        movie.DurationMinutes.Should().Be(155);
        movie.Studio.Should().Be("Warner");
        movie.Director.Should().Be("Denis Villeneuve");
        movie.ExternalRatingsJson.Should().NotBeNullOrWhiteSpace();
    }

    [Fact]
    public async Task ApplyOverwrite_ShouldKeepLocalCover_WhenSourceHasNone()
    {
        var movie = new Movie { Title = "Old", CoverUrl = "local/keep.webp", Score = 1 };
        var external = new ExternalMediaDto { ExternalId = "e", Title = "New", Type = "movie" };

        await MediaMetadataApplier.ApplyOverwriteAsync(movie, external, new StubImageStorage(), CancellationToken.None);

        movie.Title.Should().Be("New");
        movie.CoverUrl.Should().Be("local/keep.webp");
    }

    [Fact]
    public async Task ApplyOverwrite_ShouldKeepScoreAndProgress()
    {
        var manga = new Manga { Title = "Old", Score = 9, Status = MediaStatus.Completed };
        var external = new ExternalMediaDto { ExternalId = "e", Title = "New", Type = "manga", Rating = 6.1 };

        await MediaMetadataApplier.ApplyOverwriteAsync(manga, external, new StubImageStorage(), CancellationToken.None);

        manga.Score.Should().Be(9);
        manga.Status.Should().Be(MediaStatus.Completed);
        manga.ExternalRating.Should().Be(6.1);
    }

    [Fact]
    public async Task ApplyOverwrite_FailedWritePreservesPersistedCoverVariant()
    {
        using var db = MediaFixtures.CreateDatabase("Data Source=:memory:");
        var movie = new Movie { Title = "Old" };
        var variant = new MediaCoverItemDto(
            "abc1234567",
            $"/media-assets/{movie.Id}/covers/abc1234567/thumb.webp",
            $"/media-assets/{movie.Id}/covers/abc1234567/original.webp",
            "TMDb", DateTime.UtcNow, "https://cdn/old.jpg");
        movie.CoverUrl = variant.ThumbUrl;
        movie.CoversJson = MediaCoverCollection.Serialize([variant]);
        await db.InsertMediaItemAsync(movie);
        await db.ExecuteFixtureSqlAsync("""
            CREATE TRIGGER reject_refresh BEFORE UPDATE ON MediaItems
            BEGIN SELECT RAISE(ABORT, 'fixture refresh failed'); END;
            """);

        var storage = new StubImageStorage();
        var external = new ExternalMediaDto
        {
            ExternalId = "e",
            Title = "New",
            Type = "movie",
            ExternalSource = "TMDb",
            CoverUrl = "https://cdn/new.jpg",
        };
        await MediaMetadataApplier.ApplyOverwriteAsync(
            movie, external, storage, CancellationToken.None, fillMissing: false, updateMainCover: false);

        movie.CoverUrl.Should().Be($"/media-assets/{movie.Id}/cover/thumb.webp");
        MediaCoverCollection.Parse(movie.CoversJson).Should().ContainSingle().Which.SourceUrl.Should().Be(external.CoverUrl);
        var failure = await Assert.ThrowsAsync<SqliteException>(() => db.UpdateMediaItemAsync(movie));
        failure.Message.Should().Contain("fixture refresh failed");

        var stored = await db.LoadMediaItemAsync(movie.Id);
        stored!.CoverUrl.Should().Be(variant.ThumbUrl);
        MediaCoverCollection.Parse(stored.CoversJson).Should().ContainSingle().Which.Id.Should().Be(variant.Id);
        storage.DeletedVariants.Should().BeEmpty();
    }

    [Fact]
    public async Task ApplyOverwrite_ShouldNotDuplicateCover_WhenRefreshedTwiceWithSameSource()
    {
        var movie = new Movie { Title = "Old" };
        var external = new ExternalMediaDto
        {
            ExternalId = "e",
            Title = "New",
            Type = "movie",
            ExternalSource = "TMDb",
            CoverUrl = "https://cdn/dune.jpg",
        };
        var storage = new StubImageStorage();

        await MediaMetadataApplier.ApplyOverwriteAsync(movie, external, storage, CancellationToken.None);
        await MediaMetadataApplier.ApplyOverwriteAsync(movie, external, storage, CancellationToken.None);

        var covers = MediaCoverCollection.Parse(movie.CoversJson);
        covers.Should().HaveCount(1);
        covers[0].Source.Should().Be("TMDb");
        // The source's URL did not change, so the cover must not be re-downloaded.
        storage.SavedUrls.Should().HaveCount(1);
    }
}
