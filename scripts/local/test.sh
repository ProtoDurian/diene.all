#!/usr/bin/env bash
set -euo pipefail

tier="${1:-}"

cd "$(git rev-parse --show-toplevel)"

tiers=".config/bun-base.coverage.yaml"
[[ -n ${tier} && "$(yq ".tiers | has(\"${tier}\")" "${tiers}")" == "true" ]] || {
  echo "❌ usage: $0 <$(yq '.tiers | keys | join("|")' "${tiers}")> [bun test args]" >&2
  exit 2
}
tests="$(yq ".tiers.${tier}.tests // \"\"" "${tiers}")"
[[ -z ${tests} ]] && echo "❌ ${tiers} gives tier ${tier} no tests folder" >&2 && exit 2

# Same file names bun test discovers.
if [[ -z "$(rg --files -g '*{.test,_test,.spec,_spec}.{ts,tsx,js,jsx}' "${tests}" 2>/dev/null || true)" ]]; then
  echo "✅ ${tier} tier has no test files under ${tests}; nothing to run"
  exit 0
fi
config="bunfig.${tier}.toml"
[[ -f ${config} ]] || { echo "❌ ${tier} tier has tests but no ${config}" >&2 && exit 1; }

# Bun finds the tests that import an edited or new source file. It does not see a deleted or renamed file, a setting
# or a fixture: then, and when it finds no test, every test runs. It also does not see that a test starts a source file,
# reads it as text or imports it under a computed name: when another test imports that file too, only that other test runs.
# To find the tests, Bun reads every test file and all it imports: about 0.6 GB of memory at 1M lines of code, 5.2 GB at 10M.
if [[ ${2:-} == --changed ]]; then
  changed="$(git status --porcelain --no-renames --untracked-files=all)"
  sources="$(rg -c "^( M|M |MM|A |AM|[?][?]) (src|${tests})/[^\"]+[.]tsx?$" <<<"${changed}" || true)"
  if [[ ${sources} == "$(wc -l <<<"${changed}")" ]]; then
    # Without the coverage ledger, which imports the whole source.
    mkdir -p reports
    rg -v '^preload = \["[./a-z]+/(unit|int)-ledger[.]ts"\]$' "${config}" >"reports/${config}"
    bun test --config="reports/${config}" "${@:2}" 2>&1 | tee reports/changed.log
    rg -q 'Ran [1-9][0-9]* tests?' reports/changed.log && exit 0
  fi
  echo "🧪 Every ${tier} test runs: Bun cannot tell which ones the change needs"
  set -- "${tier}" "${@:3}"
fi

bun test --config="${config}" "${@:2}"
