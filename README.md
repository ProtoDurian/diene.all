# AtomiCloud.Diene.StandardConfig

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

[![CI](https://github.com/AtomiCloud/diene.dotnet-standard-config/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.dotnet-standard-config/actions/workflows/ci.yaml)
[![Unit coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-standard-config/graph/badge.svg?flag=unit)](https://codecov.io/gh/AtomiCloud/diene.dotnet-standard-config)
[![Integration coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-standard-config/graph/badge.svg?flag=int)](https://codecov.io/gh/AtomiCloud/diene.dotnet-standard-config)
[![Commit activity](https://img.shields.io/github/commit-activity/m/AtomiCloud/diene.dotnet-standard-config)](https://github.com/AtomiCloud/diene.dotnet-standard-config/commits/main)

This branch adds the .NET 10 toolchain, the `App`/`Lib`/`UnitTest`/`IntTest`/`MetaTest`
sample, merged multi-project coverage, strict and LLM dead-code modes. See [the .NET baseline](docs/developer/dotnet-baseline.md).

Common commands:

- `task build`, `task dev`, `task run`, and `task preview`
- `task test`, `task test:unit`, `task test:int`, `task test:meta`, and the coverage variants
- `task deadcode` for the non-blocking review; CI owns strict dn-inspect

The infra-preset domain is documented in [docs/domain/standard-config.md](docs/domain/standard-config.md).
Production observability is intentionally absent until the observability add-back.

<!-- ### dotnet-lib -->
<!-- #### source: dotnet-lib -->

## Library package

[![NuGet version](https://img.shields.io/nuget/v/AtomiCloud.Diene.StandardConfig)](https://www.nuget.org/packages/AtomiCloud.Diene.StandardConfig)
[![NuGet downloads](https://img.shields.io/nuget/dt/AtomiCloud.Diene.StandardConfig)](https://www.nuget.org/packages/AtomiCloud.Diene.StandardConfig)
[![Meta coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-standard-config/graph/badge.svg?flag=meta)](https://codecov.io/gh/AtomiCloud/diene.dotnet-standard-config)

This repository publishes `AtomiCloud.Diene.StandardConfig` and the companion
`AtomiCloud.Diene.StandardConfig.TestHelper` package at one committed version.
It carries the four C0-frozen infra config presets — postgres, cache, kv, and
storage — as typed, validated, schema-generating blocks, plus the small
S3-compatible block-storage surface and Testcontainers glue for testing against
the real dependencies. It ships schemas only: `AtomiCloud.Diene.Config` remains
the sole merger and validator, and engine blocks belong to their engine libs.

### Installation

```bash
dotnet add package AtomiCloud.Diene.StandardConfig
dotnet add package AtomiCloud.Diene.StandardConfig.TestHelper
```

The TestHelper package is optional and belongs in test projects.

### Usage

Select the presets needed by the application and resolve a named connection
through `IOptions`. This example binds a PostgreSQL block without contacting a
database:

```csharp
using AtomiCloud.Diene.StandardConfig.Presets;
using FluentAssertions;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

var configuration = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
{
    ["postgres:main:host"] = "localhost",
    ["postgres:main:port"] = "5432",
    ["postgres:main:database"] = "app",
    ["postgres:main:username"] = "app",
    ["postgres:main:password"] = "",
    ["postgres:main:ssl"] = "false",
    ["postgres:main:pool:min"] = "0",
    ["postgres:main:pool:max"] = "10",
}).Build();
var services = new ServiceCollection();
services.AddSingleton<IConfiguration>(configuration);
services.AddStandardConfigs(StandardConfigPreset.Postgres);

using var provider = services.BuildServiceProvider();
var main = provider.GetRequiredService<IOptions<PostgresBlock>>().Value.Named("MAIN");
main.Database.Should().Be("app");
main.Pool.Max.Should().Be(10);
```

Each preset is a keyed map of named connections. Add `REPLICA` alongside `MAIN`
in configuration to introduce another connection without changing the schema.
Production passwords are supplied through the prefixed environment layer.

The Config package remains responsible for merging and validating layers.
StandardConfig supplies PostgreSQL, cache, key-value, and storage schemas,
the S3-compatible storage adapter, and an optional TestHelper with containers
and in-memory storage. Container-based tests require a container runtime.

The example follows [`It_should_bind_a_keyed_postgres_block`](https://github.com/AtomiCloud/diene.dotnet-standard-config/blob/main/UnitTest/StandardConfigRegistrationTests.cs).

See [the domain guide](https://github.com/AtomiCloud/diene.dotnet-standard-config/blob/main/docs/domain/standard-config.md) and
[the usage guide](https://github.com/AtomiCloud/diene.dotnet-standard-config/blob/main/skills/diene-dotnet-standard-config-usage/SKILL.md).

Package validation and publishing are covered by
[the library release guide](https://github.com/AtomiCloud/diene.dotnet-standard-config/blob/main/docs/developer/dotnet-lib-baseline.md).
