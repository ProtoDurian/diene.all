#!/usr/bin/env bash
# changed-packages.sh <command...>   gives the command the Go packages that a commit changes and every package that imports them, directly or through others.
# Direct users are not enough: that a function prints like printf is known two imports further on. Whenever this is not sure, the command gets ./...
# pre-commit puts unstaged changes aside before a hook starts, so the files on disk are what the commit holds.
set -euo pipefail

[ "$#" -lt 1 ] && echo "❌ usage: changed-packages.sh <command...>" >&2 && exit 2
command=("$@")
whole() {
  echo "changed-packages: every package: $1" >&2
  exec "${command[@]}" ./...
}

# Git sets GIT_INDEX_FILE only while it commits. CI looks at everything.
[ -n "${CI:-}" ] && whole 'this is CI'
[ -z "${GIT_INDEX_FILE:-}" ] && whole 'this is not a commit'
module="$(go list -m)" || whole 'the module has no name'
[[ -e go.work || ${module} == *$'\n'* ]] && whole 'there is a Go workspace'
[[ "$(<go.mod)" =~ '=>'[[:space:]]*[\"\`]?[./] ]] && whole 'go.mod takes a module from a folder'
# Then the way from one package to the next can lead through that dependency.
[[ -e go.sum && $'\n'"$(<go.sum)" == *$'\n'"${module} v"* ]] && whole 'a dependency uses this module'
# ./... leaves out a folder with a go.mod of its own, so an import in there does not count.
modules="$(git ls-files --cached --others -z -- '*/go.mod' | tr '\0' '\n')" || whole 'git ls-files failed'
other=()
while IFS= read -r file; do
  [ -n "${file}" ] && other+=("${file%/go.mod}")
done <<<"${modules}"

declare -A seen=()
found=()
level=()
reach() { # <Go file>   its folder is a package to look at
  local dir folder
  [[ $1 =~ ^[[:alnum:]_./~+-]+$ && ! $1 =~ (^|/)([._]|vendor/|testdata/) ]] || whole "$1 belongs to no package of ./..."
  dir="$(dirname "$1")"
  for folder in "${other[@]}"; do
    [[ ${dir}/ == "${folder}/"* ]] && whole "$1 belongs to another module"
  done
  [ -n "${seen[${dir}]:-}" ] && return
  seen[${dir}]=1
  found+=("${dir}")
  level+=("${dir}")
}

staged="$(git diff --cached --name-only --no-renames --no-ext-diff -z | tr '\0' '\n')" || whole 'git diff failed'
while IFS= read -r file; do
  if [[ ${file} == *.go ]]; then
    reach "${file}"
  # Text cannot change what the linter finds, unless a deleted file was embedded.
  elif [[ ! ${file} =~ \.md$|^(docs|infra|probes|tasks|\.claude|\.github)/ || ${file} == */go.mod || ! -e ${file} ]]; then
    whole "${file:-nothing} changed"
  fi
done <<<"${staged}"

# One round for each level of imports. The text search finds an import in every file, whatever its build tags are.
while [ "${#level[@]}" -gt 0 ]; do
  [ "${#found[@]}" -gt 1000 ] && whole 'more than 1000 packages are reached'
  imports=()
  for dir in "${level[@]}"; do
    path="${module}/${dir}"
    imports+=(-e "\"${path%/.}\"" -e "\`${path%/.}\`")
  done
  level=()
  none=0
  files="$(git grep --untracked --no-exclude-standard --no-color -zlF "${imports[@]}" -- '*.go' ':(exclude).*' "${other[@]/#/:(exclude,literal)}" | tr '\0' '\n')" || none=$?
  [ "${none}" -gt 1 ] && whole 'git grep failed'
  while IFS= read -r file; do
    [ -n "${file}" ] && reach "${file}"
  done <<<"${files}"
done

packages=()
for dir in "${found[@]}"; do
  # A folder without Go files is a deleted package: its importers tell.
  compgen -G "${dir}/*.go" >/dev/null && packages+=("./${dir}")
done
[ "${#packages[@]}" -eq 0 ] && whole 'only deleted packages'
# ./... leaves out a folder whose files all have a build tag that is not set; by name it is an error.
go list -find "${packages[@]}" >/dev/null 2>&1 || whole 'Go cannot build one of the folders by its name'

echo "changed-packages: ${#packages[@]} packages: ${packages[*]}" >&2
exec "${command[@]}" "${packages[@]}"
