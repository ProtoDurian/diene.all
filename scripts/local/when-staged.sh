#!/usr/bin/env bash
# when-staged.sh <pattern> <command...>   starts a check of the whole project only when the commit touches a file of its kind.
# pre-commit hands on no deleted file, so a pattern in the hook itself misses a commit that only deletes. Git names them, and both names of a renamed file.
set -euo pipefail

[ "$#" -lt 2 ] && echo "❌ usage: when-staged.sh <pattern> <command...>" >&2 && exit 2
pattern="$1"
shift

# pre-commit reads a pattern as Python does, grep does not: \d or (?:a|b) would only find nothing.
if [[ ${pattern} == *'(?'* || ${pattern} =~ \\[[:alnum:]] ]]; then
  echo "❌ when-staged.sh: '${pattern}': write it without (? and without a backslash before a letter or digit" >&2
  exit 2
fi
valid=0
grep -qE -- "${pattern}" </dev/null 2>/dev/null || valid=$?
[ "${valid}" -gt 1 ] && echo "❌ when-staged.sh: '${pattern}' is no pattern" >&2 && exit 2

# Git sets GIT_INDEX_FILE only while it commits. Every other run (CI, pre-commit run --all-files) always checks.
if [ -n "${GIT_INDEX_FILE:-}" ]; then
  staged="$(git diff --cached --name-only --no-renames --no-ext-diff -z | tr '\0' '\n')"
  found=0
  grep -qE -- "${pattern}" <<<"${staged}" || found=$?
  [ "${found}" -gt 1 ] && echo '❌ when-staged.sh: grep failed' >&2 && exit 2
  [ "${found}" -eq 1 ] && exit 0
fi

exec "$@"
