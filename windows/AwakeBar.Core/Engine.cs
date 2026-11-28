using System;
using System.Collections.Generic;

namespace AwakeBar.Core;

public sealed class Engine
{
    public const int DimPercent = 8;
    private const uint LidDoNothing = 0;

    private readonly IPlatform _platform;
    private readonly ISettingsStore _store;
    private readonly Settings _settings;
    private readonly Func<DateTime> _now;

    public bool IsAwake { get; private set; }
    public ScreenMode Mode { get; private set; } = ScreenMode.Normal;
    public DateTime? EndTime { get; private set; }
    public string? Message { get; private set; }
    public event Action? Changed;

    public Engine(IPlatform platform, ISettingsStore store, Func<DateTime>? now = null)
    {
        _platform = platform;
        _store = store;
        _now = now ?? (() => DateTime.Now);
        _settings = store.Load();
        // Crash recovery: undo anything a previous run left behind.
        RestoreBrightness();
        if (LidModeOn) RestoreLid("Restored your lid setting left over from last time");
    }

    public IReadOnlyList<LogEntry> Events => _settings.Events;
    public bool LidModeOn => _settings.SavedLidScheme is not null;
    public bool ShowWelcome => !_settings.SeenWelcome;
    public bool CanDim => _platform.CanDim;
    public bool CanTurnScreenOff => _platform.CanTurnScreenOff;
    public bool HasLid => _platform.Lid.HasLid;
    public bool OnBattery => _platform.Battery is { OnBattery: true };

    public int DurationMinutes
    {
        get => _settings.DurationMinutes;
        set { _settings.DurationMinutes = value; Reschedule(); Save(); }
    }

    public int BatteryThreshold
    {
        get => _settings.BatteryThreshold;
        set { _settings.BatteryThreshold = value; Save(); }
    }

    public string? RemainingText => EndTime is { } end ? FormatRemaining(end - _now()) : null;

    public static string FormatRemaining(TimeSpan left)
    {
        var minutes = Math.Max(0, (int)Math.Ceiling(left.TotalMinutes));
        return minutes >= 60 ? $"{minutes / 60}h {minutes % 60}m left" : $"{minutes}m left";
    }

    public void SetAwake(bool on, string? reason = null)
    {
        if (on)
        {
            if (!ApplyRequests(true, Mode != ScreenMode.Off))
            {
                Message = "Windows refused the keep-awake request. Your PC may still sleep.";
                Log("Keep awake failed: Windows refused the request");
                Save();
                return;
            }
            var wasOn = IsAwake;
            IsAwake = true;
            Reschedule();
            if (!wasOn) Log("Keep awake ON" + (EndTime is { } e ? $" until {e:t}" : " (no time limit)"));
        }
        else
        {
            if (IsAwake) Log(reason ?? "Keep awake OFF: you turned it off");
            IsAwake = false;
            EndTime = null;
            ApplyScreen(ScreenMode.Normal);
            ApplyRequests(false, false);
        }
        Save();
    }

    public void SetMode(ScreenMode mode, string? because = null)
    {
        if (mode == ScreenMode.Off && !CanTurnScreenOff) return;
        if (mode == ScreenMode.Dim && !CanDim) return;
        if (mode != ScreenMode.Normal && !IsAwake)
        {
            SetAwake(true);
            if (!IsAwake) return;
        }
        var changed = mode != Mode;
        ApplyScreen(mode);
        if (IsAwake) ApplyRequests(true, mode != ScreenMode.Off);
        if (changed) Log(because ?? $"Screen: {mode}");
        if (mode == ScreenMode.Off) _platform.TurnScreenOff();
        Save();
    }

    private void ApplyScreen(ScreenMode mode)
    {
        _platform.HideBlackCover();
        Mode = mode;
        switch (mode)
        {
            case ScreenMode.Dim:
                RememberBrightness();
                _platform.SetBrightness(DimPercent);
                break;
            case ScreenMode.Black:
                RememberBrightness();
                if (_settings.SavedBrightness is not null) _platform.SetBrightness(0);
                _platform.ShowBlackCover();
                break;
            default:
                RestoreBrightness();
                break;
        }
    }

    private void RememberBrightness()
    {
        if (_settings.SavedBrightness is null && _platform.CanDim) _settings.SavedBrightness = _platform.GetBrightness();
    }

    private void RestoreBrightness()
    {
        if (_settings.SavedBrightness is not { } level) return;
        _platform.SetBrightness(level);
        _settings.SavedBrightness = null;
        _store.Save(_settings);
    }

    private bool ApplyRequests(bool system, bool display) => _platform.SetPowerRequests(system, display);

    private void Reschedule()
    {
        if (!IsAwake) return;
        EndTime = DurationMinutes > 0 ? _now().AddMinutes(DurationMinutes) : null;
    }

    /// <summary>Called every few seconds: timer and battery guard.</summary>
    public void Tick()
    {
        if (!IsAwake) return;
        if (EndTime is { } end && _now() >= end)
        {
            SetAwake(false, "Keep awake OFF: timer finished");
            Message = "Timer finished. Your PC can sleep again.";
        }
        else if (BatteryThreshold > 0 && _platform.Battery is { OnBattery: true } b && b.Percent < BatteryThreshold)
        {
            SetAwake(false, $"Keep awake OFF: on battery at {b.Percent}% (guard: below {BatteryThreshold}%)");
            Message = $"Stopped: battery below {BatteryThreshold}%.";
        }
        Changed?.Invoke();
    }

    public void SetLidMode(bool on)
    {
        if (on == LidModeOn) return;
        if (!on) { RestoreLid("Lid-closed mode OFF"); Save(); return; }

        var current = _platform.Lid.Read();
        if (current is not { } before)
        {
            Fail("This PC doesn't let apps read the lid setting.");
            return;
        }
        // Save the original first, so a crash between the two steps can still be undone.
        _settings.SavedLidScheme = before.Scheme;
        _settings.SavedLidAction = before.AcAction;
        _store.Save(_settings);

        var applied = _platform.Lid.Write(before with { AcAction = LidDoNothing })
                      && _platform.Lid.Read(before.Scheme) is { AcAction: LidDoNothing };
        if (!applied)
        {
            _settings.SavedLidScheme = null;
            _settings.SavedLidAction = null;
            Fail("Windows didn't allow the lid setting to change. A work or school policy may lock it.");
            return;
        }
        Log("Lid-closed mode ON (while plugged in)");
        Save();
    }

    private void RestoreLid(string logText)
    {
        if (_settings.SavedLidScheme is not { } scheme || _settings.SavedLidAction is not { } action) return;
        if (_platform.Lid.Write(new LidSetting(scheme, action)))
        {
            _settings.SavedLidScheme = null;
            _settings.SavedLidAction = null;
            Log(logText);
        }
        else
        {
            Message = "Couldn't restore your lid setting. Check Control Panel > Power Options > Choose what closing the lid does.";
            Log("Lid setting restore failed");
        }
        _store.Save(_settings);
    }

    private void Fail(string message)
    {
        Message = message;
        Log("Lid-closed mode change failed: " + message);
        Save();
    }

    public void HandleUnlock()
    {
        if (IsAwake && Mode is ScreenMode.Black or ScreenMode.Dim)
            SetMode(ScreenMode.Normal, "You unlocked the PC: screen back to Normal");
    }

    public void HandleSuspend()
    {
        if (!IsAwake) return;
        Log("PC went to sleep while AwakeBar was on (lid, power button, Sleep menu or battery limits)");
        Save();
    }

    public void HandleResume()
    {
        if (!IsAwake) return;
        ApplyRequests(false, false);
        ApplyRequests(true, Mode != ScreenMode.Off);
        Log("PC woke up");
        Tick();
        Save();
    }

    public void BlackCoverClicked() => SetMode(ScreenMode.Normal, "You clicked the black cover: screen back to Normal");

    public void DismissMessage() { Message = null; Changed?.Invoke(); }

    public void DismissWelcome() { _settings.SeenWelcome = true; Save(); }

    public void Shutdown()
    {
        ApplyScreen(ScreenMode.Normal);
        ApplyRequests(false, false);
        IsAwake = false;
        EndTime = null;
        if (LidModeOn) RestoreLid("Lid-closed mode OFF (AwakeBar closed)");
        _store.Save(_settings);
    }

    private void Log(string text)
    {
        _settings.Events.Insert(0, new LogEntry(_now(), text));
        if (_settings.Events.Count > 30) _settings.Events.RemoveRange(30, _settings.Events.Count - 30);
    }

    private void Save()
    {
        _store.Save(_settings);
        Changed?.Invoke();
    }
}
