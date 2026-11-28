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
        string[] keys = { "Bg", "Card", "Line", "Text", "Muted", "Accent", "OnAccent", "Control", "ControlHover", "Footer" };
        if (HighContrast)
        {
            foreach (var key in keys) resources[key] = SystemColors.WindowBrush;
            foreach (var key in new[] { "Line", "Text", "Muted" }) resources[key] = SystemColors.WindowTextBrush;
            resources["Accent"] = SystemColors.HighlightBrush;
            resources["OnAccent"] = SystemColors.HighlightTextBrush;
            resources["ControlHover"] = SystemColors.ControlLightBrush;
            return;
        }
        var light = new[] { "#F3F3F3", "#FFFFFF", "#E5E5E5", "#1A1A1A", "#5C5C5C", "#0067C0", "#FFFFFF", "#FBFBFB", "#EDEDED", "#EEEEEE" };
        var night = new[] { "#202020", "#2B2B2B", "#3D3D3D", "#FFFFFF", "#C5C5C5", "#4CC2FF", "#000000", "#333333", "#3E3E3E", "#1C1C1C" };
        for (var i = 0; i < keys.Length; i++) resources[keys[i]] = Solid((dark ? night : light)[i]);
    }

    private static Color Rgb(string hex) => (Color)ColorConverter.ConvertFromString(hex);
    private static SolidColorBrush Solid(string hex) => new(Rgb(hex));
}
