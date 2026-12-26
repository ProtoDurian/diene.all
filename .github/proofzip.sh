#!/usr/bin/env bash
# Proof of the module zip check. Usage (inside the CI shell): bash .github/proofzip.sh TIP SPEED NAME
# SPEED = the library with the three small commits. Prints "RESULT ..." lines. Never fails the job.
set -uo pipefail
tip=$1 speed=$2 name=$3
W=$(mktemp -d)
say() { echo "RESULT $*"; }
git worktree add -q --detach "$W/tip" "$tip" && git worktree add -q --detach "$W/speed" "$speed" || { say "FATAL worktrees"; exit 0; }
BOLT='⚡'
plant() { # dir: an emoji workflow file name, committed so the tree is clean
  local d=$1
  printf 'name: planted\non: workflow_dispatch\njobs: {}\n' >"$d/.github/workflows/${BOLT}planted.yaml"
  (cd "$d" && git add -A -f && git -c user.email=p@p -c user.name=p commit -q -m planted)
}
run() { # dir label
  local out code; out=$(cd "$1" && ./scripts/validate/go-module-path.sh 2>&1); code=$?
  printf '%s\n' "$out" | tail -n 4 | sed "s/^/    [$2] /"
  return $code
}
run "$W/speed" "speed clean"; a=$?; say "zip-clean speed=$a (expected 0)"
# 1 emoji file, no .github/go.mod, the check present: must be red
d="$W/speed"; (cd "$d" && git rm -q -f .github/go.mod 2>/dev/null; true)
plant "$d"; run "$d" "speed planted without go.mod"; b=$?; say "zip-planted-without-gomod speed=$b (expected red)"
# 2 the same with .github/go.mod: green
(cd "$d" && git reset -q --hard "$speed" && git clean -q -fdx); plant "$d"; run "$d" "speed planted with go.mod"; c=$?; say "zip-planted-with-gomod speed=$c (expected 0)"
# 3 control: the tip has no check, so the planted name goes through the module path check (the hole)
d="$W/tip"; (cd "$d" && git rm -q -f .github/go.mod 2>/dev/null; true); plant "$d"; run "$d" "tip planted"; t=$?; say "zip-planted tip=$t (the tip has no check: 0 is the hole)"
say DONE
