#!/usr/bin/env bash
# checks.sh <template> <docker|nonix|push-limit>   all hooks and named checks of a template, before and after the commit, in its own CI shell
set -uo pipefail
t=$1 kind=$2; root=$PWD; named=ci hooks=ci; case $t in shared|workspace) named=default hooks=precommit;; esac # the shells of their own workflows
 mkdir -p out; cd ctx || exit 1; old=$(git rev-parse HEAD); git fetch -q "$root/probe/$t-$kind.bundle" "refs/speed/$kind/$t" || exit 1; new=$(git rev-parse FETCH_HEAD)
git merge-base --is-ancestor "$old" "$new" || { echo "the commit does not stand on $old"; exit 1; }
for side in old new; do git checkout -qf "${!side}"; git clean -qfd; echo "== $side ${!side}"
  if [ -d ".github/named-checks/$t" ]; then NAMED_CHECKS_NODE=$t nix develop ".#$named" -c ./scripts/ci/named-checks.sh >"$root/out/named-$side.log" 2>&1; echo "named checks: exit $?"; grep -E '^(PASS|FAIL) ' "$root/out/named-$side.log" >"$root/out/named-$side.txt"; [ "$(wc -l <"$root/out/named-$side.txt")" = "$(find ".github/named-checks/$t" -maxdepth 1 -name '*.sh' | wc -l)" ] || echo "NOT ALL NAMED CHECKS RAN"; fi
  nix develop ".#$hooks" -c ./scripts/ci/pre-commit.sh >"$root/out/hooks-$side.log" 2>&1; echo "hooks: exit $?"; grep -E '(Passed|Failed|Skipped)$' "$root/out/hooks-$side.log" >"$root/out/hooks-$side.txt"
  nix develop .#ci -c sh -c 'command -v hadolint >/dev/null && hadolint infra/Dockerfile && echo "hadolint: clean"' | tail -12; git status --short | head; done 2>&1 | tee "$root/out/summary.txt"
git checkout -qf "$new"; git log -1 --format=%B >"$root/out/message.txt"; { echo "== message"; nix develop ".#$hooks" -c pre-commit run --hook-stage commit-msg --commit-msg-filename "$root/out/message.txt"; echo "commit-msg hooks: exit $?"; } 2>&1 | tail -12 | tee -a "$root/out/summary.txt"
cd "$root/out" && for k in named hooks; do [ -e $k-old.txt ] || continue; wc -l <$k-new.txt; if diff $k-old.txt $k-new.txt; then echo "$k: the same"; else echo "$k: DIFFERENT"; fi; done | tee -a summary.txt; cat ./named-new.txt ./hooks-new.txt
# red before is allowed when it is the same after; a named check that is there must have run
[ ! -d "$root/ctx/.github/named-checks/$t" ] || [ -s named-new.txt ] || { echo "no named check ran"; exit 1; }
[ -s hooks-new.txt ] || { echo "no hook ran"; exit 1; }
if grep -E 'NOT ALL|DIFFERENT' summary.txt; then exit 1; fi
