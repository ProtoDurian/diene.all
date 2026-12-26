# @atomicloud/diene.auth-engine

See the [Bun baseline](docs/developer/bun-baseline.md) for the language-specific
toolchain, task surface, test tiers, coverage ledgers, build, and maintenance
boundary. TypeScript variants accompany the shared standards for
[date/time](docs/standards/datetime/languages/typescript.md),
[domain-driven design](docs/standards/domain-driven-design/languages/typescript.md),
[functional practices](docs/standards/functional-practices/languages/typescript.md),
[SOLID](docs/standards/solid-principles/languages/typescript.md),
[stateless OOP/DI](docs/standards/stateless-oop-di/languages/typescript.md),
[testing](docs/standards/testing/languages/typescript.md),
[utilities](docs/standards/utilities/languages/typescript.md), and
[validation](docs/standards/validation/languages/typescript.md).

## Auth-engine package

`@atomicloud/diene.auth-engine` is the edge-safe authentication and onboarding
engine for Diene applications: a ready, immutable resource tree with a
single-flight token cache, the Logto provider adapter, the onboarding state
machine, and deferred app handoff. It ships dual **ESM + CommonJS** bundles with
bundled type declarations and a separate `/test-helper` subpath with fakes for
consumer tests.

The [authentication standard](https://github.com/AtomiCloud/diene.bun-auth-engine/blob/main/docs/standards/auth/index.md)
covers resource registration, token lifetimes, deferred handoff, and per-backend
onboarding. See the
[npm release runbook](https://github.com/AtomiCloud/diene.bun-auth-engine/blob/main/docs/developer/npm-release.md)
for tag publishing, API-key rotation, retry behavior, and the deliberate
no-provenance policy.

[![npm version](https://img.shields.io/npm/v/@atomicloud/diene.auth-engine)](https://www.npmjs.com/package/@atomicloud/diene.auth-engine)
[![npm downloads](https://img.shields.io/npm/dm/@atomicloud/diene.auth-engine)](https://www.npmjs.com/package/@atomicloud/diene.auth-engine)
[![CI](https://github.com/AtomiCloud/diene.bun-auth-engine/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.bun-auth-engine/actions/workflows/ci.yaml)

### Installation

```bash
bun add @atomicloud/diene.auth-engine
# or
npm install @atomicloud/diene.auth-engine
```

`@logto/js`, `jose`, `zod`, `ioredis`, `@js-temporal/polyfill`, and the Diene
core-utils, problems, and result packages are runtime dependencies and are
installed automatically.

### Usage

```ts
// ESM
import { canonicalResourceKey, resourceAudience } from '@atomicloud/diene.auth-engine';
import { FakeAuthProvider } from '@atomicloud/diene.auth-engine/test-helper';

// A resource key has four lowercase DNS labels.
const resource = { platform: 'alcohol', landscape: 'lapras', service: 'zinc', resourceName: 'api' };

const key = await canonicalResourceKey(resource).unwrap();
// 'alcohol/lapras/zinc/api'
const audience = await resourceAudience(resource).unwrap();
// 'https://api.zinc.alcohol.lapras.cluster.atomi.cloud'

// A test double for the auth provider, for consumer tests.
const provider = new FakeAuthProvider();
```

```js
// CommonJS
const { canonicalResourceKey } = require('@atomicloud/diene.auth-engine');
```

To build the full resource tree, onboarding, or deferred handoff, start from
`createResourceTree(...)`, `createOnboardSync(...)`, and `initiateHandoff(...)`;
the standard above has the wiring.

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
