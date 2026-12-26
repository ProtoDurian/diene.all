#!/usr/bin/env bash
# Planted commits for scripts/local/changed-packages.sh: which packages the linter gets.
set -euo pipefail

script="$(git rev-parse --show-toplevel)/scripts/local/changed-packages.sh"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
# HOME stays: Go finds its cache there.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GOPROXY=off GOWORK=
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE CI

git init -q -b main "${work}/repo"
cd "${work}/repo"
git config user.name planted
git config maintenance.auto false
git config user.email planted@example.invalid
printf '#!/usr/bin/env bash\nset -euo pipefail\nbash "%s" echo 2>"%s/why" >"%s/got"\n' "${script}" "${work}" "${work}" >.git/hooks/pre-commit
chmod +x .git/hooks/pre-commit

failed=0
expect() { # <name> <packages>
  local got
  got="$(tr ' ' '\n' <"${work}/got" | LC_ALL=C sort | paste -sd' ')"
  if [ "${got}" = "$2" ]; then
    echo "✅ planted '$1': ${got}"
  else
    echo "❌ planted '$1': ${got}, wanted: $2 ($(cat "${work}/why"))" >&2
    failed=1
  fi
}
planted() { # <name> <packages> <command that changes files...>
  local name="$1" wanted="$2"
  shift 2
  git reset -q --hard base
  git clean -qfdx
  "$@"
  git add -A
  git commit -q -m "${name}"
  expect "${name}" "${wanted}"
}
package() { # <folder> <import line...>
  mkdir -p "$1"
  {
    printf 'package %s\n' "$(basename "$1" | tr -d -)"
    [ "$#" -gt 1 ] && printf 'import %s\n' "${@:2}"
    echo '// end'
  } >"$1/a.go"
}
edit() { for file in "$@"; do echo '// more' >>"${file}"; done; }

text_deleted() { edit lib/note/a.go && rm docs/a.md; }
used_by_test_data() { package lib/lonely/testdata/x "_ \"${module}/lib/note\"" && edit lib/note/a.go; }
hidden_file() { echo 'package note' >lib/note/_a.go; }
module_added() { mkdir sub && echo 'module sub' >sub/go.mod && edit lib/note/a.go; }
module_in_docs() { mkdir docs/sub && echo 'module sub' >docs/sub/go.mod && edit lib/note/a.go; }
workspace() { printf 'go 1.24\n\nuse .\n' >go.work && edit lib/note/a.go; }
# note <- other/x <- lonely: the way to lonely leads through a module that go.mod takes from a folder.
replaced_module() { # <the folder of the other module>
  printf '\nrequire other v0.0.0\n\nreplace other => %s\n' "$1" >>go.mod
  package lib/lonely '_ "other/x"'
  other_module lib/note/a.go
}
used_by_dependency() {
  printf '%s v1.0.0/go.mod h1:47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU=\n' "$1" >go.sum
  git add -A && git commit -q --no-verify -m sum && edit lib/note/a.go
}
# The other module uses lib/note too; ./... does not look at it.
other_module() { package other/x "_ \"${module}/lib/note\"" && echo 'module other' >other/go.mod && git add -A && git commit -q --no-verify -m other && edit "$@"; }
no_go() { echo 'package (' >lib/note/a.go; }
many() {
  edit lib/note/a.go
  for i in $(seq 1000); do package "lib/p${i}" "_ \"${module}/lib/note\""; done
}

# note <- mid <- top <- cmd; notebook has the longer name and uses nothing of note.
module=example.invalid/planted
printf 'module %s\n\ngo 1.24\n' "${module}" >go.mod
package lib/note
echo 'package note' >lib/note/b.go
package lib/notebook
package lib/mid "\"${module}/lib/note\""
package lib/top "alias \`${module}/lib/mid\`"
package cmd/app "_ \"${module}/lib/top\""
package lib/lonely
mkdir -p tests/unit/note tests/int/top docs config
printf 'package note_test\nimport _ "%s/lib/note"\n' "${module}" >tests/unit/note/note_test.go
printf 'package top_test\nimport _ "%s/lib/top"\n' "${module}" >tests/int/top/top_test.go
printf '//go:build pins\n\npackage pins\n' >pins.go
touch .golangci.yaml flake.lock docs/a.md config/a.yaml
git add -A
git commit -q --no-verify -m base
git tag base

all='./cmd/app ./lib/mid ./lib/note ./lib/top ./tests/int/top ./tests/unit/note'
planted 'used by all' "${all}" edit lib/note/a.go
planted 'in the middle' './cmd/app ./lib/mid ./lib/top ./tests/int/top' edit lib/mid/a.go
planted 'longer name' './lib/notebook' edit lib/notebook/a.go
planted 'a test' './tests/unit/note' edit tests/unit/note/note_test.go
planted 'two packages and text' './cmd/app ./lib/lonely' edit cmd/app/a.go lib/lonely/a.go docs/a.md
planted 'one file deleted' "${all}" rm lib/note/b.go
planted 'package deleted' './cmd/app ./lib/mid ./lib/top ./tests/int/top ./tests/unit/note' rm -r lib/note
planted 'folder renamed' './cmd/app ./lib/mid ./lib/new ./lib/top ./tests/int/top ./tests/unit/note' mv lib/note lib/new
planted 'new package' './lib/fresh' package lib/fresh
planted 'new importer' './lib/lonely' package lib/lonely "_ \"${module}/lib/note\""
planted 'deleted, nobody used it' './...' rm -r lib/lonely
planted 'linter settings' './...' edit lib/note/a.go .golangci.yaml
planted 'modules' './...' edit lib/note/a.go go.mod
planted 'tool versions' './...' edit lib/note/a.go flake.lock
planted 'another file' './...' edit lib/note/a.go config/a.yaml
planted 'text deleted' './...' text_deleted
planted 'build tag that is not set' './...' edit pins.go
planted 'test data' './...' package lib/note/testdata/x
planted 'test data uses it' './...' used_by_test_data
planted 'vendored' './...' package vendor/x
planted 'file Go leaves out' './...' hidden_file
planted 'module added' './...' module_added
planted 'module added below docs' './...' module_in_docs
planted 'workspace' './...' workspace
planted 'another module is there' "${all}" other_module lib/note/a.go
planted 'change in the other module' './...' other_module other/x/a.go
planted 'a module from a folder in between' './...' replaced_module ./other
planted 'the same with the whole path' './...' replaced_module "${work}/repo/other"
planted 'a dependency uses this module' './...' used_by_dependency "${module}"
planted 'a dependency with a longer name' "${all}" used_by_dependency "${module}/other"
planted 'folder with a similar name' './otherwise' eval 'package otherwise; other_module otherwise/a.go'
planted 'does not parse' './...' no_go
planted 'more than 1000 packages' './...' many

# An importer that Git does not know is on the disk of the author, so the linter sees it.
git reset -q --hard base
git clean -qfdx
package lib/unknown "_ \"${module}/lib/lonely\""
edit lib/lonely/a.go
git commit -q -m unknown lib/lonely/a.go
expect 'importer not added' './lib/lonely ./lib/unknown'

edit lib/note/a.go
git add -A
bash "${script}" echo >"${work}/got" 2>"${work}/why"
expect 'all files, outside a commit' './...'
CI=true GIT_INDEX_FILE=.git/index bash "${script}" echo >"${work}/got" 2>"${work}/why"
expect 'CI' './...'
if GIT_INDEX_FILE=.git/index bash "${script}" false 2>/dev/null; then
  echo '❌ a red check comes out green' >&2
  failed=1
fi

[ "${failed}" -ne 0 ] && exit 1
echo '✅ changed-packages: every planted commit gives the changed packages and all their importers, or ./...'
