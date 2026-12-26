# @atomicloud/diene.frontend-utils

Diene's reproducible development environment is managed by Nix. Run `direnv allow` once, then use `task` tasks from the loaded shell.

<!-- ### workspace -->
<!-- #### source: workspace -->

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

<!-- ### bun-base -->
<!-- #### source: bun-base -->

## Bun foundation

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

<!-- ### bun-lib -->
<!-- #### source: bun-lib -->

## Frontend utilities

`@atomicloud/diene.frontend-utils` is the portable, SSR-safe frontend spine for
AtomiCloud applications. It ships dual **ESM + CommonJS** entrypoints with
bundled declarations. Core mechanisms are React-free; thin React bindings are
explicit subpaths.

See the [frontend-utils standard](https://github.com/AtomiCloud/diene.bun-frontend-utils/blob/main/docs/standards/frontend-utils/index.md) and
[npm release runbook](https://github.com/AtomiCloud/diene.bun-frontend-utils/blob/main/docs/developer/npm-release.md).

[![npm version](https://img.shields.io/npm/v/@atomicloud/diene.frontend-utils)](https://www.npmjs.com/package/@atomicloud/diene.frontend-utils)
[![CI](https://github.com/AtomiCloud/diene.bun-frontend-utils/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.bun-frontend-utils/actions/workflows/ci.yaml)

### Installation

```bash
bun add @atomicloud/diene.frontend-utils
# or
npm install @atomicloud/diene.frontend-utils
```

### Usage

Supply the landscape explicitly from the host. The module registry returns
Results and keeps module construction separate from lookup.

```ts
import { landscape } from '@atomicloud/diene.frontend-utils/landscape';
import { createModuleRegistry, defineModule } from '@atomicloud/diene.frontend-utils/module';

const active = landscape({ source: 'binding', value: 'lapras' }); // 'lapras'
const modules = createModuleRegistry();
const definition = defineModule({ id: 'profile.card', create: (value: number) => value * 2 });
const registered = await modules.register(definition, 21).unwrap(); // 42
const resolved = await modules.resolve<number>('profile.card').unwrap(); // 42
```

This example matches `module contract and registry — registers and resolves without exposing a container` in
[the test suite](https://github.com/AtomiCloud/diene.bun-frontend-utils/blob/main/tests/unit/module.test.ts).

Landscape validation matches `landscape accessor` in
[the landscape tests](https://github.com/AtomiCloud/diene.bun-frontend-utils/blob/main/tests/unit/landscape.test.ts).
