#!/usr/bin/env bash
# shell.sh <template> <old|new> <round>   the first load of the shell that most CI jobs use
set -euo pipefail
t=$1 side=$2 round=$3; root=$PWD; out=$root/out; mkdir -p "$out"; d=$RUNNER_TEMP/speed; cd ctx
if [ "$side" = new ]; then git fetch -q "$root/probe/$t.bundle" "refs/speed/registry/$t"; git checkout -qf FETCH_HEAD; fi
git log -1 --format='%H %s'; code=0
bash "$root/probe/stamp.sh" load; nix develop .#ci -c true >"$out/log.txt" 2>&1 || code=$?; bash "$root/probe/stamp.sh" ready; rm -f "$d/on"; [ "$code" = 0 ] || tail -30 "$out/log.txt"
at() { awk -v n="$1" -v c="$2" '$1==n{print $c}' "$d/stamps"; }; span() { echo $(($(at "$2" "$3") - $(at "$1" "$3"))); }
jq -nc --arg t "$t" --arg s "$side" --argjson r "$round" --argjson code "$code" --argjson setup "$(span begin tools 2)" --argjson load "$(span load ready 2)" --argjson cpu $(($(span begin tools 3) + $(span load ready 3))) --argjson ram "$(cat "$d/peak")" --argjson disk $(($(span begin tools 4) + $(span load ready 4))) --argjson built "$(grep -acE "^building '" "$out/log.txt" || true)" --argjson attic "$(grep -acE "from 'https://attic" "$out/log.txt" || true)" \
  '{template:$t,side:$s,round:$r,exit:$code,setup_ms:$setup,load_ms:$load,clock_ms:($setup+$load),cpu_ms:$cpu,ram_mb:$ram,disk_mb:$disk,built:$built,from_attic:$attic}' | tee "$out/row.json"; [ "$code" = 0 ]
if [ "$round" = 1 ]; then nix develop .#ci -c bash -c 'for p in ${PATH//:/ }; do case $p in /nix/store/*) for f in "$p"/*; do [ -x "$f" ] && echo "${f##*/}"; done;; esac; done' 2>/dev/null | LC_ALL=C sort -u >"$out/commands.txt"; wc -l <"$out/commands.txt"
  nix path-info -r -s "$(nix eval --raw .#devShells.x86_64-linux.ci.inputDerivation.outPath 2>/dev/null || true)" 2>/dev/null | sort -k2 -rn | head -5 | tee "$out/biggest.txt" || true; fi
