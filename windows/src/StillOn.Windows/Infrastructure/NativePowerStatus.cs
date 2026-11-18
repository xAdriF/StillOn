using System.Runtime.InteropServices;
using StillOn.Core.Models;

namespace StillOn.Infrastructure;

internal static class NativePowerStatus
{
    private const byte AcOnline = 1;
    private const byte NoSystemBattery = 128;
    private const byte Charging = 8;
    private const byte UnknownValue = 255;

    [StructLayout(LayoutKind.Sequential)]
    private struct SystemPowerStatus
    {
        public byte ACStatus;
        public byte BatteryFlag;
        public byte BatteryLifePercent;
        public byte SystemStatusFlag;
        public uint BatteryLifeTime;
        public uint BatteryFullLifeTime;
    }

    [DllImport("kernel32.dll")]
    private static extern bool GetSystemPowerStatus(out SystemPowerStatus status);

    public static PowerStatus Read()
    {
        if (!OperatingSystem.IsWindows())
            return new PowerStatus(true, 82, false, true, false, ThermalLevel.Nominal, false);

        try
        {
            if (!GetSystemPowerStatus(out var status))
                return PowerStatus.Unknown;

            var hasBattery = (status.BatteryFlag & NoSystemBattery) == 0
                             && status.BatteryFlag != UnknownValue;
            var percent = status.BatteryLifePercent == UnknownValue
                ? (int?)null
                : status.BatteryLifePercent;
            var isOnAc = status.ACStatus == AcOnline;
            var charging = (status.BatteryFlag & Charging) != 0;
            var batterySaver = status.SystemStatusFlag == 1;

            return new PowerStatus(
                hasBattery,
                percent,
                charging,
                isOnAc,
                batterySaver,
                ThermalLevel.Nominal,
                LidClosed: false);
        }
        catch
        {
            return PowerStatus.Unknown;
        }
    }
}
