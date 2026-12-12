using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using MediaTracker.Server.Infrastructure.Desktop;

namespace MediaTracker.Server.Features.System.Updates;

internal sealed partial class PackageUpdateTransaction
{
    private const string WindowsStartupRecoveryArgument = "--tsundoku-windows-startup-recovery";
    private const string WindowsStartupRecoveryWorker = "recovery-worker.exe";

    internal bool TryStartWindowsStartupRecovery(string[] arguments)
    {
        if (Environment.GetEnvironmentVariable(TrialVariable) is not null || !HasInterruptedReplacement())
            return false;

        using var guard = OpenGuard("operation.lock");
        if (!HasInterruptedReplacement()) return false;
        var plan = ReadPlan();
        using var owner = GetOwner(plan);
        if (owner is not null) throw new IOException("The application is still handing off a package update.");

        var launcher = CheckedPath(ApplicationDirectory, TargetExecutable);
        var launcherHash = CurrentHash(launcher);
        var expected = plan.Files[^1];
        if (launcherHash == expected.PreviousHash) return false;
        if (launcherHash != expected.IncomingHash)
            throw new IOException("The Windows launcher does not match the interrupted package update.");

        var recoveryWorker = WindowsRecoveryWorkerPath;
        if (IsWindowsRecoveryWorkerRunning(recoveryWorker)) return true;
        if (CurrentHash(recoveryWorker) != expected.IncomingHash)
        {
            var temporary = CheckedPath(Root, $"{WindowsStartupRecoveryWorker}.new");
            File.Delete(temporary);
            try
            {
                // The retained original launcher may predate this command. Copy the running,
                // signed candidate so the helper knows the command and releases the mapped target.
                CopyDurably(launcher, temporary);
                if (Fingerprint(temporary) != expected.IncomingHash)
                    throw new IOException("The Windows recovery worker changed while staging it.");
                Rename(temporary, recoveryWorker);
            }
            finally
            {
                File.Delete(temporary);
            }
        }

        using var caller = Process.GetCurrentProcess();
        var start = StartInfo(recoveryWorker,
            [WindowsStartupRecoveryArgument, plan.Id, caller.Id.ToString(CultureInfo.InvariantCulture),
                ProcessStartIdentity(caller).ToString(CultureInfo.InvariantCulture),
                Directory.GetCurrentDirectory(),
                .. AppRestartService.StripInternalHandoffArgs(arguments)]);
        try
        {
            using var recovery = Process.Start(start)
                ?? throw new IOException("The Windows startup recovery worker did not launch.");
        }
        catch (Win32Exception error)
        {
            RecordFailure(error.Message);
            throw new IOException("Could not start the Windows startup recovery worker.", error);
        }
        return true;
    }

    private static async Task<int> RunWindowsStartupRecoveryAsync(string[] arguments)
    {
        if (arguments is not [var id, var callerPid, var callerStarted, var workingDirectory, .. var restart] ||
            !int.TryParse(callerPid, NumberStyles.None, CultureInfo.InvariantCulture, out var pid) || pid <= 0 ||
            !long.TryParse(callerStarted, NumberStyles.None, CultureInfo.InvariantCulture, out var started) || started <= 0 ||
            !Path.IsPathFullyQualified(workingDirectory))
            throw new IOException("The Windows startup recovery arguments are invalid.");

        var executable = Environment.ProcessPath
            ?? throw new IOException("The Windows startup recovery worker path is unavailable.");
        var directory = Path.GetDirectoryName(executable)!;
        if (Path.GetFileName(directory) != JournalName || Path.GetFileName(executable) != WindowsStartupRecoveryWorker)
            throw new IOException("Run Windows startup recovery from the package journal worker.");
        var transaction = new PackageUpdateTransaction(Path.GetDirectoryName(directory)!);
        if (!transaction.HasInterruptedReplacement()) return 0;
        var plan = transaction.ReadPlan();
        var worker = transaction.WindowsRecoveryWorkerPath;
        if (plan.Id != id || Fingerprint(worker) != plan.Files[^1].IncomingHash)
            throw new IOException("The Windows startup recovery worker does not match the package journal.");

        await WaitForOwnerAsync(pid, started);
        var deadline = Stopwatch.StartNew();
        while (true)
        {
            try
            {
                using var trial = transaction.OpenGuard("trial.lock");
                break;
            }
            catch (IOException) when (deadline.Elapsed < TimeSpan.FromSeconds(10))
            {
                // A failed supervisor may have just closed the trial's pipe.
                await Task.Delay(100);
            }
        }
        transaction.Recover();

        var launcher = CheckedPath(transaction.ApplicationDirectory, transaction.TargetExecutable);
        if (CurrentHash(launcher) != plan.Files[^1].PreviousHash)
            throw new IOException("Windows recovery did not restore the previous launcher.");
        using var previous = Process.Start(transaction.StartInfo(launcher, restart, workingDirectory))
            ?? throw new IOException("Windows recovery could not start the restored launcher.");
        return 0;
    }

    private bool HasInterruptedReplacement() => File.Exists(Marker("installing")) && !File.Exists(Marker("committed"));

    private string WindowsRecoveryWorkerPath => CheckedPath(Root, WindowsStartupRecoveryWorker);

    private static bool IsWindowsRecoveryWorkerRunning(string executable)
    {
        foreach (var process in Process.GetProcessesByName(Path.GetFileNameWithoutExtension(executable)))
        {
            using (process)
            {
                try
                {
                    if (string.Equals(process.MainModule?.FileName, executable, StringComparison.OrdinalIgnoreCase))
                        return true;
                }
                catch (Exception error) when (error is InvalidOperationException or Win32Exception) { }
            }
        }
        return false;
    }
}
