using System.Text.Json;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Settings.UnifiedConfig;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Infrastructure.Storage;

public sealed class BackupService(
    AppDbContext db,
    AppPaths appPaths,
    IUnifiedSettingsService settings,
    ILogger<BackupService> logger) : IBackupService
{
    public async Task<Result<Stream>> CreateBackupArchiveAsync(CancellationToken ct = default)
    {
        string? workspace = null;
        FileStream? output = null;
        try
        {
            workspace = Directory.CreateTempSubdirectory("tsundoku_backup_").FullName;
            var snapshot = Path.Combine(workspace, "database.db");
            var settingsSnapshot = Path.Combine(workspace, "settings.jsonc");
            var export = new FileStreamOptions
            {
                Mode = FileMode.CreateNew,
                Access = FileAccess.ReadWrite,
                Share = FileShare.Read,
                BufferSize = 65536,
                Options = FileOptions.Asynchronous | FileOptions.DeleteOnClose,
            };
            if (!OperatingSystem.IsWindows()) export.UnixCreateMode = UnixFileMode.UserRead | UnixFileMode.UserWrite;
            output = new FileStream(Path.Combine(Path.GetTempPath(), $"tsundoku_backup_{Guid.NewGuid():N}.zip"), export);
            BackupManifest manifest;
            using (await appPaths.LockMediaAsync(ct))
            {
                using (await settings.LockSnapshotAsync(ct))
                {
                    await BackupDatabase.SnapshotAsync(db.Connection, snapshot, ct);
                    if (File.Exists(settings.SettingsFilePath))
                    {
                        BackupArchive.EnsureRegular(settings.SettingsFilePath);
                        if (new FileInfo(settings.SettingsFilePath).Length > BackupArchive.MaxSettingsBytes)
                        {
                            throw BackupArchive.Invalid("Settings file exceeds the backup limit.");
                        }
                        File.Copy(settings.SettingsFilePath, settingsSnapshot);
                    }
                }
                var schema = await BackupDatabase.ValidateAsync(snapshot, files: null, migrate: false, expectedVersion: null, ct);
                if (File.Exists(settingsSnapshot))
                {
                    var error = await ValidateSettingsAsync(settingsSnapshot, ct);
                    if (error is not null) return Result<Stream>.Failure(error);
                }
                var files = BackupRestoreTransaction.PayloadFiles(snapshot, settingsSnapshot,
                    appPaths.MediaDirectory, appPaths.CoversDirectory);
                manifest = await BackupArchive.WriteAsync(output, files, schema, ct);
            }

            await BackupDatabase.ValidateAsync(snapshot, manifest.Files.ToDictionary(file => file.Path, file => file.Size),
                migrate: false, expectedVersion: manifest.SchemaVersion, ct);
            output.Flush(flushToDisk: true);
            output.Position = 0;
            var verified = await BackupArchive.ReadAsync(output, destination: null, ct);
            if (verified is null || verified.SchemaVersion != manifest.SchemaVersion || !BackupArchive.Matches(manifest.Files, verified.Files))
            {
                throw BackupArchive.Invalid("The generated archive did not pass verification.");
            }
            output.Position = 0;
            var completed = output;
            output = null; // The HTTP response owns the completed archive.
            return Result<Stream>.Success(completed);
        }
        catch (Exception ex) when (IsBackupFailure(ex))
        {
            logger.LogError(ex, "Failed to create backup archive");
            return Result<Stream>.Failure(Error.Validation($"Не удалось создать резервную копию: {ex.Message}"));
        }
        finally
        {
            if (output is not null)
            {
                try
                {
                    await output.DisposeAsync();
                }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
                {
                    // Closing a failed ZIP may retry flushing the bytes that
                    // failed to write. Preserve the original HTTP failure.
                    logger.LogWarning(ex, "Unable to close the failed backup archive");
                }
            }
            if (workspace is not null)
            {
                Cleanup(() => Directory.Delete(workspace, recursive: true), workspace);
            }
        }
    }

    public async Task<Result> RestoreBackupArchiveAsync(Stream zipStream, CancellationToken ct = default)
    {
        if (!IsManagedPath(db.Connection.DataSource, appPaths.DatabaseFilePath) ||
            !IsManagedPath(settings.SettingsFilePath, appPaths.SettingsJsoncPath))
        {
            return Result.Failure(Error.Conflict("Восстановление возможно только для базы и настроек текущего каталога данных."));
        }
        var transaction = new BackupRestoreTransaction(appPaths);
        if (transaction.HasPending)
        {
            return Result.Failure(Error.Conflict("Архив уже ожидает восстановления. Перезапустите сервер."));
        }
        string? staging = null;
        try
        {
            staging = transaction.CreateStagingDirectory();
            var payload = BackupRestoreTransaction.NewPayload(staging);
            var archived = await BackupArchive.ReadAsync(zipStream, payload, ct);
            var database = Path.Combine(payload, BackupArchive.Database);
            var restoredSettings = Path.Combine(payload, BackupArchive.Settings);
            if (File.Exists(restoredSettings))
            {
                var error = await ValidateSettingsAsync(restoredSettings, ct);
                if (error is not null) return Result.Failure(error);
            }

            // Legacy exports omitted empty directories. Always give the installed
            // library independent directories and keep the previous ones in the journal.
            var media = Directory.CreateDirectory(Path.Combine(payload, "media")).FullName;
            var covers = Directory.CreateDirectory(Path.Combine(payload, "covers")).FullName;
            var assets = BackupArchive.EnumerateAssets(media, "media").Concat(BackupArchive.EnumerateAssets(covers, "covers"))
                .ToDictionary(file => file.Name, file => new FileInfo(file.Path).Length, StringComparer.Ordinal);
            var schema = await BackupDatabase.ValidateAsync(database, assets, migrate: true, archived?.SchemaVersion, ct);
            var files = await BackupArchive.FingerprintAsync(
                BackupRestoreTransaction.PayloadFiles(database, restoredSettings, media, covers), ct);
            using var storage = await appPaths.LockMediaAsync(ct);
            ct.ThrowIfCancellationRequested();
            if (appPaths.StorageChangePending)
            {
                return Result.Failure(Error.Conflict("Сервер перезапускается для смены каталога данных."));
            }
            try
            {
                transaction.Publish(staging, BackupArchive.Describe(schema, files));
            }
            catch (IOException) when (Directory.Exists(staging) && transaction.HasPending)
            {
                return Result.Failure(Error.Conflict("Другой архив уже ожидает восстановления. Перезапустите сервер."));
            }
            logger.LogInformation("Backup restore verified and staged for the next server startup");
            return Result.Success();
        }
        catch (Exception ex) when (IsBackupFailure(ex))
        {
            logger.LogError(ex, "Failed to stage backup restore");
            var detail = ex is SqliteException ? BackupArchive.Invalid(ex.Message).Message : ex.Message;
            return Result.Failure(Error.Validation($"Ошибка при восстановлении резервной копии: {detail}"));
        }
        finally
        {
            if (staging is not null && Directory.Exists(staging))
            {
                Cleanup(() => Directory.Delete(staging, recursive: true), staging);
            }
        }
    }

    internal static bool IsManagedPath(string configured, string expected) =>
        !string.IsNullOrEmpty(configured) && Path.GetFullPath(configured).Equals(Path.GetFullPath(expected),
            OperatingSystem.IsWindows() ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal);

    private async Task<Error?> ValidateSettingsAsync(string file, CancellationToken ct)
    {
        var parsed = SettingsJsoncStore.ReadSettings(await File.ReadAllTextAsync(file, ct));
        if (!parsed.TryGetValue(out var config)) return parsed.Error!;
        var errors = settings.Validate(config);
        return errors.Count == 0 ? null : Error.Validation(string.Join(' ', errors));
    }

    private static bool IsBackupFailure(Exception error) =>
        error is IOException or UnauthorizedAccessException or InvalidDataException or SqliteException or JsonException or ArgumentException;

    private void Cleanup(Action action, string path)
    {
        try
        {
            action();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            logger.LogWarning(ex, "Unable to remove temporary backup file or directory: {Path}", path);
        }
    }
}
