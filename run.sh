#!/usr/bin/env bash
# run.sh <part> <parts>   runs its share of the commands, each from a clean copy; writes one line for each
root=$PWD; mkdir -p out; n=$(jq length commands.json); cd ctx || exit 1; bad=0
for ((i = $1; i < n; i += $2)); do c=$(jq -r ".[$i].command" "$root/commands.json"); f=$(jq -r ".[$i].files|join(\" \")" "$root/commands.json"); git clean -xfdq -e .pre-commit-config.yaml; git checkout -qf .; s=$(date +%s); bash -c "$c" >"$root/out/$i.log" 2>&1 </dev/null; e=$?; echo "$i exit $e $(($(date +%s) - s)) s $f" | tee -a "$root/out/part-$1.txt"; [ $e = 0 ] || { bad=1; tail -25 "$root/out/$i.log"; }; done; exit $bad
