using System;
using System.Runtime.InteropServices;

namespace AwakeBar.App;

internal static class Native
{
    public enum PowerRequestType { DisplayRequired = 0, SystemRequired = 1 }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct ReasonContext
    {
        public uint Version;
        public uint Flags;
        [MarshalAs(UnmanagedType.LPWStr)] public string SimpleReasonString;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern IntPtr PowerCreateRequest(ref ReasonContext context);
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool PowerSetRequest(IntPtr request, PowerRequestType type);
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool PowerClearRequest(IntPtr request, PowerRequestType type);
    [DllImport("kernel32.dll")]
    public static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll")]
    public static extern IntPtr LocalFree(IntPtr memory);

    [DllImport("powrprof.dll")]
    public static extern uint PowerGetActiveScheme(IntPtr rootKey, out IntPtr schemeGuid);
    [DllImport("powrprof.dll")]
    public static extern uint PowerSetActiveScheme(IntPtr rootKey, ref Guid scheme);
    [DllImport("powrprof.dll")]
    public static extern uint PowerReadACValueIndex(IntPtr rootKey, ref Guid scheme, ref Guid subGroup, ref Guid setting, out uint value);
    [DllImport("powrprof.dll")]
    public static extern uint PowerWriteACValueIndex(IntPtr rootKey, ref Guid scheme, ref Guid subGroup, ref Guid setting, uint value);

    // SYSTEM_POWER_CAPABILITIES is 76 bytes. Byte 2 = LidPresent, byte 18 = AoAc (Modern Standby).
    [DllImport("powrprof.dll")]
    public static extern byte GetPwrCapabilities([Out] byte[] capabilities);

    [DllImport("user32.dll")]
    public static extern IntPtr SendMessageTimeout(IntPtr window, uint message, IntPtr wParam, IntPtr lParam, uint flags, uint timeout, out IntPtr result);
    [DllImport("user32.dll")]
    public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")]
    public static extern bool DestroyIcon(IntPtr icon);
    [DllImport("user32.dll")]
    public static extern uint GetDpiForWindow(IntPtr window);
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);
}
