using System.Windows;
using System.Windows.Media;
using Microsoft.Win32;
using Color = System.Windows.Media.Color;
using ColorConverter = System.Windows.Media.ColorConverter;
using Brushes = System.Windows.Media.Brushes;
using SystemColors = System.Windows.SystemColors;
using Point = System.Windows.Point;

namespace AwakeBar.App;

internal static class Theme
{
    public static bool SystemIsDark()
    {
        using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
        return key?.GetValue("AppsUseLightTheme") is int light && light == 0;
    }

    public static bool HighContrast => SystemParameters.HighContrast;

    public static void Apply(ResourceDictionary resources, bool dark)
    {
        if (HighContrast)
        {
            resources["Bg"] = SystemColors.WindowBrush;
            resources["Card"] = SystemColors.WindowBrush;
            resources["ChipFill"] = SystemColors.ControlBrush;
            resources["ChipHover"] = SystemColors.ControlLightBrush;
            resources["Line"] = SystemColors.WindowTextBrush;
            resources["Text"] = SystemColors.WindowTextBrush;
            resources["Muted"] = SystemColors.WindowTextBrush;
            resources["Accent"] = SystemColors.HighlightBrush;
            resources["OnAccent"] = SystemColors.HighlightTextBrush;
            return;
        }
        resources["Bg"] = Solid(dark ? "#202124" : "#F7F8FA");
        resources["Card"] = Solid(dark ? "#2B2D31" : "#FFFFFF");
        resources["ChipFill"] = Solid(dark ? "#34363B" : "#ECEEF2");
        resources["ChipHover"] = Solid(dark ? "#42454B" : "#DEE2E9");
        resources["Line"] = Solid(dark ? "#3C3F45" : "#DDE0E6");
        resources["Text"] = Solid(dark ? "#F3F4F6" : "#14181F");
        resources["Muted"] = Solid(dark ? "#B4B9C2" : "#565E6C");
        resources["Accent"] = new LinearGradientBrush(Rgb("#12856A"), Rgb("#2468CF"), new Point(0, 0), new Point(1, 1));
        resources["OnAccent"] = Brushes.White;
    }

    private static Color Rgb(string hex) => (Color)ColorConverter.ConvertFromString(hex);
    private static SolidColorBrush Solid(string hex) => new(Rgb(hex));
}
