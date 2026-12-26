#!/usr/bin/env bash
# bun-round.sh [STATEMENTS=20000] [UNCOVERED=1]
# Does Bun's own coverage gate (coverageThreshold = 1.0, the gate of every Bun template: bunfig.unit.toml) let one
# uncovered statement through in a big file? A made-up project in RAM: STATEMENTS functions of one statement each,
# the tests call all but UNCOVERED of them. Prints Bun's coverage line for the file and the exit code of bun test.
# This is a try, not a row: it says how the tool compares, not how long anything takes.
set -uo pipefail
n="${1:-20000}"; skip="${2:-1}"
d=${TMPDIR:-/tmp}/bunround-$n-$skip
rm -rf "$d"
mkdir -p "$d/src/lib" "$d/tests/unit"
{
  for ((i = 1; i <= n; i++)); do printf 'export const f%s = () => %s;\n' "$i" "$i"; done
} >"$d/src/lib/gen.ts"
{
  printf "import * as gen from '../../src/lib/gen';\n\ntest('all but %s', () => {\n  for (const name of Object.keys(gen)) {\n" "$skip"
  for ((i = 1; i <= skip; i++)); do printf "    if (name === 'f%s') continue;\n" "$i"; done
  printf '    gen[name]();\n  }\n});\n'
} >"$d/tests/unit/all.test.ts"
printf '[test]\nroot = "tests/unit"\ncoverageReporter = ["text"]\ncoverageDir = "reports/unit"\ncoverageSkipTestFiles = true\ncoverageThreshold = 1.0\n' >"$d/bunfig.unit.toml"
cd "$d" || exit 1
echo "bun $("$1" --version 2>/dev/null || bun --version): $n statements, $skip uncovered, coverageThreshold = 1.0"
bun test --config=bunfig.unit.toml --coverage >"$d/out.txt" 2>&1
rc=$?
grep -E 'gen\.ts|All files|File .*% lines|error:|Ran ' "$d/out.txt" | head -6 | cut -c1-160
echo "bun test exit code: $rc"
