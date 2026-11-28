using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using AwakeBar.Core;
using Application = System.Windows.Application;

namespace AwakeBar.App;

/// <summary>Command-line checks used by the build server: real Windows calls, and screenshots of the UI.</summary>
internal static class Tools
{
    private static string? Argument(string[] args, string name)
    {
        var i = Array.IndexOf(args, name);
        return i >= 0 && i + 1 < args.Length ? args[i + 1] : null;
    }

    public static int SelfTest(string[] args)
    {
        var report = new System.Text.StringBuilder();
        var failures = 0;
        void Check(string name, bool ok, string detail = "")
        {
            report.AppendLine($"{(ok ? "PASS" : "FAIL")}  {name}  {detail}");
            if (!ok) failures++;
        }
        try
        {
            _ = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
            using var pc = new WindowsPlatform();
            report.AppendLine($"INFO  lid present={pc.Lid.HasLid} modernStandby={pc.ModernStandby} canDim={pc.CanDim} battery={pc.Battery}");

            Check("keep-awake requests accepted", pc.SetPowerRequests(true, true));
            var held = PowerRequests();
            report.AppendLine("INFO  powercfg /requests:\n" + held);
            if (held.Contains("DISPLAY", StringComparison.OrdinalIgnoreCase))
                Check("Windows lists our request", held.Contains("AwakeBar", StringComparison.OrdinalIgnoreCase));
            Check("keep-awake requests released", pc.SetPowerRequests(false, false) && !PowerRequests().Contains("AwakeBar"));

            var before = pc.Lid.Read();
            if (before is { } original)
            {
                try
                {
                    var other = original.AcAction == 0 ? 1u : 0u;
                    Check("lid setting can be written without elevation prompt", pc.Lid.Write(original with { AcAction = other }));
                    Check("lid setting reads back", pc.Lid.Read(original.Scheme)?.AcAction == other);
                }
                finally { Check("lid setting restored", pc.Lid.Write(original) && pc.Lid.Read(original.Scheme) == original); }
            }
            else report.AppendLine("SKIP  no lid setting on this machine");

            pc.ShowBlackCover();
            Check("black cover opens on every screen", pc.CoverCount == System.Windows.Forms.Screen.AllScreens.Length);
            pc.HideBlackCover();
            Check("black cover closes", pc.CoverCount == 0);

            var startup = Startup.Enabled;
            Startup.Set(true);
            Check("open at login can be switched on", Startup.Enabled);
            Startup.Set(false);
            Check("open at login can be switched off", !Startup.Enabled);
            if (startup) Startup.Set(true);
        }
        catch (Exception e) { Check("no unexpected error", false, e.ToString()); }

        report.AppendLine(failures == 0 ? "ALL PASSED" : $"{failures} FAILED");
        File.WriteAllText(Argument(args, "--out") ?? "selftest.txt", report.ToString());
        return failures == 0 ? 0 : 1;
    }

    private static string PowerRequests()
    {
        // Listing requests needs an elevated process; build servers have one, normal PCs return an error text.
        var info = new ProcessStartInfo("powercfg", "/requests") { RedirectStandardOutput = true, UseShellExecute = false, CreateNoWindow = true };
        using var process = Process.Start(info)!;
        var text = process.StandardOutput.ReadToEnd();
        process.WaitForExit(5000);
        return text;
    }

    private sealed class DemoPlatform : IPlatform, ILidPolicy
    {
        public bool SetPowerRequests(bool a, bool b) => true;
        public bool CanDim => true;
        public int? GetBrightness() => 60;
        public bool SetBrightness(int p) => true;
        public bool CanTurnScreenOff => true;
        public void TurnScreenOff() { }
        public void ShowBlackCover() { }
        public void HideBlackCover() { }
        public BatteryState? Battery { get; set; }
        public ILidPolicy Lid => this;
        public bool HasLid => true;
        public LidSetting? Read() => new LidSetting(Guid.Empty, 1);
        public LidSetting? Read(Guid s) => new LidSetting(s, 0);
        public bool Write(LidSetting s) => true;
    }

    private sealed class MemoryStore : ISettingsStore
    {
        private readonly Settings _settings = new();
        public Settings Load() => _settings;
        public void Save(Settings s) { }
    }

    public static int Render(string[] args)
    {
        var folder = Argument(args, "--render") ?? "shots";
        Directory.CreateDirectory(folder);
        try { RenderAll(folder); return 0; }
        catch (Exception e) { File.WriteAllText(Path.Combine(folder, "error.txt"), e.ToString()); return 1; }
    }

    private static void RenderAll(string folder)
    {
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        foreach (var dark in new[] { false, true })
        {
            Theme.Apply(app.Resources, dark);
            var pc = new DemoPlatform();
            var engine = new Engine(pc, new MemoryStore());
            var theme = dark ? "dark" : "light";
            var window = new Flyout(engine) { KeepOpen = true, Left = 0, Top = 0 };
            window.Show();
            Save(window, Path.Combine(folder, $"first-run-{theme}.png"), 1);
            engine.DismissWelcome();
            window.Refresh();
            Save(window, Path.Combine(folder, $"off-{theme}.png"), 1);
            engine.DurationMinutes = 120;
            engine.SetAwake(true);
            window.Refresh();
            foreach (var scale in new[] { 1.0, 1.5, 2.0 })
                Save(window, Path.Combine(folder, $"on-{theme}-{scale * 100:0}.png"), scale);
            pc.Battery = new BatteryState(55, true);
            engine.SetMode(ScreenMode.Black);
            window.Refresh();
            Save(window, Path.Combine(folder, $"black-battery-{theme}.png"), 1);
            window.ShowAbout(true);
            Save(window, Path.Combine(folder, $"about-{theme}.png"), 1);
            window.AllowClose = true;
            window.Close();
        }
        app.Shutdown();
    }

    private static void Save(Window window, string path, double scale)
    {
        window.UpdateLayout();
        window.Dispatcher.Invoke(() => { }, System.Windows.Threading.DispatcherPriority.ApplicationIdle);
        var content = (FrameworkElement)window.Content;
        var width = window.ActualWidth;
        var height = window.ActualHeight;
        var visual = new DrawingVisual();
        using (var dc = visual.RenderOpen())
        {
            dc.DrawRectangle(window.Background, null, new System.Windows.Rect(0, 0, width, height));
            dc.DrawRectangle(new VisualBrush(content), null, new System.Windows.Rect(0, 0, content.ActualWidth, content.ActualHeight));
        }
        var bitmap = new RenderTargetBitmap((int)(width * scale), (int)(height * scale), 96 * scale, 96 * scale, PixelFormats.Pbgra32);
        bitmap.Render(visual);
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(bitmap));
        using var file = File.Create(path);
        encoder.Save(file);
    }
}
