namespace StillOn.Core.Models;

public enum ProtectionState
{
    Inactive,
    Activating,
    Active,
    LimitedSupport,
    AttentionRequired,
    Error,
    Unsupported
}

[Flags]
public enum ProtectionLevels
{
    None = 0,
    IdleSleep = 1,
    ClosedLid = 2
}

public sealed record PowerStatus(
    bool HasBattery,
    int? BatteryPercent,
    bool IsCharging,
    bool IsOnAC,
    bool IsBatterySaver,
    ThermalLevel Thermal,
    bool LidClosed)
{
    public static readonly PowerStatus Unknown = new(
        false, null, false, true, false, ThermalLevel.Nominal, false);
}
