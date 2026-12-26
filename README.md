# @atomicloud/diene.result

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

## Result and Option

`@atomicloud/diene.result` provides async-native `Result<T, E>` and `Option<T>`
interfaces, their concrete `KResult`/`KOption` implementations, and factories.
It ships as dual **ESM + CommonJS** with bundled type declarations, plus a
framework-free `/test-helper` subpath and a usage skill.

See the [npm release runbook](https://github.com/AtomiCloud/diene.bun-result/blob/main/docs/developer/npm-release.md)
for tag publishing, API-key rotation, retry behavior, and the deliberate
no-provenance policy.

[![npm version](https://img.shields.io/npm/v/@atomicloud/diene.result)](https://www.npmjs.com/package/@atomicloud/diene.result)
[![npm downloads](https://img.shields.io/npm/dm/@atomicloud/diene.result)](https://www.npmjs.com/package/@atomicloud/diene.result)
[![CI](https://github.com/AtomiCloud/diene.bun-result/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.bun-result/actions/workflows/ci.yaml)

### Installation

```bash
bun add @atomicloud/diene.result
# or
npm install @atomicloud/diene.result
```

The package has no runtime dependencies.

### Usage

Results and Options support asynchronous transformations. Use `unwrapOr` to
supply a fallback without throwing for an error variant.

```ts
import { Ok, Opt } from '@atomicloud/diene.result';

const doubled = await Ok<number, string>(21)
  .map(value => value * 2)
  .unwrapOr(0); // 42

const present = await Opt.fromNative('configured').isSome(); // true
const absent = await Opt.fromNative<string>(undefined).isNone(); // true
```

This example matches `Result transforms — should map only Ok and mapErr only Err with async-aware mappers` in
[the test suite](https://github.com/AtomiCloud/diene.bun-result/blob/main/tests/unit/result.test.ts).

Assert variants in consumer suites through `@atomicloud/diene.result/test-helper`
(`expectOk`, `expectErr`, `expectSome`, `expectNone`). Read the
[Result and Option standard](https://github.com/AtomiCloud/diene.bun-result/blob/main/docs/standards/result/index.md) for the full API.

Option construction matches `Option construction and serialization` in
[the Option tests](https://github.com/AtomiCloud/diene.bun-result/blob/main/tests/unit/option.test.ts).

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
