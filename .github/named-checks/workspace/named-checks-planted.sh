#!/usr/bin/env bash
# Planted pull requests and pushes for scripts/ci/named-checks.sh: whose checks run, and when a name without checks is red.
set -euo pipefail

runner="$(git rev-parse --show-toplevel)/scripts/ci/named-checks.sh"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
export HOME="${work}" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE NAMED_CHECKS_NODE GITHUB_REPOSITORY GITHUB_HEAD_REF GITHUB_BASE_REF GITHUB_REF_NAME

git init -q -b main "${work}/repo"
cd "${work}/repo"
git config user.name planted
git config user.email planted@example.invalid

check() { # <branch> <what it demands of the file state>
  mkdir -p ".github/named-checks/$1"
  printf '#!/usr/bin/env bash\ngrep -qx "%s" state\n' "$2" >".github/named-checks/$1/state-is-$2.sh"
  chmod +x ".github/named-checks/$1/state-is-$2.sh"
}

git commit -q --allow-empty -m empty
git branch bare
check parent good
check child good
printf '#!/usr/bin/env bash\n' >.github/named-checks/child/second.sh
chmod +x .github/named-checks/child/second.sh
check lib/go/one good
check other bad
mkdir -p .github/named-checks/quiet
echo 'a tool, no template' >.github/named-checks/quiet/none.txt
echo good >state
git add -A
git commit -q -m base
for branch in child other quiet nameless lib/go/one; do git branch "${branch}"; done

failed=0
expect() { # <green|red> <text in the output> <name> <variables of the event...>
  local wanted="$1" text="$2" name="$3" got=green out
  shift 3
  out="$(env "$@" bash "${runner}" 2>&1)" || got=red
  if [[ ${got} == "${wanted}" && ${out} == *"${text}"* ]]; then
    echo "✅ planted '${name}': ${got}"
  else
    echo "❌ planted '${name}': ${got}, wanted: ${wanted} with '${text}'" >&2
    printf '%s\n' "${out}" >&2
    failed=1
  fi
}
pull() { # <base> <head> <command that changes something...>   leaves the merge result checked out, as GitHub does
  local base="$1" head="$2"
  shift 2
  git checkout -q -B work "${base}"
  "$@"
  git add -A
  git commit -q --allow-empty -m "${head}"
  git checkout -q --detach "${base}"
  git merge -q --no-ff -m merge work
}
state() { echo "$1" >state; }

pull child work state good
expect green 'named checks for child: 2 passed' 'healthy pull request' GITHUB_BASE_REF=child GITHUB_HEAD_REF=work GITHUB_REF_NAME=1/merge
pull child work state bad
expect red 'named checks for child: 1 passed, 1 failed' 'fault in a pull request' GITHUB_BASE_REF=child GITHUB_HEAD_REF=work GITHUB_REF_NAME=1/merge
expect red 'named checks for child' 'fault, from a branch named like another template' GITHUB_BASE_REF=child GITHUB_HEAD_REF=other GITHUB_REF_NAME=1/merge
pull lib/go/one work state bad
expect red 'named checks for lib/go/one' 'fault, a name with slashes' GITHUB_BASE_REF=lib/go/one GITHUB_HEAD_REF=work GITHUB_REF_NAME=1/merge
pull child work git rm -rq .github/named-checks/child
expect red 'named checks for child: 0 passed, 2 failed' 'all checks of the base are deleted' GITHUB_BASE_REF=child GITHUB_HEAD_REF=work GITHUB_REF_NAME=1/merge
lose() { # <command...>   a fault, and the one check that finds it no longer runs
  state bad
  (cd .github/named-checks/child && "$@")
}
for way in 'rm state-is-good.sh' 'ln -sf second.sh state-is-good.sh' 'mv state-is-good.sh second.txt'; do
  read -ra command <<<"${way}"
  pull child work lose "${command[@]}"
  expect red 'state-is-good.sh is a check of the base branch' "one check of the base is lost: ${way}" GITHUB_BASE_REF=child GITHUB_HEAD_REF=work GITHUB_REF_NAME=1/merge
done
silence() { git rm -rq .github/named-checks/child && mkdir -p .github/named-checks/child && echo no >.github/named-checks/child/none.txt; }
pull child work silence
expect red 'named checks for child: 0 passed, 2 failed' 'all checks of the base become none.txt' GITHUB_BASE_REF=child GITHUB_HEAD_REF=work GITHUB_REF_NAME=1/merge
pull nameless work state good
expect red "no named checks for 'nameless'" 'a base without checks of its own' GITHUB_BASE_REF=nameless GITHUB_HEAD_REF=child GITHUB_REF_NAME=1/merge
pull quiet work state good
expect green '0 checked: quiet declares none: a tool, no template' 'a base that declares none' GITHUB_BASE_REF=quiet GITHUB_HEAD_REF=work GITHUB_REF_NAME=1/merge
pull bare work state good
expect green '0 checked: bare has no named checks at all' 'a base without any named checks' GITHUB_BASE_REF=bare GITHUB_HEAD_REF=work GITHUB_REF_NAME=1/merge

git checkout -q -f child
state bad
git commit -q -am fault
expect red 'named checks for child: 1 passed, 1 failed' 'fault in a push' GITHUB_REF_NAME=child
expect red "no named checks for 'chidl'" 'push of a branch that is no template' GITHUB_REF_NAME=chidl

[[ ${failed} -eq 0 ]] || exit 1
echo '✅ named-checks: a pull request is checked as its base, a push as itself, and a name without checks is red'
