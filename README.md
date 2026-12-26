# @atomicloud/diene.api-engine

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

<!-- ### api-engine -->
<!-- #### source: api-engine -->

## API engine package

`@atomicloud/diene.api-engine` turns generated Kiota TypeScript SDKs into an
immutable multi-backend client tree whose calls always return
`Result<T, Problem>`. It ships ESM, CommonJS, declarations, and a
`@atomicloud/diene.api-engine/test-helper` subpath.

[![npm version](https://img.shields.io/npm/v/@atomicloud/diene.api-engine)](https://www.npmjs.com/package/@atomicloud/diene.api-engine)
[![npm downloads](https://img.shields.io/npm/dm/@atomicloud/diene.api-engine)](https://www.npmjs.com/package/@atomicloud/diene.api-engine)
[![CI](https://github.com/AtomiCloud/diene.bun-api-engine/actions/workflows/ci.yaml/badge.svg)](https://github.com/AtomiCloud/diene.bun-api-engine/actions/workflows/ci.yaml)

### Installation

```bash
bun add @atomicloud/diene.api-engine
# or
npm install @atomicloud/diene.api-engine
```

### Usage

This self-contained example uses `/test-helper` to exercise registration,
client resolution, and Result reconciliation without network calls. In an
application, call `registerApiProblems(problemRegistry)` on its existing
registry and provide the complete binding list to `createApiEngine`.

```ts
import { createApiEngine } from '@atomicloud/diene.api-engine';
import {
  canonicalTestResource,
  createApiTestProblems,
  createScriptedKiotaClient,
  fakeAuthed,
} from '@atomicloud/diene.api-engine/test-helper';

const { problems } = await createApiTestProblems();
const coordinate = { landscape: 'local', platform: 'platform', service: 'orders', module: 'public' };
const resource = { landscape: 'local', platform: 'platform', service: 'orders', resourceName: 'api' };
const resourceKey = await canonicalTestResource(resource);
const scripted = createScriptedKiotaClient({ root: [{ kind: 'return', value: { id: 7 } }] });
const engine = createApiEngine({
  problems,
  bindings: [
    {
      coordinate,
      resource,
      baseUrl: 'https://orders.local.test/api',
      auth: fakeAuthed({ [resourceKey]: 'orders-token' }),
      createClient: () => scripted.client,
    },
  ],
});
const response = await engine
  .andThen(tree => tree.resolve<typeof scripted.client>(coordinate))
  .andThen(client => client.root())
  .serial();
// ['ok', { id: 7 }]
```

This example matches `SDK result reconciliation — returns typed/direct success as Ok` in
[the test suite](https://github.com/AtomiCloud/diene.bun-api-engine/blob/main/tests/unit/api-engine.test.ts).

Each backend has a config-derived base URL, an auth-engine resource key, and
its own `IAuthStateRetriever`. Tokens are selected by canonical resource key.
Only opaque failures without an HTTP status receive a second attempt; an
injected rescue callback can run after both attempts. See
[the domain contract](https://github.com/AtomiCloud/diene.bun-api-engine/blob/main/docs/domain/README.md) for auth flow and retry rules.
