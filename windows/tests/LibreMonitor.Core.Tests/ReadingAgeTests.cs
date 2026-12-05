using LibreMonitor.Core;

namespace LibreMonitor.Core.Tests;

public class ReadingAgeTests
{
    [Theory]
    [InlineData(0, "just now")]
    [InlineData(59, "just now")]
    [InlineData(60, "1 min ago")]
    [InlineData(59 * 60 + 59, "59 min ago")]
    [InlineData(3600, "1 hour ago")]
    [InlineData(2 * 3600 - 1, "1 hour ago")]
    [InlineData(2 * 3600, "2 hours ago")]
    [InlineData(23 * 3600 + 3599, "23 hours ago")]
    [InlineData(86400, "1 day ago")]
    [InlineData(4210 * 60, "2 days ago")] // 70 hours, rounded down
    [InlineData(10 * 86400, "10 days ago")]
    public void Describe_UsesTheLargestWholeUnit(int seconds, string expected) =>
        Assert.Equal(expected, ReadingAge.Describe(TimeSpan.FromSeconds(seconds)));
}
