using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;
using AtomiCloud.Diene.Problems.TestHelper;
using AtomiCloud.DotnetBase.App.StartUp;
using AtomiCloud.DotnetBase.IntTest.Api;
using FluentAssertions;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

namespace AtomiCloud.DotnetBase.IntTest.StartUp;

/// <summary>
/// The settings that switch a part of the server on or off. Each case shows both sides, because a
/// setting that is read by nobody looks exactly like a setting that is off.
/// </summary>
[Collection(ProcessSettingsCollection.Name)]
public class Server_Settings
{
    private const string Origin = "https://app.example.test";

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task It_should_answer_a_cross_origin_preflight_only_when_cors_is_enabled(bool enabled)
    {
        // Arrange
        using var settings = new ProcessSettings(
            new("http:cors:enabled", enabled ? "true" : "false"),
            new("http:cors:allowed_origins:0", Origin),
            new("http:cors:allow_credentials", "true"));
        await using var host = new ServiceHost();
        using var client = host.CreateClient();
        using var preflight = new HttpRequestMessage(HttpMethod.Options, "/api/v1/notes");
        preflight.Headers.Add("Origin", Origin);
        preflight.Headers.Add("Access-Control-Request-Method", "POST");

        // Act
        var response = await client.SendAsync(preflight, Ct);

        // Assert
        Header(response, "Access-Control-Allow-Origin").Should().Be(enabled ? Origin : null);
        Header(response, "Access-Control-Allow-Credentials").Should().Be(enabled ? "true" : null);
    }

    [Fact]
    public async Task It_should_not_allow_an_origin_that_is_not_configured()
    {
        // Arrange
        using var settings = new ProcessSettings(
            new("http:cors:enabled", "true"),
            new("http:cors:allowed_origins:0", Origin));
        await using var host = new ServiceHost();
        using var client = host.CreateClient();
        using var request = new HttpRequestMessage(HttpMethod.Get, "/");
        request.Headers.Add("Origin", "https://other.example.test");

        // Act
        var response = await client.SendAsync(request, Ct);

        // Assert
        response.StatusCode.Should().Be(HttpStatusCode.OK);
        Header(response, "Access-Control-Allow-Origin").Should().BeNull();
    }

    [Theory]
    [InlineData(true, ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto)]
    [InlineData(false, ForwardedHeaders.None)]
    public async Task It_should_trust_forwarded_headers_only_when_told_to(bool enabled, ForwardedHeaders expected)
    {
        // Arrange
        using var settings = new ProcessSettings(
            new KeyValuePair<string, string?>("http:forwarded_headers", enabled ? "true" : "false"));
        await using var host = new ServiceHost();

        // Act
        var actual = host.Services.GetRequiredService<IOptions<ForwardedHeadersOptions>>().Value;

        // Assert
        actual.ForwardedHeaders.Should().Be(expected);
    }

    [Fact]
    public async Task It_should_describe_the_api_with_the_configured_title_and_description()
    {
        // Arrange
        using var settings = new ProcessSettings(
            new("http:open_api:enabled", "true"),
            new("http:open_api:title", "Renamed API"),
            new("http:open_api:description", "Described by configuration."));
        await using var host = new ServiceHost();
        using var client = host.CreateClient();

        // Act
        var document = await client.GetFromJsonAsync<JsonNode>("/openapi/v1.json", Ct);

        // Assert
        ((string?)document!["info"]!["title"]).Should().Be("Renamed API");
        ((string?)document["info"]!["description"]).Should().Be("Described by configuration.");
    }

    [Theory]
    [InlineData("true", "true", HttpStatusCode.OK, HttpStatusCode.OK)]
    [InlineData("true", "false", HttpStatusCode.OK, HttpStatusCode.NotFound)]
    [InlineData("false", "true", HttpStatusCode.NotFound, HttpStatusCode.NotFound)]
    public async Task It_should_serve_the_document_and_its_page_as_configured(
        string enabled, string ui, HttpStatusCode document, HttpStatusCode page)
    {
        // Arrange
        using var settings = new ProcessSettings(
            new("http:open_api:enabled", enabled),
            new("http:open_api:ui", ui));
        await using var host = new ServiceHost();
        using var client = host.CreateClient();

        // Act
        var actualDocument = await client.GetAsync("/openapi/v1.json", Ct);
        var actualPage = await client.GetAsync("/scalar/v1", Ct);

        // Assert
        actualDocument.StatusCode.Should().Be(document);
        actualPage.StatusCode.Should().Be(page);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task It_should_mount_the_login_handoff_only_when_auth_is_enabled(bool enabled)
    {
        // Arrange
        using var settings = new ProcessSettings(
            new("auth:enabled", enabled ? "true" : "false"),
            new("auth:audience", "https://api.example.test"),
            new("auth:logto:endpoint", "https://login.example.test"),
            new("auth:logto:issuer", "https://login.example.test/oidc"),
            new("auth:logto:app_id", "test-app"),
            new("auth:logto:app_secret", "test-only"),
            new("auth:logto:management:endpoint", "https://login.example.test"),
            new("auth:logto:management:resource", "https://default.logto.app/api"),
            new("auth:logto:management:client_id", "test-client"),
            new("auth:logto:management:client_secret", "test-only"));
        await using var host = new ServiceHost();
        using var client = host.CreateClient();

        // Act: without a session, so a mounted endpoint must refuse this caller.
        var response = await client.GetAsync("/app-handoff/session", Ct);

        // Assert
        if (enabled)
        {
            var problem = (await response.Should().BeRfc9457()).Which;
            problem.Should().HaveStatus((int)HttpStatusCode.Unauthorized);
        }
        else
        {
            response.StatusCode.Should().Be(HttpStatusCode.NotFound);
        }
    }

    [Theory]
    [InlineData("server_engine:webhook_tolerance", "five minutes", "server_engine:webhook_tolerance")]
    [InlineData("auth:tokens:access", "ten minutes", "auth:tokens:access")]
    [InlineData("http:open_api:title", "", "http:open_api:title")]
    public void It_should_refuse_to_start_on_a_setting_that_cannot_work(string key, string value, string named)
    {
        // Arrange
        using var settings = new ProcessSettings(new KeyValuePair<string, string?>(key, value));

        // Act
        var start = () => Server.Build([]);

        // Assert: the message must name the setting, or an operator cannot find it.
        start.Should().Throw<OptionsValidationException>().WithMessage($"*{named}*");
    }

    [Fact]
    public async Task It_should_refuse_an_init_job_whose_single_try_outlasts_its_window()
    {
        // Arrange
        using var settings = new ProcessSettings(
            new("db_init:reachability_timeout", "PT5M"),
            new("db_init:reachability_window", "PT1M"));

        // Act
        var run = async () => await DbInit.RunAsync([]);

        // Assert
        await run.Should().ThrowAsync<OptionsValidationException>()
            .WithMessage("*db_init:reachability_timeout must not exceed*");
    }

    [Fact]
    public async Task It_should_answer_a_missing_body_with_the_documented_problem()
    {
        // Arrange
        await using var host = new ServiceHost();
        using var client = host.CreateClient();
        using var body = new StringContent("null", System.Text.Encoding.UTF8, "application/json");

        // Act
        var response = await client.PostAsync("/api/v1/notes", body, Ct);

        // Assert
        var problem = (await response.Should().BeRfc9457()).Which;
        problem.Status.Should().BeInRange(400, 499);
    }

    private static string? Header(HttpResponseMessage response, string name) =>
        response.Headers.TryGetValues(name, out var values) ? string.Join(",", values) : null;
}
