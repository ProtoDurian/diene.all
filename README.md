# AtomiCloud.Diene.E2e

[![NuGet version](https://img.shields.io/nuget/v/AtomiCloud.Diene.E2e)](https://www.nuget.org/packages/AtomiCloud.Diene.E2e)
[![NuGet downloads](https://img.shields.io/nuget/dt/AtomiCloud.Diene.E2e)](https://www.nuget.org/packages/AtomiCloud.Diene.E2e)
[![CI](https://github.com/AtomiCloud/diene.dotnet-e2e/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.dotnet-e2e/actions/workflows/ci.yaml)
[![Unit coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-e2e/graph/badge.svg?flag=unit)](https://codecov.io/gh/AtomiCloud/diene.dotnet-e2e)
[![Integration coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-e2e/graph/badge.svg?flag=int)](https://codecov.io/gh/AtomiCloud/diene.dotnet-e2e)
[![Meta coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-e2e/graph/badge.svg?flag=meta)](https://codecov.io/gh/AtomiCloud/diene.dotnet-e2e)

`AtomiCloud.Diene.E2e` is the black-box/SIT harness and compatibility train for
the ten published Diene .NET libraries. It selects an explicit service venue,
drives an ASP.NET application in-process through `WebApplicationFactory`, or
targets a validated Garden preview hostname over HTTP.

`AtomiCloud.Diene.E2e.TestHelper` carries the helper packages that really exist:
Result, Interfaces, Config, Problems, Otel, AuthEngine, StandardConfig,
ApiEngine, and ServerEngine. CoreUtils deliberately has no TestHelper.

## Installation

```bash
dotnet add package AtomiCloud.Diene.E2e
dotnet add package AtomiCloud.Diene.E2e.TestHelper
```

The TestHelper package is optional and belongs in test projects.

## Choose the SIT venue

Set `SIT_DRIVER=inprocess` to drive an ASP.NET entry point through
`InProcessSitDriver<TEntryPoint>`, or `SIT_DRIVER=garden` to target a deployed
preview. `SitDriverSelection.Resolve` rejects missing and unknown values.

This example explicitly selects Garden and validates the service-tree hostname
before constructing the driver. Construction makes no HTTP request:

```csharp
using System.Net;
using AtomiCloud.Diene.E2e.Drivers;
using AtomiCloud.Diene.E2e.Garden;
using AtomiCloud.Diene.E2e.TestHelper.Assertions;
using FluentAssertions;

SitDriverSelection.Resolve("garden").Should().Be(SitDriverKind.Garden);
var fixture = new GardenNamespaceFixture(
    "api", "notes", "sulfoxide", "pichu", "mew", "cluster.atomi.cloud");
var endpoint = GardenPreviewEndpoint.Resolve(fixture.Hostname, fixture);
endpoint.Should().Be(new Uri("https://api.notes.sulfoxide.pichu.mew.cluster.atomi.cloud/"));
await using var driver = new GardenSitDriver(endpoint);
```

The hostname is `module.service.platform.instance.landscape.zone`. HTTPS is the
default; HTTP must be explicit. For an actual service test, use the driver's
`Client` to send requests and check their results. The usage guide includes the
in-process entry-point setup.

## TestHelper bundle

The companion package exposes the nine published helper assemblies through its
normal NuGet dependencies. Reference it from test projects. `ShouldHaveStatus`
asserts one exact HTTP status and returns the response for further checks:

```csharp
using System.Net;
using AtomiCloud.Diene.E2e.Drivers;
using AtomiCloud.Diene.E2e.Garden;
using AtomiCloud.Diene.E2e.TestHelper.Assertions;
using FluentAssertions;

using var response = new HttpResponseMessage(HttpStatusCode.MisdirectedRequest);
response.ShouldHaveStatus(HttpStatusCode.MisdirectedRequest);
```

Telemetry tests use the Interfaces and Otel in-memory seams. Preview tests use
the deployed telemetry pipeline. This package contains no fake OTLP collector.

The examples follow [`It_should_resolve_the_final_https_hostname`](https://github.com/AtomiCloud/diene.dotnet-e2e/blob/main/UnitTest/Garden/GardenPreviewEndpoint_Resolve.cs),
[`It_should_parse_an_explicit_driver`](https://github.com/AtomiCloud/diene.dotnet-e2e/blob/main/UnitTest/Drivers/SitDriverSelection_Resolve.cs),
and [`It_should_accept_the_exact_expected_status`](https://github.com/AtomiCloud/diene.dotnet-e2e/blob/main/UnitTest/Meta/HttpResponseAssertions_Meta.cs).

See [the domain guide](https://github.com/AtomiCloud/diene.dotnet-e2e/blob/main/docs/domain/e2e.md) and
[the usage guide](https://github.com/AtomiCloud/diene.dotnet-e2e/blob/main/skills/diene-dotnet-e2e-usage/SKILL.md).
