using System.Runtime.InteropServices;

namespace MediaTracker.Server.Infrastructure.Desktop;

/// <summary>
/// Windows system tray via Shell_NotifyIconW on a hidden Win32 message window —
/// full NativeAOT compatibility with zero external dependencies. Right-click opens
/// a custom Obsidian Dark TopMost popup window with DWM rounded corners; left-click
/// opens the UI. All Win32 text marshaling strictly uses UTF-16LE.
/// </summary>
public static unsafe partial class WindowsTray
{
    private const uint WmApp = 0x8000; // WM_APP
    private const uint WmTrayCallback = WmApp + 1;

    // Obsidian Dark palette in Win32 COLORREF (0x00BBGGRR)
    private const uint ColorBg = 0x001C1512;       // #12151C
    private const uint ColorBorder = 0x00382B26;   // #262B38
    private const uint ColorText = 0x00F6F4F3;     // #F3F4F6
    private const uint ColorHover = 0x00B83B47;    // #473BB8

    private enum MenuAction
    {
        OpenUi = 1,
        OpenLogs = 2,
        Exit = 3,
    }

    private readonly struct MenuItemEntry(MenuAction action, string label, bool isSeparator = false)
    {
        public MenuAction Action { get; } = action;
        public string Label { get; } = label;
        public bool IsSeparator { get; } = isSeparator;
    }

    private static readonly MenuItemEntry[] MenuItems =
    [
        new(MenuAction.OpenUi, "Открыть Tsundoku"),
        new(MenuAction.OpenLogs, "Консоль логов"),
        new(0, string.Empty, isSeparator: true),
        new(MenuAction.Exit, "Выход"),
    ];

    private static Action _openUi = static () => { };
    private static Action _openLogs = static () => { };
    private static Action _exit = static () => { };

    private static readonly Lock Lifecycle = new();
    private static Thread? _owner;
    private static volatile bool _stopping;
    private static volatile bool _ready;
    private static ushort _windowClassAtom;
    private static bool _ownsIcon;
    private static IntPtr _window;
    private static IntPtr _popupWindow;
    private static IntPtr _icon;
    private static IntPtr _menuFont;
    private static ushort _menuClassAtom;
    private static int _hoverIndex = -1;
    private static bool _trackingMouse;
    private static int _menuWidth = 220;
    private static int _menuHeight = 128;
    private static double _menuScale = 1.0;

    public static bool TryStart(Action openUi, Action openLogs, Action exit)
    {
        lock (Lifecycle)
        {
            if (_owner is not null) return false;

            _stopping = false;
            _openUi = openUi;
            _openLogs = openLogs;
            _exit = exit;

            var thread = new Thread(MessageLoop)
            {
                IsBackground = true,
                Name = "Tsundoku-Tray-Win32",
            };
            thread.Start();
            _owner = thread;
            return true;
        }
    }

    /// <summary>Request shutdown even if the message window is still being created.</summary>
    public static void Shutdown()
    {
        Thread? owner;
        lock (Lifecycle)
        {
            owner = _owner;
            if (owner is null) return;

            _stopping = true;
            if (_window != IntPtr.Zero && PostMessageW(_window, WmClose, 0, 0) == 0)
                Serilog.Log.Warning("Tray: failed to wake the message loop for shutdown");
        }

        // Exit can run inside WndProc. Never join ourselves or hold the lock while waiting.
        if (owner != Thread.CurrentThread && !owner.Join(TimeSpan.FromSeconds(2)))
            Serilog.Log.Warning("Tray: message loop is still stopping");
    }

    [UnmanagedCallersOnly(CallConvs = [typeof(System.Runtime.CompilerServices.CallConvStdcall)])]
    private static IntPtr WndProc(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam)
    {
        switch (msg)
        {
            case WmTrayCallback when !_ready || _stopping:
            case WmCommand when !_ready || _stopping:
                return IntPtr.Zero;

            case WmTrayCallback:
                var mouse = (uint)(long)lParam & 0xFFFF;
                const uint WmLButtonUp = 0x0202;
                const uint WmRButtonUp = 0x0205;
                if (mouse == WmLButtonUp)
                {
                    ClosePopupMenu();
                    Safe(_openUi);
                }
                else if (mouse == WmRButtonUp)
                {
                    ShowContextMenu(hWnd);
                }

                return IntPtr.Zero;

            case WmCommand:
                var id = (uint)(long)wParam & 0xFFFF;
                switch ((MenuAction)id)
                {
                    case MenuAction.OpenUi: Safe(_openUi); break;
                    case MenuAction.OpenLogs: Safe(_openLogs); break;
                    case MenuAction.Exit: Safe(_exit); break;
                }

                return IntPtr.Zero;

            case WmClose:
                _stopping = true;
                PostQuitMessage(0);
                return IntPtr.Zero;
        }

        return DefWindowProcW(hWnd, msg, wParam, lParam);
    }

    [UnmanagedCallersOnly(CallConvs = [typeof(System.Runtime.CompilerServices.CallConvStdcall)])]
    private static IntPtr MenuWndProc(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam)
    {
        switch (msg)
        {
            case WmPaint:
                PaintPopupMenu(hWnd);
                return IntPtr.Zero;

            case WmEraseBkgnd:
                return 1;

            case WmMouseMove:
                {
                    if (!_trackingMouse)
                    {
                        var tme = new TRACKMOUSEEVENT
                        {
                            cbSize = (uint)sizeof(TRACKMOUSEEVENT),
                            dwFlags = TmeLeave,
                            hwndTrack = hWnd,
                        };
                        _trackingMouse = TrackMouseEvent(ref tme) != 0;
                    }

                    var y = (short)(((long)lParam >> 16) & 0xFFFF);
                    var nextHover = HitTestItem(y);
                    if (nextHover != _hoverIndex)
                    {
                        _hoverIndex = nextHover;
                        _ = InvalidateRect(hWnd, IntPtr.Zero, 0);
                    }

                    return IntPtr.Zero;
                }

            case WmMouseLeave:
                _trackingMouse = false;
                if (_hoverIndex != -1)
                {
                    _hoverIndex = -1;
                    _ = InvalidateRect(hWnd, IntPtr.Zero, 0);
                }

                return IntPtr.Zero;

            case WmLButtonUp:
                {
                    var y = (short)(((long)lParam >> 16) & 0xFFFF);
                    var hit = HitTestItem(y);
                    if (hit >= 0 && hit < MenuItems.Length && !MenuItems[hit].IsSeparator)
                    {
                        var action = MenuItems[hit].Action;
                        ClosePopupMenu();
                        if (_window != IntPtr.Zero)
                        {
                            _ = PostMessageW(_window, WmCommand, (nint)action, IntPtr.Zero);
                        }
                    }

                    return IntPtr.Zero;
                }

            case WmKeyDown:
                switch ((int)(long)wParam)
                {
                    case VkEscape:
                        ClosePopupMenu();
                        return IntPtr.Zero;

                    case VkUp:
                        MoveHover(-1);
                        _ = InvalidateRect(hWnd, IntPtr.Zero, 0);
                        return IntPtr.Zero;

                    case VkDown:
                        MoveHover(1);
                        _ = InvalidateRect(hWnd, IntPtr.Zero, 0);
                        return IntPtr.Zero;

                    case VkReturn:
                        if (_hoverIndex >= 0 && _hoverIndex < MenuItems.Length && !MenuItems[_hoverIndex].IsSeparator)
                        {
                            var action = MenuItems[_hoverIndex].Action;
                            ClosePopupMenu();
                            if (_window != IntPtr.Zero)
                            {
                                _ = PostMessageW(_window, WmCommand, (nint)action, IntPtr.Zero);
                            }
                        }

                        return IntPtr.Zero;
                }

                break;

            case WmActivate:
                if (((uint)(long)wParam & 0xFFFF) == WaInactive)
                {
                    ClosePopupMenu();
                }

                return IntPtr.Zero;

            case WmKillFocus:
                ClosePopupMenu();
                return IntPtr.Zero;

            case WmClose:
                ClosePopupMenu();
                return IntPtr.Zero;

            case WmDestroy:
                if (_menuFont != IntPtr.Zero)
                {
                    _ = DeleteObject(_menuFont);
                    _menuFont = IntPtr.Zero;
                }

                _popupWindow = IntPtr.Zero;
                _hoverIndex = -1;
                _trackingMouse = false;
                return IntPtr.Zero;
        }

        return DefWindowProcW(hWnd, msg, wParam, lParam);
    }

    private static void MessageLoop()
    {
        try
        {
            var window = CreateMessageWindow();
            lock (Lifecycle)
            {
                _window = window;
                if (_stopping) return;
            }

            if (window == IntPtr.Zero)
            {
                Serilog.Log.Warning("Tray: failed to create the message window — continuing without a tray icon");
                return;
            }

            if (!AddIcon(window))
            {
                Serilog.Log.Warning("Tray: Shell_NotifyIconW failed — continuing without a tray icon");
                return;
            }

            _ready = true;
            Serilog.Log.Information("System tray icon created");

            // Pump messages until the host shuts down (WM_CLOSE arrives from StopAsync).
            while (!_stopping && GetMessageW(out var msg, IntPtr.Zero, 0, 0) > 0 && !_stopping)
            {
                _ = TranslateMessage(in msg);
                _ = DispatchMessageW(in msg);
            }
        }
        catch (Exception error)
        {
            Serilog.Log.Warning(error, "Tray thread failed — continuing without a tray icon");
        }
        finally
        {
            // Release every handle on the creating thread, including partial startup.
            IntPtr window;
            lock (Lifecycle)
            {
                _stopping = true;
                _ready = false;
                window = _window;
                _window = IntPtr.Zero;
            }
            ClosePopupMenu();
            if (window != IntPtr.Zero)
            {
                RemoveIcon(window);
                _ = DestroyWindow(window);
            }
            lock (Lifecycle)
            {
                _openUi = _openLogs = _exit = static () => { };
                _owner = null;
            }
        }
    }

    private static void ClosePopupMenu()
    {
        var popup = _popupWindow;
        if (popup != IntPtr.Zero)
        {
            _popupWindow = IntPtr.Zero;
            _ = DestroyWindow(popup);
        }
    }

    private static void ShowContextMenu(IntPtr ownerHwnd)
    {
        ClosePopupMenu();

        if (!EnsureMenuClassRegistered())
        {
            return;
        }

        var cursor = new POINT();
        _ = GetCursorPos(ref cursor);

        var monitor = MonitorFromPoint(cursor, MonitorDefaultToNearest);
        var monitorInfo = new MONITORINFO { cbSize = (uint)sizeof(MONITORINFO) };
        var hasMonitor = GetMonitorInfoW(monitor, ref monitorInfo) != 0;

        var screenDc = GetDC(IntPtr.Zero);
        var dpi = screenDc != IntPtr.Zero ? GetDeviceCaps(screenDc, LogPixelsY) : 96;
        if (screenDc != IntPtr.Zero)
        {
            _ = ReleaseDC(IntPtr.Zero, screenDc);
        }
        if (dpi <= 0) dpi = 96;

        _menuScale = dpi / 96.0;
        _menuWidth = Scale(216);
        _menuHeight = CalculateMenuHeight();
        _hoverIndex = -1;
        _trackingMouse = false;

        var x = cursor.X;
        var y = cursor.Y - _menuHeight;

        if (hasMonitor)
        {
            var work = monitorInfo.rcWork;
            var margin = Scale(6);
            if (x + _menuWidth > work.Right - margin)
            {
                x = work.Right - _menuWidth - margin;
            }
            if (x < work.Left + margin)
            {
                x = work.Left + margin;
            }
            if (y < work.Top + margin)
            {
                y = cursor.Y;
            }
            if (y + _menuHeight > work.Bottom - margin)
            {
                y = work.Bottom - _menuHeight - margin;
            }
            if (y < work.Top + margin)
            {
                y = work.Top + margin;
            }
        }

        var hInstance = GetModuleHandleW(null);
        _popupWindow = CreateWindowExW(
            WsExTopMost | WsExToolWindow,
            "TsundokuTrayMenu",
            "TsundokuMenu",
            WsPopup,
            x,
            y,
            _menuWidth,
            _menuHeight,
            ownerHwnd,
            IntPtr.Zero,
            hInstance,
            IntPtr.Zero);

        if (_popupWindow == IntPtr.Zero)
        {
            return;
        }

        // Apply Windows 11 DWM rounded corners (DWMWCP_ROUND) and Obsidian border color when available.
        try
        {
            uint cornerPref = DwmwcpRound;
            _ = DwmSetWindowAttribute(_popupWindow, DwmwaWindowCornerPreference, &cornerPref, sizeof(uint));
            uint borderColor = ColorBorder;
            _ = DwmSetWindowAttribute(_popupWindow, DwmwaBorderColor, &borderColor, sizeof(uint));
        }
        catch
        {
            // Ignore on Windows 10 or systems without DWM corner attributes.
        }

        var fontHeight = -MulDiv(10, dpi, 72);
        _menuFont = CreateFontW(
            fontHeight,
            0,
            0,
            0,
            FwMedium,
            0,
            0,
            0,
            DefaultCharset,
            OutDefaultPrecis,
            ClipDefaultPrecis,
            ClearTypeQuality,
            DefaultPitch | FfDontCare,
            "Segoe UI");

        _ = SetForegroundWindow(_popupWindow);
        _ = ShowWindow(_popupWindow, SwShow);
        _ = SetFocus(_popupWindow);
    }

    internal static void FocusWindow(IntPtr handle)
    {
        if (handle == IntPtr.Zero)
        {
            return;
        }

        const int swRestore = 9;
        if (IsIconic(handle) != 0)
        {
            _ = ShowWindow(handle, swRestore);
        }
        _ = SetForegroundWindow(handle);
    }

    [LibraryImport("user32.dll")]
    private static partial int IsIconic(IntPtr hWnd);

    private static void PaintPopupMenu(IntPtr hWnd)
    {
        var hdc = BeginPaint(hWnd, out var ps);
        if (hdc == IntPtr.Zero)
        {
            return;
        }

        var memDc = CreateCompatibleDC(hdc);
        var memBitmap = CreateCompatibleBitmap(hdc, _menuWidth, _menuHeight);
        var oldBitmap = SelectObject(memDc, memBitmap);

        var bgBrush = CreateSolidBrush(ColorBg);
        var borderBrush = CreateSolidBrush(ColorBorder);
        var hoverBrush = CreateSolidBrush(ColorHover);
        var nullPen = GetStockObject(NullPen);

        var fullRect = new RECT { Left = 0, Top = 0, Right = _menuWidth, Bottom = _menuHeight };
        _ = FillRect(memDc, in fullRect, bgBrush);

        var padX = Scale(6);
        var padY = Scale(6);
        var itemHeight = Scale(34);
        var sepHeight = Scale(9);
        var radius = Scale(6);
        var textPadX = Scale(12);

        var oldFont = _menuFont != IntPtr.Zero ? SelectObject(memDc, _menuFont) : IntPtr.Zero;
        _ = SetBkMode(memDc, Transparent);
        _ = SetTextColor(memDc, ColorText);

        var currentY = padY;
        for (var i = 0; i < MenuItems.Length; i++)
        {
            var entry = MenuItems[i];
            if (entry.IsSeparator)
            {
                var lineY = currentY + sepHeight / 2;
                var sepRect = new RECT
                {
                    Left = padX + Scale(6),
                    Top = lineY,
                    Right = _menuWidth - padX - Scale(6),
                    Bottom = lineY + 1,
                };
                _ = FillRect(memDc, in sepRect, borderBrush);
                currentY += sepHeight;
                continue;
            }

            if (i == _hoverIndex)
            {
                var prevBrush = SelectObject(memDc, hoverBrush);
                var prevPen = SelectObject(memDc, nullPen);
                _ = RoundRect(
                    memDc,
                    padX,
                    currentY,
                    _menuWidth - padX,
                    currentY + itemHeight,
                    radius * 2,
                    radius * 2);
                _ = SelectObject(memDc, prevPen);
                _ = SelectObject(memDc, prevBrush);
            }

            var textRect = new RECT
            {
                Left = padX + textPadX,
                Top = currentY,
                Right = _menuWidth - padX - textPadX,
                Bottom = currentY + itemHeight,
            };
            _ = DrawTextW(
                memDc,
                entry.Label,
                entry.Label.Length,
                ref textRect,
                DtLeft | DtVCenter | DtSingleLine | DtEndEllipsis);

            currentY += itemHeight;
        }

        // Crisp 1px border fallback (visible on Windows 10 and reinforces DWM border on Win11).
        _ = FrameRect(memDc, in fullRect, borderBrush);

        _ = BitBlt(hdc, 0, 0, _menuWidth, _menuHeight, memDc, 0, 0, SrcCopy);

        if (oldFont != IntPtr.Zero)
        {
            _ = SelectObject(memDc, oldFont);
        }

        _ = SelectObject(memDc, oldBitmap);
        _ = DeleteObject(memBitmap);
        _ = DeleteObject(bgBrush);
        _ = DeleteObject(borderBrush);
        _ = DeleteObject(hoverBrush);
        _ = DeleteDC(memDc);
        _ = EndPaint(hWnd, in ps);
    }

    private static int Scale(int logicalPx) => (int)Math.Round(logicalPx * _menuScale);

    private static int CalculateMenuHeight()
    {
        var padY = Scale(6);
        var itemHeight = Scale(34);
        var sepHeight = Scale(9);
        var total = padY * 2;
        foreach (var entry in MenuItems)
        {
            total += entry.IsSeparator ? sepHeight : itemHeight;
        }
        return total;
    }

    private static int HitTestItem(int mouseY)
    {
        var padY = Scale(6);
        var itemHeight = Scale(34);
        var sepHeight = Scale(9);
        var currentY = padY;
        for (var i = 0; i < MenuItems.Length; i++)
        {
            var h = MenuItems[i].IsSeparator ? sepHeight : itemHeight;
            if (mouseY >= currentY && mouseY < currentY + h)
            {
                return MenuItems[i].IsSeparator ? -1 : i;
            }
            currentY += h;
        }

        return -1;
    }

    private static void MoveHover(int delta)
    {
        var count = MenuItems.Length;
        if (count == 0) return;

        var idx = _hoverIndex;
        for (var step = 0; step < count; step++)
        {
            idx = idx < 0
                ? (delta > 0 ? 0 : count - 1)
                : (idx + delta + count) % count;

            if (!MenuItems[idx].IsSeparator)
            {
                _hoverIndex = idx;
                return;
            }
        }
    }

    private static bool EnsureMenuClassRegistered()
    {
        if (_menuClassAtom != 0)
        {
            return true;
        }

        var classNamePtr = Marshal.StringToHGlobalUni("TsundokuTrayMenu");
        var wndClass = new WNDCLASSEXW
        {
            cbSize = (uint)sizeof(WNDCLASSEXW),
            style = 0x0002 /* CS_HREDRAW */ | 0x0001 /* CS_VREDRAW */,
            lpfnWndProc = (IntPtr)(void*)(delegate* unmanaged[Stdcall]<IntPtr, uint, IntPtr, IntPtr, IntPtr>)&MenuWndProc,
            hInstance = GetModuleHandleW(null),
            hCursor = LoadCursorW(IntPtr.Zero, (IntPtr)32512 /* IDC_ARROW */),
            lpszClassName = classNamePtr,
        };
        _menuClassAtom = RegisterClassExW(in wndClass);
        Marshal.FreeHGlobal(classNamePtr);
        return _menuClassAtom != 0;
    }

    private static IntPtr CreateMessageWindow()
    {
        const string className = "TsundokuTrayWindow";
        var instance = GetModuleHandleW(null);
        if (_windowClassAtom == 0)
        {
            fixed (char* name = className)
            {
                var wndClass = new WNDCLASSEXW
                {
                    cbSize = (uint)sizeof(WNDCLASSEXW),
                    lpfnWndProc = (IntPtr)(void*)(delegate* unmanaged[Stdcall]<IntPtr, uint, IntPtr, IntPtr, IntPtr>)&WndProc,
                    lpszClassName = (IntPtr)name,
                    hInstance = instance,
                };
                _windowClassAtom = RegisterClassExW(in wndClass);
            }
            if (_windowClassAtom == 0) return IntPtr.Zero;
        }

        // HWND_MESSAGE: an invisible message-only window.
        return CreateWindowExW(0, className, "Tsundoku", 0, 0, 0, 0, 0,
            (IntPtr)(-3) /* HWND_MESSAGE */, IntPtr.Zero, instance, IntPtr.Zero);
    }

    private static bool AddIcon(IntPtr hWnd)
    {
        _icon = LoadTrayIcon();

        var data = new NOTIFYICONDATAW
        {
            cbSize = (uint)sizeof(NOTIFYICONDATAW),
            hWnd = hWnd,
            uID = 1,
            uFlags = 0x1 /* NIF_MESSAGE */ | 0x2 /* NIF_ICON */ | 0x4 /* NIF_TIP */,
            uCallbackMessage = WmTrayCallback,
            hIcon = _icon,
        };
        var chars = "Tsundoku".AsSpan();
        for (var i = 0; i < chars.Length && i < 126; i++)
        {
            data.szTip[i] = chars[i];
        }

        return Shell_NotifyIconW(0 /* NIM_ADD */, in data) != 0;
    }

    private static void RemoveIcon(IntPtr hWnd)
    {
        var data = new NOTIFYICONDATAW
        {
            cbSize = (uint)sizeof(NOTIFYICONDATAW),
            hWnd = hWnd,
            uID = 1,
        };
        _ = Shell_NotifyIconW(2 /* NIM_DELETE */, in data);
        if (_ownsIcon) _ = DestroyIcon(_icon);
        _icon = IntPtr.Zero;
        _ownsIcon = false;
    }

    private static IntPtr LoadTrayIcon()
    {
        if (Environment.ProcessPath is { } exePath
            && ExtractIconExW(exePath, 0, out IntPtr large, out IntPtr small, 1) is > 0 and < uint.MaxValue)
        {
            if (large != IntPtr.Zero)
            {
                _ = DestroyIcon(large);
            }
            if (small != IntPtr.Zero)
            {
                _ownsIcon = true;
                return small;
            }
        }

        return LoadIconW(IntPtr.Zero, (IntPtr)32512 /* IDI_APPLICATION */);
    }

    private static void Safe(Action action)
    {
        try
        {
            action();
        }
        catch (Exception error)
        {
            Serilog.Log.Warning(error, "Tray action failed");
        }
    }

    private struct WNDCLASSEXW
    {
        public uint cbSize;
        public uint style;
        public IntPtr lpfnWndProc;
        public int cbClsExtra;
        public int cbWndExtra;
        public IntPtr hInstance;
        public IntPtr hIcon;
        public IntPtr hCursor;
        public IntPtr hbrBackground;
        public IntPtr lpszMenuName;
        public IntPtr lpszClassName;
        public IntPtr hIconSm;
    }

    private struct NOTIFYICONDATAW
    {
        public uint cbSize;
        public IntPtr hWnd;
        public uint uID;
        public uint uFlags;
        public uint uCallbackMessage;
        public IntPtr hIcon;
        public fixed char szTip[128];
        public uint dwState;
        public uint dwStateMask;
        public fixed char szInfo[256];
        public uint uVersion;
        public fixed char szInfoTitle[64];
        public uint dwInfoFlags;
        public Guid guidItem;
        public IntPtr hBalloonIcon;
    }

    private struct MSG
    {
        public IntPtr hwnd;
        public uint message;
        public IntPtr wParam;
        public IntPtr lParam;
        public uint time;
        public POINT pt;
        public uint lPrivate;
    }

    private struct POINT
    {
        public int X;
        public int Y;
    }

    private struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    private struct PAINTSTRUCT
    {
        public IntPtr hdc;
        public int fErase;
        public RECT rcPaint;
        public int fRestore;
        public int fIncUpdate;
        public fixed byte rgbReserved[32];
    }

    private struct TRACKMOUSEEVENT
    {
        public uint cbSize;
        public uint dwFlags;
        public IntPtr hwndTrack;
        public uint dwHoverTime;
    }

    private struct MONITORINFO
    {
        public uint cbSize;
        public RECT rcMonitor;
        public RECT rcWork;
        public uint dwFlags;
    }

    private const uint WmDestroy = 0x0002;
    private const uint WmActivate = 0x0006;
    private const uint WmKillFocus = 0x0008;
    private const uint WmPaint = 0x000F;
    private const uint WmClose = 0x0010;
    private const uint WmEraseBkgnd = 0x0014;
    private const uint WmKeyDown = 0x0100;
    private const uint WmCommand = 0x0111;
    private const uint WmMouseMove = 0x0200;
    private const uint WmLButtonUp = 0x0202;
    private const uint WmMouseLeave = 0x02A3;

    private const uint WaInactive = 0;
    private const uint TmeLeave = 0x00000002;
    private const int VkReturn = 0x0D;
    private const int VkEscape = 0x1B;
    private const int VkUp = 0x26;
    private const int VkDown = 0x28;

    private const uint WsPopup = 0x80000000;
    private const uint WsExTopMost = 0x00000008;
    private const uint WsExToolWindow = 0x00000080;
    private const int SwShow = 5;

    private const uint MonitorDefaultToNearest = 2;
    private const int LogPixelsY = 90;

    private const int DwmwaWindowCornerPreference = 33;
    private const int DwmwaBorderColor = 34;
    private const uint DwmwcpRound = 2;

    private const int FwMedium = 500;
    private const uint DefaultCharset = 1;
    private const uint OutDefaultPrecis = 0;
    private const uint ClipDefaultPrecis = 0;
    private const uint ClearTypeQuality = 5;
    private const uint DefaultPitch = 0;
    private const uint FfDontCare = 0;
    private const int Transparent = 1;
    private const int NullPen = 8;
    private const uint SrcCopy = 0x00CC0020;

    private const uint DtLeft = 0x00000000;
    private const uint DtVCenter = 0x00000004;
    private const uint DtSingleLine = 0x00000020;
    private const uint DtEndEllipsis = 0x00008000;

    [LibraryImport("user32.dll", EntryPoint = "RegisterClassExW", SetLastError = true)]
    private static partial ushort RegisterClassExW(in WNDCLASSEXW lpWndClass);

    [LibraryImport("user32.dll", EntryPoint = "CreateWindowExW", StringMarshalling = StringMarshalling.Utf16, SetLastError = true)]
    private static partial IntPtr CreateWindowExW(
        uint dwExStyle, string lpClassName, string lpWindowName, uint dwStyle,
        int x, int y, int nWidth, int nHeight, IntPtr hWndParent, IntPtr hMenu, IntPtr hInstance, IntPtr lpParam);

    [LibraryImport("user32.dll", EntryPoint = "DefWindowProcW")]
    private static partial IntPtr DefWindowProcW(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    [LibraryImport("user32.dll", EntryPoint = "GetMessageW")]
    private static partial int GetMessageW(out MSG lpMsg, IntPtr hWnd, uint wMsgFilterMin, uint wMsgFilterMax);

    [LibraryImport("user32.dll")]
    private static partial int TranslateMessage(in MSG lpMsg);

    [LibraryImport("user32.dll", EntryPoint = "DispatchMessageW")]
    private static partial IntPtr DispatchMessageW(in MSG lpMsg);

    [LibraryImport("user32.dll")]
    private static partial void PostQuitMessage(int nExitCode);

    [LibraryImport("user32.dll", EntryPoint = "PostMessageW")]
    private static partial int PostMessageW(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    [LibraryImport("user32.dll")]
    private static partial int DestroyWindow(IntPtr hWnd);

    [LibraryImport("user32.dll")]
    private static partial int ShowWindow(IntPtr hWnd, int nCmdShow);

    [LibraryImport("user32.dll")]
    private static partial int SetForegroundWindow(IntPtr hWnd);

    [LibraryImport("user32.dll")]
    private static partial IntPtr SetFocus(IntPtr hWnd);

    [LibraryImport("user32.dll")]
    private static partial int GetCursorPos(ref POINT lpPoint);

    [LibraryImport("user32.dll")]
    private static partial IntPtr MonitorFromPoint(POINT pt, uint dwFlags);

    [LibraryImport("user32.dll", EntryPoint = "GetMonitorInfoW")]
    private static partial int GetMonitorInfoW(IntPtr hMonitor, ref MONITORINFO lpmi);

    [LibraryImport("user32.dll")]
    private static partial IntPtr GetDC(IntPtr hWnd);

    [LibraryImport("user32.dll")]
    private static partial int ReleaseDC(IntPtr hWnd, IntPtr hDC);

    [LibraryImport("user32.dll")]
    private static partial IntPtr BeginPaint(IntPtr hWnd, out PAINTSTRUCT lpPaint);

    [LibraryImport("user32.dll")]
    private static partial int EndPaint(IntPtr hWnd, in PAINTSTRUCT lpPaint);

    [LibraryImport("user32.dll")]
    private static partial int InvalidateRect(IntPtr hWnd, IntPtr lpRect, int bErase);

    [LibraryImport("user32.dll")]
    private static partial int FillRect(IntPtr hDC, in RECT lprc, IntPtr hbr);

    [LibraryImport("user32.dll")]
    private static partial int FrameRect(IntPtr hDC, in RECT lprc, IntPtr hbr);

    [LibraryImport("user32.dll", EntryPoint = "DrawTextW", StringMarshalling = StringMarshalling.Utf16)]
    private static partial int DrawTextW(IntPtr hdc, string lpchText, int cchText, ref RECT lprc, uint format);

    [LibraryImport("user32.dll")]
    private static partial int TrackMouseEvent(ref TRACKMOUSEEVENT lpEventTrack);

    [LibraryImport("user32.dll", EntryPoint = "LoadCursorW")]
    private static partial IntPtr LoadCursorW(IntPtr hInstance, IntPtr lpCursorName);

    [LibraryImport("user32.dll", EntryPoint = "LoadIconW")]
    private static partial IntPtr LoadIconW(IntPtr hInstance, IntPtr lpIconName);

    [LibraryImport("user32.dll")]
    private static partial int DestroyIcon(IntPtr hIcon);

    [LibraryImport("gdi32.dll")]
    private static partial int GetDeviceCaps(IntPtr hdc, int index);

    [LibraryImport("gdi32.dll", EntryPoint = "CreateFontW", StringMarshalling = StringMarshalling.Utf16)]
    private static partial IntPtr CreateFontW(
        int cHeight, int cWidth, int cEscapement, int cOrientation, int cWeight,
        uint bItalic, uint bUnderline, uint bStrikeOut, uint iCharSet,
        uint iOutPrecision, uint iClipPrecision, uint iQuality, uint iPitchAndFamily,
        string pszFaceName);

    [LibraryImport("gdi32.dll")]
    private static partial IntPtr CreateSolidBrush(uint color);

    [LibraryImport("gdi32.dll")]
    private static partial IntPtr GetStockObject(int i);

    [LibraryImport("gdi32.dll")]
    private static partial IntPtr CreateCompatibleDC(IntPtr hdc);

    [LibraryImport("gdi32.dll")]
    private static partial IntPtr CreateCompatibleBitmap(IntPtr hdc, int cx, int cy);

    [LibraryImport("gdi32.dll")]
    private static partial IntPtr SelectObject(IntPtr hdc, IntPtr h);

    [LibraryImport("gdi32.dll")]
    private static partial int DeleteObject(IntPtr ho);

    [LibraryImport("gdi32.dll")]
    private static partial int DeleteDC(IntPtr hdc);

    [LibraryImport("gdi32.dll")]
    private static partial int SetBkMode(IntPtr hdc, int mode);

    [LibraryImport("gdi32.dll")]
    private static partial uint SetTextColor(IntPtr hdc, uint color);

    [LibraryImport("gdi32.dll")]
    private static partial int RoundRect(IntPtr hdc, int left, int top, int right, int bottom, int width, int height);

    [LibraryImport("gdi32.dll")]
    private static partial int BitBlt(IntPtr hdc, int x, int y, int cx, int cy, IntPtr hdcSrc, int x1, int y1, uint rop);

    [LibraryImport("kernel32.dll")]
    private static partial int MulDiv(int nNumber, int nNumerator, int nDenominator);

    [LibraryImport("dwmapi.dll")]
    private static partial int DwmSetWindowAttribute(IntPtr hwnd, int dwAttribute, void* pvAttribute, uint cbAttribute);

    [LibraryImport("shell32.dll", EntryPoint = "Shell_NotifyIconW", SetLastError = true)]
    private static partial int Shell_NotifyIconW(uint dwMessage, in NOTIFYICONDATAW lpData);

    [LibraryImport("shell32.dll", EntryPoint = "ExtractIconExW", StringMarshalling = StringMarshalling.Utf16)]
    private static partial uint ExtractIconExW(string lpszFile, int nIconIndex, out IntPtr phiconLarge, out IntPtr phiconSmall, uint nIcons);

    [LibraryImport("kernel32.dll", EntryPoint = "GetModuleHandleW", StringMarshalling = StringMarshalling.Utf16)]
    private static partial IntPtr GetModuleHandleW(string? lpModuleName);
}
