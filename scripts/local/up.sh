#!/usr/bin/env bash
set -euo pipefail

container="${OPERATOR_LEDGER_CONTAINER:-fleet-operator-ledger}"
# MinIO took its own images off Docker Hub (404 on 24 Dec 2026). This is the community build; the digest fixes its content.
image="${MINIO_IMAGE:-pgsty/minio:RELEASE.2026-08-04T00-00-00Z@sha256:b6bfe7239bfc83fb90d31612d9704d86039dd714f7904b3f1ad68f211e602372}"
port="${LEDGER_PORT:-19000}"
access_key="${LEDGER_ACCESS_KEY:-minioadmin}"
secret_key="${LEDGER_SECRET_KEY:-minioadmin}"
running="$(docker inspect --format '{{.State.Running}}' "${container}" 2>/dev/null || true)"
binding="$(docker port "${container}" 9000/tcp 2>/dev/null || true)"
if [ "${running}" = "true" ] && printf '%s\n' "${binding}" | tr -d '\r' | grep -Fqx -- "127.0.0.1:${port}"; then
  echo "✅ Local MinIO ledger already running on 127.0.0.1:${port}"
  exit 0
fi

docker rm -f "${container}" >/dev/null 2>&1 || true
docker run -d --name "${container}" -p "127.0.0.1:${port}:9000" -e "MINIO_ROOT_USER=${access_key}" -e "MINIO_ROOT_PASSWORD=${secret_key}" "${image}" server /data >/dev/null

echo "✅ Local MinIO ledger started on 127.0.0.1:${port}"
