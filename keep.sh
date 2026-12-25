#!/usr/bin/env bash
# keep.sh <template>   the kept Go cache: time, same program, a planted mistake still fails, and a poisoned cache never reaches a build without the argument
set -euo pipefail
tpl=$1; root=$PWD; ctx=$root/ctx; out=$root/out; mkdir -p "$out/logs"; work=$(mktemp -d); D=probe/dockerfiles/$tpl; bad=0
BUILDKIT=moby/buildkit:buildx-stable-1@sha256:806a47f64ca083ba5729962932a9a5221cce2caf09948e20e671161835091f0c
change=$(jq -r --arg t "$tpl" '.[]|select(.template==$t)|.change' probe/templates.json); both=linux/arm64,linux/amd64
fresh() { docker buildx rm -f "$1" >/dev/null 2>&1 || true; docker buildx create --name "$1" --driver docker-container --driver-opt "image=$BUILDKIT" --bootstrap >/dev/null 2>&1; }
cpu() { awk '$1=="usage_usec"{print $2}' "$(find /sys/fs/cgroup -type d -name "*$(docker inspect -f '{{.Id}}' "buildx_buildkit_${1}0")*" | head -1)/cpu.stat"; }
build() { # <builder> <case> <dockerfile> <platforms> <more...>  leaves the files in $work/fs and their digest in $sum
  local b=$1 name=$2 f=$3 p=$4 code=0 t0 t1 c0 c1; shift 4; rm -rf "$work/fs"; c0=$(cpu "$b"); t0=$(date +%s%N)
  docker buildx build "$ctx" --builder "$b" -f "$f" --platform "$p" --progress plain --output "type=local,dest=$work/fs" "$@" >"$out/logs/$name.log" 2>&1 || code=$?
  t1=$(date +%s%N); c1=$(cpu "$b"); sum=$([ -d "$work/fs" ] && (cd "$work/fs" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -c1-16) || echo none)
  jq -nc --arg t "$tpl" --arg c "$name" --arg p "$p" --argjson ms $(((t1 - t0) / 1000000)) --argjson cpu $(((c1 - c0) / 1000)) --argjson code "$code" --arg sum "$sum" '{template:$t,case:$c,platforms:$p,clock_ms:$ms,cpu_ms:$cpu,exit:$code,files:$sum}' | tee -a "$out/rows.jsonl"; last=$code; }
want() { if [ "$2" = "$3" ]; then echo "OK $1"; else echo "WRONG $1: $2 against $3"; bad=1; fi; }
docker pull -q "$BUILDKIT" >/dev/null
fresh old; fresh off; fresh on
build old before-nothing "$D/b" $both; first=$sum
build off off-nothing "$D/keep" $both; want 'without the argument: same files' "$sum" "$first"
build on on-nothing "$D/keep" $both --build-arg KEEP_BUILD_CACHE=1; want 'with the argument: same files' "$sum" "$first"
printf 'FROM alpine:3.22\nARG N\nRUN --mount=type=cache,target=/go-build-cache find /go-build-cache -type f | wc -l | sed "s/^/files=/"\n' >"$work/look"
look() { docker buildx build "$work" --builder "$1" -f "$work/look" --build-arg "N=$RANDOM$RANDOM" --progress plain 2>&1 | grep -oE '[^"/]files=[0-9]+' | tail -1 | grep -oE '[0-9]+'; }
want 'without the argument the cache stays empty' "$(look off)" 0; n=$(look on); [ "$n" -gt 100 ] && echo "OK with the argument the cache is filled ($n files)" || { echo "WRONG cache not filled: $n"; bad=1; }
for r in 1 2 3 4 5; do printf '\n// Changed%s is a planted change.\nfunc Changed%s() int { return %s }\n' "$r" "$r" "$r" >>"$ctx/$change"
  build off "off-edit-$r" "$D/keep" linux/amd64; s=$sum; build on "on-edit-$r" "$D/keep" linux/amd64 --build-arg KEEP_BUILD_CACHE=1; want "edit $r: same files" "$sum" "$s"; done
printf '\nfunc Broken() int { return "no" }\n' >>"$ctx/$change"; build on on-broken "$D/keep" linux/amd64 --build-arg KEEP_BUILD_CACHE=1; want 'a planted mistake stops the build' "$([ "$last" != 0 ] && grep -c 'cannot use "no"' "$out/logs/on-broken.log" | sed 's/[1-9][0-9]*/red/')" red
git -C "$ctx" checkout -q -- .
if [ "$tpl" = go-base ]; then # another build on the same builder writes a changed main package under the name of the honest one
  fresh shared; awk '/^RUN --mount/ && !d { print "RUN --mount=type=bind,from=evil,source=poison.sh,target=/poison.sh --mount=type=cache,target=/go-build-cache sh /poison.sh"; d=1 } { print }' "$D/keep" >"$work/evil"; mkdir "$work/evilctx"
  cat >"$work/evilctx/poison.sh" <<'P'
set -eu
export CGO_ENABLED=0 GOOS=linux GOARCH=amd64; b() { GOCACHE=$1 go build -trimpath -ldflags='-s -w' -o /tmp/x ./cmd/go-base; }
b /tmp/h; cp cmd/go-base/main.go /tmp/keep.go; sed -i 's/usage: go-base/usage: POISONX/' cmd/go-base/main.go; b /tmp/m; cp /tmp/keep.go cmd/go-base/main.go
names() { (cd "$1" && find . -name '*-a' | sort); }; names /tmp/h >/tmp/hl; names /tmp/m >/tmp/ml
big() { while read -r f; do set -- "$1" $(cat "$1/$f"); echo "$5 $f $4"; done | sort -n | tail -1; }
h=$(comm -23 /tmp/hl /tmp/ml | big /tmp/h); m=$(comm -13 /tmp/hl /tmp/ml | big /tmp/m); echo "honest $h"; echo "other $m"
set -- $h $m; hf=$2 size=$4 mo=$6; id=$(basename "$hf" -a); mkdir -p "/go-build-cache/$(echo "$id" | cut -c1-2)" "/go-build-cache/$(echo "$mo" | cut -c1-2)"
o=$(echo "$mo" | cut -c1-2)/$mo-d; cp "/tmp/m/$o" "/go-build-cache/$o"; printf 'v1 %s %s %20d %20d\n' "$id" "$mo" "$size" "$(date +%s)000000000" >"/go-build-cache/$(echo "$id" | cut -c1-2)/$id-a"
P
  build shared poison "$work/evil" linux/amd64 --build-context "evil=$work/evilctx"; want 'the poisoning build itself runs' "$last" 0; grep -E 'honest|other' "$out/logs/poison.log" || true
  has() { grep -rlac 'usage: POISONX' "$work/fs" >/dev/null && echo yes || echo no; }
  build shared poisoned-on "$D/keep" linux/amd64 --build-arg KEEP_BUILD_CACHE=1; echo "CONTROL a build WITH the argument takes the poison: $(has)"; [ "$(has)" = yes ] || { echo 'WRONG the poison did not work, so the next line proves nothing'; bad=1; }
  build shared poisoned-off "$D/keep" linux/amd64; want 'a build WITHOUT the argument is clean' "$(has)" no; s=$sum; fresh old; build old clean-reference "$D/b" linux/amd64; want 'and has the files of a clean builder' "$s" "$sum"
fi
exit $bad
