# AtomiCloud.Diene.Problems

See the [.NET baseline](docs/developer/dotnet-baseline.md) for the
language-specific toolchain, task surface, test tiers, coverage ledgers, dead-code
passes, and the typed-problem contract ([docs/domain/problems.md](docs/domain/problems.md)).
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

[![NuGet version](https://img.shields.io/nuget/v/AtomiCloud.Diene.Problems)](https://www.nuget.org/packages/AtomiCloud.Diene.Problems)
[![NuGet downloads](https://img.shields.io/nuget/dt/AtomiCloud.Diene.Problems)](https://www.nuget.org/packages/AtomiCloud.Diene.Problems)
[![Meta coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-problems/graph/badge.svg?flag=meta)](https://codecov.io/gh/AtomiCloud/diene.dotnet-problems)

`AtomiCloud.Diene.Problems` provides typed domain problems, a consumer-owned
catalog, the canonical type-URI builder, RFC 9457 rendering, schema export, and
Problem custom-resource emission. `AtomiCloud.Diene.Problems.TestHelper`
provides FluentAssertions for domain, result, envelope, and HTTP boundaries.

### Installation

```bash
dotnet add package AtomiCloud.Diene.Problems
dotnet add package AtomiCloud.Diene.Problems.TestHelper
```

The TestHelper package is optional and belongs in test projects.

## Register problems and build type URIs

Register the baseline catalog and each application problem explicitly. Resolve
`IProblemTypeUriBuilder` when a type URI is needed:

```csharp
using AtomiCloud.Diene.Problems;
using AtomiCloud.Diene.Problems.Catalog;
using FluentAssertions;
using Microsoft.Extensions.DependencyInjection;

var services = new ServiceCollection();
services.AddLogging();
services.AddAtomiProblems(
    new ProblemIdentity("lapras", "dotnet", "notes", "api"),
    new ErrorPortalOption { Scheme = "https", Host = "docs.example.test" },
    problems => problems.AddBaseline());

using var provider = services.BuildServiceProvider();
var catalog = provider.GetRequiredService<IProblemCatalog>();
catalog.StatusOf(new EntityNotFound("Note was not found.", "Note", "n-1")).Should().Be(404);

var uri = provider.GetRequiredService<IProblemTypeUriBuilder>().Build("v1", "entity_not_found");
uri.AbsoluteUri.Should().Be("https://docs.example.test/docs/lapras/dotnet/notes/api/v1/entity_not_found");
```

In ASP.NET Core, enable `UseExceptionHandler` after building the host to render
domain problem exceptions as RFC 9457 responses. Within domain code, prefer
`ProblemGuard` and Result-returning adapters; throw a problem only at a framework
boundary.

`AddBaseline` registers validation (400), entity-not-found (404), conflict (409),
unauthenticated (401), unauthorized (403), and invalid-JSON (400) problems, plus
the .NET multiple-entity and entity-conflict variants. Entity references carry
`entityType` and `id`; validation errors carry an `issues` array. Problems without
a payload omit `data` from their envelope.

Resolve `ProblemResourceEmitter` from the same provider for catalog resource
emission. The TestHelper offers domain, Result, HTTP-response, and RFC 9457
envelope assertions.

The example follows [`It_should_expand_every_identity_segment_and_version`](https://github.com/AtomiCloud/diene.dotnet-problems/blob/main/UnitTest/ProblemTypeUriBuilder_Build.cs).

See [the domain guide](https://github.com/AtomiCloud/diene.dotnet-problems/blob/main/docs/domain/problems.md) and
[the usage guide](https://github.com/AtomiCloud/diene.dotnet-problems/blob/main/skills/diene-dotnet-problems-usage/SKILL.md).

Package validation and publishing are covered by
[the library release guide](https://github.com/AtomiCloud/diene.dotnet-problems/blob/main/docs/developer/dotnet-lib-baseline.md).
