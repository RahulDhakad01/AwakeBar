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
using Color = System.Windows.Media.Color;
using FontFamily = System.Windows.Media.FontFamily;
using LinearGradientBrush = System.Windows.Media.LinearGradientBrush;
using SolidColorBrush = System.Windows.Media.SolidColorBrush;
using Geometry = System.Windows.Media.Geometry;
using Canvas = System.Windows.Controls.Canvas;
using DockPanel = System.Windows.Controls.DockPanel;
using Dock = System.Windows.Controls.Dock;
using VerticalAlignment = System.Windows.VerticalAlignment;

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

    private double _maxHeight = 680;
    private (int Left, int Top, int Bottom, int Width, double Scale, bool AtTop)? _anchor;

    /// <summary>Where the window sits (physical pixels), so it can resize while staying beside the taskbar.</summary>
    public void Anchor(AwakeBar.Core.Rect r, double scale, bool atTop)
    {
        _anchor = (r.Left, r.Top, r.Bottom, r.Width, scale, atTop);
        _maxHeight = r.Height / scale;
        Fit();
    }

    /// <summary>Makes the window exactly as tall as its content (scrolling only when the screen is too short).</summary>
    public void Fit()
    {
        if (Content is not FrameworkElement root) return;
        root.InvalidateMeasure();
        root.Measure(new System.Windows.Size(Width, double.PositiveInfinity));
        var wanted = Math.Min(Math.Ceiling(root.DesiredSize.Height), _maxHeight);
        root.InvalidateMeasure();
        if (wanted < 100) return;
        Height = wanted;
        if (_anchor is not { } a) return;
        var pixels = (int)Math.Round(wanted * a.Scale);
        var handle = new WindowInteropHelper(this).Handle;
        Native.SetWindowPos(handle, new IntPtr(-1), a.Left, a.AtTop ? a.Top : a.Bottom - pixels, a.Width, pixels, 0x0010);
    }

    private static readonly (string Label, string Unit, int Minutes, string Tint, string Name)[] Durations =
    {
        ("\u221E", "always", 0, "Lilac", "No time limit"), ("30", "min", 30, "Pink", "30 minutes"), ("1", "hour", 60, "Yellow", "1 hour"),
        ("2", "hours", 120, "Mint", "2 hours"), ("4", "hours", 240, "Blue", "4 hours"), ("8", "hours", 480, "Peach", "8 hours"),
    };
    private static readonly int[] Thresholds = { 0, 10, 20, 30 };

    public Flyout(Engine engine)
    {
        InitializeComponent();
        _engine = engine;
        var chip = (Style)FindResource("Chip");

        foreach (var (label, unit, minutes, tint, name) in Durations)
        {
            var content = new StackPanel();
            content.Children.Add(new TextBlock { Text = label, FontSize = 15, FontWeight = FontWeights.Bold, HorizontalAlignment = HorizontalAlignment.Center });
            content.Children.Add(new TextBlock { Text = unit, FontSize = 9.5, HorizontalAlignment = HorizontalAlignment.Center });
            var button = new RadioButton { Content = content, Style = chip, GroupName = "duration", MinHeight = 48 };
            button.SetResourceReference(BackgroundProperty, tint);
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
            content.Children.Add(new TextBlock { Text = glyph, FontFamily = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets"), FontSize = 16, HorizontalAlignment = HorizontalAlignment.Center });
            content.Children.Add(new TextBlock { Text = mode.ToString(), FontSize = 11, HorizontalAlignment = HorizontalAlignment.Center });
            var button = new RadioButton { Content = content, Style = chip, GroupName = "mode", MinHeight = 54, Margin = new Thickness(3, 0, 3, 0) };
            button.SetResourceReference(BackgroundProperty, mode switch { ScreenMode.Normal => "Yellow", ScreenMode.Dim => "Blue", ScreenMode.Black => "Lilac", _ => "Mint" });
            AutomationProperties.SetName(button, "Screen " + mode);
            button.Checked += (_, _) => Act(() => _engine.SetMode(mode));
            _modes[mode] = button;
            ModeRow.Children.Add(button);
        }

        foreach (var t in Thresholds)
        {
            var button = new RadioButton { Content = t == 0 ? "Off" : $"{t}%", Style = chip, GroupName = "battery", MinHeight = 26, FontSize = 11, FontWeight = FontWeights.Bold, Margin = new Thickness(2, 0, 2, 0) };
            button.SetResourceReference(BackgroundProperty, "IconTile");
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
            HeroTitle.Text = on ? "Staying\nawake" : "Keep your\nPC awake";
            HeroSubtitle.Text = on ? _engine.RemainingText ?? "Until you turn it off" : "Off: sleeps normally";
            Hero.SetResourceReference(Border.BackgroundProperty, on ? "Hero" : "Card");
            foreach (var text in new[] { HeroTitle, HeroSubtitle })
                text.SetResourceReference(TextBlock.ForegroundProperty, on ? "OnHero" : "Text");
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
        Fit();
    }

    public void ShowAbout(bool about)
    {
        if (about) { BuildAbout(); AboutTab.IsChecked = true; }
        else ControlsTab.IsChecked = true;
        AboutPage.Visibility = about ? Visibility.Visible : Visibility.Collapsed;
        ControlsPage.Visibility = about ? Visibility.Collapsed : Visibility.Visible;
        Fit();
    }

    private void BuildAbout()
    {
        AboutPage.Children.Clear();
        AboutPage.Children.Add(IntroCard());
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

    private static readonly Dictionary<string, string> Icons = new()
    {
        ["Keep PC awake"] = "\uE945", ["Keep awake for"] = "\uE823", ["Screen: Dim"] = "\uE793", ["Screen: Black"] = "\uE708",
        ["Screen: Off"] = "\uE7F4", ["Lid closed"] = "\uE7F8", ["Battery guard"] = "\uE83E", ["Battery"] = "\uE83E",
        ["Power button and Sleep"] = "\uE7E8", ["Not a lock"] = "\uE72E", ["Heat"] = "\uE9CA", ["Work PCs"] = "\uE821",
        ["No network"] = "\uEB5E", ["Stored on this PC"] = "\uEDA2", ["No administrator rights"] = "\uEA18",
        ["Icon missing"] = "\uE897", ["PC still sleeps"] = "\uE897", ["Lid setting looks wrong"] = "\uE897",
    };

    private static TextBlock Words(string text, double size, string colour, bool bold = false)
    {
        var block = new TextBlock { Text = text, FontSize = size, FontWeight = bold ? FontWeights.Bold : FontWeights.Normal };
        block.SetResourceReference(TextBlock.ForegroundProperty, colour);
        return block;
    }

    private static Border Rounded(UIElement child, double radius, Thickness padding)
    {
        var card = new Border { Child = child, CornerRadius = new CornerRadius(radius), Padding = padding, Focusable = false };
        card.SetResourceReference(Border.BackgroundProperty, "Card");
        return card;
    }

    /// <summary>A small drawn laptop and a short description.</summary>
    private static Border IntroCard()
    {
        var wave = new System.Windows.Shapes.Path
        {
            Data = Geometry.Parse("M -4,42 C 30,6 52,54 96,18"), StrokeThickness = 6,
            Stroke = new SolidColorBrush(Color.FromRgb(0xCD, 0xB5, 0xF5)),
        };
        var screen = new Border
        {
            Width = 100, Height = 66, CornerRadius = new CornerRadius(7), Background = new SolidColorBrush(Color.FromRgb(0x17, 0x13, 0x1F)),
            Padding = new Thickness(4),
            Child = new Border
            {
                ClipToBounds = true, CornerRadius = new CornerRadius(3),
                Background = new LinearGradientBrush(Color.FromRgb(0x2A, 0x14, 0x59), Color.FromRgb(0x6C, 0x3F, 0xD1), 90),
                Child = new Canvas { Children = { wave }, ClipToBounds = true },
            },
        };
        var keyboard = new Border { Width = 124, Height = 7, CornerRadius = new CornerRadius(1, 1, 5, 5), Background = new SolidColorBrush(Color.FromRgb(0x9A, 0x93, 0xAD)) };
        var stack = new StackPanel { Children = { screen, keyboard } };
        var title = Words("What is AwakeBar?", 17, "Text", bold: true);
        title.HorizontalAlignment = HorizontalAlignment.Center;
        title.Margin = new Thickness(0, 10, 0, 4);
        var body = Words("Keeps your Windows PC awake so long tasks keep running and you can reach it remotely, and lets you dim or blacken the screen.", 12, "Muted");
        body.TextAlignment = TextAlignment.Center;
        stack.Children.Add(title);
        stack.Children.Add(body);
        return Rounded(stack, 22, new Thickness(14));
    }

    private void Section(string title, params (string Heading, string Body)[] rows)
    {
        var heading = Words(title, 15, "Text", bold: true);
        heading.Margin = new Thickness(2, 12, 0, 7);
        AboutPage.Children.Add(heading);
        var list = new StackPanel();
        foreach (var (name, body) in rows)
        {
            var glyph = Words(Icons.TryGetValue(name, out var g) ? g : "\uE81C", 15, "Icon");
            glyph.FontFamily = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets");
            glyph.HorizontalAlignment = HorizontalAlignment.Center;
            glyph.VerticalAlignment = VerticalAlignment.Center;
            var tile = new Border { Width = 32, Height = 32, CornerRadius = new CornerRadius(10), Child = glyph, Margin = new Thickness(0, 0, 10, 0), VerticalAlignment = VerticalAlignment.Top };
            tile.SetResourceReference(Border.BackgroundProperty, "IconTile");
            DockPanel.SetDock(tile, Dock.Left);
            var words = new StackPanel { Children = { Words(name, 12.5, "Text", bold: true), Words(body, 12, "Muted") } };
            list.Children.Add(new DockPanel { Children = { tile, words }, Margin = new Thickness(0, 7, 0, 7) });
        }
        AboutPage.Children.Add(Rounded(list, 20, new Thickness(12, 3, 12, 3)));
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
