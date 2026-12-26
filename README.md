# AtomiCloud.Diene.ApiEngine

Diene's reproducible development environment is managed by Nix. Run `direnv allow` once, then use `task` tasks from the loaded shell.

This branch is the all-features workspace baseline inherited by every downstream sample: split CI/CD, secrets, release configuration, validators, and standards.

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

[![CI](https://github.com/AtomiCloud/diene.dotnet-api-engine/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.dotnet-api-engine/actions/workflows/ci.yaml)
[![Unit coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-api-engine/graph/badge.svg?flag=unit)](https://codecov.io/gh/AtomiCloud/diene.dotnet-api-engine)
[![Integration coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-api-engine/graph/badge.svg?flag=int)](https://codecov.io/gh/AtomiCloud/diene.dotnet-api-engine)
[![Commit activity](https://img.shields.io/github/commit-activity/m/AtomiCloud/diene.dotnet-api-engine)](https://github.com/AtomiCloud/diene.dotnet-api-engine/commits/main)

This branch adds the .NET 10 toolchain, the `App`/`Lib`/`UnitTest`/`IntTest`
sample, merged multi-project coverage, strict and LLM dead-code modes. See [the .NET baseline](docs/developer/dotnet-baseline.md).

Common commands:

- `task build`, `task dev`, `task run`, and `task preview`
- `task test`, `task test:unit`, `task test:int`, and the coverage variants
- `task deadcode` for the non-blocking review; CI owns strict dn-inspect

The client contract is documented in [docs/domain/api-engine.md](docs/domain/api-engine.md).
Production observability is intentionally absent until the observability add-back.

<!-- ### dotnet-lib -->
<!-- #### source: dotnet-lib -->

## Library package

[![NuGet version](https://img.shields.io/nuget/v/AtomiCloud.Diene.ApiEngine)](https://www.nuget.org/packages/AtomiCloud.Diene.ApiEngine)
[![NuGet downloads](https://img.shields.io/nuget/dt/AtomiCloud.Diene.ApiEngine)](https://www.nuget.org/packages/AtomiCloud.Diene.ApiEngine)
[![Meta coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-api-engine/graph/badge.svg?flag=meta)](https://codecov.io/gh/AtomiCloud/diene.dotnet-api-engine)

`AtomiCloud.Diene.ApiEngine` is the typed backend-client layer: an LPSM client
tree over generated SDKs, per-backend token attachment, a
retry-once-on-network-error transport profile, and full classification of every
response into `Result<T, Problem>`. It is a client only — the MVC controller base
and the exception-to-problem filter live in `AtomiCloud.Diene.ServerEngine`.
`AtomiCloud.Diene.ApiEngine.TestHelper` provides the fake upstreams, response
fixtures, and outcome assertions consumers would otherwise write per project.

### Installation

```bash
dotnet add package AtomiCloud.Diene.ApiEngine
dotnet add package AtomiCloud.Diene.ApiEngine.TestHelper
```

The TestHelper package is optional and belongs in test projects. The assertions in the example below also use `AtomiCloud.Diene.Result.TestHelper` in the test project.

### Usage

This example configures an upstream and exercises a successful call through
`ApiCaller`. The callback returns a local value so the example needs no running
service. At an application call site, pass the generated SDK operation instead.
The assertion example runs in an xUnit v3 test and uses its cancellation token.

```csharp
using AtomiCloud.Diene.ApiEngine.Calls;
using AtomiCloud.Diene.ApiEngine.Client;
using AtomiCloud.Diene.ApiEngine.Config;
using AtomiCloud.Diene.Problems;
using AtomiCloud.Diene.Results.TestHelper;
using Xunit;

var address = ServiceAddress.Create("lithium", "notes", "note").Get();
var config = ApiEngineConfig.Create(new Dictionary<string, HttpClientOption>
{
    [address.ToString()] = new()
    {
        BaseAddress = "https://notes.example.test/",
        Timeout = "PT30S",
    },
}).Get();
var typeUris = new ProblemTypeUriBuilder(new ErrorPortalConfig(
    "https", "errors.example.test", new ProblemIdentity("lapras", "lithium", "notes", "note")));
var caller = new ApiCaller(config, typeUris);

var outcome = await caller.Call(address, _ => Task.FromResult(42), TestContext.Current.CancellationToken);
outcome.Should().BeOk(42);
```

For dependency injection, register SDK clients with `AddAtomiClientTree` and
resolve them through `IClientTree` or a keyed service. Each registration receives
the configured base address, timeout, and handler pipeline. An upstream with an
`AuthResource` gets a credential bound to that resource.

A failed call produces a typed problem: `UpstreamRejected` represents an
unrecognized JSON response (502), while `UpstreamTransportFailure` represents an
unreadable response or a transport failure (504). The configured transport
retries network failures once.

The example follows [`A_successful_call_returns_its_value`](https://github.com/AtomiCloud/diene.dotnet-api-engine/blob/main/UnitTest/Calls/ApiCaller_Call.cs).

See [the domain guide](https://github.com/AtomiCloud/diene.dotnet-api-engine/blob/main/docs/domain/api-engine.md) and
[the usage guide](https://github.com/AtomiCloud/diene.dotnet-api-engine/blob/main/skills/diene-dotnet-api-engine-usage/SKILL.md).

Package validation and publishing are covered by
[the library release guide](https://github.com/AtomiCloud/diene.dotnet-api-engine/blob/main/docs/developer/dotnet-lib-baseline.md).
