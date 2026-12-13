// Link the actual window procedures into a disposable win-x64 NativeAOT process.
// Only send messages to this process's own window. No desktop app or profile needed.
namespace MediaTracker.Server.Infrastructure.Desktop;

public static unsafe partial class WindowsTray
{
    private static void Require(bool condition, string message)
    {
        if (!condition) throw new InvalidOperationException(message);
    }

    private static void ExerciseCallbacks()
    {
        using var entered = new ManualResetEventSlim();
        using var release = new ManualResetEventSlim();
        using var stopped = new ManualResetEventSlim();
        var calls = 0;
        void OnOpen()
        {
            if (Interlocked.Increment(ref calls) != 1) return;
            entered.Set();
            if (!release.Wait(TimeSpan.FromSeconds(5))) return;
            Shutdown(); // Same-thread exit with other notifications already queued.
            stopped.Set();
        }

        try
        {
            Require(TryStart(OnOpen, OnOpen, OnOpen), "start failed");
            Require(SpinWait.SpinUntil(() => _ready, 5000), "window unavailable");
            var window = Volatile.Read(ref _window);
            Require(PostMessageW(window, WmCommand, 999, 0) != 0, "could not queue invalid command");
            Require(PostMessageW(window, WmTrayCallback, 1, 0x0202) != 0, "could not queue left click");
            Require(entered.Wait(TimeSpan.FromSeconds(5)), "no callback, check interactive shell");
            for (var i = 0; i < 100; i++)
                Require(PostMessageW(window, WmCommand, 1, 0) != 0, "queue full");
            release.Set();
            Require(stopped.Wait(TimeSpan.FromSeconds(5)), "callback shutdown stalled");
            Require(SpinWait.SpinUntil(() => Volatile.Read(ref _window) == 0, 5000), "window survived");
            Require(calls == 1, $"unexpected dispatch count: {calls}");
        }
        finally
        {
            release.Set();
            Shutdown();
        }
    }

    public static void Main()
    {
        Require(sizeof(WNDCLASSEXW) == 80 && sizeof(NOTIFYICONDATAW) == 976 &&
                sizeof(MSG) == 48 && sizeof(PAINTSTRUCT) == 72 && sizeof(TRACKMOUSEEVENT) == 24 &&
                sizeof(MONITORINFO) == 40, "Win64 ABI mismatch");
        for (var i = 0; i < 5; i++)
        {
            ExerciseCallbacks();
            Require(TryStart(() => { }, () => { }, () => { }), "restart failed");
            try
            {
                Require(!TryStart(() => { }, () => { }, () => { }), "duplicate accepted");
            }
            finally
            {
                Shutdown();
                Shutdown();
            }

            Require(_window == 0 && _icon == 0 && _popupWindow == 0, "tray handles survived");
        }
        Console.WriteLine("PASS: Win64 layouts, invalid command, 5 callback bursts, duplicate and early shutdown");
    }
}
