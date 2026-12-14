using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.External.EnrichMetadata;
using MediaTracker.Server.Features.External.RefreshMetadata;
using MediaTracker.Server.Features.Jobs;
using MediaTracker.Server.Infrastructure.Jobs;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Logging.Abstractions;
using Xunit;

namespace MediaTracker.Tests;

public sealed class MediaJobAdmissionTests
{
    private static Task NeverRun(IServiceProvider _, CancellationToken token, IProgress<JobProgressDto> progress) =>
        throw new InvalidOperationException("queued body must not start");

    [Fact]
    public async Task RejectedDirectRefreshAndEnrichment_NeverTouchExistingRow()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var item = new Movie { Title = "Original", SyncStatus = SyncStatus.Failed };
        await db.InsertMediaItemAsync(item);
        var jobs = new JobManager();
        for (var n = 0; n < JobManager.QueueCapacity; n++) jobs.Enqueue(null, "queued", NeverRun, highPriority: true);

        var refresh = new RefreshMetadataHandler(db, jobs);
        var enrich = new EnrichMetadataHandler(db, jobs, NullLogger<EnrichMetadataHandler>.Instance);
        await Assert.ThrowsAsync<JobQueueFullException>(() => refresh.HandleAsync(new(item.Id), default));
        await Assert.ThrowsAsync<JobQueueFullException>(() => enrich.HandleAsync(new(item.Id), default));
        Assert.Equal(SyncStatus.Failed, (await db.LoadMediaItemAsync(item.Id))!.SyncStatus);
    }

    [Fact]
    public async Task RejectedOptionalEnrichment_LeavesCommittedChangesAndRestoresReview()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var row = new Movie { Title = "Committed", SyncStatus = SyncStatus.Syncing, PendingMatchesJson = "[]" };
        await db.InsertMediaItemAsync(row);
        var jobs = new JobManager();
        for (var n = 0; n < JobManager.QueueCapacity; n++) jobs.Enqueue(null, "queued", NeverRun);
        Assert.False(jobs.TryEnqueueEnrichment(db, row.Id, row.Title, NeverRun));
        var after = await db.LoadMediaItemAsync(row.Id);
        Assert.Equal("Committed", after!.Title);
        Assert.Equal("[]", after.PendingMatchesJson);
        Assert.Equal(SyncStatus.NeedsReview, after.SyncStatus);
    }

    [Fact]
    public async Task CleanupFailureAfterRejection_DoesNotReportTheCommittedMutationAsFailed()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var row = new Movie { Title = "Committed", SyncStatus = SyncStatus.Syncing };
        await db.InsertMediaItemAsync(row);
        using var command = db.Connection.CreateCommand();
        command.CommandText = "CREATE TRIGGER reject_cleanup BEFORE UPDATE ON MediaItems BEGIN SELECT RAISE(ABORT, 'fixture'); END;";
        await command.ExecuteNonQueryAsync();
        var jobs = new JobManager();
        for (var n = 0; n < JobManager.QueueCapacity; n++) jobs.Enqueue(null, "queued", NeverRun);
        Assert.False(jobs.TryEnqueueEnrichment(db, row.Id, row.Title, NeverRun));
        Assert.Equal("Committed", (await db.LoadMediaItemAsync(row.Id))!.Title);
    }

    [Fact]
    public async Task CancelledJob_CannotReleaseAClaimAcquiredWhileCleanupWasPaused()
    {
        var connectionString = $"Data Source={Guid.NewGuid():N};Mode=Memory;Cache=Shared;Pooling=False";
        await using var firstDb = new AppDbContext(connectionString);
        await using var secondDb = new AppDbContext(connectionString);
        await firstDb.EnsureSchemaAsync();
        var item = new Movie { Title = "First", SyncStatus = SyncStatus.Syncing };
        await firstDb.InsertMediaItemAsync(item);

        var paused = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        using var resume = new ManualResetEventSlim();
        var jobs = new JobManager(releaseSync: (manager, ids) =>
        {
            Assert.Contains(item.Id, ids);
            paused.TrySetResult();
            Assert.True(resume.Wait(TimeSpan.FromSeconds(20)));
            MediaSyncRecovery.Release(firstDb, manager, ids);
        });
        var first = jobs.EnqueueMedia(item.Id, item.Title, NeverRun, [item.Id]);
        var cleanup = Task.Run(() => jobs.CancelJob(first));
        Guid second;
        try
        {
            await paused.Task.WaitAsync(TimeSpan.FromSeconds(20));
            second = jobs.EnqueueMedia(item.Id, "Second", NeverRun, [item.Id], highPriority: true);
            item.Title = "Second";
            item.SyncStatus = SyncStatus.Syncing;
            await secondDb.UpdateMediaItemAsync(item);
        }
        finally
        {
            resume.Set();
            Assert.True(await cleanup);
        }

        var after = await secondDb.LoadMediaItemAsync(item.Id);
        Assert.Equal("Second", after!.Title);
        Assert.Equal(SyncStatus.Syncing, after.SyncStatus);
        Assert.True(jobs.CancelJob(second));
        Assert.Equal(SyncStatus.Ready, (await secondDb.LoadMediaItemAsync(item.Id))!.SyncStatus);
        using var integrity = firstDb.Connection.CreateCommand();
        integrity.CommandText = "PRAGMA integrity_check;";
        Assert.Equal("ok", integrity.ExecuteScalar());
    }

    [Fact]
    public async Task OverlappingBatches_LastOwnerCanReleaseBeforeEitherWorkerReturns()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var row = new Movie { Title = "Merged", SyncStatus = SyncStatus.Syncing, PendingMatchesJson = "[]" };
        await db.InsertMediaItemAsync(row);
        var jobs = new JobManager();
        var first = jobs.EnqueueMedia(null, "First", NeverRun, [row.Id]);
        var second = jobs.EnqueueMedia(null, "Second", NeverRun, [row.Id], highPriority: true);
        var (_, firstToken) = (await jobs.TakeAsync(highPriority: false))!.Value;
        var (_, secondToken) = (await jobs.TakeAsync(highPriority: true))!.Value;

        MediaSyncRecovery.Release(db, jobs, [row.Id], firstToken, finalBatch: true);
        Assert.Equal(SyncStatus.Syncing, (await db.LoadMediaItemAsync(row.Id))!.SyncStatus);
        MediaSyncRecovery.Release(db, jobs, [row.Id], secondToken, finalBatch: true);
        Assert.Equal(SyncStatus.NeedsReview, (await db.LoadMediaItemAsync(row.Id))!.SyncStatus);

        await jobs.FinishAsync(first, null, null);
        await jobs.FinishAsync(second, null, null);
    }

    [Fact]
    public async Task CancelledBatch_OnlyReleasesClaimsWithoutAnotherOwner()
    {
        await using var db = new AppDbContext("Data Source=:memory:");
        await db.EnsureSchemaAsync();
        var a = new Movie { Title = "A", SyncStatus = SyncStatus.Syncing };
        var b = new Movie { Title = "B", SyncStatus = SyncStatus.Syncing };
        var c = new Movie { Title = "C", SyncStatus = SyncStatus.Syncing };
        await db.InsertMediaItemAsync(a);
        await db.InsertMediaItemAsync(b);
        await db.InsertMediaItemAsync(c);
        var jobs = new JobManager(releaseSync: (manager, ids) => MediaSyncRecovery.Release(db, manager, ids));
        var first = jobs.EnqueueMedia(null, "first", NeverRun, [a.Id, b.Id, c.Id]);
        var second = jobs.EnqueueMedia(b.Id, "second", NeverRun, [b.Id], highPriority: true);
        a.Title = "Updated after admission";
        await db.UpdateMediaItemAsync(a);
        c.SyncStatus = SyncStatus.Failed;
        await db.UpdateMediaItemAsync(c);

        Assert.True(jobs.CancelJob(first));
        var released = await db.LoadMediaItemAsync(a.Id);
        Assert.Equal(SyncStatus.Ready, released!.SyncStatus);
        Assert.Equal("Updated after admission", released.Title);
        Assert.Equal(SyncStatus.Syncing, (await db.LoadMediaItemAsync(b.Id))!.SyncStatus);
        Assert.Equal(SyncStatus.Failed, (await db.LoadMediaItemAsync(c.Id))!.SyncStatus);
        Assert.True(jobs.CancelJob(second));
        Assert.Equal(SyncStatus.Ready, (await db.LoadMediaItemAsync(b.Id))!.SyncStatus);
    }
}
