#!/usr/bin/env bash
# Proof of the exact Go coverage gate. Usage (inside the template's CI shell): bash .github/proofcov.sh TIP SPEED NAME
# TIP = the template as it is today, SPEED = the same with the new gate. Prints lines "RESULT ...". Never fails the job.
set -uo pipefail
tip=$1 speed=$2 name=$3
W=$(mktemp -d)
sum="${GITHUB_STEP_SUMMARY:-/dev/null}"
git worktree add -q --detach "$W/tip" "$tip" && git worktree add -q --detach "$W/speed" "$speed" || { echo "RESULT FATAL worktrees"; exit 0; }
echo "### $name: tip ${tip:0:8}, new gate ${speed:0:8}" >>"$sum"
echo "| step | tip (old gate) | speed (new gate) |" >>"$sum"; echo "|---|---|---|" >>"$sum"
say() { echo "RESULT $*"; }
runin() { # dir label cmd...
  local d=$1 l=$2; shift 2
  local out code; out=$(cd "$d" && NAMED_CHECKS_NODE="$name" "$@" 2>&1); code=$?
  printf '%s\n' "$out" | tail -n 6 | sed "s/^/    [$l] /"
  return $code
}
git diff --stat "$tip" "$speed" | tail -n 5
for tier in unit int; do
  [ "$name" = go-consumer ] && [ "$tier" = int ] && { say "$tier skipped (go-consumer int tier needs images that do not exist)"; continue; }
  runin "$W/tip" "tip $tier" ./scripts/ci/test.sh "$tier"; a=$?
  runin "$W/speed" "speed $tier" ./scripts/ci/test.sh "$tier"; b=$?
  say "tier-$tier tip=$a speed=$b"; echo "| $tier tier of the template | exit $a | exit $b |" >>"$sum"
done
# a planted one-statement function in the real template (appended to the first source under lib/)
for side in tip speed; do
  d="$W/$side"; f=$(cd "$d" && find lib -name '*.go' -not -name '*_test.go' | sort | head -n 1)
  printf '\n// PlantedUntested has one statement and no test.\nfunc PlantedUntested() int {\n\treturn 1\n}\n' >>"$d/$f"
  runin "$d" "$side planted" ./scripts/ci/test.sh unit; eval "p_$side=$?"
  (cd "$d" && git checkout -q -- .)
done
say "planted-in-template tip=$p_tip speed=$p_speed (expected: red on both here, the project is small)"; echo "| planted function, unit tier | exit $p_tip | exit $p_speed |" >>"$sum"
# files without code (shaquille's rule): a doc-only file must not break the unit tier, a file WITH statements, or only a const, that nobody measures must stay red
plantfile() { # label dir file content : unit tier on tip and speed with one more file
  local l=$1 dir=$2 file=$3 content=$4 side
  for side in tip speed; do
    d="$W/$side"; mkdir -p "$d/lib/$dir"; printf '%b' "$content" >"$d/lib/$dir/$file"
    runin "$d" "$side $l" ./scripts/ci/test.sh unit; eval "x_$side=$?"
    (cd "$d" && git clean -fdq lib && git checkout -q -- .)
  done
  say "plant-$l tip=$x_tip speed=$x_speed"; echo "| plant: $l | exit $x_tip | exit $x_speed |" >>"$sum"
}
plantfile doc-only zzdoc doc.go '// Package zzdoc only has a comment.\npackage zzdoc\n'
plantfile code-unmeasured zzcode code.go 'package zzcode\n\nfunc G() int {\n\treturn 2\n}\n'
plantfile const-only zzconst c.go 'package zzconst\n\nconst X = 1\n'
# the rounding hole, in a project of 2,600 statements: the old gate passes one untested statement, the new one must not
cfg=$(grep -o '\.config/[a-z-]*\.coverage\.yaml' "$W/speed/scripts/validate/go-coverage.sh" | head -n 1)
mini() { # dir untested(yes|no)
  local m=$1; rm -rf "$m"; mkdir -p "$m/lib" "$m/.config"
  printf 'module mini\n\ngo 1.22\n' >"$m/go.mod"
  printf 'tiers:\n  unit:\n    pathMarker: /lib/\n    threshold: 100\n' >"$m/$cfg"
  { echo 'package lib'; for i in $(seq 1 2600); do printf '\nfunc F%d() int {\n\treturn %d\n}\n' "$i" "$i"; done; } >"$m/lib/big.go"
  { echo 'package lib'; echo 'import "testing"'; echo 'func TestAll(t *testing.T) {'; for i in $(seq 1 2600); do echo "	F$i()"; done; echo '}'; } >"$m/lib/big_test.go"
  [ "$2" = yes ] && printf '\nfunc Untested() int {\n\treturn 1\n}\n' >>"$m/lib/big.go"
  (cd "$m" && go test -coverpkg=./lib/... -coverprofile=p.out ./lib >/dev/null 2>&1; echo "    mini total: $(go tool cover -func=p.out | awk '/^total:/ {print $3}')")
}
for case in no yes; do
  mini "$W/mini" $case
  (cd "$W/mini" && bash "$W/tip/scripts/validate/go-coverage.sh" unit p.out >o 2>&1; echo $? >old.code; tail -n 1 o | sed 's/^/    [old gate] /')
  (cd "$W/mini" && bash "$W/speed/scripts/validate/go-coverage.sh" unit p.out >o 2>&1; echo $? >new.code; tail -n 1 o | sed 's/^/    [new gate] /')
  o=$(cat "$W/mini/old.code"); n=$(cat "$W/mini/new.code")
  say "mini-2600 untested=$case old-gate=$o new-gate=$n"; echo "| 2,600 statements, untested one: $case | exit $o | exit $n |" >>"$sum"
done
# the named checks of the template, if it has them
if [ -x "$W/speed/scripts/ci/named-checks.sh" ]; then
  for side in tip speed; do o=$(cd "$W/$side" && NAMED_CHECKS_NODE="$name" ./scripts/ci/named-checks.sh 2>&1); c=$?; [ $side = tip ] && a=$c || b=$c; printf "%s\n" "$o" | grep -E "^(PASS|FAIL)|named checks for|❌" | sed "s/^/    [$side named] /"; done
  say "named-checks tip=$a speed=$b"; echo "| named checks | exit $a | exit $b |" >>"$sum"
fi
# does Bun's own gate (coverageThreshold = 1.0) let one untested statement of 20,000 through? Once, on go-lib's run.
if [ "$name" = go-lib ]; then
  for v in 445d861c6d31b4af0c79d8d4be2331f762a361d7 390a25727ab14d1a6bfc9a392556cecd84d97b2b; do
    echo "bun-round with nixpkgs $v"
    for k in 1 0; do nix shell "github:NixOS/nixpkgs/$v#bun" -c bash "$(git rev-parse --show-toplevel)/.github/bun-round.sh" 20000 $k 2>&1 | sed "s/^/    [bun] /" | tail -n 5; done
  done
fi
say DONE
