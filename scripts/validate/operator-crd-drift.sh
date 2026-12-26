#!/usr/bin/env bash
set -euo pipefail

crd_dir="infra/root_chart/templates/crds"

echo "🔨 regenerating CRDs and deepcopy from ./api"

controller-gen crd paths=./api/... output:crd:dir="${crd_dir}"
controller-gen object paths=./api/...

# A diff does not show a file that Git does not know: a generated file that was deleted or never added.
generated=("${crd_dir}" ':(glob)api/**/zz_generated.deepcopy.go')
drift="$(git --no-pager diff -- "${generated[@]}")"
untracked="$(git ls-files --others --exclude-standard -- "${generated[@]}")"
[ -n "${untracked}" ] && drift+="generated, but not in Git: ${untracked}"
[ -n "${drift}" ] && echo "${drift}" >&2 && echo "❌ operator CRD drift: generated CRDs/deepcopy differ from committed — run scripts/local/operator-manifests.sh" >&2 && exit 1

echo "✅ operator CRD drift check passed"
