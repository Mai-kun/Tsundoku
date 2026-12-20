using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Franchises;

namespace MediaTracker.Server.Features.Media.GetMediaStats;

internal static class FranchiseStatistics
{
    public static IReadOnlyCollection<MediaItem> ProjectTitles(
        IReadOnlyCollection<MediaItem> items, IReadOnlyCollection<Franchise> franchises)
    {
        if (franchises.Count == 0) return items;

        var catalog = franchises.ToDictionary(franchise => franchise.Id);
        var counted = new List<MediaItem>();
        var grouped = new Dictionary<Guid, List<MediaItem>>();
        foreach (var item in items)
        {
            if (item.FranchiseId is not { } id || !catalog.ContainsKey(id))
            {
                counted.Add(item);
                continue;
            }

            if (!grouped.TryGetValue(id, out var members))
            {
                grouped.Add(id, members = []);
            }
            members.Add(item);
        }

        foreach (var (id, members) in grouped)
        {
            var group = FranchiseAggregation.Summarize(catalog[id], members);
            MediaItem countedTitle = members[0] switch
            {
                Book first => new Book
                {
                    Title = group.Title,
                    Author = string.Empty,
                    CurrentPage = members.OfType<Book>().Sum(member => member.CurrentPage),
                    Format = first.Format,
                    // Mixed units and partial totals cannot describe the whole franchise.
                    TotalPages = members.All(m => m is Book { Format: not ("light_novel" or "web_novel"), TotalPages: > 0 })
                        ? group.TotalPages : 0,
                    CurrentChapter = members.OfType<Book>().Sum(member => member.CurrentChapter),
                    TotalChapters = members.All(m => m is Book
                        { Format: "light_novel" or "web_novel", CurrentChapter: not null, TotalChapters: > 0 })
                        ? members.OfType<Book>().Sum(member => member.TotalChapters) : null,
                },
                Manga => new Manga
                {
                    Title = group.Title,
                    CurrentChapter = members.OfType<Manga>().Sum(member => member.CurrentChapter),
                    TotalChapters = members.All(m => m is Manga { TotalChapters: > 0 })
                        ? group.TotalChapters : null,
                },
                VideoGame game => new VideoGame
                {
                    Title = group.Title,
                    Platform = game.Platform,
                    HoursPlayed = members.OfType<VideoGame>().Sum(member => member.HoursPlayed),
                },
                TvShow show => new TvShow
                {
                    Title = group.Title,
                    IsAnime = show.IsAnime,
                    Seasons = members.All(m => m is TvShow { Seasons.Count: > 0 })
                        ? members.OfType<TvShow>().SelectMany(member => member.Seasons).ToList() : [],
                },
                _ => new Movie { Title = group.Title, IsAnime = group.MediaType == "anime" },
            };
            countedTitle.Id = id;
            countedTitle.FranchiseId = id;
            countedTitle.Status = group.CompletionStatus;
            if (group.CompletionStatus == MediaStatus.Dropped)
            {
                var reasons = members.Select(m => m.DropReason?.Trim()).Distinct().Take(2).ToArray();
                countedTitle.DropReason = reasons.Length == 1 ? reasons[0] : null;
            }
            countedTitle.Score = group.UserRating is { } score
                ? (int)Math.Round(score, MidpointRounding.AwayFromZero)
                : null;
            countedTitle.Genres = string.Join(',', group.Genres);
            countedTitle.FinishedAt = group.CompletedAt;
            countedTitle.StartedAt = group.StartedAt;
            countedTitle.CreatedAt = members.Min(member => member.CreatedAt);
            countedTitle.UpdatedAt = group.SortActivityDate;
            countedTitle.ReleaseYear = members.Min(member => member.ReleaseYear ?? member.ReleaseDate?.Year);
            countedTitle.CoverUrl = group.CoverUrl;
            var ratings = members.Where(item => item.ExternalRating is > 0).Select(item => item.ExternalRating);
            countedTitle.ExternalRating = ratings.Average();
            counted.Add(countedTitle);
        }

        return counted;
    }

    public static List<AuthorStatDto> CountAuthors(
        IReadOnlyCollection<MediaItem> members, IReadOnlyCollection<MediaItem> counted, bool onlyCompleted)
    {
        var eligible = counted.Where(item => !onlyCompleted || item.Status == MediaStatus.Completed)
            .Select(item => item.Id).ToHashSet();
        var counts = new Dictionary<string, HashSet<Guid>>(StringComparer.OrdinalIgnoreCase);
        foreach (var member in members)
        {
            var id = member.FranchiseId is { } groupId && eligible.Contains(groupId) ? groupId : member.Id;
            if (!eligible.Contains(id)) continue;

            foreach (var name in FranchiseAggregation.AuthorsOf(member))
            {
                if (!counts.TryGetValue(name, out var titles))
                {
                    counts.Add(name, titles = []);
                }
                titles.Add(id);
            }
        }

        return counts.Select(pair => new AuthorStatDto(pair.Key, pair.Value.Count))
            .OrderByDescending(author => author.Count)
            .ThenBy(author => author.Author, StringComparer.OrdinalIgnoreCase)
            .Take(10)
            .ToList();
    }
}
