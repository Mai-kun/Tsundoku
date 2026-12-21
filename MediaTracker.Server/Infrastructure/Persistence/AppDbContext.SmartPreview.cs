using System.Runtime.CompilerServices;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;

namespace MediaTracker.Server.Infrastructure.Persistence;

public sealed partial class AppDbContext
{
    // One SQLite snapshot, no OFFSET rescans. Only the current batch and four
    // winning covers need to survive while the evaluator scans the library.
    internal async IAsyncEnumerable<List<MediaItem>> ReadSmartPreviewBatchesAsync(
        bool includeEpisodeCounts, [EnumeratorCancellation] CancellationToken ct)
    {
        const int batchSize = 256;
        var connection = await OpenConnectionAsync(ct);
        using var command = connection.CreateCommand();
        var episodes = includeEpisodeCounts
            ? ", (SELECT SUM(s.TotalEpisodes) FROM TvSeasons s WHERE s.TvShowId = m.Id) AS EpisodeCount"
            : "";
        command.CommandText = $"SELECT {ListMediaItemColumns}{episodes} FROM MediaItems m WHERE {VisibleMediaPredicate}";
        command.Parameters.AddWithValue("@needsReview", (int)SyncStatus.NeedsReview);
        using var reader = await command.ExecuteReaderAsync(ct);
        var ordinals = new MediaItemOrdinals(reader, includeDetailBlobs: false);
        var episodeOrdinal = includeEpisodeCounts ? reader.GetOrdinal("EpisodeCount") : -1;
        var batch = new List<MediaItem>(batchSize);
        while (await reader.ReadAsync(ct))
        {
            ct.ThrowIfCancellationRequested();
            var row = ReadMediaItemRow(reader, in ordinals);
            var item = ToLibraryEntity(row, null, null);
            // TotalEpisodesCount sums seasons. Project just the aggregate for
            // that rule instead of loading every season's episode data.
            if (item is TvShow show && includeEpisodeCounts && !reader.IsDBNull(episodeOrdinal))
            {
                show.Seasons.Add(new TvSeason { Title = "", TotalEpisodes = reader.GetInt32(episodeOrdinal) });
            }
            batch.Add(item);
            if (batch.Count < batchSize) continue;
            yield return batch;
            batch = new List<MediaItem>(batchSize);
        }
        if (batch.Count > 0) yield return batch;
    }
}
