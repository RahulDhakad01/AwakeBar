using System;
using System.Collections.Generic;
using System.Management;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using AwakeBar.Core;
using Forms = System.Windows.Forms;
using Brushes = System.Windows.Media.Brushes;
using Cursors = System.Windows.Input.Cursors;

namespace AwakeBar.App;

internal sealed class PowerCapabilities
{
    public bool LidPresent { get; }
    public bool ModernStandby { get; }

    public PowerCapabilities()
    {
        var data = new byte[76];
        if (Native.GetPwrCapabilities(data) == 0) { ModernStandby = true; return; }   // unknown: stay cautious
        LidPresent = data[2] != 0;
        ModernStandby = data[18] != 0;
    }
}

internal sealed class WindowsLidPolicy : ILidPolicy
{
    private static readonly Guid Buttons = new("4f971e89-eebd-4455-a8de-9e59040e7347");
    private static readonly Guid LidAction = new("5ca83367-6e45-459f-a27b-476b1d01c936");

    public bool HasLid { get; }
    public WindowsLidPolicy(bool hasLid) => HasLid = hasLid;

    public LidSetting? Read()
    {
        if (Native.PowerGetActiveScheme(IntPtr.Zero, out var pointer) != 0) return null;
        try { return Read(Marshal.PtrToStructure<Guid>(pointer)); }
        finally { Native.LocalFree(pointer); }
    }

    public LidSetting? Read(Guid scheme)
    {
        Guid group = Buttons, setting = LidAction;
        return Native.PowerReadACValueIndex(IntPtr.Zero, ref scheme, ref group, ref setting, out var value) == 0
            ? new LidSetting(scheme, value) : null;
    }

    public bool Write(LidSetting s)
    {
        Guid scheme = s.Scheme, group = Buttons, setting = LidAction;
        if (Native.PowerWriteACValueIndex(IntPtr.Zero, ref scheme, ref group, ref setting, s.AcAction) != 0) return false;
        // Re-activating the current plan makes the new value take effect. Never switch the user's plan.
        if (Native.PowerGetActiveScheme(IntPtr.Zero, out var pointer) != 0) return false;
        try
        {
            var active = Marshal.PtrToStructure<Guid>(pointer);
            return active != scheme || Native.PowerSetActiveScheme(IntPtr.Zero, ref active) == 0;
        }
        finally { Native.LocalFree(pointer); }
    }
}

internal sealed class WindowsPlatform : IPlatform, IDisposable
{
    private readonly PowerCapabilities _capabilities = new();
    private readonly List<Window> _covers = new();
    private IntPtr _request;
    private bool _systemHeld, _displayHeld;
    private readonly bool _canDim;

    public Action? CoverClicked;

    public WindowsPlatform()
    {
        Lid = new WindowsLidPolicy(_capabilities.LidPresent);
        _canDim = GetBrightness() is not null;
    }

    public ILidPolicy Lid { get; }
    public bool ModernStandby => _capabilities.ModernStandby;

    public bool SetPowerRequests(bool systemAwake, bool displayOn)
    {
        if (_request == IntPtr.Zero)
        {
            var context = new Native.ReasonContext { Version = 0, Flags = 1, SimpleReasonString = "AwakeBar: keep this PC awake" };
            _request = Native.PowerCreateRequest(ref context);
            if (_request == new IntPtr(-1)) { _request = IntPtr.Zero; return false; }
        }
        var ok = Hold(Native.PowerRequestType.SystemRequired, systemAwake, ref _systemHeld);
        ok &= Hold(Native.PowerRequestType.DisplayRequired, displayOn, ref _displayHeld);
        return ok;
    }

    private bool Hold(Native.PowerRequestType type, bool wanted, ref bool held)
    {
        if (wanted == held) return true;
        var ok = wanted ? Native.PowerSetRequest(_request, type) : Native.PowerClearRequest(_request, type);
        if (ok) held = wanted;
        return ok;
    }

    public bool CanDim => _canDim;

    public int? GetBrightness()
    {
        try
        {
            using var searcher = new ManagementObjectSearcher(@"root\wmi", "SELECT CurrentBrightness FROM WmiMonitorBrightness WHERE Active=TRUE");
            foreach (ManagementObject o in searcher.Get())
                using (o) return Convert.ToInt32(o["CurrentBrightness"]);
        }
        catch (Exception e) when (e is ManagementException or COMException or UnauthorizedAccessException) { }
        return null;
    }

    public bool SetBrightness(int percent)
    {
        var done = false;
        try
        {
            using var searcher = new ManagementObjectSearcher(@"root\wmi", "SELECT * FROM WmiMonitorBrightnessMethods WHERE Active=TRUE");
            foreach (ManagementObject o in searcher.Get())
                using (o)
                {
                    o.InvokeMethod("WmiSetBrightness", new object[] { 1u, (byte)Math.Clamp(percent, 0, 100) });
                    done = true;
                }
        }
        catch (Exception e) when (e is ManagementException or COMException or UnauthorizedAccessException) { }
        return done;
    }

    public bool CanTurnScreenOff => !_capabilities.ModernStandby;

    public void TurnScreenOff()
    {
        // Short delay so releasing the mouse button doesn't wake the screen straight away.
        var timer = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromMilliseconds(700) };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            // WM_SYSCOMMAND / SC_MONITORPOWER, 2 = off
            Native.SendMessageTimeout(new IntPtr(0xFFFF), 0x0112, new IntPtr(0xF170), new IntPtr(2), 0x0002, 500, out _);
        };
        timer.Start();
    }

    public void ShowBlackCover()
    {
        HideBlackCover();
        var shownAt = DateTime.UtcNow;
        void Dismiss() { if ((DateTime.UtcNow - shownAt).TotalMilliseconds > 800) CoverClicked?.Invoke(); }

        foreach (var screen in Forms.Screen.AllScreens)
        {
            var window = new Window
            {
                WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize, ShowInTaskbar = false,
                Topmost = true, Background = Brushes.Black, Cursor = Cursors.None, Title = "AwakeBar black screen",
                WindowStartupLocation = WindowStartupLocation.Manual, Width = 200, Height = 200,
            };
            window.PreviewMouseDown += (_, _) => Dismiss();
            window.PreviewKeyDown += (_, _) => Dismiss();
            window.PreviewTouchDown += (_, _) => Dismiss();
            var handle = new WindowInteropHelper(window).EnsureHandle();
            var b = screen.Bounds;
            Native.SetWindowPos(handle, new IntPtr(-1), b.X, b.Y, b.Width, b.Height, 0x0010);
            window.Show();
            Native.SetWindowPos(handle, new IntPtr(-1), b.X, b.Y, b.Width, b.Height, 0);
            window.Activate();
            _covers.Add(window);
        }
    }

    public void HideBlackCover()
    {
        foreach (var window in _covers) window.Close();
        _covers.Clear();
    }

    public int CoverCount => _covers.Count;

    public BatteryState? Battery
    {
        get
        {
            var status = Forms.SystemInformation.PowerStatus;
            if (status.BatteryChargeStatus.HasFlag(Forms.BatteryChargeStatus.NoSystemBattery) || status.BatteryLifePercent > 1) return null;
            return new BatteryState((int)Math.Round(status.BatteryLifePercent * 100), status.PowerLineStatus == Forms.PowerLineStatus.Offline);
        }
    }

    public void Dispose()
    {
        HideBlackCover();
        if (_request != IntPtr.Zero) { Native.CloseHandle(_request); _request = IntPtr.Zero; }
    }
}
