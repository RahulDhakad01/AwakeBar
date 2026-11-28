using System;
using System.IO;
using System.Linq;
using System.Threading;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Threading;
using AwakeBar.Core;
using Application = System.Windows.Application;
using MessageBox = System.Windows.MessageBox;
using Rect = AwakeBar.Core.Rect;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

namespace AwakeBar.App;

internal static class Program
{
    private const string InstanceName = @"Local\AwakeBar.Instance";
    private const string ShowName = @"Local\AwakeBar.Show";
    private const string QuitName = @"Local\AwakeBar.Quit";

    public static string SettingsPath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AwakeBar", "settings.json");

    [STAThread]
    private static int Main(string[] args)
    {
        if (args.Contains("--selftest")) return Tools.SelfTest(args);
        if (args.Contains("--render")) return Tools.Render(args);
        if (args.Contains("--quit")) return SignalQuit();
        if (args.Contains("--restore")) return Restore();

        using var instance = new Mutex(true, InstanceName, out var first);
        if (!first)
        {
            if (EventWaitHandle.TryOpenExisting(ShowName, out var existing)) existing.Set();
            return 0;
        }
        return Run(args.Contains("--background"));
    }

    private static int SignalQuit()
    {
        if (EventWaitHandle.TryOpenExisting(QuitName, out var quit))
        {
            quit.Set();
            for (var i = 0; i < 50; i++)
            {
                if (!Mutex.TryOpenExisting(InstanceName, out var m)) return 0;
                m.Dispose();
                Thread.Sleep(100);
            }
        }
        return 0;
    }

    /// <summary>Used by the uninstaller: undo anything AwakeBar changed, then remove its settings.</summary>
    private static int Restore()
    {
        SignalQuit();
        using var platform = new WindowsPlatform();
        var engine = new Engine(platform, new JsonSettingsStore(SettingsPath));
        engine.Shutdown();
        Startup.Set(false);
        return engine.LidModeOn ? 1 : 0;
    }

    private static int Run(bool background)
    {
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        Theme.Apply(app.Resources, Theme.SystemIsDark());

        using var platform = new WindowsPlatform();
        var engine = new Engine(platform, new JsonSettingsStore(SettingsPath));
        var flyout = new Flyout(engine);
        TrayIcon? tray = null;

        void Quit()
        {
            engine.Shutdown();
            flyout.AllowClose = true;
            flyout.Close();
            app.Shutdown();
        }
        void Update()
        {
            tray?.Update(engine.IsAwake, engine.RemainingText);
            if (flyout.IsVisible) flyout.Refresh();
        }
        void Open()
        {
            if (flyout.IsVisible) { flyout.HideFlyout(); return; }
            // A click on the tray icon first deactivates (hides) the window; don't immediately reopen it.
            if ((DateTime.UtcNow - flyout.LastHidden).TotalMilliseconds < 250) return;
            // Opening the window means you're back: don't keep showing "Off".
            if (engine.Mode == ScreenMode.Off) engine.SetMode(ScreenMode.Normal, "You're back: screen set to Normal");
            Show(flyout, fromTray: true);
        }

        platform.CoverClicked = () => app.Dispatcher.BeginInvoke(() => { engine.BlackCoverClicked(); Update(); });
        tray = new TrayIcon(Open, () => { engine.SetAwake(!engine.IsAwake); Update(); }, Quit);
        engine.Changed += Update;
        flyout.QuitRequested += Quit;

        var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(10) };
        timer.Tick += (_, _) => engine.Tick();
        timer.Start();

        void SessionSwitch(object s, SessionSwitchEventArgs e)
        {
            if (e.Reason == SessionSwitchReason.SessionUnlock) app.Dispatcher.BeginInvoke(engine.HandleUnlock);
        }
        void PowerChanged(object s, PowerModeChangedEventArgs e) => app.Dispatcher.BeginInvoke(() =>
        {
            if (e.Mode == PowerModes.Suspend) engine.HandleSuspend();
            else if (e.Mode == PowerModes.Resume) engine.HandleResume();
            else engine.Tick();
            Update();
        });
        void ThemeChanged(object s, UserPreferenceChangedEventArgs e) =>
            app.Dispatcher.BeginInvoke(() => Theme.Apply(app.Resources, Theme.SystemIsDark()));
        SystemEvents.SessionSwitch += SessionSwitch;
        SystemEvents.PowerModeChanged += PowerChanged;
        SystemEvents.UserPreferenceChanged += ThemeChanged;

        app.SessionEnding += (_, _) => engine.Shutdown();      // log off / restart: restore settings
        app.DispatcherUnhandledException += (_, e) =>
        {
            engine.Shutdown();
            MessageBox.Show("AwakeBar hit a problem and will close. Your power settings were restored.\n\n" + e.Exception.Message, "AwakeBar");
            e.Handled = true;
            app.Shutdown(1);
        };

        using var show = new EventWaitHandle(false, EventResetMode.AutoReset, ShowName);
        using var quit = new EventWaitHandle(false, EventResetMode.AutoReset, QuitName);
        var showWait = ThreadPool.RegisterWaitForSingleObject(show, (_, _) => app.Dispatcher.BeginInvoke(() => Show(flyout, fromTray: false)), null, -1, false);
        var quitWait = ThreadPool.RegisterWaitForSingleObject(quit, (_, _) => app.Dispatcher.BeginInvoke(Quit), null, -1, false);

        app.Startup += (_, _) =>
        {
            Update();
            if (background) return;
            if (engine.ShowWelcome) Show(flyout, fromTray: false);
            else tray.Tip("AwakeBar is running", "Click the cup next to the clock.");
        };

        var code = app.Run();

        showWait.Unregister(null);
        quitWait.Unregister(null);
        SystemEvents.SessionSwitch -= SessionSwitch;
        SystemEvents.PowerModeChanged -= PowerChanged;
        SystemEvents.UserPreferenceChanged -= ThemeChanged;
        tray.Dispose();
        return code;
    }

    private static void Show(Flyout flyout, bool fromTray)
    {
        flyout.ShowAbout(false);
        flyout.Refresh();
        var cursor = Forms.Cursor.Position;
        var screen = fromTray ? Forms.Screen.FromPoint(cursor) : Forms.Screen.PrimaryScreen ?? Forms.Screen.FromPoint(cursor);
        var area = screen.WorkingArea;
        // Taskbar edge decides the side; without a tray click, use the corner by the clock.
        var anchorX = area.Left > screen.Bounds.Left ? area.Left : fromTray ? cursor.X : area.Right;
        var openAtTop = area.Top > screen.Bounds.Top;
        var handle = new WindowInteropHelper(flyout).EnsureHandle();
        // Move onto the target monitor first, so its scaling is the one we measure.
        Native.SetWindowPos(handle, IntPtr.Zero, area.Left, area.Top, 0, 0, 0x0001 | 0x0004 | 0x0010);
        var scale = Math.Max(96u, Native.GetDpiForWindow(handle)) / 96.0;
        var r = Placement.Flyout(new Rect(area.Left, area.Top, area.Right, area.Bottom), anchorX, openAtTop,
                                 (int)(340 * scale), (int)(680 * scale), (int)(12 * scale));
        flyout.Width = r.Width / scale;
        flyout.Height = r.Height / scale;
        flyout.Show();
        Native.SetWindowPos(handle, new IntPtr(-1), r.Left, r.Top, r.Width, r.Height, 0);
        flyout.Anchor(r, scale, openAtTop);
        flyout.Activate();
        Native.SetForegroundWindow(handle);
    }
}
