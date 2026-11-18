using System.Runtime.InteropServices;

namespace StillOn.Helper;

/// <summary>
/// Thin wrapper around the documented power-scheme APIs. GUIDs are used
/// directly, so the result does not depend on the Windows display language.
/// </summary>
internal static class NativePower
{
    private static readonly Guid SubButtons = new("4f971e89-eebd-4455-a8de-9e59040e7347");
    private static readonly Guid LidAction = new("5ca83367-6e45-459f-a27b-476b1d01c936");

    public const uint LidDoNothing = 0;

    [DllImport("powrprof.dll")]
    private static extern uint PowerGetActiveScheme(IntPtr userRootPowerKey, out IntPtr activePolicyGuid);

    [DllImport("powrprof.dll")]
    private static extern uint PowerReadACValueIndex(
        IntPtr rootPowerKey, IntPtr schemeGuid, IntPtr subGroupGuid, IntPtr settingGuid, out uint value);

    [DllImport("powrprof.dll")]
    private static extern uint PowerReadDCValueIndex(
        IntPtr rootPowerKey, IntPtr schemeGuid, IntPtr subGroupGuid, IntPtr settingGuid, out uint value);

    [DllImport("powrprof.dll")]
    private static extern uint PowerWriteACValueIndex(
        IntPtr rootPowerKey, IntPtr schemeGuid, IntPtr subGroupGuid, IntPtr settingGuid, uint value);

    [DllImport("powrprof.dll")]
    private static extern uint PowerWriteDCValueIndex(
        IntPtr rootPowerKey, IntPtr schemeGuid, IntPtr subGroupGuid, IntPtr settingGuid, uint value);

    [DllImport("powrprof.dll")]
    private static extern uint PowerSetActiveScheme(IntPtr userRootPowerKey, IntPtr schemeGuid);

    [DllImport("kernel32.dll")]
    private static extern IntPtr LocalFree(IntPtr hMem);

    public static bool TryReadLidAction(out uint ac, out uint dc, out string? error)
    {
        ac = 0;
        dc = 0;
        error = null;

        var result = PowerGetActiveScheme(IntPtr.Zero, out var schemePointer);
        if (result != 0)
        {
            error = $"PowerGetActiveScheme failed ({result}).";
            return false;
        }

        var subPointer = Marshal.AllocHGlobal(16);
        var settingPointer = Marshal.AllocHGlobal(16);
        try
        {
            Marshal.StructureToPtr(SubButtons, subPointer, false);
            Marshal.StructureToPtr(LidAction, settingPointer, false);

            var acResult = PowerReadACValueIndex(IntPtr.Zero, schemePointer, subPointer, settingPointer, out ac);
            var dcResult = PowerReadDCValueIndex(IntPtr.Zero, schemePointer, subPointer, settingPointer, out dc);
            if (acResult != 0 || dcResult != 0)
            {
                error = $"PowerReadValueIndex failed (AC {acResult}, DC {dcResult}).";
                return false;
            }
            return true;
        }
        finally
        {
            Marshal.FreeHGlobal(subPointer);
            Marshal.FreeHGlobal(settingPointer);
            LocalFree(schemePointer);
        }
    }

    public static bool TryWriteLidAction(uint ac, uint dc, out string? error)
    {
        error = null;

        var result = PowerGetActiveScheme(IntPtr.Zero, out var schemePointer);
        if (result != 0)
        {
            error = $"PowerGetActiveScheme failed ({result}).";
            return false;
        }

        var subPointer = Marshal.AllocHGlobal(16);
        var settingPointer = Marshal.AllocHGlobal(16);
        try
        {
            Marshal.StructureToPtr(SubButtons, subPointer, false);
            Marshal.StructureToPtr(LidAction, settingPointer, false);

            var acResult = PowerWriteACValueIndex(IntPtr.Zero, schemePointer, subPointer, settingPointer, ac);
            var dcResult = PowerWriteDCValueIndex(IntPtr.Zero, schemePointer, subPointer, settingPointer, dc);
            if (acResult != 0 || dcResult != 0)
            {
                error = $"PowerWriteValueIndex failed (AC {acResult}, DC {dcResult}).";
                return false;
            }

            var activeResult = PowerSetActiveScheme(IntPtr.Zero, schemePointer);
            if (activeResult != 0)
            {
                error = $"PowerSetActiveScheme failed ({activeResult}).";
                return false;
            }
            return true;
        }
        finally
        {
            Marshal.FreeHGlobal(subPointer);
            Marshal.FreeHGlobal(settingPointer);
            LocalFree(schemePointer);
        }
    }
}
