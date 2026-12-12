using MediaTracker.Server.Infrastructure.Storage;

namespace MediaTracker.Server.Features.System.Updates;

/// <summary>Disposable download and extraction data, separate from the install and restore journals.</summary>
internal sealed class UpdateTransferWorkspace : IDisposable
{
    private const string RootName = ".tsundoku-update-transfer";
    private const string LeaseName = "lease";
    private const string ActiveName = "active";
    private static ReadOnlySpan<byte> LeaseHeader => "Tsundoku update transfer v1\n"u8;
    private FileStream? _lease;

    private UpdateTransferWorkspace(string activePath, FileStream lease)
    {
        ActivePath = activePath;
        _lease = lease;
    }

    internal string ActivePath { get; }

    internal static UpdateTransferWorkspace Open(string dataDirectory)
    {
        var root = Path.Combine(dataDirectory, RootName);
        var active = Path.Combine(root, ActiveName);
        Directory.CreateDirectory(root);
        var lease = OpenLease(root, FileMode.OpenOrCreate);
        try
        {
            if (lease.Length == 0 && !Path.Exists(active))
            {
                lease.Write(LeaseHeader);
                lease.Flush(flushToDisk: true);
                lease.Position = 0;
            }
            if (!HasLeaseHeader(lease))
                throw new IOException("The update transfer directory is reserved by an unknown owner.");

            RemoveActive(active);
            Directory.CreateDirectory(active);
            return new UpdateTransferWorkspace(active, lease);
        }
        catch
        {
            lease.Dispose();
            throw;
        }
    }

    internal static void CleanInterruptedTransfer(string dataDirectory)
    {
        var root = Path.Combine(dataDirectory, RootName);
        var active = Path.Combine(root, ActiveName);
        if (!Path.Exists(active) || !File.Exists(Path.Combine(root, LeaseName))) return;
        try
        {
            using var lease = OpenLease(root, FileMode.Open);
            if (HasLeaseHeader(lease)) RemoveActive(active);
        }
        catch (IOException)
        {
            // Another running instance can own the transfer. Never clean around its lease.
        }
        catch (UnauthorizedAccessException error)
        {
            Serilog.Log.Warning(error, "Could not clean the interrupted update transfer");
        }
    }

    public void Dispose()
    {
        if (_lease is not { } lease) return;
        _lease = null;
        try
        {
            RemoveActive(ActivePath);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            Serilog.Log.Warning(error, "Could not clean the update transfer");
        }
        finally
        {
            lease.Dispose();
        }
    }

    private static FileStream OpenLease(string root, FileMode mode)
    {
        BackupArchive.EnsureRegular(root, allowDirectory: true);
        var leasePath = Path.Combine(root, LeaseName);
        if (Path.Exists(leasePath)) BackupArchive.EnsureRegular(leasePath);
        return new FileStream(leasePath, mode, FileAccess.ReadWrite, FileShare.None);
    }

    private static bool HasLeaseHeader(FileStream lease)
    {
        Span<byte> header = stackalloc byte[LeaseHeader.Length];
        return lease.Length == header.Length &&
            lease.ReadAtLeast(header, header.Length, throwOnEndOfStream: false) == header.Length &&
            header.SequenceEqual(LeaseHeader);
    }

    private static void RemoveActive(string active)
    {
        if (!Path.Exists(active)) return;
        BackupArchive.EnsureRegular(active, allowDirectory: true);
        Directory.Delete(active, recursive: true);
    }
}
