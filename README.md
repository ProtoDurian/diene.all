# AtomiCloud.Diene.CoreUtils

See the [.NET baseline](docs/developer/dotnet-baseline.md) for the
language-specific toolchain, task surface, test tiers, coverage ledgers, dead-code
passes, and the wire contract ([docs/domain/core-utils.md](docs/domain/core-utils.md)).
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

[![NuGet version](https://img.shields.io/nuget/v/AtomiCloud.Diene.CoreUtils)](https://www.nuget.org/packages/AtomiCloud.Diene.CoreUtils)
[![NuGet downloads](https://img.shields.io/nuget/dt/AtomiCloud.Diene.CoreUtils)](https://www.nuget.org/packages/AtomiCloud.Diene.CoreUtils)

`AtomiCloud.Diene.CoreUtils` provides wire codecs for dates, times, UTC instants,
durations, IANA timezone IDs, decimals, and 64-bit integers. It also provides slug
and namespaced-key helpers and the key-matching rule used by Config. These
deterministic value functions have no TestHelper companion.

### Installation

```bash
dotnet add package AtomiCloud.Diene.CoreUtils
```

The assertions below also use `AtomiCloud.Diene.Result.TestHelper` and
`FluentAssertions` in a test project.

### Usage

Use `AtomiJson.DefaultOptions` for canonical JSON representations, and the value
helpers when parsing or formatting individual fields:

```csharp
using System.Text.Json;
using AtomiCloud.Diene.CoreUtils;
using AtomiCloud.Diene.CoreUtils.Json;
using AtomiCloud.Diene.Results.TestHelper;
using FluentAssertions;

var json = JsonSerializer.Serialize(new DateOnly(2026, 7, 25), AtomiJson.DefaultOptions);
json.Should().Be("\"2026-07-25\"");

Wire.Format(TimeSpan.FromMinutes(90)).Should().Be("PT1H30M");
Wire.ParseTimeZone("Singapore Standard Time").Should().BeErr();
Slug.NamespacedKey("AtomiCloud", "Express Parcel").Should().BeOk("atomicloud:express-parcel");
KeyNormalizer.KeysMatch("error_portal", "ErrorPortal").Should().BeTrue();
```

Wire values use RFC 3339 UTC instants, ISO 8601 durations, and IANA timezone IDs.
The Result-returning parsers report invalid input as values. This package has no
TestHelper; its deterministic functions can be asserted directly with
`AtomiCloud.Diene.Result.TestHelper` in a test project.

The example follows `It_should_render_a_duration_in_the_canonical_spelling` and
`It_should_reject_a_timezone_that_is_not_a_known_iana_id` in
[WireTests](https://github.com/AtomiCloud/diene.dotnet-core-utils/blob/main/UnitTest/WireTests.cs),
`It_should_apply_the_converters_to_options_a_caller_already_owns` in
[AtomiJsonTests](https://github.com/AtomiCloud/diene.dotnet-core-utils/blob/main/UnitTest/AtomiJsonTests.cs),
`It_should_compose_a_namespaced_key_from_slugified_parts` in
[SlugTests](https://github.com/AtomiCloud/diene.dotnet-core-utils/blob/main/UnitTest/SlugTests.cs), and
`It_should_match_keys_by_their_canonical_form` in
[KeyNormalizerTests](https://github.com/AtomiCloud/diene.dotnet-core-utils/blob/main/UnitTest/KeyNormalizerTests.cs).

See [the domain guide](https://github.com/AtomiCloud/diene.dotnet-core-utils/blob/main/docs/domain/core-utils.md) and
[the usage guide](https://github.com/AtomiCloud/diene.dotnet-core-utils/blob/main/skills/diene-dotnet-core-utils-usage/SKILL.md).

Package validation and publishing are covered by
[the library release guide](https://github.com/AtomiCloud/diene.dotnet-core-utils/blob/main/docs/developer/dotnet-lib-baseline.md).
