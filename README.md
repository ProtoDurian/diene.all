# AtomiCloud.Diene.AuthEngine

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

[![CI](https://github.com/AtomiCloud/diene.dotnet-auth-engine/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.dotnet-auth-engine/actions/workflows/ci.yaml)
[![Unit coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-auth-engine/graph/badge.svg?flag=unit)](https://codecov.io/gh/AtomiCloud/diene.dotnet-auth-engine)
[![Integration coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-auth-engine/graph/badge.svg?flag=int)](https://codecov.io/gh/AtomiCloud/diene.dotnet-auth-engine)
[![Commit activity](https://img.shields.io/github/commit-activity/m/AtomiCloud/diene.dotnet-auth-engine)](https://github.com/AtomiCloud/diene.dotnet-auth-engine/commits/main)

This branch adds the .NET 10 toolchain, the `App`/`Lib`/`UnitTest`/`IntTest`
sample, merged multi-project coverage, strict and LLM dead-code modes. See [the .NET baseline](docs/developer/dotnet-baseline.md).

Common commands:

- `task build`, `task dev`, `task run`, and `task preview`
- `task test`, `task test:unit`, `task test:int`, and the coverage variants
- `task deadcode` for the non-blocking review; CI owns strict dn-inspect

The auth contract is documented in [docs/domain/auth-engine.md](docs/domain/auth-engine.md).
Production observability is intentionally absent until the observability add-back.

<!-- ### dotnet-lib -->
<!-- #### source: dotnet-lib -->

## Library package

[![NuGet version](https://img.shields.io/nuget/v/AtomiCloud.Diene.AuthEngine)](https://www.nuget.org/packages/AtomiCloud.Diene.AuthEngine)
[![NuGet downloads](https://img.shields.io/nuget/dt/AtomiCloud.Diene.AuthEngine)](https://www.nuget.org/packages/AtomiCloud.Diene.AuthEngine)
[![Meta coverage](https://codecov.io/gh/AtomiCloud/diene.dotnet-auth-engine/graph/badge.svg?flag=meta)](https://codecov.io/gh/AtomiCloud/diene.dotnet-auth-engine)

`AtomiCloud.Diene.AuthEngine` covers both directions of a Logto-compatible auth
boundary: server-side token validation with scope and home-landscape policies,
and client-side credential acquisition with rotating refresh and session
revocation. It also ships the deferred app-handoff mint/redeem module and the
full Logto management seam. `AtomiCloud.Diene.AuthEngine.TestHelper` provides
the identity-provider, token, management, deferred-store, and per-backend
onboarding fakes consumers must stand in for.

### Installation

```bash
dotnet add package AtomiCloud.Diene.AuthEngine
dotnet add package AtomiCloud.Diene.AuthEngine.TestHelper
```

The TestHelper package is optional and belongs in test projects.

### Usage

The TestHelper supplies a signed-token issuer and an injectable clock. This
self-contained example validates a current token and checks its subject and
scope. The credentials below are local test values; production credentials must
come from application configuration.
Run this assertion example in an xUnit v3 test.

```csharp
using AtomiCloud.Diene.AuthEngine.Config;
using AtomiCloud.Diene.AuthEngine.TestHelper.Assertions;
using AtomiCloud.Diene.AuthEngine.TestHelper.Builders;
using AtomiCloud.Diene.AuthEngine.TestHelper.Fakes;
using AtomiCloud.Diene.AuthEngine.Tokens;
using Xunit;

const string issuerUrl = "https://idp.example.test/oidc";
const string audience = "https://api.example.test";
var management = LogtoManagementConfig.Create(
    "https://idp.example.test", "https://idp.example.test/api", "test-client", "test-secret").Get();
var logto = LogtoConfig.Create(
    "https://idp.example.test", issuerUrl, "test-app", "test-secret", management).Get();
var config = AuthEngineConfig.Create(
    logto, HandoffConfig.Default, TokenLifetimeConfig.Default, "home_landscape").Get();

var now = new DateTimeOffset(2026, 1, 1, 12, 0, 0, TimeSpan.Zero);
using var issuer = new TestTokenIssuer(issuerUrl);
var clock = new FakeAuthClock(now);
var validator = new JwtTokenValidator(config, issuer.KeyResolver, clock);
var token = issuer.MintValidFor("user-1", audience, now, TimeSpan.FromMinutes(10), ["notes:read"]);

(await validator.ValidateAsync(token, audience, TestContext.Current.CancellationToken))
    .ShouldBeAuthorized()
    .ShouldHaveSubject("user-1")
    .ShouldGrantScopes("notes:read");
```

For a host, register `AddAtomiAuthEngine` and map `MapAtomiAuthEngine` with the
same validated configuration. The expected OIDC issuer is configured explicitly;
discovery supplies signing keys. Policies distinguish missing identity
(`Unauthenticated`) from missing permission (`Unauthorized`).

Deferred app handoff exposes mint, redeem, and session routes. A production
`IDeferredTokenStore` must persist state and claim each nonce atomically. Register
`AddAtomiAuthEngineProblems` with the Problems pipeline and enable its exception
handler. The usage guide covers complete host composition, storage, credential
caching, and onboarding fakes.

The example follows [`Accepts_a_correctly_signed_current_token`](https://github.com/AtomiCloud/diene.dotnet-auth-engine/blob/main/UnitTest/Tokens/JwtTokenValidator_ValidateAsync.cs).

See [the domain guide](https://github.com/AtomiCloud/diene.dotnet-auth-engine/blob/main/docs/domain/auth-engine.md) and
[the usage guide](https://github.com/AtomiCloud/diene.dotnet-auth-engine/blob/main/skills/diene-dotnet-auth-engine-usage/SKILL.md).

Package validation and publishing are covered by
[the library release guide](https://github.com/AtomiCloud/diene.dotnet-auth-engine/blob/main/docs/developer/dotnet-lib-baseline.md).
