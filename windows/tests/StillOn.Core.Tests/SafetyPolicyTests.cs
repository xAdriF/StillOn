using StillOn.Core.Logic;
using StillOn.Core.Models;
using Xunit;

namespace StillOn.Core.Tests;

public sealed class SafetyPolicyTests
{
    private static SafetyInput Input(
        int? battery = 80,
        bool charging = false,
        bool onAc = false,
        bool hasBattery = true,
        bool allowOnBattery = true,
        bool requireAdapter = false,
        int floor = 20,
        ThermalLevel thermal = ThermalLevel.Nominal,
        bool batterySaver = false,
        bool lidClosed = false,
        bool engaged = false) =>
        new(hasBattery, battery, charging, onAc, allowOnBattery, requireAdapter,
            floor, thermal, batterySaver, lidClosed, engaged);

    [Fact]
    public void HealthyBatteryAllowsProtection()
    {
        var decision = SafetyPolicy.Evaluate(Input());
        Assert.True(decision.IsAllowed);
        Assert.Empty(decision.Warnings);
    }

    [Fact]
    public void BatteryFloorStopsProtection()
    {
        var decision = SafetyPolicy.Evaluate(Input(battery: 15));
        Assert.Equal(SafetyAction.Stop, decision.Action);
        Assert.Equal(SafetyReason.BatteryFloor, decision.Reason);
        Assert.Equal(15, decision.BatteryPercent);
        Assert.Equal(20, decision.BatteryFloor);
    }

    [Fact]
    public void BatteryAtFloorIsBlockedButChargingIsFine()
    {
        Assert.False(SafetyPolicy.Evaluate(Input(battery: 20)).IsAllowed);
        Assert.True(SafetyPolicy.Evaluate(Input(battery: 20, charging: true)).IsAllowed);
    }

    [Fact]
    public void BatteryFloorDoesNotMatterOnAc()
    {
        Assert.True(SafetyPolicy.Evaluate(Input(battery: 5, onAc: true)).IsAllowed);
    }

    [Fact]
    public void AdapterRequirementBlocksOnBattery()
    {
        Assert.False(SafetyPolicy.Evaluate(Input(battery: 90, requireAdapter: true)).IsAllowed);
        Assert.True(SafetyPolicy.Evaluate(Input(battery: 90, onAc: true, requireAdapter: true)).IsAllowed);
    }

    [Fact]
    public void BatteryProtectionCanBeDisabled()
    {
        Assert.False(SafetyPolicy.Evaluate(Input(battery: 90, allowOnBattery: false)).IsAllowed);
        Assert.True(SafetyPolicy.Evaluate(Input(battery: 90, onAc: true, allowOnBattery: false)).IsAllowed);
    }

    [Fact]
    public void CriticalThermalStopsProtection()
    {
        var decision = SafetyPolicy.Evaluate(Input(onAc: true, thermal: ThermalLevel.Critical, engaged: true));
        Assert.Equal(SafetyAction.Stop, decision.Action);
        Assert.Equal(SafetyReason.ThermalCritical, decision.Reason);
    }

    [Fact]
    public void SeriousThermalOnlyWarns()
    {
        var decision = SafetyPolicy.Evaluate(Input(onAc: true, thermal: ThermalLevel.Serious));
        Assert.True(decision.IsAllowed);
        Assert.Contains(SafetyWarning.ThermalWarm, decision.Warnings);
    }

    [Fact]
    public void ClosedLidWarnsAboutVentilation()
    {
        var decision = SafetyPolicy.Evaluate(Input(onAc: true, lidClosed: true, engaged: true));
        Assert.Contains(SafetyWarning.LidInBag, decision.Warnings);
    }

    [Fact]
    public void DesktopWithoutBatteryIsAllowed()
    {
        Assert.True(SafetyPolicy.Evaluate(Input(battery: null, hasBattery: false)).IsAllowed);
    }

    [Fact]
    public void BatterySaverWarns()
    {
        var decision = SafetyPolicy.Evaluate(Input(onAc: true, batterySaver: true));
        Assert.True(decision.IsAllowed);
        Assert.Contains(SafetyWarning.BatterySaver, decision.Warnings);
    }

    [Fact]
    public void LowBatteryNearFloorWarns()
    {
        var decision = SafetyPolicy.Evaluate(Input(battery: 25));
        Assert.True(decision.IsAllowed);
        Assert.Contains(SafetyWarning.BatteryLow, decision.Warnings);
    }

    [Fact]
    public void OnBatteryWithLidClosedHasTwoWarnings()
    {
        var decision = SafetyPolicy.Evaluate(Input(battery: 80, lidClosed: true, engaged: true));
        Assert.Contains(SafetyWarning.OnBatteryLidClosed, decision.Warnings);
        Assert.Contains(SafetyWarning.LidInBag, decision.Warnings);
    }
}
