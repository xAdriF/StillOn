using StillOn.Core.Logic;
using Xunit;

namespace StillOn.Core.Tests;

public sealed class TimerAndFormattingTests
{
    private static readonly DateTimeOffset Now = new(2026, 11, 18, 12, 0, 0, TimeSpan.Zero);

    [Fact]
    public void MinutesAreClamped()
    {
        Assert.Equal(1, ProtectionTimer.ClampMinutes(0));
        Assert.Equal(1, ProtectionTimer.ClampMinutes(-10));
        Assert.Equal(1_440, ProtectionTimer.ClampMinutes(5_000));
    }

    [Fact]
    public void DeadlineUsesAddedMinutes()
    {
        Assert.Equal(Now.AddMinutes(45), ProtectionTimer.DeadlineFromNow(45, Now));
    }

    [Fact]
    public void RemainingNeverGoesNegative()
    {
        Assert.Equal(TimeSpan.Zero, ProtectionTimer.Remaining(Now.AddMinutes(-1), Now));
        Assert.Equal(TimeSpan.FromMinutes(5), ProtectionTimer.Remaining(Now.AddMinutes(5), Now));
    }

    [Fact]
    public void ExpirationIsInclusive()
    {
        Assert.True(ProtectionTimer.IsExpired(Now, Now));
        Assert.False(ProtectionTimer.IsExpired(Now.AddSeconds(1), Now));
        Assert.False(ProtectionTimer.IsExpired(null, Now));
    }

    [Theory]
    [InlineData(1, "1 min")]
    [InlineData(59, "59 min")]
    [InlineData(60, "1 h")]
    [InlineData(90, "1 h 30 min")]
    [InlineData(1_440, "24 h")]
    public void DescribeMinutes(int minutes, string expected)
    {
        Assert.Equal(expected, DurationText.Describe(minutes));
    }

    [Theory]
    [InlineData(0, "00:00")]
    [InlineData(59, "00:59")]
    [InlineData(60, "01:00")]
    [InlineData(3_599, "59:59")]
    [InlineData(3_600, "1:00:00")]
    [InlineData(3_661, "1:01:01")]
    public void CountdownFormat(int seconds, string expected)
    {
        Assert.Equal(expected, DurationText.Countdown(TimeSpan.FromSeconds(seconds)));
    }

    [Fact]
    public void CountdownCeilsPartialSeconds()
    {
        Assert.Equal("00:01", DurationText.Countdown(TimeSpan.FromMilliseconds(100)));
    }
}
