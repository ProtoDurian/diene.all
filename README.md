# AtomiCloud.Diene.ServerEngine

Diene's reproducible development environment is managed by Nix. Run `direnv allow` once, then use `task` tasks from the loaded shell.

## Commands

Run `task --list` for every available task and its description. The task set is
declared in [`Taskfile.yaml`](Taskfile.yaml), whose `includes:` block maps each
namespace to a file under [`tasks/`](tasks); a task shown as `<namespace>:<task>`
is that key in the included file. See [the Taskfile standard](docs/standards/taskfile/index.md) for the
conventions.

## Standards

The conventions this repository follows live under
[`docs/standards/`](docs/standards). Read the standard for the surface you are
changing before you change it. [`CLAUDE.md`](CLAUDE.md) links the ones an agent
reaches for most often; it is a convenience, not a required index, and nothing
checks that it names every surface.

Domain-specific architecture and behavior belongs under
[`docs/domain/`](docs/domain/README.md), not under `docs/standards/`.

<!-- ### shared -->
<!-- #### source: shared -->

## Shared standards

- [Authorization](docs/standards/authorization/index.md)
- [Date and time](docs/standards/datetime/index.md)
- [Domain-driven design](docs/standards/domain-driven-design/index.md)
- [Functional practices](docs/standards/functional-practices/index.md)
- [Software design philosophy](docs/standards/software-design-philosophy/index.md)
- [SOLID principles](docs/standards/solid-principles/index.md)
- [Stateless OOP and dependency injection](docs/standards/stateless-oop-di/index.md)
- [Testing](docs/standards/testing/index.md)
- [Three-layer architecture](docs/standards/three-layer-architecture/index.md)
- [Utility libraries](docs/standards/utilities/index.md)
- [Data validation](docs/standards/validation/index.md)

<!-- ### dotnet-base -->
<!-- #### source: dotnet-base -->

## .NET 10 foundation

[![CI](https://github.com/AtomiCloud/diene.dotnet-server-engine/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.dotnet-server-engine/actions/workflows/ci.yaml)
[![Unit coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-server-engine/graph/badge.svg?flag=unit)](https://codecov.io/gh/AtomiCloud/diene.dotnet-server-engine)
[![Integration coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-server-engine/graph/badge.svg?flag=int)](https://codecov.io/gh/AtomiCloud/diene.dotnet-server-engine)
[![Commit activity](https://img.shields.io/github/commit-activity/m/AtomiCloud/diene.dotnet-server-engine)](https://github.com/AtomiCloud/diene.dotnet-server-engine/commits/main)

This branch adds the .NET 10 toolchain, the `App`/`Lib`/`UnitTest`/`IntTest`/`MetaTest`
sample, merged multi-project coverage, strict and LLM dead-code modes. See [the .NET baseline](docs/developer/dotnet-baseline.md).

Common commands:

- `task build`, `task dev`, `task run`, and `task preview`
- `task test`, `task test:unit`, `task test:int`, `task test:meta`, and the coverage variants
- `task deadcode` for the non-blocking review; CI owns strict dn-inspect

The infra-preset domain is documented in [docs/domain/server-engine.md](docs/domain/server-engine.md).
Production observability is intentionally absent until the observability add-back.

<!-- ### dotnet-lib -->
<!-- #### source: dotnet-lib -->

## Library package

[![NuGet version](https://img.shields.io/nuget/v/AtomiCloud.Diene.ServerEngine)](https://www.nuget.org/packages/AtomiCloud.Diene.ServerEngine)
[![NuGet downloads](https://img.shields.io/nuget/dt/AtomiCloud.Diene.ServerEngine)](https://www.nuget.org/packages/AtomiCloud.Diene.ServerEngine)
[![Meta coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-server-engine/graph/badge.svg?flag=meta)](https://codecov.io/gh/AtomiCloud/diene.dotnet-server-engine)

This repository publishes `AtomiCloud.Diene.ServerEngine` and the companion
`AtomiCloud.Diene.ServerEngine.TestHelper` package at one committed version. The
library owns the MVC server wiring every Diene service shares: the
`AtomiController` base, the exception-to-Problem filter, the system routes, the
OnboardSync endpoints, and the signed `/internal/webhooks/{provider}` receiver.

### Installation

```bash
dotnet add package AtomiCloud.Diene.ServerEngine
dotnet add package AtomiCloud.Diene.ServerEngine.TestHelper
```

The TestHelper package is optional and belongs in test projects.

### Usage

Create a validated identity and webhook configuration, then register the MVC
server module:

```csharp
using AtomiCloud.Diene.ServerEngine.Config;
using AtomiCloud.Diene.ServerEngine.Module;
using FluentAssertions;
using Microsoft.Extensions.DependencyInjection;

var identity = ServiceIdentityConfig.Create("lapras", "sulfoxide", "notes", "api", "1.0.0").Get();
var config = ServerEngineConfig.Create(identity, WebhookConfig.Default).Get();
var services = new ServiceCollection();
services.AddAtomiServerEngine(config);

using var provider = services.BuildServiceProvider();
provider.GetRequiredService<ServerEngineConfig>().Should().BeSameAs(config);
provider.GetRequiredService<ServiceIdentityConfig>().Should().BeSameAs(identity);
```

In a web host, also compose the Problems and AuthEngine dependencies required
by enabled endpoints, register webhook secrets and provider handlers, and map
controllers. The usage guide shows complete host composition.

Controllers derive from `AtomiController` and resolve
`Result<T, IDomainProblem>` values through `Resolve`. The shipped exception
filter renders failures as RFC 9457 envelopes. The module includes system
routes, OnboardSync endpoints, and signed internal webhook receivers. The
TestHelper provides an in-process host, request builders, fakes, and assertions.

The example follows [`It_should_hold_both_validated_sections`](https://github.com/AtomiCloud/diene.dotnet-server-engine/blob/main/UnitTest/Config/ServerEngineConfig_Create.cs).

See [the domain guide](https://github.com/AtomiCloud/diene.dotnet-server-engine/blob/main/docs/domain/server-engine.md) and
[the usage guide](https://github.com/AtomiCloud/diene.dotnet-server-engine/blob/main/skills/diene-dotnet-server-engine-usage/SKILL.md).

Package validation and publishing are covered by
[the library release guide](https://github.com/AtomiCloud/diene.dotnet-server-engine/blob/main/docs/developer/dotnet-lib-baseline.md).
