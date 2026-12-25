#!/usr/bin/env bash
# guard.sh <template> <first file>   a native add-on in the bundle must stop the new build with the clear message; without one it must build
set -euo pipefail
t=$1 first=$2; root=$PWD; mkdir -p out; cd ctx; git fetch -q "$root/probe/$t.bundle" "refs/speed/docker/$t"; new=$(git rev-parse FETCH_HEAD); docker buildx create --name guard --driver docker-container --bootstrap >/dev/null 2>&1
build() { docker buildx build . --builder guard -f "$1" --platform linux/arm64,linux/amd64 --progress plain --output "type=oci,dest=$root/image.tar" >"$root/out/$2.log" 2>&1; }
bad=0; say() { echo "$1" | tee -a "$root/out/summary.txt"; }
cp infra/Dockerfile "$root/old.Dockerfile"; git show "$new:infra/Dockerfile" >"$root/new.Dockerfile"
if build "$root/new.Dockerfile" clean; then say "no add-on, new file: builds"; else say "WRONG: no add-on, new file: red"; bad=1; fi
printf 'amd64 only' >"$(dirname "$first")/native.node"; printf "\nexport const native = require('./native.node');\nconsole.log(native);\n" >>"$first"
if build "$root/old.Dockerfile" old-planted; then say "add-on, old file: builds"; else say "add-on, old file: red"; fi
if build "$root/new.Dockerfile" new-planted; then say "WRONG: add-on, new file: builds"; bad=1; elif grep -q 'a native add-on is not the same for every architecture: take --platform out of this stage$' "$root/out/new-planted.log"; then say "add-on, new file: stops with the clear message"; else say "WRONG: red for another reason"; tail -20 "$root/out/new-planted.log"; bad=1; fi
exit $bad
