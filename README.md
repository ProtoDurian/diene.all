# AtomiCloud.Diene.Otel

See the [.NET baseline](docs/developer/dotnet-baseline.md) for the
language-specific toolchain, task surface, test tiers, coverage ledgers, dead-code
passes, and the otel engine ([docs/domain/otel.md](docs/domain/otel.md)).
C# variants accompany the shared standards for
[date/time](docs/standards/datetime/languages/csharp.md),
[domain-driven design](docs/standards/domain-driven-design/languages/csharp.md),
[functional practices](docs/standards/functional-practices/languages/csharp.md),
[SOLID](docs/standards/solid-principles/languages/csharp.md),
[stateless OOP/DI](docs/standards/stateless-oop-di/languages/csharp.md),
[testing](docs/standards/testing/languages/csharp.md),
[utilities](docs/standards/utilities/languages/csharp.md), and
[validation](docs/standards/validation/languages/csharp.md). This node also owns
the [authorization standard](docs/standards/authorization/index.md).

# Commands

Run `task --list` for every available task and its description. The task set is
declared in [`Taskfile.yaml`](Taskfile.yaml), whose `includes:` block maps each
namespace to a file under [`tasks/`](tasks); a task shown as `<namespace>:<task>`
is that key in the included file. See
[the Taskfile standard](docs/standards/taskfile/index.md) for the conventions.

# Development Environment

All binaries, tools, and PATH are managed by **Nix**. Do not install tools manually or modify PATH outside of the nix configuration.

## Prerequisites

1. **[Nix](https://nixos.org/download)** — package manager
2. **[Docker](https://docs.docker.com/get-docker)** — container runtime
3. **[direnv](https://direnv.net/docs/installation.html)** — auto-loads the nix shell on `cd`

## Getting Started

```bash
direnv allow    # first time only — loads the nix dev shell
```

Once allowed, direnv automatically loads the development environment whenever you enter the project directory.

## Nix Configuration

See [docs/standards/nix/index.md](docs/standards/nix/index.md) for the full guide on:

- File structure (`flake.nix`, `nix/`, `.envrc`)
- Adding/removing packages
- Environment groups and shells
- Formatters and pre-commit hooks
- Adding registries

# Standards

The conventions this repository follows live under
[`docs/standards/`](docs/standards). Read the standard for the surface you are
changing before you change it. [`CLAUDE.md`](CLAUDE.md) links the ones an agent
reaches for most often; it is a convenience, not a required index, and nothing
checks that it names every surface.

# Workspace baseline

This tree is the all-features workspace baseline inherited by every downstream sample: split CI/CD, secrets, release configuration, validators, and standards.

## Library package

[![NuGet version](https://img.shields.io/nuget/v/AtomiCloud.Diene.Otel)](https://www.nuget.org/packages/AtomiCloud.Diene.Otel)
[![NuGet downloads](https://img.shields.io/nuget/dt/AtomiCloud.Diene.Otel)](https://www.nuget.org/packages/AtomiCloud.Diene.Otel)
[![Meta coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-otel/graph/badge.svg?flag=meta)](https://codecov.io/gh/AtomiCloud/diene.dotnet-otel)

This repository publishes `AtomiCloud.Diene.Otel` and the companion
`AtomiCloud.Diene.Otel.TestHelper` package at one committed version. The engine
owns the canonical `otel:` block, semconv resource mapping, host wiring, and the
concrete logging/metrics/trace seam implementations. The TestHelper ships the
trace double only — logging and metrics mocks come from
`AtomiCloud.Diene.Interfaces.TestHelper`.

### Installation

```bash
dotnet add package AtomiCloud.Diene.Otel
dotnet add package AtomiCloud.Diene.Otel.TestHelper
```

The TestHelper package is optional and belongs in test projects.

### Usage

Register service identity and telemetry seams on a .NET host. This example uses
the default options, which leave exporters disabled, and an explicit empty
environment so it is deterministic:

```csharp
using AtomiCloud.Diene.Otel;
using AtomiCloud.Diene.Results.TestHelper;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;

var builder = Host.CreateApplicationBuilder();
var identity = AppIdentity.Create("lapras", "atomi", "billing", "api", "1.0.0").Get();
var environment = new Dictionary<string, string?>();
builder.AddAtomiOtel(identity, new OtelOption(), environment).Should().BeOk();

using var host = builder.Build();
var trace = TraceRecord.Create("example.operation").Get();
host.Services.GetRequiredService<ITraceEmitter>().Emit(trace).Should().BeOk();
```

For a configured application, use the `IConfiguration` overload of
`AddAtomiOtel` to bind the `Otel` block. Standard `OTEL_*` environment variables
override that block. Registration returns a Result; handle a rejected
configuration before starting the host. Enable exporters in configuration to
send signals to a collector.

The TestHelper provides `InMemoryTraceEmitter` and trace assertions. Logging and
metrics test doubles come from `AtomiCloud.Diene.Interfaces.TestHelper`.

The example follows [`AddAtomiOtel_BuildsACleanNoOpPipelineWhenEveryExporterIsOff`](https://github.com/AtomiCloud/diene.dotnet-otel/blob/main/UnitTest/OtelHostExtensionsTests.cs).

See [the domain guide](https://github.com/AtomiCloud/diene.dotnet-otel/blob/main/docs/domain/otel.md) and
[the usage guide](https://github.com/AtomiCloud/diene.dotnet-otel/blob/main/skills/diene-dotnet-otel-usage/SKILL.md).

Package validation and publishing are covered by
[the library release guide](https://github.com/AtomiCloud/diene.dotnet-otel/blob/main/docs/developer/dotnet-lib-baseline.md).
