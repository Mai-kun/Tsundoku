using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.Media.DeleteMedia;

public sealed record DeleteMediaCommand(Guid Id);

public interface IDeleteMediaHandler
{
    Task<Result> HandleAsync(DeleteMediaCommand command, CancellationToken ct);
}

public sealed class DeleteMediaHandler(
    AppDbContext db,
    IImageStorageService imageStorage,
    IMemoryCache cache,
    ILogger<DeleteMediaHandler>? logger = null,
    AppPaths? paths = null) : IDeleteMediaHandler
{
    public async Task<Result> HandleAsync(DeleteMediaCommand command, CancellationToken ct)
    {
        var (deleted, cover) = await db.DeleteMediaWithCoverAsync(command.Id, ct);
        if (!deleted)
        {
            return Result.Failure(Error.NotFound($"Media item '{command.Id}' was not found."));
        }

        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);
        MediaListCache.Invalidate();
        await DeletedMediaAssets.CleanupAsync(db, [(command.Id, cover)], imageStorage, paths, logger);

        return Result.Success();
    }
}
