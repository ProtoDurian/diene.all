#!/usr/bin/env bash
# Planted commits for scripts/local/when-staged.sh: which of them start a check that belongs to *.ts files.
set -euo pipefail

script="$(git rev-parse --show-toplevel)/scripts/local/when-staged.sh"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
export HOME="${work}" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

git init -q -b main "${work}/repo"
cd "${work}/repo"
git config user.name planted
git config user.email planted@example.invalid
printf '#!/usr/bin/env bash\nset -euo pipefail\nexec bash "%s" "\\.ts$" touch "%s/ran"\n' "${script}" "${work}" >.git/hooks/pre-commit
chmod +x .git/hooks/pre-commit

failed=0
expect() { # <runs|skips> <name>
  local got=skips
  [ -e "${work}/ran" ] && got=runs
  rm -f "${work}/ran"
  if [ "${got}" = "$1" ]; then
    echo "✅ planted '$2': the check ${got}"
  else
    echo "❌ planted '$2': the check ${got}, wanted: $1" >&2
    failed=1
  fi
}
planted() { # <runs|skips> <name> <command that stages something...>
  local wanted="$1" name="$2"
  shift 2
  git reset -q --hard base
  "$@"
  git commit -q -m "${name}"
  expect "${wanted}" "${name}"
}
text() { echo more >>notes.md && git add notes.md; }
mixed() { git rm -q used.ts && text; }

echo a >used.ts
echo b >'odd "name.ts'
echo c >notes.md
echo d >old.md
git add -A
git commit -q --no-verify -m base
git tag base

planted runs 'only deleted' git rm -q used.ts
planted runs 'only deleted, a quote in the name' git rm -q 'odd "name.ts'
planted runs 'renamed to another kind' git mv used.ts used.txt
planted runs 'renamed from another kind' git mv notes.md notes.ts
planted runs 'text and deleted' mixed
planted skips 'text only' text
planted skips 'only text deleted' git rm -q old.md

git reset -q --hard base
text
bash "${script}" '\.ts$' touch "${work}/ran"
expect runs 'all files, outside a commit'

if bash "${script}" '\.ts$' false; then
  echo '❌ a red check comes out green' >&2
  failed=1
fi
for pattern in '(' '^a\d+\.ts$' '(?:a|b)\.ts$' '(?!x)a'; do
  if bash "${script}" "${pattern}" true 2>/dev/null || GIT_INDEX_FILE=.git/index bash "${script}" "${pattern}" true 2>/dev/null; then
    echo "❌ the pattern '${pattern}', which grep does not read as pre-commit does, comes out green" >&2
    failed=1
  else
    echo "✅ planted pattern '${pattern}' is refused"
  fi
done

[ "${failed}" -ne 0 ] && exit 1
echo '✅ when-staged: planted commits start the check, or skip it, as they should'
