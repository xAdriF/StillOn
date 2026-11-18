namespace StillOn.Core.Logic;

public static class ProtectionTimer
{
    public const int MinimumMinutes = 1;
    public const int MaximumMinutes = 1_440;

    public static int ClampMinutes(int minutes) =>
        Math.Clamp(minutes, MinimumMinutes, MaximumMinutes);

    public static DateTimeOffset DeadlineFromNow(int minutes, DateTimeOffset now) =>
        now.AddMinutes(ClampMinutes(minutes));

    public static TimeSpan? Remaining(DateTimeOffset? deadline, DateTimeOffset now)
    {
        if (deadline is null) return null;
        var remaining = deadline.Value - now;
        return remaining > TimeSpan.Zero ? remaining : TimeSpan.Zero;
    }

    public static bool IsExpired(DateTimeOffset? deadline, DateTimeOffset now) =>
        deadline is not null && now >= deadline.Value;
}
