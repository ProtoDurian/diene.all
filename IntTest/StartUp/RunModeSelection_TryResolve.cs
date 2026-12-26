using AtomiCloud.DotnetBase.App;
using AtomiCloud.DotnetBase.App.StartUp;
using FluentAssertions;

namespace AtomiCloud.DotnetBase.IntTest.StartUp;

/// <summary>Which of its two modes the artifact starts in.</summary>
public class RunModeSelection_TryResolve
{
    [Theory]
    [InlineData(new string[0], RunMode.Server)]
    [InlineData(new[] { "--urls=http://127.0.0.1:0" }, RunMode.Server)]
    [InlineData(new[] { "server" }, RunMode.Server)]
    [InlineData(new[] { "db-init" }, RunMode.DbInit)]
    [InlineData(new[] { "--verbose", "db-init" }, RunMode.DbInit)]
    public void It_should_read_the_mode_from_the_first_plain_argument(string[] input, RunMode expected)
    {
        // Act
        var known = RunModeSelection.TryResolve(input, out var actual, out var rejected);

        // Assert
        known.Should().BeTrue();
        actual.Should().Be(expected);
        rejected.Should().BeEmpty();
    }

    [Fact]
    public async Task It_should_refuse_a_misspelled_mode_instead_of_starting_a_web_host()
    {
        // Act
        var known = RunModeSelection.TryResolve(["db-innit"], out _, out var rejected);
        var exit = await Program.Main(["db-innit"]);

        // Assert
        known.Should().BeFalse();
        rejected.Should().Be("db-innit");
        exit.Should().Be(2);
    }
}
