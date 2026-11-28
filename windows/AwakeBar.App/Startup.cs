using System;
using Microsoft.Win32;

namespace AwakeBar.App;

/// <summary>"Open at login" for the current user only: no administrator rights.</summary>
internal static class Startup
{
    private const string Key = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string Approved = @"Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run";
    private const string Name = "AwakeBar";

    public static bool Enabled
    {
        get
        {
            using var run = Registry.CurrentUser.OpenSubKey(Key);
            return run?.GetValue(Name) is string;
        }
    }

    /// <summary>True when the user switched it off in Task Manager or Settings.</summary>
    public static bool BlockedByWindows
    {
        get
        {
            using var key = Registry.CurrentUser.OpenSubKey(Approved);
            return key?.GetValue(Name) is byte[] { Length: > 0 } data && (data[0] & 1) == 1;
        }
    }

    public static void Set(bool enabled)
    {
        using var run = Registry.CurrentUser.CreateSubKey(Key);
        if (enabled) run.SetValue(Name, $"\"{Environment.ProcessPath}\" --background");
        else run.DeleteValue(Name, throwOnMissingValue: false);
    }
}
