#!/usr/bin/env bash
set -euo pipefail

# The proxy builds the module zip from the repository. It refuses a file name with a character that Go does not
# allow (an emoji, for one), and then no version of the module can be fetched. gorelease builds the same zip, so a
# bad file name is red here. The copy leaves out .git, so a working tree with changes does not get in the way.
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
while IFS= read -r -d '' file; do
  if [ -e "${file}" ]; then cp --parents "${file}" "${tmp}"; fi
done < <(git ls-files -z --cached --others --exclude-standard --deduplicate)

out="$(cd "${tmp}" && gorelease -base=none 2>&1)" || {
  echo "${out}" >&2
  echo "❌ the module zip cannot be built: a file name is not allowed in a Go module zip. Keep the folder out of the zip with a go.mod, or rename the file" >&2
  exit 1
}

echo "✅ Go module zip is accepted"
