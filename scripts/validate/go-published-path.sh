#!/usr/bin/env bash
set -euo pipefail

# go.mod must name the path of the newest PUBLISHED version of this library, or the
# config must say "neverPublished: true". A path that differs makes a release that
# the proxy refuses. The proxy answers for the path in go.mod, and the go.mod it
# serves for the newest version tells which path the library really has.
[ -z "${CI:-}" ] && echo "⏭️  published-path check runs in CI only: it asks the network" && exit 0

module="$(yq -r '.module' .config/go-lib.yaml)"
proxy="${GOPROXY_URL:-$(yq -r '.proxy' .config/go-lib.yaml)}"
never="$(yq -r '.neverPublished // false' .config/go-lib.yaml)"
tmp="$(mktemp -d)"
trap 'chmod -R u+w "${tmp}" 2>/dev/null || true; rm -rf "${tmp}"' EXIT

cd "${tmp}"
if ! info="$(GOPROXY="${proxy}" GOSUMDB=sum.golang.org GOFLAGS=-mod=mod timeout 120 go mod download -json "${module}@latest" 2>&1)"; then
  if grep -qiE "404 not found|410 gone|no matching versions" <<<"${info}"; then
    if [ "${never}" = "true" ]; then
      echo "✅ Go module has not been published yet (neverPublished: true)"
      exit 0
    fi
    echo "❌ ${module} has no published version: publish it first, or set neverPublished: true in .config/go-lib.yaml" >&2
    exit 1
  fi
  echo "${info}" >&2
  echo "❌ could not ask the module proxy ${proxy} for the newest version of ${module}: the path is not checked" >&2
  exit 1
fi
gomod="$(jq -r '.GoMod' <<<"${info}")"
version="$(jq -r '.Version' <<<"${info}")"
if [ "${never}" = "true" ] && [[ "${version}" == v0.0.0-* ]]; then
  echo "✅ Go module has no tagged version yet (neverPublished: true, found ${version})"
  exit 0
fi
published="$(awk '$1 == "module" {print $2; exit}' "${gomod}")"
[ "${published}" != "${module}" ] && echo "❌ go.mod says '${module}' but the newest published version ${version} says '${published}'" >&2 && exit 1

echo "✅ Go module path equals the path of the newest published version (${version})"
