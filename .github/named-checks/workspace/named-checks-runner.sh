#!/usr/bin/env bash
# The named checks run on GitHub's machine only in the public template repository, where it is free: a private copy must not pay.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

free="github.repository == 'ProtoDurian/diene.all' && github.event.repository.visibility == 'public' && 'ubuntu-26.04'"

# every job of the file: exactly this condition, and nothing but nscloud labels behind it
rule() {
  local rows row labels
  rows="$(yq -o=json -I=0 '.jobs[] | .["runs-on"]' "$1")" && [[ -n ${rows} ]] || return 1
  while IFS= read -r row; do
    row="$(jq -r 'strings | gsub("\\s+"; " ")' <<<"${row}")"
    [[ ${row} == "\${{ ${free} || fromJSON('"*"') }}" ]] || return 1
    labels="${row#"\${{ ${free} || fromJSON('"}"
    jq -e 'type == "array" and length > 0 and all(.[]; type == "string" and startswith("nscloud-"))' <<<"${labels%"') }}"}" >/dev/null 2>&1 || return 1
  done <<<"${rows}"
}

file=.github/workflows/⚡reusable-named-checks.yaml
rule "${file}" || { echo "❌ ${file}: a job may use GitHub's machine outside the public template repository" >&2 && exit 1; }

failed=0
planted() { # <name> <sed edit>
  sed -E "$2" "${file}" >"${work}/planted.yaml"
  if cmp -s "${file}" "${work}/planted.yaml"; then
    echo "❌ planted '$1' changed nothing" >&2
    failed=1
  elif rule "${work}/planted.yaml"; then
    echo "❌ planted '$1' stayed green" >&2
    failed=1
  else
    echo "✅ planted '$1' is red"
  fi
}
planted 'any repository' "s/github\.repository == '[^']*' && //"
planted 'another repository' "s/ProtoDurian\/diene\.all/ProtoDurian\/other/"
planted 'also when private' "s/ && github\.event\.repository\.visibility == 'public'//"
planted 'or instead of and' "s/ && github\.event/ || github.event/"
planted 'GitHub machine everywhere else' 's/\["nscloud-ubuntu[^"]*"/["ubuntu-26.04"/'
planted 'no other machine' "s/fromJSON\('.*'\)/'ubuntu-26.04'/"
planted 'always the GitHub machine' '/^    runs-on: >-$/{N;N;s/.*/    runs-on: ubuntu-26.04/}'
[[ ${failed} -eq 0 ]] || exit 1

echo "✅ named-checks-runner: GitHub's machine only in the public template repository, nscloud everywhere else"
