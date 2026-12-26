#!/usr/bin/env bash
set -euo pipefail

# The node-owned consumer fixture: a throwaway package that `bun add`s the
# library, then proves `import`, `require()` and the TypeScript types of both
# conditions resolve. With no argument it consumes this tree's packed tarball;
# pass a registry spec (e.g. @atomicloud/diene.auth-engine@1.0.0) to consume a real
# publish instead.

root_dir="$(git rev-parse --show-toplevel)"
cd "${root_dir}"

spec="${1:-}"
if [[ -z ${spec} ]]; then
  [[ ! -f pkg.tgz ]] && echo "❌ pkg.tgz is missing; pack the library first" >&2 && exit 1
  spec="${root_dir}/pkg.tgz"
fi
name="$(jq -r .name package.json)"
tsc="${root_dir}/node_modules/.bin/tsc"
[[ ! -x ${tsc} ]] && echo "❌ ${tsc} is missing; install dependencies first" >&2 && exit 1

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

cat >"${work}/package.json" <<JSON
{ "name": "auth-engine-consumer-fixture", "private": true, "version": "0.0.0" }
JSON
# The public types reference pino's, which need Node's: give the fixture the repo's pinned @types/node.
cat >"${work}/tsconfig.json" <<JSON
{
  "compilerOptions": {
    "module": "nodenext",
    "moduleResolution": "nodenext",
    "strict": true,
    "noEmit": true,
    "types": ["node"],
    "typeRoots": ["${root_dir}/node_modules/@types"]
  },
  "include": ["*.mts", "*.cts"]
}
JSON
cat >"${work}/esm.mjs" <<JS
import { DEFAULT_HANDOFF_MOUNT, initiateHandoff } from '${name}';
import * as helper from '${name}/test-helper';
if (DEFAULT_HANDOFF_MOUNT !== '/app-handoff') throw new Error('ESM import returned the wrong handoff mount');
if (typeof initiateHandoff !== 'function') throw new Error('ESM import has no initiateHandoff');
if (typeof helper !== 'object') throw new Error('ESM /test-helper did not load');
JS
cat >"${work}/cjs.cjs" <<JS
const { DEFAULT_HANDOFF_MOUNT, initiateHandoff } = require('${name}');
const helper = require('${name}/test-helper');
if (DEFAULT_HANDOFF_MOUNT !== '/app-handoff') throw new Error('CJS require returned the wrong handoff mount');
if (typeof initiateHandoff !== 'function') throw new Error('CJS require has no initiateHandoff');
if (typeof helper !== 'object') throw new Error('CJS /test-helper did not load');
JS
cat >"${work}/types-esm.mts" <<TS
import { DEFAULT_HANDOFF_MOUNT, initiateHandoff } from '${name}';
const mount: string = DEFAULT_HANDOFF_MOUNT;
export { initiateHandoff, mount };
TS
cat >"${work}/types-cjs.cts" <<TS
import { DEFAULT_HANDOFF_MOUNT, initiateHandoff } from '${name}';
const mount: string = DEFAULT_HANDOFF_MOUNT;
export { initiateHandoff, mount };
TS

echo "📥 bun add ${spec}..."
(cd "${work}" && bun add --no-progress "${spec}")

echo "🔎 import, require() and types..."
(cd "${work}" && node esm.mjs && node cjs.cjs && "${tsc}" -p tsconfig.json)

echo "✅ consumer fixture: ${spec} installs; import, require() and both type conditions resolve"
