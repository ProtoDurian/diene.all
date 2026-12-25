#!/usr/bin/env bash
# shell.sh <template> <packages|newer-registry>   what the time of an old template's shell is made of, on an empty machine
set -uo pipefail
t=$1 what=$2; mkdir -p out; out=$PWD/out; cd ctx || exit 1
took() { local n=$1 s code=0; shift; s=$(date +%s%3N); "$@" >"$out/$n.log" 2>&1 || code=$?; echo "$t $what | $n | $(($(date +%s%3N) - s)) ms | exit $code" | tee -a "$out/shell.txt"; [ "$code" = 0 ] || tail -15 "$out/$n.log"; return 0; }
if [ "$what" = packages ]; then
  took atomiutils nix build --no-link /nix/store/gmlq3a5ryn9jipxcx65lsf1d4500cir8-atomiutils
  took infrautils nix build --no-link "/nix/store/$(cat "$OLDPWD/probe/infrautils-hash")-infrautils"
  took rest-of-the-shell nix develop .#cd -c true
else took whole-shell-with-the-registry-of-go-base nix develop .#cd --override-input atomipkgs "github:AtomiCloud/nix-registry/$(cat "$OLDPWD/probe/go-base-registry")" --no-write-lock-file -c true; fi
nix path-info -S -h /nix/store/*-atomiutils /nix/store/*-infrautils 2>/dev/null | tee -a "$out/shell.txt"; grep -cE 'exit 0$' "$out/shell.txt"
