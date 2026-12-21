using Dapper;
using FluentValidation;
using MediaTracker.Server.Common.Http;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Features.Media.Cycles;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.Media.UpdateProgress;

public sealed record UpdateProgressCommand(Guid Id, int CurrentProgress, string? BookUnit = null, string? CycleToken = null);

public interface IUpdateProgressHandler
{
    Task<Result> HandleAsync(UpdateProgressCommand command, CancellationToken ct);
}

public sealed class UpdateProgressHandler(
    AppDbContext db,
    IValidator<UpdateProgressRequest> validator,
    IMemoryCache cache) : IUpdateProgressHandler
{
    public async Task<Result> HandleAsync(UpdateProgressCommand command, CancellationToken ct)
    {
        var validation = await validator.ValidateAsync(
            new UpdateProgressRequest { CurrentProgress = command.CurrentProgress, BookUnit = command.BookUnit },
            ct);

        if (validation.ToError() is { } validationError)
        {
            return Result.Failure(validationError);
        }

        var progress = Math.Max(command.CurrentProgress, 0);
        await using var transaction = await db.BeginWriteTransactionAsync(ct);

        var now = DateTime.UtcNow;
        var idStr = command.Id.ToString().ToUpperInvariant();
        var item = await db.Connection.QueryFirstOrDefaultAsync<MediaItemRow>(
            """
            SELECT Id, CycleToken, CycleOrdinal, StartedAt, MediaType, Status, CurrentPage, TotalPages, CurrentChapter, TotalChapters,
                CurrentVolume, Manga_TotalVolumes, Book_Format, HoursPlayed
            FROM MediaItems WHERE Id = @id
            """,
            new { id = idStr }, transaction);
        if (item is null)
        {
            return Result.Failure(Error.Unsupported("Progress is not supported for this media type."));
        }

        if (command.CycleToken != item.CycleToken)
            return Result.Failure(Error.Conflict("The consumption cycle has changed. Reload this item."));

        if (string.Equals(item.MediaType, SqliteSchemaInitializer.MediaTypes.Book, StringComparison.OrdinalIgnoreCase))
        {
            var isNovel = string.Equals(item.Book_Format, "light_novel", StringComparison.OrdinalIgnoreCase)
                || string.Equals(item.Book_Format, "web_novel", StringComparison.OrdinalIgnoreCase);
            var unit = command.BookUnit ?? (isNovel ? "chapters" : "pages");
            var (counter, old, total, suffix) = unit switch
            {
                "chapters" => ("CurrentChapter", item.CurrentChapter ?? 0, item.TotalChapters, "гл."),
                "volumes" => ("CurrentVolume", item.CurrentVolume ?? 0, item.Manga_TotalVolumes, "т."),
                _ => ("CurrentPage", item.CurrentPage ?? 0, item.TotalPages, "стр."),
            };
            var next = total is > 0 ? Math.Min(progress, total.Value) : progress;
            if (await WriteProgressAsync(db, transaction, command.Id, item, $"{counter} = @next",
                old, next, now, ct) is { } error) return Result.Failure(error);
            await RecordProgressAsync(db, transaction, command.Id, $"{old} {suffix}", $"{next} {suffix}", ct);
        }
        else if (command.BookUnit is not null)
        {
            return Result.Failure(Error.Validation("BookUnit applies only to books."));
        }
        else if (string.Equals(item.MediaType, SqliteSchemaInitializer.MediaTypes.Manga, StringComparison.OrdinalIgnoreCase))
        {
            var old = item.CurrentChapter ?? 0;
            var next = item.TotalChapters is > 0 ? Math.Min(progress, item.TotalChapters.Value) : progress;
            if (await WriteProgressAsync(db, transaction, command.Id, item, "CurrentChapter = @next",
                old, next, now, ct) is { } error) return Result.Failure(error);
            await RecordProgressAsync(db, transaction, command.Id, $"{item.CurrentChapter} гл.", $"{next} гл.", ct);
        }
        else if (string.Equals(item.MediaType, SqliteSchemaInitializer.MediaTypes.Game, StringComparison.OrdinalIgnoreCase))
        {
            var old = item.HoursPlayed ?? 0;
            if (await WriteProgressAsync(db, transaction, command.Id, item, "HoursPlayed = @next",
                old, progress, now, ct) is { } error) return Result.Failure(error);
            await RecordProgressAsync(db, transaction, command.Id, $"{old} ч.", $"{progress} ч.", ct);
        }
        else
        {
            return Result.Failure(Error.Unsupported("Progress is not supported for this media type."));
        }

        await transaction.CommitAsync(ct);

        // List counters are cached, so a refetch must see the committed values.
        MediaListCache.Invalidate();
        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);
        return Result.Success();
    }

    /// <summary>
    /// Writes the type-specific counter and applies the only automatic status rule (rule 1): a
    /// 0 → 1 step promotes the title to InProgress. Any other progress change leaves the stored
    /// status untouched — dropped stays dropped, on hold stays on hold.
    /// </summary>
    private static async Task<Error?> WriteProgressAsync(
        AppDbContext db,
        SqliteTransaction transaction,
        Guid mediaId,
        MediaItemRow item,
        string counterSet,
        int oldProgress,
        int newProgress,
        DateTime now,
        CancellationToken ct)
    {
        var promotes = ProgressStepperRules.PromotesToInProgress(oldProgress, newProgress);
        var start = promotes && item.CycleOrdinal > 1 && item.StartedAt is null
            ? await CycleDates.PromotionStartAsync(mediaId, item.CycleOrdinal, now, transaction, ct)
            : now;
        if (start is null) return Error.Validation("The previous cycle ends after the progress date.");
        var sql = promotes
            ? $"UPDATE MediaItems SET {counterSet}, {AppDbContext.ProgressActivityColumns}, Status = @inProgress, StartedAt = COALESCE(StartedAt, @start), FinishedAt = NULL WHERE Id = @id"
            : $"UPDATE MediaItems SET {counterSet}, {AppDbContext.ProgressActivityColumns} WHERE Id = @id";

        await db.Connection.ExecuteAsync(sql, new { next = newProgress, now, start, id = item.Id, inProgress = (int)MediaStatus.InProgress }, transaction);

        if (promotes)
        {
            await db.InsertMediaEventAsync(new MediaEvent
            {
                MediaId = mediaId,
                Type = MediaEventType.StatusChanged,
                OldValue = ((MediaStatus)item.Status).ToString(),
                NewValue = MediaStatus.InProgress.ToString(),
                CreatedAt = now
            }, ct, transaction);
        }
        return null;
    }

    private static async Task RecordProgressAsync(
        AppDbContext db, SqliteTransaction transaction, Guid mediaId, string? oldValue, string newValue, CancellationToken ct)
    {
        if (oldValue == newValue) return;

        await db.InsertMediaEventAsync(new MediaEvent
        {
            MediaId = mediaId,
            Type = MediaEventType.ProgressChanged,
            OldValue = oldValue,
            NewValue = newValue,
            CreatedAt = DateTime.UtcNow
        }, ct, transaction);
    }
}
