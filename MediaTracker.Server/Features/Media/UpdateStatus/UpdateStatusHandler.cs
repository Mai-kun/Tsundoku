using FluentValidation;
using MediaTracker.Server.Common.Http;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.Media.UpdateStatus;

public sealed record UpdateStatusCommand(Guid Id, MediaStatus Status, string? DropReason = null, string? DropNotes = null, string? CycleToken = null);

public interface IUpdateStatusHandler
{
    Task<Result> HandleAsync(UpdateStatusCommand command, CancellationToken ct);
}

public sealed class UpdateStatusHandler(
    AppDbContext db,
    IValidator<UpdateStatusRequest> validator,
    IMemoryCache cache) : IUpdateStatusHandler
{
    public async Task<Result> HandleAsync(UpdateStatusCommand command, CancellationToken ct)
    {
        var validation = await validator.ValidateAsync(
            new UpdateStatusRequest
            {
                Status = command.Status,
                DropReason = command.DropReason,
                DropNotes = command.DropNotes,
            },
            ct);
        if (validation.ToError() is { } validationError)
        {
            return Result.Failure(validationError);
        }

        await using var transaction = await db.BeginWriteTransactionAsync(ct);
        var item = await db.LoadMediaItemAsync(command.Id, ct, transaction);

        if (item is null)
        {
            return Result.Failure(Error.NotFound($"Media item '{command.Id}' was not found."));
        }

        if (command.CycleToken != item.CycleToken)
            return Result.Failure(Error.Conflict("The consumption cycle has changed. Reload this item."));

        var previousStatus = item.Status;
        var dates = CycleDates.Capture(item);

        // The entity sets timestamps and resets progress when leaving Completed.
        item.ChangeStatus(command.Status);
        if (await dates.ValidateAsync(item, transaction, ct, automatic: true) is { } dateError)
            return Result.Failure(dateError);

        if (command.Status == MediaStatus.Dropped)
        {
            if (previousStatus != MediaStatus.Dropped || command.DropReason is not null)
            {
                item.DropReason = string.IsNullOrWhiteSpace(command.DropReason) ? null : command.DropReason;
            }

            if (previousStatus != MediaStatus.Dropped || command.DropNotes is not null)
            {
                item.DropNotes = string.IsNullOrWhiteSpace(command.DropNotes) ? null : command.DropNotes;
            }
        }
        else
        {
            item.DropReason = null;
            item.DropNotes = null;
        }

        item.MarkUpdated();

        var statusChanged = item.Status != previousStatus;
        if (statusChanged)
        {
            item.LastActivityAt = DateTime.UtcNow;
        }

        await db.UpdateMediaItemAsync(item, ct, transaction: transaction, writeCycleProgress: true);

        if (statusChanged && previousStatus == MediaStatus.Completed && item is TvShow show)
        {
            foreach (var season in show.Seasons)
            {
                await db.InsertTvSeasonAsync(season, ct, transaction, writeCycleProgress: true);
            }
        }

        if (statusChanged)
        {
            await db.InsertMediaEventAsync(MediaEventRecorder.StatusChanged(item, previousStatus, item.Status), ct, transaction);
        }

        await transaction.CommitAsync(ct);

        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);
        MediaListCache.Invalidate();
        return Result.Success();
    }
}
