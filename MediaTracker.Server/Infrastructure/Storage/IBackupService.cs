using MediaTracker.Server.Domain.Common;

namespace MediaTracker.Server.Infrastructure.Storage;

public interface IBackupService
{
    Task<Result<Stream>> CreateBackupArchiveAsync(CancellationToken ct = default);
    /// <summary>Validates an archive and queues an offline restore for the next server startup.</summary>
    Task<Result> RestoreBackupArchiveAsync(Stream zipStream, CancellationToken ct = default);
}
