namespace StillOn.Core.Models;

public sealed class StillOnSettings
{
    public bool AllowOnBattery { get; set; } = true;
    public bool RequireAdapter { get; set; }
    public int BatteryFloor { get; set; } = 20;
    public int MaxProtectionMinutes { get; set; } = 240;
    public bool ClosedLidEnabled { get; set; } = true;
    public bool StartAtLogin { get; set; }
    public string Language { get; set; } = "system";
    public string Appearance { get; set; } = "system";
    public DateTimeOffset? TimerDeadline { get; set; }
    public bool HasCompletedOnboarding { get; set; } = true;
    public List<CustomAgent> CustomAgents { get; set; } = [];
    public List<string> DisabledAgents { get; set; } = [];

    public StillOnSettings Clone() => new()
    {
        AllowOnBattery = AllowOnBattery,
        RequireAdapter = RequireAdapter,
        BatteryFloor = BatteryFloor,
        MaxProtectionMinutes = MaxProtectionMinutes,
        ClosedLidEnabled = ClosedLidEnabled,
        StartAtLogin = StartAtLogin,
        Language = Language,
        Appearance = Appearance,
        TimerDeadline = TimerDeadline,
        HasCompletedOnboarding = HasCompletedOnboarding,
        CustomAgents = [.. CustomAgents],
        DisabledAgents = [.. DisabledAgents]
    };
}
