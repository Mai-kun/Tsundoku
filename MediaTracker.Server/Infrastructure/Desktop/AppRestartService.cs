using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text;
using MediaTracker.Server.Infrastructure.Storage;

namespace MediaTracker.Server.Infrastructure.Desktop;

public static class AppRestartService
{
    private static readonly List<string> AdditionalRestartArgs = [];

    public static bool IsRestartScheduled { get; private set; }

    public static void ScheduleRestart(params string[] extraArgs)
    {
        IsRestartScheduled = true;
        if (extraArgs is { Length: > 0 })
        {
            foreach (var arg in extraArgs)
            {
                if (!AdditionalRestartArgs.Contains(arg, StringComparer.OrdinalIgnoreCase))
                {
                    AdditionalRestartArgs.Add(arg);
                }
            }
        }
    }

    /// <summary>
    /// Перезапуск с сохранением уже открытого окна Chromium: ApplicationStopping не закрывает
    /// окно, новый процесс стартует свернутым (--no-browser) и усыновляет живое окно по PID
    /// (--adopt-browser-pid) — иначе после execv терялось managed-состояние BrowserLauncher:
    /// закрытие окна пользователем переставало работать, а финальный выход из трея оставлял
    /// бы окно висеть на мёртвом порту. Если окна нет, новый процесс открывает его сам.
    /// </summary>
    public static void ScheduleRestartKeepingWindow()
    {
        var windowPid = BrowserLauncher.GetWindowPidForHandoff();
        if (windowPid > 0)
        {
            // Значение отдельным токеном: CLI-парсер матчит метки case по точному равенству,
            // и форма --adopt-browser-pid=123 не доходит до своего case (Unknown option).
            ScheduleRestart("--no-browser", "--adopt-browser-pid", windowPid.ToString());
        }
        else
        {
            ScheduleRestart();
        }
    }

    public static void ExecuteRestart()
    {
        var exePath = AppPaths.GetExecutablePath();
        var rawArgs = Environment.GetCommandLineArgs().Skip(1);
        var argsList = StripInternalHandoffArgs(rawArgs).ToList();
        foreach (var extra in AdditionalRestartArgs)
        {
            if (!argsList.Contains(extra, StringComparer.OrdinalIgnoreCase))
            {
                argsList.Add(extra);
            }
        }
        var args = argsList.ToArray();

        if (OperatingSystem.IsWindows())
        {
            var appDir = Path.GetFullPath(AppPaths.GetAppDirectory()).TrimEnd('\\', '/');
            var scriptPath = Path.Combine(Path.GetTempPath(), $"tsundoku-restart-{Guid.NewGuid():N}.cmd");
            var pidText = Environment.ProcessId.ToString(CultureInfo.InvariantCulture);
            var formattedArgs = args.Length == 0
                ? string.Empty
                : " " + string.Join(' ', args.Select(a =>
                    $"\"{a.Replace("\"", "\\\"", StringComparison.Ordinal).Replace("%", "%%", StringComparison.Ordinal)}\""));

            var script = string.Join(
                "\r\n",
                "@echo off",
                "chcp 65001 >nul",
                "setlocal EnableExtensions",
                $"set \"OLD_PID={pidText}\"",
                $"set \"APP_DIR={appDir}\"",
                $"set \"EXE_PATH={exePath}\"",
                "set /a ATTEMPTS=0",
                ":wait_old",
                "tasklist /FI \"PID eq %OLD_PID%\" /FO CSV /NH 2>nul | findstr /C:\",\\\"%OLD_PID%\\\",\" >nul",
                "if not errorlevel 1 (",
                "    set /a ATTEMPTS+=1",
                "    if %ATTEMPTS% GEQ 10 goto launch_new",
                "    ping -n 2 127.0.0.1 >nul",
                "    goto wait_old",
                ")",
                ":launch_new",
                $"start \"\" /D \"%APP_DIR%\" \"%EXE_PATH%\"{formattedArgs}",
                "cd /d \"%TEMP%\"",
                "(goto) 2>nul & del /F /Q \"%~f0\" >nul 2>&1",
                string.Empty);

            File.WriteAllText(scriptPath, script, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));

            var psi = new ProcessStartInfo("cmd.exe")
            {
                CreateNoWindow = true,
                UseShellExecute = false,
                WorkingDirectory = Path.GetTempPath(),
            };
            psi.ArgumentList.Add("/c");
            psi.ArgumentList.Add(scriptPath);
            Process.Start(psi);
            return;
        }

        if (OperatingSystem.IsLinux())
        {
            try
            {
                var execArgs = new List<string> { exePath };
                execArgs.AddRange(args);

                var ptrs = new IntPtr[execArgs.Count + 1];
                for (int i = 0; i < execArgs.Count; i++)
                {
                    ptrs[i] = Marshal.StringToCoTaskMemUTF8(execArgs[i]);
                }
                ptrs[execArgs.Count] = IntPtr.Zero;

                Execv(exePath, ptrs);
            }
            catch (Exception ex)
            {
                Serilog.Log.Error(ex, "execv failed during restart, falling back to Process.Start");
            }
        }

        try
        {
            var psi = new ProcessStartInfo(exePath)
            {
                UseShellExecute = false,
                WorkingDirectory = AppPaths.GetAppDirectory()
            };
            foreach (var arg in args)
            {
                psi.ArgumentList.Add(arg);
            }
            Process.Start(psi);
        }
        catch (Exception ex)
        {
            Serilog.Log.Error(ex, "Failed to restart application");
        }
    }

#pragma warning disable CA2101 // Specify marshaling for P/Invoke string arguments
    [DllImport("libc", SetLastError = true, EntryPoint = "execv", ExactSpelling = true)]
    private static extern int Execv([MarshalAs(UnmanagedType.LPUTF8Str)] string path, IntPtr[] argv);
#pragma warning restore CA2101

    /// <summary>
    /// Strips internal <c>--adopt-browser-pid &lt;pid&gt;</c> (and its paired <c>--no-browser</c>)
    /// inherited from a prior restart so a fresh restart does not adopt a dead PID or stay hidden.
    /// </summary>
    internal static IReadOnlyList<string> StripInternalHandoffArgs(IEnumerable<string> rawArgs)
    {
        var args = rawArgs.ToList();
        var hasAdoptPid = args.Any(a =>
            string.Equals(a, "--adopt-browser-pid", StringComparison.OrdinalIgnoreCase));
        if (!hasAdoptPid)
        {
            return args;
        }

        var result = new List<string>(args.Count);
        for (var i = 0; i < args.Count; i++)
        {
            var arg = args[i];
            if (string.Equals(arg, "--adopt-browser-pid", StringComparison.OrdinalIgnoreCase))
            {
                if (i + 1 < args.Count && !args[i + 1].StartsWith('-'))
                {
                    i++;
                }
                continue;
            }

            if (string.Equals(arg, "--no-browser", StringComparison.OrdinalIgnoreCase))
            {
                continue;
            }

            result.Add(arg);
        }

        return result;
    }
}
