---
id: bun-baseline
title: Bun Baseline
---

# Bun Baseline

`bun-base` is the Bun and TypeScript foundation inherited by the Bun sample
family. This page documents only language-layer behavior; general engineering
rules remain in `docs/standards/`.

## Local commands

- `task setup` installs the locked Bun dependencies after synchronizing vendored
  package skills.
- `task lint` runs every generated pre-commit hook.
- `task test`, `task test:unit`, and `task test:int` run the test tiers without
  coverage through `scripts/local/test.sh <tier>`.
- `task test:coverage`, `task test:unit:coverage`, and
  `task test:int:coverage` write scoped LCOV artifacts.
- `task test:unit:changed` runs only the unit tests that import an uncommitted
  source change, without coverage. It is quick feedback, no gate: CI and
  `task test` run every test. It runs every unit test too after a deleted or
  renamed file, after a change outside `src` and `tests/unit`, and when no test
  imports the change. It misses a test that starts a source file, reads it as
  text or imports it under a computed name, when another test imports that file.
- `task test:unit:watch` watches the unit tier.
- `task build` bundles `src/index.ts` to `dist/index.js`.
- `task deadcode` runs the two non-blocking LLM Knip views.
- `task run -- <args>` executes the source entry point.
- `task preview -- <args>` rebuilds and executes the bundled artifact.
- `task docker:build` and `task docker:run` build and run the Bun image.
- `task helm:lint` and `task helm:template` retain the inherited Helm axis.

Each tier task is a one-line call to `scripts/local/test.sh`, and `task clean`
is one `rm -rf` of `dist`, `coverage`, `reports` and `node_modules`.

There is no `task dev`, `task up`, or `task down` surface in this base. Hot reload
belongs to runnable descendants, and the integration tier owns its Redis
dependency through Testcontainers.

## Quality gates

treefmt runs Biome to format TS, JS and JSON in the style set in `biome.json`;
Prettier formats only Markdown and YAML. The Biome hook only lints.

TypeScript uses strict no-emit typechecking. In bun-base the compiler is the native
TypeScript 7, pinned to `7.0.2` in `package.json`, and the hook runs
`./node_modules/.bin/tsc --noEmit`. When `tsconfig.json` lists `references`, it runs
`scripts/local/typecheck.ts`, because plain `tsc` does not look into those projects.
CI and `pre-commit run --all-files` check every project, with `tsc -b --force`: without
`--force` a deleted file that another project uses stays green. A commit checks the
projects that own a staged file and every project that uses those, also through others,
as `references` says. A changed setting, script or lock file, or a file of no project,
checks every project. A commit only names what it leaves to CI: a project that uses more
than 50 others and the projects that use it, unless one of its own files changed, and a
project without `composite: true` whose `references` lead to no changed project. Give
every part `composite: true`: only then `tsc` holds it to its `references`. A type error
that is already in the last commit shows only when a commit reaches that project; CI
finds it. Each project needs an
`outDir` of its own below `reports`: `tsc -b` writes files, and a declaration file left
beside the sources answers for a deleted one. `tsconfig.json` is unchanged
from TypeScript 6 and keeps `strict: true` and the existing checks.
`noUncheckedSideEffectImports` stays on, as it is by default in TypeScript 6 and 7.
TypeScript 7 has no JavaScript compiler library, so a tool that imports `typescript`
needs its own copy of TypeScript 6. Nothing in bun-base does, and Knip does not. A
descendant that runs such a tool keeps its own exact TypeScript 6 pin, with a named
check that gives the reason and says when it ends.

Knip has four dead-code modes, none with ignore or exclude lists:

- `knip.json`: blocking hook over source and tests, so dead test code fails too.
- `knip.production.json`: blocking `--production` hook from `src/index.ts`
  that ignores test usage, so a file only tests use fails.
- `knip.llm.json`: non-blocking repository review for LLMs.
- `knip.production.llm.json`: non-blocking production review for LLMs.

## Test and coverage tiers

- `.config/bun-base.coverage.yaml` lists the tiers (`unit`, `int`), each
  with its test folder and coverage scope; `scripts/ci/test.sh <tier>` and
  `scripts/local/test.sh <tier>` read it.
  A tier with no test files passes and writes no coverage file.
- Unit tests live under `tests/unit/` and cover only `src/lib/**`.
- Integration tests live under `tests/integration/`, use Testcontainers Redis,
  and cover only `src/adapters/**`.
- Both CI entry points require an LCOV artifact, reject paths outside their
  tier ledger, and require every ledger line to be hit.
- Each tier writes its own LCOV file: `reports/unit/lcov.info` and
  `reports/integration/lcov.info`.

Tests use `bun:test`, `describe`/`it`, `// Arrange` / `// Act` / `// Assert`
blocks, and prototype `should` assertions.
Container images are version-pinned without digests.

## Build and runtime

The local build and CI build share `scripts/local/build.sh`.
The Dockerfile uses version-pinned `oven/bun` build and runtime stages,
installs from the frozen lockfile, bundles the sample, and runs as the
unprivileged `bun` user.
The sample is stateless classes wired in `src/index.ts`: the domain in
`src/lib/sample/`, pino and Redis in `src/adapters/`. It prints a composed key
by default; `REDIS_HOST` plus `REDIS_PORT` enable a Redis round trip.

The sample logs pino JSON only. Trace-context injection belongs to the
observability payload, which descendants add; this node declares no
`@atomicloud/diene.*` dependency.

## TypeScript standards

Read the TypeScript variants alongside their shared standards:

- [date/time](../standards/datetime/languages/typescript.md)
- [domain-driven design](../standards/domain-driven-design/languages/typescript.md)
- [functional practices](../standards/functional-practices/languages/typescript.md)
- [SOLID principles](../standards/solid-principles/languages/typescript.md)
- [stateless OOP and dependency injection](../standards/stateless-oop-di/languages/typescript.md)
- [testing](../standards/testing/languages/typescript.md)
- [utilities](../standards/utilities/languages/typescript.md)
- [validation](../standards/validation/languages/typescript.md)

## External service / compute cost

- Integration tests require a Docker runtime.
- Docker image builds require a Docker runtime.
- Separate CI jobs:
  - unit
  - integration
  - build
  - Docker
  - Helm

## Template maintenance boundary

Downstream templates may adapt:

- package identity
- coverage thresholds
- the Docker entry point
- badges
- the fenced illustrative `src/` plus `tests/` sample

They should not fork the inherited task, workflow, release, Nix, lint,
or standards machinery. Shared fixes land at the earliest owning branch and
merge down.
