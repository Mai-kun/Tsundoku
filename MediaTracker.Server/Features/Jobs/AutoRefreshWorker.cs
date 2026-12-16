using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Jobs;

/// <summary>
/// Hourly sweep for titles whose auto-refresh date has come due. Five titles per cycle, three
/// seconds between API calls: the external providers throttle hard, and a burst poll reads exactly
/// like the scraping they ban for.
/// </summary>
public sealed class AutoRefreshWorker(
    IServiceScopeFactory scopeFactory,
    ILogger<AutoRefreshWorker> logger) : BackgroundService
{
    private static readonly TimeSpan StartupDelay = TimeSpan.FromSeconds(45);

    private static readonly TimeSpan CycleDelay = TimeSpan.FromHours(1);

    /// <summary>Cool-down between two providers calls inside one cycle.</summary>
    private static readonly TimeSpan PerItemDelay = TimeSpan.FromSeconds(3);

    private const int BatchSize = 5;

    // Probe the schedule index once in the same snapshot. Otherwise SQLite can
    // walk both media-type indexes for the OR even when no title is due.
    internal const string DueQuery = """
        SELECT Id FROM MediaItems
        WHERE EXISTS (SELECT 1 FROM MediaItems WHERE NextAutoRefreshAt <= @now)
          AND NextAutoRefreshAt IS NOT NULL
          AND NextAutoRefreshAt <= @now
          AND AutoRefreshOverrideDays IS NOT 0
          AND (MediaType IN ('Manga', 'TvShow') OR (MediaType = 'Movie' AND Movie_IsAnime = 1))
          AND ReleaseStatus IS NOT @finished
          AND Status != @dropped
        ORDER BY NextAutoRefreshAt
        LIMIT @batchSize;
        """;

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        try
        {
            await Task.Delay(StartupDelay, stoppingToken);
        }
        catch (OperationCanceledException)
        {
            return;
        }

        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                await RunCycleAsync(stoppingToken);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                return;
            }
            catch (Exception ex)
            {
                logger.LogWarning(ex, "[AutoRefresh] Cycle failed; retrying on the next tick");
            }

            try
            {
                await Task.Delay(CycleDelay, stoppingToken);
            }
            catch (OperationCanceledException)
            {
                return;
            }
        }
    }

    private async Task RunCycleAsync(CancellationToken ct)
    {
        using var scope = scopeFactory.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var aggregator = scope.ServiceProvider.GetRequiredService<MetadataAggregatorService>();

        var conn = await db.OpenConnectionAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = DueQuery;
        cmd.Parameters.Add(new Microsoft.Data.Sqlite.SqliteParameter("@now", DateTime.UtcNow));
        cmd.Parameters.Add(new Microsoft.Data.Sqlite.SqliteParameter("@finished", ReleaseStatusRules.Finished));
        cmd.Parameters.Add(new Microsoft.Data.Sqlite.SqliteParameter("@dropped", (int)MediaStatus.Dropped));
        cmd.Parameters.Add(new Microsoft.Data.Sqlite.SqliteParameter("@batchSize", BatchSize));

        var overdue = new List<Guid>();
        using (var reader = await cmd.ExecuteReaderAsync(ct))
        {
            while (await reader.ReadAsync(ct))
            {
                overdue.Add(reader.GetGuid(0));
            }
        }

        foreach (var id in overdue)
        {
            ct.ThrowIfCancellationRequested();
            await Task.Delay(PerItemDelay, ct);
            var item = await db.LoadMediaItemAsync(id, ct);
            if (item is null || !AutoRefreshRules.ShouldScheduleRefresh(item) ||
                item.NextAutoRefreshAt is not { } nextCheck || nextCheck > DateTime.UtcNow)
            {
                continue;
            }

            await AutoRefreshRunner.RunAsync(db, aggregator, logger, item, ct);
        }
    }
}
