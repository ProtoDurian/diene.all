#!/usr/bin/env bash
# check.sh   the library before and after, and go-consumer built against the new library; one line for each step
root=$PWD; mkdir -p out; bad=0; step() { local n=$1; shift; "$@" >"$root/out/$n.log" 2>&1 </dev/null; e=$?; echo "$n: exit $e" | tee -a "$root/out/summary.txt"; [ $e = 0 ] || { bad=1; tail -40 "$root/out/$n.log"; }; }
export GOTOOLCHAIN=local GOWORK=off GONOSUMDB=github.com/AtomiCloud; go version
(cd lib && git fetch -q "$root/otel.bundle" refs/speed/registry/go-otel && git worktree add -q "$root/new" FETCH_HEAD); (cd consumer && git fetch -q "$root/consumer.bundle" refs/speed/registry/go-consumer-holes && git checkout -qf FETCH_HEAD)
cd "$root/lib" && step old-all-tests go test ./...
cp "$root/new/tests/int/otelsdk/logs_test.go" tests/int/otelsdk/logs_test.go; step old-with-the-new-text-test go test -count=1 -v -run 'TestLogAttributeTextStaysTheSame|TestLogAttributeBridge' ./tests/int/otelsdk; git checkout -qf .
cd "$root/new" && step new-vet go vet ./... && step new-all-tests go test -count=1 -v ./... && step new-race go test -race -count=1 ./...
step new-coverage-int go test -count=1 -coverpkg=./adapters/...,./testhelper/... -coverprofile="$root/out/new.cover" ./tests/int/... ./tests/meta/...; go tool cover -func="$root/out/new.cover" | grep -vE '100.0%' | tee "$root/out/not-covered.txt"
(cd "$root/lib" && go test -count=1 -coverpkg=./adapters/...,./testhelper/... -coverprofile="$root/out/old.cover" ./tests/int/... ./tests/meta/... >/dev/null 2>&1; go tool cover -func="$root/out/old.cover" | grep -vE '100.0%' >"$root/out/not-covered-old.txt"); diff "$root/out/not-covered-old.txt" "$root/out/not-covered.txt" >"$root/out/cover.diff"
step new-api-compat ./scripts/validate/go-api-compat.sh; tail -25 "$root/out/new-api-compat.log"
cd "$root/lib" && govulncheck ./... >"$root/out/vuln-old.txt" 2>&1; cd "$root/new" && govulncheck ./... >"$root/out/vuln-new.txt" 2>&1; for s in old new; do echo "library $s: $(grep -oE '^Vulnerability #[0-9]+: GO-[0-9-]+' "$root/out/vuln-$s.txt" | awk '{print $3}' | sort | tr '\n' ' ')" | tee -a "$root/out/summary.txt"; done
cd "$root/consumer" && step consumer-alone-build go build ./... && step consumer-alone-vet go vet ./... && step consumer-alone-unit go test -count=1 ./tests/unit/... && step consumer-alone-int go test -count=1 ./tests/int/postgres/... ./tests/int/redis/... ./tests/int/redisstreams/... ./tests/int/tracing/...
govulncheck ./... >"$root/out/vuln-consumer-before.txt" 2>&1
go mod edit -replace "github.com/AtomiCloud/diene.go-otel=$root/new" && go mod tidy >"$root/out/get.log" 2>&1; git diff go.mod >"$root/out/consumer.diff"
step consumer-build go build ./... && step consumer-vet go vet ./... && step consumer-unit go test -count=1 ./tests/unit/...
step consumer-int go test -count=1 ./tests/int/postgres/... ./tests/int/redis/... ./tests/int/redisstreams/... ./tests/int/tracing/...
govulncheck ./... >"$root/out/vuln-consumer-after.txt" 2>&1; for s in before after; do echo "go-consumer $s: $(grep -oE '^Vulnerability #[0-9]+: GO-[0-9-]+' "$root/out/vuln-consumer-$s.txt" | awk '{print $3}' | sort | tr '\n' ' ') $(tail -4 "$root/out/vuln-consumer-$s.txt" | grep -oE 'No vulnerabilities found|affected by [0-9]+ vulnerabilit[a-z]+')" | tee -a "$root/out/summary.txt"; done; exit $bad
