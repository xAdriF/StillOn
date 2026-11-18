using StillOn.Core.Models;

namespace StillOn.Core.Logic;

/// <summary>
/// Pure decision model for "is it safe to keep this PC awake right now?".
/// Keeping a closed laptop awake draws power and produces heat, so unsafe
/// configurations are refused instead of silently draining the battery.
/// </summary>
public static class SafetyPolicy
{
    public static SafetyDecision Evaluate(SafetyInput input)
    {
        var warnings = new List<SafetyWarning>();

        if (input.HasBattery)
        {
            if (input.RequirePowerAdapter && !input.IsOnAC)
                return new SafetyDecision(SafetyAction.Block, SafetyReason.AdapterRequired, [], null, null);

            if (!input.AllowOnBattery && !input.IsOnAC)
                return new SafetyDecision(SafetyAction.Block, SafetyReason.BatteryDisabled, [], null, null);

            if (input.BatteryPercent is { } percent)
            {
                if (percent <= input.BatteryFloor && !input.IsOnAC && !input.IsCharging)
                {
                    return new SafetyDecision(
                        SafetyAction.Stop,
                        SafetyReason.BatteryFloor,
                        [],
                        percent,
                        input.BatteryFloor);
                }

                if (!input.IsOnAC && percent <= input.BatteryFloor + 10)
                    warnings.Add(SafetyWarning.BatteryLow);
            }

            if (input.IsEngaged && !input.IsOnAC)
            {
                warnings.Add(input.LidClosed
                    ? SafetyWarning.OnBatteryLidClosed
                    : SafetyWarning.OnBattery);
            }
        }

        if (input.Thermal == ThermalLevel.Critical)
            return new SafetyDecision(SafetyAction.Stop, SafetyReason.ThermalCritical, [], null, null);

        if (input.Thermal == ThermalLevel.Serious)
            warnings.Add(SafetyWarning.ThermalWarm);

        if (input.IsBatterySaver)
            warnings.Add(SafetyWarning.BatterySaver);

        if (input.LidClosed && input.IsEngaged)
            warnings.Add(SafetyWarning.LidInBag);

        return SafetyDecision.Allow([.. warnings]);
    }
}
