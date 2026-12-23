#!/usr/bin/env bash
set -euo pipefail

# The guard allows the .NET files by name. Any other new file must still be refused, near misses first.
guard="$(dirname "$0")/merge-down-exactness.sh"
index="$(mktemp)"
trap 'rm -f "${index}"' EXIT
export GIT_INDEX_FILE="${index}"
failed=0

# Adds one empty file to a copy of HEAD's index, never to the real one, and shows what the guard says about it.
refused() {
  git read-tree HEAD
  git update-index --add --cacheinfo "100644,$(git hash-object -w --stdin </dev/null),$1"
  said="$("${guard}" 2>&1 || true)"
  grep -Fxq "❌ added outside the .NET toolchain: $1" <<<"${said}"
}

if refused "Directory.Build.rsp"; then
  echo "❌ Directory.Build.rsp is a .NET file and must be allowed" >&2
  failed=1
fi

for path in Directory.Build.rsp2 Directory.Build.rsp.bak Directory-Build.rsp Directory.Packages.rsp Directory.Build.targets MSBuild.rsp App/Directory.Build.rsp x.rsp; do
  if ! refused "${path}"; then
    echo "❌ ${path} is not on the list and must be refused" >&2
    failed=1
  fi
done

if [[ ${failed} -ne 0 ]]; then
  exit 1
fi

echo "✅ merge-down-exactness-test: Directory.Build.rsp is allowed, 8 files close to it are refused"
