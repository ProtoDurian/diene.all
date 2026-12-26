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
  echo "{ \"extends\": \"../tsconfig.${kind:-base}.json\", \"include\": [\"./**/*.ts\"], \"references\": [${references}] }" >"${folder}/tsconfig.json"
  echo 'export {};' >"${folder}/index.ts"
}

says() { # <line> <name>
  if grep -qxF -- "$1" "${work}/said"; then
    echo "✅ planted '$2': says '$1'"
  else
    echo "❌ planted '$2': does not say '$1'" >&2
    failed=1
  fi
}
fresh() { # <file> <name>
  if [ -n "$(find "$1" -mmin -5)" ]; then
    echo "✅ planted '$2': $1 has a new date"
  else
    echo "❌ planted '$2': $1 keeps its old date, tsc -b takes it for unchanged" >&2
    failed=1
  fi
}
aged() { line "$1" && touch -d '1 day ago' "$1"; }
aged_user() { line c/index.ts && touch -d '1 day ago' loose/tsconfig.json; }

# c uses b, b uses a; main uses more projects than the script follows, e2e uses main; loose is not composite and uses c
echo '{ "compilerOptions": { "composite": true } }' >tsconfig.base.json
echo '{ "compilerOptions": {} }' >tsconfig.loose.json
project a
project b a
project c b
kind=loose project loose c
many='{ "path": "./a" }'
for i in $(seq 1 50); do
  project "d${i}"
  many+=", { \"path\": \"./d${i}\" }"
done
echo "{ \"extends\": \"./tsconfig.base.json\", \"include\": [\"main\"], \"references\": [${many}] }" >tsconfig.main.json
line main/index.ts
project e2e ../tsconfig.main.json
sed -i 's#"\.\./\.\./#"../#' e2e/tsconfig.json
echo '{ "files": [], "references": [{ "path": "./e2e" }, { "path": "./loose" }] }' >tsconfig.json
echo text >notes.md
git add -A
git commit -q --no-verify -m base
git tag base

every='--force -b'
users='a/tsconfig.json b/tsconfig.json c/tsconfig.json loose/tsconfig.json'
planted "-b ${users}" 'used through another project' line a/index.ts
says 'not checked here, CI does: e2e/tsconfig.json, tsconfig.main.json' 'the project that uses too many, and its user'
planted "-b ${users}" 'a file with an old date' aged a/index.ts
fresh a/index.ts 'a file with an old date'
planted '-b c/tsconfig.json loose/tsconfig.json' 'used by one that is not composite' aged_user
fresh loose/tsconfig.json 'used by one that is not composite'
planted '-b d1/tsconfig.json' 'used by the main project only' line d1/index.ts
says 'not checked here, CI does: loose/tsconfig.json, e2e/tsconfig.json, tsconfig.main.json' 'one that is not composite may use it and not say so'
planted '-b tsconfig.main.json' 'the main project itself' line main/index.ts
planted "--force -b ${users}" 'deleted' git rm -q a/index.ts
planted "--force -b ${users}" 'moved to another project' git mv a/index.ts c/moved.ts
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
