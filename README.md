# AtomiCloud.Diene.Config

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

[![CI](https://github.com/AtomiCloud/diene.dotnet-config/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.dotnet-config/actions/workflows/ci.yaml)
[![Unit coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-config/graph/badge.svg?flag=unit)](https://codecov.io/gh/AtomiCloud/diene.dotnet-config)
[![Integration coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-config/graph/badge.svg?flag=int)](https://codecov.io/gh/AtomiCloud/diene.dotnet-config)
[![Commit activity](https://img.shields.io/github/commit-activity/m/AtomiCloud/diene.dotnet-config)](https://github.com/AtomiCloud/diene.dotnet-config/commits/main)

This branch adds the .NET 10 toolchain, the `App`/`Lib`/`UnitTest`/`IntTest`
sample, merged multi-project coverage, strict and LLM dead-code modes. See [the .NET baseline](docs/developer/dotnet-baseline.md).

Common commands:

- `task build`, `task dev`, `task run`, and `task preview`
- `task test`, `task test:unit`, `task test:int`, and the coverage variants
- `task deadcode` for the non-blocking review; CI owns strict dn-inspect

The config domain language is documented in [docs/domain/config.md](docs/domain/config.md).
Production observability is intentionally absent until the observability add-back.

<!-- ### dotnet-lib -->
<!-- #### source: dotnet-lib -->

## Library package

[![NuGet version](https://img.shields.io/nuget/v/AtomiCloud.Diene.Config)](https://www.nuget.org/packages/AtomiCloud.Diene.Config)
[![NuGet downloads](https://img.shields.io/nuget/dt/AtomiCloud.Diene.Config)](https://www.nuget.org/packages/AtomiCloud.Diene.Config)
[![Meta coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-config/graph/badge.svg?flag=meta)](https://codecov.io/gh/AtomiCloud/diene.dotnet-config)

This repository publishes `AtomiCloud.Diene.Config` and the companion
`AtomiCloud.Diene.Config.TestHelper` package at one committed version. It is
the sole config merger and validator for the Diene .NET family: it loads YAML
layers, applies the prefixed environment layer last, and validates the
service-composed root on the final merged layer only.

### Installation

```bash
dotnet add package AtomiCloud.Diene.Config
dotnet add package AtomiCloud.Diene.Config.TestHelper
```

The TestHelper package is optional and belongs in test projects.

### Usage

Configuration loads the base YAML file, then a sparse landscape overlay, then
prefixed environment overrides. This complete example uses temporary files and
an explicit environment prefix:

```csharp
using AtomiCloud.Diene.Config;
using AtomiCloud.Diene.Config.TestHelper;
using FluentAssertions;
using Microsoft.Extensions.Configuration;

var directory = Directory.CreateTempSubdirectory("config-example").FullName;
try
{
    File.WriteAllText(Path.Combine(directory, "settings.yaml"),
        "error_portal:\n  scheme: https\n  host: base.example.test\n");
    File.WriteAllText(Path.Combine(directory, "settings.lapras.yaml"),
        "error_portal:\n  host: overlay.example.test\n");

    var config = new ConfigurationBuilder().AddAtomiConfig(new AtomiConfigSource
    {
        BaseFile = Path.Combine(directory, "settings.yaml"),
        LandscapePattern = Path.Combine(directory, "settings.{0}.yaml"),
        Landscape = "lapras",
        EnvPrefix = "DIENE_README_EXAMPLE_",
    }).Build();

    config["errorportal:host"].Should().Be("overlay.example.test");
    config["errorportal:scheme"].Should().Be("https");
}
finally
{
    Directory.Delete(directory, recursive: true);
}
```

Keys match across snake_case YAML, SCREAMING_SNAKE environment variables, and
PascalCase option properties. Nested environment keys use double underscores;
lists use indexed keys such as `HOSTS__0`. Register typed option blocks with
`RegisterOption`; validation runs against the final merged configuration.

### Test configuration without files

The TestHelper applies the same layer order without changing process environment
variables:

```csharp
using AtomiCloud.Diene.Config;
using AtomiCloud.Diene.Config.TestHelper;
using FluentAssertions;
using Microsoft.Extensions.Configuration;

var config = new AtomiConfigFixture()
    .WithBase("error_portal:host", "base")
    .WithLandscape("error_portal:host", "landscape")
    .WithEnvironment("ERROR_PORTAL__HOST", "environment")
    .Build();

config["errorportal:host"].Should().Be("environment");
```

The examples follow [`A_sparse_landscape_overlay_beats_the_base_layer_key_by_key`](https://github.com/AtomiCloud/diene.dotnet-config/blob/main/UnitTest/AtomiConfigTests.cs)
and [`The_environment_layer_beats_both`](https://github.com/AtomiCloud/diene.dotnet-config/blob/main/UnitTest/MetaConfigFixtureTests.cs).

See [the domain guide](https://github.com/AtomiCloud/diene.dotnet-config/blob/main/docs/domain/config.md) and
[the usage guide](https://github.com/AtomiCloud/diene.dotnet-config/blob/main/skills/diene-dotnet-config-usage/SKILL.md).

Package validation and publishing are covered by
[the library release guide](https://github.com/AtomiCloud/diene.dotnet-config/blob/main/docs/developer/dotnet-lib-baseline.md).
