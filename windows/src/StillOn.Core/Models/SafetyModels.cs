namespace StillOn.Core.Models;

public enum ThermalLevel
{
    Nominal,
    Serious,
    Critical
}

public enum SafetyAction
{
    Allow,
    Block,
    Stop
}

public enum SafetyReason
{
    None,
    AdapterRequired,
    BatteryDisabled,
    BatteryFloor,
    ThermalCritical
}

public enum SafetyWarning
{
    BatteryLow,
    OnBattery,
    OnBatteryLidClosed,
    ThermalWarm,
    BatterySaver,
    LidInBag
}

public sealed record SafetyInput(
    bool HasBattery,
    int? BatteryPercent,
    bool IsCharging,
    bool IsOnAC,
    bool AllowOnBattery,
    bool RequirePowerAdapter,
    int BatteryFloor,
    ThermalLevel Thermal,
    bool IsBatterySaver,
    bool LidClosed,
    bool IsEngaged);

public sealed record SafetyDecision(
    SafetyAction Action,
    SafetyReason Reason,
    IReadOnlyList<SafetyWarning> Warnings,
    int? BatteryPercent,
    int? BatteryFloor)
{
    public bool IsAllowed => Action == SafetyAction.Allow;

    public static SafetyDecision Allow(params SafetyWarning[] warnings) =>
        new(SafetyAction.Allow, SafetyReason.None, warnings, null, null);
}
