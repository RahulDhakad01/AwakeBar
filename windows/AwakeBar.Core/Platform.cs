using System;

namespace AwakeBar.Core;

public enum ScreenMode { Normal, Dim, Black, Off }

/// <summary>Everything the engine needs from the operating system. Faked in tests.</summary>
public interface IPlatform
{
    /// <summary>Hold (or release) keep-awake requests. Returns false if Windows refused.</summary>
    bool SetPowerRequests(bool systemAwake, bool displayOn);

    bool CanDim { get; }
    int? GetBrightness();
    bool SetBrightness(int percent);

    /// <summary>False on Modern Standby PCs, where turning the screen off can start standby.</summary>
    bool CanTurnScreenOff { get; }
    void TurnScreenOff();

    void ShowBlackCover();
    void HideBlackCover();

    /// <summary>Battery percentage and whether the PC is running on battery; null when there is no battery.</summary>
    BatteryState? Battery { get; }

    ILidPolicy Lid { get; }
}

public readonly record struct BatteryState(int Percent, bool OnBattery);

/// <summary>The "when I close the lid, plugged in" setting of one power plan.</summary>
public readonly record struct LidSetting(Guid Scheme, uint AcAction);

public interface ILidPolicy
{
    bool HasLid { get; }
    LidSetting? Read();
    LidSetting? Read(Guid scheme);
    /// <summary>Returns false if Windows or an administrator policy refused the change.</summary>
    bool Write(LidSetting setting);
}
