using AtomiCloud.DotnetBase.App.Adapters.Postgres.Migrations;
using AtomiCloud.DotnetBase.IntTest.StartUp;
using FluentAssertions;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace AtomiCloud.DotnetBase.IntTest.Adapters.Postgres;

/// <summary>
/// The context that <c>dotnet ef</c> builds. It must point where the service's own settings point,
/// or a migration is generated or applied against another database.
/// </summary>
[Collection(ProcessSettingsCollection.Name)]
public class NoteDbContextDesignTimeFactory_CreateDbContext
{
    [Fact]
    public void It_should_read_the_connection_from_the_service_settings()
    {
        // Arrange
        using var settings = new ProcessSettings(
            new("postgres:MAIN:host", "db.example.test"),
            new("postgres:MAIN:port", "6543"),
            new("postgres:MAIN:database", "design_time"));

        // Act
        using var context = new NoteDbContextDesignTimeFactory().CreateDbContext([]);

        // Assert
        var actual = new NpgsqlConnectionStringBuilder(context.Database.GetConnectionString());
        actual.Host.Should().Be("db.example.test");
        actual.Port.Should().Be(6543);
        actual.Database.Should().Be("design_time");
        context.Database.GetMigrations().Should().NotBeEmpty();
    }
}
