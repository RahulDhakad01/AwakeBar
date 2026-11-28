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
        string[] keys = { "Bg", "Card", "Line", "Text", "Muted", "Ink", "OnInk", "Hero", "OnHero", "IconTile", "Icon",
                          "Yellow", "Peach", "Mint", "Blue", "Pink", "Lilac" };
        if (HighContrast)
        {
            foreach (var key in keys) resources[key] = SystemColors.WindowBrush;
            foreach (var key in new[] { "Line", "Text", "Muted", "Icon" }) resources[key] = SystemColors.WindowTextBrush;
            resources["Ink"] = SystemColors.HighlightBrush;
            resources["OnInk"] = SystemColors.HighlightTextBrush;
            resources["Hero"] = SystemColors.WindowBrush;
            resources["OnHero"] = SystemColors.WindowTextBrush;
            return;
        }
        // Every text/background pair below is at least 4.5:1 in both themes.
        var light = new[] { "#F1ECFC", "#FFFFFF", "#DDD5EE", "#17131F", "#58516B", "#17131F", "#FFFFFF", "#D8C3F7", "#17131F", "#ECE6FD", "#4B32C3",
                            "#FDEBB0", "#FBD8C8", "#CBEBE1", "#D4E7FC", "#F3D5E4", "#E3D6FA" };
        var night = new[] { "#15121D", "#221D2F", "#3A3350", "#F5F3FB", "#BEB7D1", "#F5F3FB", "#17131F", "#CDB5F5", "#17131F", "#342A52", "#CBBBFF",
                            "#473D1E", "#4B3025", "#1E423A", "#203553", "#48273B", "#372A55" };
        for (var i = 0; i < keys.Length; i++) resources[keys[i]] = Solid((dark ? night : light)[i]);
    }

    private static Color Rgb(string hex) => (Color)ColorConverter.ConvertFromString(hex);
    private static SolidColorBrush Solid(string hex) => new(Rgb(hex));
}
