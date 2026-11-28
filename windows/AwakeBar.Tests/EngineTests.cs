using System;
using AwakeBar.Core;
using Xunit;

namespace AwakeBar.Tests;

internal sealed class FakeLid : ILidPolicy
{
    public static readonly Guid Plan = Guid.Parse("381b4222-f694-41f0-9685-ff5bb260df2e");
    public uint Action = 1;          // 1 = Sleep
    public bool Refuse;
    public bool HasLid => true;
    public LidSetting? Read() => new LidSetting(Plan, Action);
    public LidSetting? Read(Guid scheme) => new LidSetting(scheme, Action);
    public bool Write(LidSetting s) { if (Refuse) return false; Action = s.AcAction; return true; }
}

internal sealed class FakePlatform : IPlatform
{
    public bool System, Display, Refuse, Covered;
    public int Brightness = 70, ScreenOffCalls;
    public bool CanDim { get; set; } = true;
    public bool CanTurnScreenOff { get; set; } = true;
    public BatteryState? Battery { get; set; }
    public readonly FakeLid FakeLid = new();
    public ILidPolicy Lid => FakeLid;
    public bool SetPowerRequests(bool s, bool d) { if (Refuse && s) return false; System = s; Display = d; return true; }
    public int? GetBrightness() => Brightness;
    public bool SetBrightness(int p) { Brightness = p; return true; }
    public void TurnScreenOff() => ScreenOffCalls++;
    public void ShowBlackCover() => Covered = true;
    public void HideBlackCover() => Covered = false;
}

internal sealed class MemoryStore : ISettingsStore
{
    public Settings Value = new();
    public Settings Load() => Value;
    public void Save(Settings s) => Value = s;
}

public class EngineTests
{
    private DateTime _time = new(2026, 1, 1, 12, 0, 0);
    private readonly FakePlatform _pc = new();
    private readonly MemoryStore _store = new();
    private Engine Make() => new(_pc, _store, () => _time);

    [Fact]
    public void OnHoldsRequestsAndOffReleasesThem()
    {
        var e = Make();
        e.SetAwake(true);
        Assert.True(_pc.System && _pc.Display);
        e.SetAwake(false);
        Assert.False(_pc.System || _pc.Display);
    }

    [Fact]
    public void RefusedRequestIsReportedNotPretended()
    {
        _pc.Refuse = true;
        var e = Make();
        e.SetAwake(true);
        Assert.False(e.IsAwake);
        Assert.NotNull(e.Message);
    }

    [Fact]
    public void ScreenOffReleasesDisplayRequestOnly()
    {
        var e = Make();
        e.SetMode(ScreenMode.Off);
        Assert.True(e.IsAwake && _pc.System);
        Assert.False(_pc.Display);
        Assert.Equal(1, _pc.ScreenOffCalls);
    }

    [Fact]
    public void ScreenOffIsIgnoredWhenUnsafe()
    {
        _pc.CanTurnScreenOff = false;
        var e = Make();
        e.SetMode(ScreenMode.Off);
        Assert.Equal(ScreenMode.Normal, e.Mode);
        Assert.Equal(0, _pc.ScreenOffCalls);
    }

    [Fact]
    public void DimAndBlackRestoreOriginalBrightness()
    {
        var e = Make();
        e.SetMode(ScreenMode.Dim);
        Assert.Equal(Engine.DimPercent, _pc.Brightness);
        e.SetMode(ScreenMode.Black);
        Assert.True(_pc.Covered);
        e.BlackCoverClicked();
        Assert.False(_pc.Covered);
        Assert.Equal(70, _pc.Brightness);
        Assert.True(e.IsAwake);
    }

    [Fact]
    public void BlackWorksWithoutBrightnessControl()
    {
        _pc.CanDim = false;
        var e = Make();
        e.SetMode(ScreenMode.Black);
        Assert.True(_pc.Covered);
        Assert.Equal(70, _pc.Brightness);
    }

    [Fact]
    public void CrashWhileDimmedIsRepairedAtNextStart()
    {
        Make().SetMode(ScreenMode.Dim);
        Make();
        Assert.Equal(70, _pc.Brightness);
    }

    [Fact]
    public void TimerStopsAtTheEndNotBefore()
    {
        var e = Make();
        e.DurationMinutes = 30;
        e.SetAwake(true);
        _time = _time.AddMinutes(29); e.Tick();
        Assert.True(e.IsAwake);
        _time = _time.AddMinutes(2); e.Tick();
        Assert.False(e.IsAwake);
        Assert.Contains("timer", e.Events[0].Text);
    }

    [Theory]
    [InlineData(10, true, false)]
    [InlineData(10, false, true)]
    [InlineData(50, true, true)]
    public void BatteryGuard(int percent, bool onBattery, bool stays)
    {
        var e = Make();
        e.SetAwake(true);
        _pc.Battery = new BatteryState(percent, onBattery);
        e.Tick();
        Assert.Equal(stays, e.IsAwake);
    }

    [Fact]
    public void LidModeChangesAndRestoresTheSetting()
    {
        var e = Make();
        e.SetLidMode(true);
        Assert.Equal(0u, _pc.FakeLid.Action);
        Assert.True(e.LidModeOn);
        e.SetLidMode(false);
        Assert.Equal(1u, _pc.FakeLid.Action);
        Assert.False(e.LidModeOn);
    }

    [Fact]
    public void LidSettingIsRestoredOnCloseAndAfterCrash()
    {
        Make().SetLidMode(true);
        Make();                                   // previous run "crashed"
        Assert.Equal(1u, _pc.FakeLid.Action);
        var e = Make();
        e.SetLidMode(true);
        e.Shutdown();
        Assert.Equal(1u, _pc.FakeLid.Action);
    }

    [Fact]
    public void RefusedLidChangeIsReported()
    {
        _pc.FakeLid.Refuse = true;
        var e = Make();
        e.SetLidMode(true);
        Assert.False(e.LidModeOn);
        Assert.NotNull(e.Message);
    }

    [Fact]
    public void UnlockReturnsBlackToNormal()
    {
        var e = Make();
        e.SetMode(ScreenMode.Black);
        e.HandleUnlock();
        Assert.Equal(ScreenMode.Normal, e.Mode);
        Assert.True(e.IsAwake);
    }

    [Fact]
    public void SleepAndResumeKeepItOn()
    {
        var e = Make();
        e.SetAwake(true);
        e.HandleSuspend();
        e.HandleResume();
        Assert.True(e.IsAwake && _pc.System);
    }

    [Theory]
    [InlineData(500, false)]     // taskbar at the bottom
    [InlineData(500, true)]      // taskbar at the top
    [InlineData(0, false)]       // taskbar on the left
    [InlineData(1920, false)]    // bottom-right corner
    public void FlyoutAlwaysStaysInsideTheWorkArea(int anchor, bool top)
    {
        var r = Placement.Flyout(new Rect(0, 0, 1920, 1032), anchor, top, 360, 640, 12);
        Assert.True(r.Left >= 0 && r.Top >= 0 && r.Right <= 1920 && r.Bottom <= 1032);
        Assert.Equal(top ? 12 : 1032 - 12 - 640, r.Top);
    }

    [Fact]
    public void FlyoutShrinksOnSmallScreens()
    {
        var r = Placement.Flyout(new Rect(0, 0, 800, 400), 700, false, 360, 640, 12);
        Assert.True(r.Height <= 376 && r.Top >= 12);
    }

    [Fact]
    public void RemainingTimeIsReadable()
    {
        Assert.Equal("1h 30m left", Engine.FormatRemaining(TimeSpan.FromMinutes(90)));
        Assert.Equal("30m left", Engine.FormatRemaining(TimeSpan.FromMinutes(29.1)));
    }
}
