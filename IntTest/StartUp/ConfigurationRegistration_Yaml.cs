using AtomiCloud.Diene.Config;
using AtomiCloud.DotnetBase.App.Options;
using AtomiCloud.DotnetBase.App.StartUp.Registration;
using FluentAssertions;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace AtomiCloud.DotnetBase.IntTest.StartUp;

/// <summary>
/// That a value written into a landscape's YAML file really arrives in the typed settings. No code
/// calls these setters, so nothing else would notice when the binder stops filling one.
/// </summary>
[Collection(ProcessSettingsCollection.Name)]
public sealed class ConfigurationRegistration_Yaml : IDisposable
{
    private const string Overlay = """
        http:
          forwarded_headers: true
          cors:
            enabled: true
            allowed_origins:
              - https://app.example.test
            allow_credentials: true
        auth:
          enabled: true
          audience: https://api.example.test
          logto:
            endpoint: https://login.example.test
            issuer: https://login.example.test/oidc
            app_id: test-app
            app_secret: test-only
        db_init:
          create_bucket: true
        """;

    private readonly DirectoryInfo _directory = Directory.CreateTempSubdirectory("settings-");

    [Fact]
    public void It_should_fill_every_switch_from_the_landscape_file()
    {
        // Arrange
        File.WriteAllText(Path.Combine(this._directory.FullName, "settings.test.yaml"), Overlay);

        // Act
        var (before, _) = this.Bind(landscape: "absent");
        var (actual, page) = this.Bind(landscape: "test");

        // Assert: the base layer switches these off, so only the landscape file can switch them on.
        before.Should().AllBeEquivalentTo(false);
        actual.Should().HaveCount(5).And.AllBeEquivalentTo(true);

        // The page is on in the base layer and off in the class, so the base file filled it.
        new OpenApiOption().Ui.Should().BeFalse();
        page.Should().BeTrue();
    }

    /// <summary>Removes the settings file.</summary>
    public void Dispose() => this._directory.Delete(recursive: true);

    private (bool[] Switches, bool Page) Bind(string landscape)
    {
        var configuration = new ConfigurationBuilder()
            .AddAtomiConfig(new AtomiConfigSource
            {
                BaseFile = Path.Combine(AppContext.BaseDirectory, ConfigurationRegistration.BaseFile),
                LandscapePattern = Path.Combine(this._directory.FullName, "settings.{0}.yaml"),
                Landscape = landscape,
                EnvPrefix = "NOT_SET_BY_ANY_TEST_",
            })
            .Build();

        var services = new ServiceCollection();
        services.AddSingleton<IConfiguration>(configuration);
        services.AddServiceOptions();

        var http = services.Resolve<HttpOption>();
        var auth = services.Resolve<AuthOption>();
        var dbInit = services.Resolve<DbInitOption>();

        return (
            [http.ForwardedHeaders, http.Cors.Enabled, http.Cors.AllowCredentials, auth.Enabled, dbInit.CreateBucket],
            http.OpenApi.Ui);
    }
}
