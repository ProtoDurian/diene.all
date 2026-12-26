#!/usr/bin/env bash
# Planted commits for scripts/local/typecheck.ts: which projects it gives to tsc. The tsc here only writes down its arguments.
set -euo pipefail

script="$(git rev-parse --show-toplevel)/scripts/local/typecheck.ts"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
export HOME="${work}" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

git init -q -b main "${work}/repo"
cd "${work}/repo"
git config user.name planted
git config user.email planted@example.invalid
printf '#!/usr/bin/env bash\nexec bun "%s" >"%s/said"\n' "${script}" "${work}" >.git/hooks/pre-commit
mkdir -p node_modules/.bin
# shellcheck disable=SC2016  # the planted tsc expands them, not this script
printf '#!/usr/bin/env bash\necho "$@" >"%s/ran"\nexit "${TSC_EXIT:-0}"\n' "${work}" >node_modules/.bin/tsc
chmod +x .git/hooks/pre-commit node_modules/.bin/tsc
echo node_modules >.git/info/exclude

failed=0
expect() { # <arguments of tsc, sorted> <name>
  local got=''
  [ -e "${work}/ran" ] && got="$(tr ' ' '\n' <"${work}/ran" | LC_ALL=C sort | paste -sd ' ')"
  rm -f "${work}/ran"
  if [ "${got}" = "$1" ]; then
    echo "✅ planted '$2': tsc ${got:-does not run}"
  else
    echo "❌ planted '$2': tsc '${got}', wanted: '$1'" >&2
    failed=1
  fi
}
planted() { # <arguments of tsc, sorted> <name> <command that stages something...>
  local wanted="$1" name="$2"
  shift 2
  git reset -q --hard base
  "$@"
  git add -A
  git commit -q -m "${name}"
  expect "${wanted}" "${name}"
}
line() { mkdir -p "$(dirname "$1")" && echo '// more' >>"$1"; }
project() { # <folder> <projects it uses...>
  local folder="$1" references=''
  shift
  for to in "$@"; do references+="${references:+, }{ \"path\": \"../${to}\" }"; done
  mkdir -p "${folder}"
  echo "{ \"include\": [\"./**/*.ts\"], \"references\": [${references}] }" >"${folder}/tsconfig.json"
  echo 'export {};' >"${folder}/index.ts"
}

# c uses b, b uses a; main uses more projects than the script follows
project a
project b a
project c b
many='{ "path": "./a" }'
for i in $(seq 1 50); do
  project "d${i}"
  many+=", { \"path\": \"./d${i}\" }"
done
echo "{ \"include\": [\"main\"], \"references\": [${many}] }" >tsconfig.main.json
line main/index.ts
echo '{ "files": [], "references": [{ "path": "./tsconfig.main.json" }, { "path": "./c" }] }' >tsconfig.json
echo text >notes.md
git add -A
git commit -q --no-verify -m base
git tag base

every='--force -b'
planted '-b a/tsconfig.json b/tsconfig.json c/tsconfig.json' 'used through another project' line a/index.ts
if grep -q '^tsconfig.main.json uses 51 projects: not checked here, CI does$' "${work}/said"; then
  echo '✅ the project that uses too many is named'
else
  echo '❌ the project that uses too many is left out without a word' >&2
  failed=1
fi
planted '-b c/tsconfig.json' 'used by none' line c/index.ts
planted '-b tsconfig.main.json' 'the main project itself' line main/index.ts
planted '--force -b a/tsconfig.json b/tsconfig.json c/tsconfig.json' 'deleted' git rm -q a/index.ts
planted '--force -b a/tsconfig.json b/tsconfig.json c/tsconfig.json' 'moved to another project' git mv a/index.ts c/moved.ts
planted '' 'text only' line notes.md
planted "${every}" 'a file of no project' line other/index.ts
planted "${every}" 'a tsconfig' line a/tsconfig.json
planted "${every}" 'the lock file' line bun.lock

git reset -q --hard base
bun "${script}" >/dev/null
expect "${every}" 'all files, outside a commit'
line a/index.ts
git add -A
if TSC_EXIT=2 git commit -q -m red 2>/dev/null; then
  echo '❌ a red type check comes out green' >&2
  failed=1
fi

[ "${failed}" -ne 0 ] && exit 1
echo '✅ typecheck: planted commits check the changed projects and their users, or every project'
