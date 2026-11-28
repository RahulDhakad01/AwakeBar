using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using AwakeBar.Core;
using RadioButton = System.Windows.Controls.RadioButton;
using StackPanel = System.Windows.Controls.StackPanel;
using TextBlock = System.Windows.Controls.TextBlock;
using Border = System.Windows.Controls.Border;
using MessageBox = System.Windows.MessageBox;
using HorizontalAlignment = System.Windows.HorizontalAlignment;
using Style = System.Windows.Style;

namespace AwakeBar.App;

public partial class Flyout : Window
{
    private readonly Engine _engine;
    private readonly Dictionary<int, RadioButton> _durations = new();
    private readonly Dictionary<ScreenMode, RadioButton> _modes = new();
    private readonly Dictionary<int, RadioButton> _thresholds = new();
    private bool _refreshing;
    public DateTime LastHidden { get; private set; } = DateTime.MinValue;
    public bool AllowClose;
    public bool KeepOpen;
    public event Action? QuitRequested;

    private static readonly (string Label, int Minutes, string Name)[] Durations =
    {
        ("∞", 0, "No time limit"), ("30m", 30, "30 minutes"), ("1h", 60, "1 hour"),
        ("2h", 120, "2 hours"), ("4h", 240, "4 hours"), ("8h", 480, "8 hours"),
    };
    private static readonly int[] Thresholds = { 0, 10, 20, 30 };

    public Flyout(Engine engine)
    {
        InitializeComponent();
        _engine = engine;
        var chip = (Style)FindResource("Chip");

        foreach (var (label, minutes, name) in Durations)
        {
            var button = new RadioButton { Content = label, Style = chip, GroupName = "duration", FontWeight = FontWeights.SemiBold };
            AutomationProperties.SetName(button, name);
            button.Checked += (_, _) => Act(() => _engine.DurationMinutes = minutes);
            _durations[minutes] = button;
            DurationRow.Children.Add(button);
        }

        // Glyphs from Segoe MDL2 Assets, present on Windows 10 and 11.
        var modes = new (ScreenMode Mode, string Glyph)[]
        {
            (ScreenMode.Normal, ""), (ScreenMode.Dim, ""), (ScreenMode.Black, ""), (ScreenMode.Off, ""),
        };
        foreach (var (mode, glyph) in modes)
        {
            if ((mode == ScreenMode.Dim && !engine.CanDim) || (mode == ScreenMode.Off && !engine.CanTurnScreenOff)) continue;
            var content = new StackPanel();
            content.Children.Add(new TextBlock { Text = glyph, FontFamily = new("Segoe Fluent Icons, Segoe MDL2 Assets"), FontSize = 16, HorizontalAlignment = HorizontalAlignment.Center });
            content.Children.Add(new TextBlock { Text = mode.ToString(), FontSize = 11, HorizontalAlignment = HorizontalAlignment.Center });
            var button = new RadioButton { Content = content, Style = chip, GroupName = "mode", MinHeight = 48 };
            AutomationProperties.SetName(button, "Screen " + mode);
            button.Checked += (_, _) => Act(() => _engine.SetMode(mode));
            _modes[mode] = button;
            ModeRow.Children.Add(button);
        }

        foreach (var t in Thresholds)
        {
            var button = new RadioButton { Content = t == 0 ? "Off" : $"{t}%", Style = chip, GroupName = "battery", MinHeight = 26, FontSize = 11 };
            AutomationProperties.SetName(button, t == 0 ? "Battery guard off" : $"Battery guard: stop below {t} percent");
            button.Checked += (_, _) => Act(() => _engine.BatteryThreshold = t);
            _thresholds[t] = button;
            BatteryRow.Children.Add(button);
        }

        AwakeSwitch.Click += (_, _) => Act(() => _engine.SetAwake(AwakeSwitch.IsChecked == true));
        LidSwitch.Click += (_, _) => Act(() => _engine.SetLidMode(LidSwitch.IsChecked == true));
        StartupSwitch.Click += (_, _) => Act(ToggleStartup);
        DismissMessage.Click += (_, _) => { _engine.DismissMessage(); Refresh(); };
        DismissWelcome.Click += (_, _) => { _engine.DismissWelcome(); Refresh(); };
        QuitButton.Click += (_, _) => QuitRequested?.Invoke();
        ControlsTab.Checked += (_, _) => ShowAbout(false);
        AboutTab.Checked += (_, _) => ShowAbout(true);
        LidRow.Visibility = engine.HasLid ? Visibility.Visible : Visibility.Collapsed;
        VersionText.Text = "v" + typeof(Flyout).Assembly.GetName().Version?.ToString(3);

        PreviewKeyDown += (_, e) => { if (e.Key == System.Windows.Input.Key.Escape) HideFlyout(); };
        Deactivated += (_, _) => { if (!KeepOpen) HideFlyout(); };
        SourceInitialized += (_, _) =>
        {
            var handle = new WindowInteropHelper(this).Handle;
            var round = 2;   // DWMWA_WINDOW_CORNER_PREFERENCE = round (Windows 11; ignored on 10)
            Native.DwmSetWindowAttribute(handle, 33, ref round, sizeof(int));
        };
        Refresh();
    }

    /// <summary>Runs a user action once, ignoring the events caused by refreshing the controls.</summary>
    private void Act(Action action)
    {
        if (_refreshing) return;
        action();
        Refresh();
    }

    private void ToggleStartup()
    {
        var wanted = StartupSwitch.IsChecked == true;
        try { Startup.Set(wanted); }
        catch (Exception e) when (e is UnauthorizedAccessException or System.Security.SecurityException)
        {
            MessageBox.Show(this, "Windows didn't allow changing the startup setting.", "AwakeBar");
            return;
        }
        if (wanted && Startup.BlockedByWindows)
            MessageBox.Show(this, "AwakeBar is switched off under Settings > Apps > Startup. Turn it on there.", "AwakeBar");
    }

    public void Refresh()
    {
        _refreshing = true;
        try
        {
            var on = _engine.IsAwake;
            StatusText.Text = on ? "● Awake" : "○ Sleep allowed";
            HeroTitle.Text = on ? "Staying awake" : "Keep PC awake";
            HeroSubtitle.Text = on ? _engine.RemainingText ?? "Until you turn it off" : "Off: sleeps normally";
            Hero.SetResourceReference(Border.BackgroundProperty, on ? "Accent" : "Card");
            foreach (var text in new[] { HeroTitle, HeroSubtitle })
                text.SetResourceReference(TextBlock.ForegroundProperty, on ? "OnAccent" : "Text");
            AwakeSwitch.IsChecked = on;

            if (_durations.TryGetValue(_engine.DurationMinutes, out var d)) d.IsChecked = true;
            if (_modes.TryGetValue(_engine.Mode, out var m)) m.IsChecked = true;
            ModeBlurb.Text = _engine.Mode switch
            {
                ScreenMode.Dim => "Built-in screen at very low brightness.",
                ScreenMode.Black => "Black cover on every screen. Click or press a key to exit.",
                ScreenMode.Off => "Screen turns off; the PC keeps running.",
                _ => "Screen stays on at your usual brightness.",
            };
            BatteryNote.Visibility = _engine.OnBattery ? Visibility.Visible : Visibility.Collapsed;
            if (_thresholds.TryGetValue(_engine.BatteryThreshold, out var level)) level.IsChecked = true;
            LidSwitch.IsChecked = _engine.LidModeOn;
            StartupSwitch.IsChecked = Startup.Enabled && !Startup.BlockedByWindows;
            MessageCard.Visibility = _engine.Message is null ? Visibility.Collapsed : Visibility.Visible;
            MessageText.Text = _engine.Message ?? "";
            WelcomeCard.Visibility = _engine.ShowWelcome ? Visibility.Visible : Visibility.Collapsed;
            if (AboutPage.Visibility == Visibility.Visible) BuildAbout();
        }
        finally { _refreshing = false; }
    }

    public void ShowAbout(bool about)
    {
        if (about) { BuildAbout(); AboutTab.IsChecked = true; }
        else ControlsTab.IsChecked = true;
        AboutPage.Visibility = about ? Visibility.Visible : Visibility.Collapsed;
        ControlsPage.Visibility = about ? Visibility.Collapsed : Visibility.Visible;
    }

    private void BuildAbout()
    {
        AboutPage.Children.Clear();
        Paragraph("Keeps your Windows PC awake so long tasks keep running and you can reach it remotely, and lets you dim or blacken the screen.");
        Section("What each control does",
            ("Keep PC awake", "Stops Windows sleeping from inactivity."),
            ("Keep awake for", "Turns itself off after the chosen time, or never."),
            ("Screen: Dim", "Lowers the built-in screen to about 8%. Hidden if your screen doesn't support it."),
            ("Screen: Black", "A black cover on every screen. Click or press a key to bring it back."),
            ("Screen: Off", "Turns the screen off. Hidden on Modern Standby PCs, where it could put the PC to sleep."),
            ("Lid closed", "Sets your power plan to do nothing on lid close while plugged in, and restores your setting when switched off or when AwakeBar quits."),
            ("Battery guard", "Turns AwakeBar off when unplugged and below the chosen level."));
        Section("Good to know",
            ("Battery", "On many laptops Windows ends keep-awake requests a few minutes after the sleep timeout when on battery. Plug in for long tasks."),
            ("Power button and Sleep", "These always put the PC to sleep."),
            ("Not a lock", "The black cover is not a security feature. Press Windows+L to lock."),
            ("Heat", "A closed laptop in a bag can overheat."),
            ("Work PCs", "Company policy may block the lid setting."));
        Section("Privacy",
            ("No network", "AwakeBar never connects to the internet and collects nothing."),
            ("Stored on this PC", "Settings and the activity list, in your AppData folder."),
            ("No administrator rights", "It installs and runs for your account only."));
        Section("Troubleshooting",
            ("Icon missing", "Click the ^ arrow next to the clock and drag the cup onto the taskbar, or open AwakeBar from the Start menu."),
            ("PC still sleeps", "Plug in, and check Recent activity below."),
            ("Lid setting looks wrong", "Control Panel > Power Options > Choose what closing the lid does."));
        Section("Recent activity", _engine.Events.Count == 0
            ? new[] { ("Nothing yet", "State changes and their reasons appear here.") }
            : _engine.Events.Take(12).Select(x => (x.Time.ToString("t"), x.Text)).ToArray());
    }

    private void Paragraph(string text) => AboutPage.Children.Add(new TextBlock { Text = text, Margin = new Thickness(2, 0, 2, 4) });

    private void Section(string title, params (string Heading, string Body)[] rows)
    {
        var heading = new TextBlock { Text = title.ToUpperInvariant(), FontSize = 10, FontWeight = FontWeights.SemiBold, Margin = new Thickness(2, 10, 0, 5) };
        heading.SetResourceReference(TextBlock.ForegroundProperty, "Muted");
        AboutPage.Children.Add(heading);
        var stack = new StackPanel();
        foreach (var (name, body) in rows)
        {
            stack.Children.Add(new TextBlock { Text = name, FontWeight = FontWeights.SemiBold, FontSize = 12, Margin = new Thickness(0, 5, 0, 0) });
            var detail = new TextBlock { Text = body, FontSize = 12, Margin = new Thickness(0, 1, 0, 3) };
            detail.SetResourceReference(TextBlock.ForegroundProperty, "Muted");
            stack.Children.Add(detail);
        }
        var card = new Border { Child = stack, CornerRadius = new CornerRadius(10), Padding = new Thickness(12, 3, 12, 5), Focusable = false };
        card.SetResourceReference(Border.BackgroundProperty, "Card");
        AboutPage.Children.Add(card);
    }

    public void HideFlyout()
    {
        if (!IsVisible) return;
        LastHidden = DateTime.UtcNow;
        Hide();
    }

    protected override void OnClosing(CancelEventArgs e)
    {
        // Alt+F4 hides the window; only Quit really exits.
        if (!AllowClose) { e.Cancel = true; HideFlyout(); }
        base.OnClosing(e);
    }
}
