using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;

namespace AwakeBar.Core;

public sealed record LogEntry(DateTime Time, string Text);

public sealed class Settings
{
    public int DurationMinutes { get; set; }
    public int BatteryThreshold { get; set; } = 20;
    public bool SeenWelcome { get; set; }
    /// <summary>Brightness to restore if the app stopped while dimmed.</summary>
    public int? SavedBrightness { get; set; }
    /// <summary>Lid setting to restore. Non-null means lid mode is on.</summary>
    public Guid? SavedLidScheme { get; set; }
    public uint? SavedLidAction { get; set; }
    public List<LogEntry> Events { get; set; } = new();
}

public interface ISettingsStore
{
    Settings Load();
    void Save(Settings settings);
}

public sealed class JsonSettingsStore : ISettingsStore
{
    private readonly string _path;
    public JsonSettingsStore(string path) => _path = path;

    public Settings Load()
    {
        try
        {
            if (File.Exists(_path))
                return JsonSerializer.Deserialize<Settings>(File.ReadAllText(_path)) ?? new Settings();
        }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException) { }
        return new Settings();
    }

    public void Save(Settings settings)
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
            var temp = _path + ".tmp";
            File.WriteAllText(temp, JsonSerializer.Serialize(settings, new JsonSerializerOptions { WriteIndented = true }));
            File.Move(temp, _path, overwrite: true);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }
}
