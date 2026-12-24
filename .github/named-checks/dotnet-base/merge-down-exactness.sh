#!/usr/bin/env bash
set -euo pipefail

parent_sha="${NAMED_CHECKS_PARENT_SHA:-$(cat "$(dirname "$0")/parent.sha")}"
git rev-parse --verify --quiet "${parent_sha}^{commit}" >/dev/null || git fetch --quiet --no-tags origin "${parent_sha}" || true
git rev-parse --verify --quiet "${parent_sha}^{commit}" >/dev/null || { echo "❌ shared .3 commit ${parent_sha} not found; fetch it first" >&2 && exit 1; }

topics='datetime|domain-driven-design|functional-practices|solid-principles|stateless-oop-di|testing|utilities|validation|wire-format'
projects='(App|Lib|UnitTest|IntTest)[A-Za-z0-9]*/[^/]+\.(cs|csproj)|(App|Lib|UnitTest|IntTest)[A-Za-z0-9]*/.+/[^/]+\.cs'
config='dotnet-base\.slnx|global\.json|Directory\.(Build|Packages)\.props|Directory\.Build\.rsp|\.config/dotnet-(base\.test\.yaml|tools\.json)'
scripts='scripts/ci/(build|test|dead-code)\.sh|scripts/local/(build|dotnet-dead-code|dotnet-test|test)\.sh|scripts/release/bump\.sh'
probes='probes/(dotnet-[a-z-]+|hook-dotnetlint)\.ts|probes/lib/dotnet\.ts'
docs="docs/developer/dotnet-baseline\\.md|docs/domain/note\\.md|docs/standards/authorization/index\\.md|docs/standards/(${topics})/languages/csharp\\.md"
added_pattern="^((${projects})|(${config})|(${scripts})|(${probes})|(${docs})|tasks/Taskfile\\.test\\.yaml|\\.github/workflows/⚡reusable-(build|test|dead-code)\\.yaml|\\.claude/skills/(authorization|dotnet-base)/SKILL\\.md|\\.github/named-checks/dotnet-base/[^/]+)$"
insert_only_pattern='^(\.dockerignore|\.gitignore|\.github/dependabot\.yml|\.github/workflows/ci\.yaml|CLAUDE\.md|README\.md|Taskfile\.yaml|nix/(env|packages|pre-commit)\.nix|probes/features\.json|scripts/ci/pre-commit\.sh|scripts/local/setup\.sh)$'
# Parent files with a line-local rewrite, and how many parent lines each may drop.
declare -A rewrite_max=(['release.yaml']=3 ['flake.nix']=2 ['flake.lock']=4)

# index tree == HEAD in CI; keeps local staged mutations visible
tree="$(git write-tree)"
failed=0

while IFS=$'\t' read -r status path; do
  case "${status}" in
  A)
    if [[ ! ${path} =~ ${added_pattern} ]]; then
      echo "❌ added outside the .NET toolchain: ${path}" >&2
      failed=1
    fi
    ;;
  M)
    if [[ ! ${path} =~ ${insert_only_pattern} && -z ${rewrite_max[${path}]:-} ]]; then
      echo "❌ parent-owned file modified: ${path}" >&2
      failed=1
    fi
    ;;
  *)
    echo "❌ ${status} of a shared path: ${path}" >&2
    failed=1
    ;;
  esac
done < <(git -c core.quotePath=false diff --no-renames --name-status "${parent_sha}" "${tree}")

while IFS=$'\t' read -r added deleted path; do
  if [[ ${path} =~ ${insert_only_pattern} && ${deleted} != 0 ]]; then
    echo "❌ ${path} must only gain lines; ${deleted} removed (+${added})" >&2
    failed=1
  fi
  limit="${rewrite_max[${path}]:-}"
  if [[ -n ${limit} && ${deleted} -gt ${limit} ]]; then
    echo "❌ ${path} may drop at most ${limit} parent lines; ${deleted} removed (+${added})" >&2
    failed=1
  fi
done < <(git -c core.quotePath=false diff --no-renames --numstat "${parent_sha}" "${tree}")

# Speed exception (Dec 2026), only for the nix-registry pin in flake.nix and flake.lock.
# Why: the fast dn-inspect and dotnetlint need registry v6.8.0 or later, and shared is still on an older one.
# Until: shared itself is on registry v6.9.0 or later. Merge it down then, and take out this block and the two flake
# entries in rewrite_max.
# Rule: both files are what shared has, moved to exactly registry v6.9.0 and its new input nixpkgs-go127. Every other
# byte and the file modes are the same, and shared must be on an older registry without another nixpkgs-go127.
if ! git diff --quiet "${parent_sha}" "${tree}" -- flake.nix flake.lock; then
  v690='{
    "lastModified": 1798064981,
    "narHash": "sha256-IvXwN2I+ubfm29HN/ZPTRBJvtKFwCiWQnOrUH/DaydQ=",
    "owner": "AtomiCloud", "repo": "nix-registry",
    "rev": "d946b0d3c8c774b61bf4201b5c039eb9a71f3a28", "type": "github"
  }'
  go127='{"owner": "NixOS", "repo": "nixpkgs", "rev": "d5cc6833999746cffdfe0598f7bc801a57b887a9", "type": "github"}'
  move_flake='s|^(    # atomipkgs deliberately floats on the )v5( major line\.)$|\1v6\2|; s|^(    atomipkgs\.url = "github:AtomiCloud/nix-registry/)v5(";)$|\1v6\2|'
  # flake.lock is written with sorted keys, as jq -S writes it.
  move_lock() {
    jq -S --argjson v690 "${v690}" --argjson go "${go127}" '
      "nixpkgs-go127" as $name
      | {
          locked: ($go + {lastModified: 1794537146, narHash: "sha256-Wpz/7x/YWnDIBu7yj6ixe8j6fIMsidd9Y+o1PqPF3iM="}),
          original: $go
        } as $node
      | if [.nodes[$name] // $node, .nodes.atomipkgs.inputs[$name] // $name] != [$node, $name]
        then error("shared has another nixpkgs-go127")
        else . end
      | .nodes.atomipkgs.locked = $v690
      | .nodes.atomipkgs.original.ref = "v6"
      | .nodes.atomipkgs.inputs[$name] = $name
      | .nodes[$name] = $node'
  }
  modes() { git ls-tree --format='%(objectmode) %(path)' "$1" -- flake.nix flake.lock; }
  # Plain commands, so that one that fails ends the check, whatever it printed before.
  work="$(mktemp -d)"
  trap 'rm -rf -- "${work}"' EXIT
  git show "${parent_sha}:flake.nix" | sed -E "${move_flake}" >"${work}/nix.want"
  git show "${tree}:flake.nix" >"${work}/nix.have"
  git show "${parent_sha}:flake.lock" >"${work}/lock.parent"
  move_lock <"${work}/lock.parent" >"${work}/lock.want"
  git show "${tree}:flake.lock" >"${work}/lock.have"
  modes_want="$(modes "${parent_sha}")"
  modes_have="$(modes "${tree}")"
  parent_date="$(jq -r '.nodes.atomipkgs.locked.lastModified | numbers' "${work}/lock.parent")"
  if ! cmp -s "${work}/nix.want" "${work}/nix.have"; then
    echo "❌ flake.nix may differ from shared only in the major version of nix-registry" >&2
    failed=1
  fi
  if ! cmp -s "${work}/lock.want" "${work}/lock.have"; then
    echo "❌ flake.lock may differ from shared only by the move to nix-registry v6.9.0" >&2
    failed=1
  fi
  if [[ ${modes_have} != "${modes_want}" ]]; then
    echo "❌ flake.nix and flake.lock must keep the file modes of shared" >&2
    failed=1
  fi
  if [[ ! ${parent_date} =~ ^[0-9]+$ ]] || ((parent_date >= 1798064981)); then
    echo "❌ shared is on nix-registry v6.9.0 or later: take its flake.nix and flake.lock, the exception is over" >&2
    failed=1
  fi
fi

if [[ ${failed} -ne 0 ]]; then
  exit 1
fi

echo "✅ merge-down-exactness: .NET additions and anchored edits against shared .3 ${parent_sha}"
