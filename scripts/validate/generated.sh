#!/usr/bin/env bash
set -euo pipefail

mode="${1:-}"
[ "${mode}" != "sdk" ] && [ "${mode}" != "translations" ] && [ "${mode}" != "config" ] && echo "❌ mode must be sdk, translations, or config" >&2 && exit 1

# A diff does not show a file that Git does not know: a generated file that was deleted or never added.
fresh() { # <paths...>
  local untracked
  untracked="$(git ls-files --others --exclude-standard -- "$@")"
  [ -n "${untracked}" ] && echo "generated, but not in Git: ${untracked}" >&2 && return 1
  git diff --exit-code -- "$@"
}

if [ "${mode}" = "sdk" ]; then
  ./scripts/local/generate-sdk.sh
  fresh lib/generated/service || {
    echo "❌ generated OA3 client is stale" >&2
    exit 1
  }
elif [ "${mode}" = "translations" ]; then
  ./scripts/local/generate-translations.sh
  fresh ':(glob)lib/i18n/*.g.dart' || {
    echo "❌ generated Slang translations are stale" >&2
    exit 1
  }
else
  tmp="$(mktemp)"
  expected="$(mktemp)"
  actual="$(mktemp)"
  trap 'rm -f "${tmp}" "${expected}" "${actual}"' EXIT
  bun tool/generate-config-schema.ts >"${tmp}"
  jq -S . "${tmp}" >"${expected}"
  jq -S . config/schema.json >"${actual}"
  cmp -s "${expected}" "${actual}" || {
    echo "❌ config/schema.json is stale" >&2
    exit 1
  }
fi

echo "✅ ${mode} generated output is fresh"
