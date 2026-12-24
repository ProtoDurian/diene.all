#!/usr/bin/env bash
set -euo pipefail

# The one place nextjs-frontend is allowed to differ from bun-base on the type checker.
#
# bun-base type-checks with TypeScript 7 (decided 24 Dec 2026 with Kirin's order to switch the Bun
# template). nextjs-frontend stays on TypeScript 6 because `next build` reads the tsconfig path
# aliases through the TypeScript JavaScript compiler library, which TypeScript 7 does not ship: with
# 7.0.2 and Next 15.3.4 the build fails on every `@/...` import (measured 24 Dec 2026, TypeScript
# 6.0.3 builds). The type-check hook cannot replace this, because the library is used to resolve
# imports, not only to check types. A merge-down from bun-base must therefore never bring 7 in.
#
# Exception, exact: devDependencies.typescript is `6.0.3` (no range, no alias, no override) and the
# parsed bun.lock agrees: the root workspace declares the same pin, the resolved entry is 6.0.3, and
# no TypeScript of version 7 or higher is in the lock (nested older copies stay as they are).
#
# This exception ends when a Next.js version whose `next build` passes with TypeScript 7 is in use.
# Then delete this file and let nextjs-frontend follow bun-base again.

tree="$(git write-tree)"
export TREE="${tree}"

# shellcheck disable=SC2016  # the JavaScript is meant to stay literal
bun --eval '
const { spawnSync } = require("node:child_process");
const show = (path) => {
  const r = spawnSync("git", ["show", `${process.env.TREE}:${path}`], { encoding: "utf8", maxBuffer: 1 << 28 });
  if (r.status !== 0) throw new Error(`cannot read ${path} from the index tree`);
  return r.stdout;
};
const PIN = "6.0.3";
const problems = [];
const fail = (message) => problems.push(message);

const pkg = JSON.parse(show("package.json"));
// bun.lock is JSONC: comments and trailing commas are not values.
const lock = Bun.JSONC.parse(show("bun.lock"));
const root = lock?.workspaces?.[""];
if (!root || !lock.packages) throw new Error("bun.lock has no root workspace or no packages");

const sections = ["dependencies", "devDependencies", "peerDependencies", "optionalDependencies"];
const declared = (manifest, name) => sections.filter((s) => manifest[s] && Object.hasOwn(manifest[s], name));

// package.json: the exact pin in devDependencies only, by exact dependency name.
if (pkg.devDependencies?.typescript !== PIN) fail(`package.json devDependencies.typescript must be exactly ${PIN}, found ${JSON.stringify(pkg.devDependencies?.typescript ?? null)}`);
const extra = declared(pkg, "typescript").filter((s) => s !== "devDependencies");
if (extra.length > 0) fail(`package.json declares typescript also in ${extra.join(", ")}`);
for (const field of ["overrides", "resolutions"]) {
  if (pkg[field] && JSON.stringify(pkg[field]).includes("\"typescript\"")) fail(`package.json ${field} names typescript`);
}
for (const key of Object.keys(pkg.patchedDependencies ?? {})) if (key === "typescript" || key.startsWith("typescript@")) fail(`package.json patches ${key}`);
// Real npm aliases only: a dependency whose value is npm:typescript@..., whatever its name.
for (const section of sections) {
  for (const [name, range] of Object.entries(pkg[section] ?? {})) {
    if (typeof range === "string" && /^npm:typescript(@|$)/.test(range)) fail(`package.json ${section}.${name} is an alias of typescript: ${range}`);
  }
}

// bun.lock: root workspace and packages table, read together.
for (const section of sections) {
  if (section !== "devDependencies" && root[section] && Object.hasOwn(root[section], "typescript")) fail(`bun.lock root workspace declares typescript in ${section}`);
}
if (root.devDependencies?.typescript !== PIN) fail(`bun.lock root workspace devDependencies.typescript must be ${PIN}, found ${JSON.stringify(root.devDependencies?.typescript ?? null)}`);
for (const section of sections) {
  const left = JSON.stringify(Object.entries(pkg[section] ?? {}).sort());
  const right = JSON.stringify(Object.entries(root[section] ?? {}).sort());
  if (left !== right) fail(`bun.lock root workspace ${section} differs from package.json: the lock is stale`);
}
if (lock.packages.typescript?.[0] !== `typescript@${PIN}`) fail(`bun.lock must resolve typescript to ${PIN}, found ${JSON.stringify(lock.packages.typescript?.[0] ?? null)}`);
for (const [key, entry] of Object.entries(lock.packages)) {
  const resolved = String(entry?.[0] ?? "");
  const match = /^typescript@(\d+)\./.exec(resolved);
  if (match && Number(match[1]) >= 7) fail(`bun.lock entry ${key} holds ${resolved}; nextjs-frontend stays below 7`);
  if (key.startsWith("@typescript/typescript-") || resolved.startsWith("@typescript/typescript-")) fail(`bun.lock holds the TypeScript 7 platform package ${key}`);
}

// The reason must still be true; while it is not, this exception is removed, not carried.
const NEXT_RANGE = /^[~^]?15(\.|$)/;
const next = pkg.dependencies?.next;
if (!next) fail("next is not a dependency; the reason for this exception is gone, delete it and follow bun-base");
else if (!NEXT_RANGE.test(next)) fail(`next is requested as ${next}, no longer 15.x; re-run next build with TypeScript 7 and delete this exception on purpose if it passes`);
if (next && root.dependencies?.next !== next) fail("bun.lock root workspace does not declare the same next range as package.json");
if (!/^next@15\./.test(String(lock.packages.next?.[0] ?? ""))) fail(`bun.lock resolves next to ${JSON.stringify(lock.packages.next?.[0] ?? null)}, not 15.x`);

if (problems.length > 0) {
  for (const p of problems) console.error(`❌ ${p}`);
  process.exit(1);
}
console.log(`✅ typescript-exception: TypeScript ${PIN} only, next 15.x still the reason`);
'
