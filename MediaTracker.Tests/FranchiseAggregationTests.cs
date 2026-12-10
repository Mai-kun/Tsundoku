using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Franchises;
using MediaTracker.Server.Features.Media.MediaContract;
using Xunit;

namespace MediaTracker.Tests;

public sealed class FranchiseAggregationTests
{
    [Fact]
    public void DetailsCombineLiveDataInNaturalMemberOrder()
    {
        var firstDay = new DateTime(2026, 1, 1, 0, 0, 0, DateTimeKind.Utc);
        var secondDay = firstDay.AddDays(1);
        var thirdDay = firstDay.AddDays(2);
        var first = new Book
        {
            Title = "Cycle 2",
            Author = "Author One, Cowriter",
            CoverUrl = "/covers/2",
            StartedAt = firstDay,
            FinishedAt = secondDay,
            UpdatedAt = firstDay,
            CurrentPage = 100,
            TotalPages = 100,
            TotalChapters = 10,
            Score = 6,
            Description = "Original synopsis",
            TranslatedSynopsis = "Translated synopsis",
            Genres = """["Fantasy","action"]""",
            ExternalRatingsJson = """[{"source":"MangaLib","score":6},{"source":"LiveLib","score":7}]""",
            QuotesJson = """[{"id":"q1","text":"A quote","pageOrContext":"12","createdAt":"2026-01-01"}]""",
            Notes = "Reader notes",
            StaffJson = """[{"name":"Staff One","role":"Writer"}]""",
            AttachmentsJson = MediaAttachmentCollection.SerializeAttachments([new("book.epub", "Book.epub", 10, null, firstDay)]),
            GalleryJson = MediaAttachmentCollection.SerializeGallery([new("img1", "/thumb/1", "/original/1", null, firstDay)]),
        };
        first.SetStatus(MediaStatus.Completed);
        var second = new Book
        {
            Title = "Cycle 10",
            Author = "author one",
            CoverUrl = "/covers/10",
            StartedAt = secondDay,
            UpdatedAt = thirdDay,
            CurrentPage = 50,
            TotalPages = 200,
            TotalChapters = 25,
            Score = 8,
            ReleaseStatus = "announced",
            Genres = """["fantasy","drama","Unknown custom tag"]""",
            ExternalRatingsJson = """[{"source":"mangalib","score":8}]""",
            StaffJson = """[{"name":"staff one","role":"writer"}]""",
            GalleryJson = MediaAttachmentCollection.SerializeGallery([new("img2", "/thumb/1", "/original/1", null, secondDay)]),
        };
        second.SetStatus(MediaStatus.InProgress);
        var franchise = new Franchise
        {
            Id = Guid.NewGuid(),
            Name = "Cycle",
            CustomTitle = "My cycle",
            MediaType = "book",
            PrimaryCoverMediaId = second.Id,
        };

        var details = FranchiseAggregation.Build(franchise, [second, first]);

        details.Summary.Title.Should().Be("My cycle");
        details.Summary.StartedAt.Should().Be(firstDay);
        details.Summary.CompletedAt.Should().BeNull();
        details.Summary.SortActivityDate.Should().Be(thirdDay);
        details.Summary.CompletionStatus.Should().Be(MediaStatus.InProgress);
        details.Summary.ReleaseStatus.Should().Be(ReleaseStatusRules.Releasing);
        details.Summary.TotalPages.Should().Be(300);
        details.Summary.TotalChapters.Should().Be(35);
        details.Summary.UserRating.Should().Be(7);
        details.Summary.Genres.Should().BeEquivalentTo(["fantasy", "action", "drama"]);
        details.Summary.Authors.Should().Equal("Author One", "Cowriter");
        details.Summary.PrimaryCoverMediaId.Should().Be(second.Id);
        details.Summary.CoverUrl.Should().Be(second.CoverUrl);
        details.PooledCovers.Select(cover => cover.MediaId).Should().Equal(first.Id, second.Id);
        details.Members.Select(member => member.Id).Should().Equal(first.Id, second.Id);
        details.Synopses[0].Synopsis.Should().Be("Translated synopsis");
        details.Progress.CompletedMembers.Should().Be(1);
        details.Progress.SumCurrent.Should().Be(150);
        details.Progress.SumTotal.Should().Be(300);
        details.Progress.TotalTimeMinutes.Should().Be(225);
        details.Quotes.Should().ContainSingle().Which.MediaId.Should().Be(first.Id);
        details.Notes.Should().ContainSingle().Which.MemberTitle.Should().Be(first.Title);
        details.Files.Should().ContainSingle().Which.File.FileName.Should().Be("Book.epub");
        details.Staff.Should().ContainSingle();
        details.Gallery.Should().ContainSingle();
        details.ExternalRatings.Should().Contain(rating => rating.Source == "MangaLib" && rating.Rating == 7 && rating.RatedMembers == 2);
        details.MemberProgress.Select(member => member.ProgressUnit).Should().Equal("pages", "pages");
        details.MemberProgress[0].ExternalRatings.Should().BeEquivalentTo(
            new[] { new FranchiseExternalRatingDto("MangaLib", 6, 1), new FranchiseExternalRatingDto("LiveLib", 7, 1) });
        details.MemberProgress[1].ExternalRatings.Should().ContainSingle()
            .Which.Rating.Should().Be(8);

        second.SetStatus(MediaStatus.Completed);
        second.FinishedAt = thirdDay;
        second.Notes = "Finished the volume";
        franchise.UserRatingOverride = 9.5;
        var completed = FranchiseAggregation.Build(franchise, [second, first]);

        completed.Summary.CompletionStatus.Should().Be(MediaStatus.Completed);
        completed.Summary.CompletedAt.Should().Be(thirdDay);
        completed.Summary.UserRating.Should().Be(9.5);
        completed.Notes.Should().Contain(note => note.MediaId == second.Id && note.Notes == second.Notes);
    }

    [Theory]
    [InlineData(MediaStatus.Completed, MediaStatus.Planned, MediaStatus.InProgress)]
    [InlineData(MediaStatus.Completed, MediaStatus.Dropped, MediaStatus.Completed)]
    [InlineData(MediaStatus.Planned, MediaStatus.Planned, MediaStatus.Planned)]
    [InlineData(MediaStatus.Planned, MediaStatus.Dropped, MediaStatus.OnHold)]
    [InlineData(MediaStatus.OnHold, MediaStatus.Dropped, MediaStatus.OnHold)]
    [InlineData(MediaStatus.Dropped, MediaStatus.Dropped, MediaStatus.Dropped)]
    public void DeterminesStatusFromAllMembers(MediaStatus firstStatus, MediaStatus secondStatus, MediaStatus expected)
    {
        var first = new Manga { Title = "First", FranchiseOrder = 2 };
        var second = new Manga { Title = "Second", FranchiseOrder = 1 };
        first.SetStatus(firstStatus);
        second.SetStatus(secondStatus);

        var details = FranchiseAggregation.Build(new Franchise { Name = "Cycle", MediaType = "manga" }, [first, second]);

        details.Summary.CompletionStatus.Should().Be(expected);
        details.Members.Select(member => member.Id).Should().Equal(second.Id, first.Id);
    }

    [Theory]
    [InlineData("book", 0, "pages")]
    [InlineData("light_novel", 0, "chapters")]
    [InlineData("web_novel", 0, "chapters")]
    [InlineData("book", 2, "volumes")]
    public void MemberProgressUsesTheBooksTrackedUnit(string format, int volumes, string unit)
    {
        var book = new Book { Title = "Title", Author = "Author", Format = format, TotalVolumes = volumes };
        var details = FranchiseAggregation.Build(new Franchise { Name = "Cycle", MediaType = "book" }, [book]);

        details.MemberProgress.Should().ContainSingle().Which.ProgressUnit.Should().Be(unit);
    }
}
