#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

if [[ -n ${GITHUB_REPOSITORY:-} && ${GITHUB_REPOSITORY} != */diene.all ]]; then
  echo "named checks run only on diene.all; skipping on ${GITHUB_REPOSITORY}"
  exit 0
fi

# A pull request is checked as the branch it goes into, on the merge result that CI checks out; a push as its own branch.
node_ref="${NAMED_CHECKS_NODE:-${GITHUB_BASE_REF:-${GITHUB_REF_NAME:-$(git rev-parse --abbrev-ref HEAD)}}}"

case "${node_ref}" in
'' | /* | */ | *..*)
  echo "❌ refusing malformed node ref '${node_ref}'" >&2
  exit 1
  ;;
esac

declared() { git ls-tree -r --name-only "$1" -- .github/named-checks | sed -n 's|^\.github/named-checks/\(.*\)/[^/]*\.sh$|\1|p' | LC_ALL=C sort -u; }

checks_dir=".github/named-checks/${node_ref}"
checks=()
[[ -d ${checks_dir} ]] && mapfile -t checks < <(find "${checks_dir}" -maxdepth 1 -type f -name '*.sh' | LC_ALL=C sort)
if [[ ${#checks[@]} -eq 0 ]]; then
  # On a pull request the first parent of the merge result is the base branch, so deleting the checks does not count as none.
  base=HEAD
  [[ -n ${GITHUB_BASE_REF:-} ]] && base='HEAD^1'
  names="$(declared "${base}")"
  if [[ -z ${names} ]]; then
    echo "0 checked: ${node_ref} has no named checks at all"
  elif grep -qxF -- "${node_ref}" <<<"${names}"; then
    echo "❌ ${node_ref} declares named checks and they are gone" >&2
    exit 1
  elif [[ -s ${checks_dir}/none.txt ]]; then
    echo "0 checked: ${node_ref} declares none: $(<"${checks_dir}/none.txt")"
  else
    echo "❌ no named checks for '${node_ref}', and no ${checks_dir}/none.txt that says why; declared are: ${names//$'\n'/, }" >&2
    exit 1
  fi
  exit 0
fi

echo "named checks for ${node_ref} (${#checks[@]})"

passed=0
failed=0
for check in "${checks[@]}"; do
  name="$(basename "${check}" .sh)"
  if [[ ! -x ${check} ]]; then
    echo "❌ ${check} is not executable" >&2
    echo "FAIL ${name}"
    failed=$((failed + 1))
    continue
  fi
  echo "::group::${name}"
  if "${check}"; then
    result="PASS"
    passed=$((passed + 1))
  else
    result="FAIL"
    failed=$((failed + 1))
  fi
  echo "::endgroup::"
  echo "${result} ${name}"
done

echo "named checks for ${node_ref}: ${passed} passed, ${failed} failed"
[[ ${failed} -eq 0 ]]
