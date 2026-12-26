#!/usr/bin/env bash
# in-git.sh <file> <command...>   runs the command that makes a file; red when Git does not know that file, because it was deleted or never added.
# pre-commit itself only sees a file that changed.
set -euo pipefail

file="$1"
shift
"$@"
if [ -n "$(git ls-files --others -- "${file}")" ] || [ ! -e "${file}" ]; then
  echo "❌ ${file} is generated, but not in Git: add it" >&2
  exit 1
fi
