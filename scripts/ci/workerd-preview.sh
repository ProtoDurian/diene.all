#!/usr/bin/env bash
set -euo pipefail

# workerd preview smoke (caveat 8): the OpenNext artifact must run under REAL
# workerd, not just `next dev`. Boots `opennextjs-cloudflare preview`, waits
# for readiness and asks three things: the home page, which comes prerendered
# out of the page cache; a page and a route that are computed on request; and
# whether a setting given to the running Worker wins over the built-in one.

bun install --frozen-lockfile

PATH="$(pwd)/node_modules/.bin:${PATH}"
export PATH

if [[ ! -d .open-next ]]; then
  echo "🔧 Building OpenNext artifact first..."
  bunx opennextjs-cloudflare build
fi

port=8787
echo "🚀 Starting workerd preview on :${port}..."
name="workerd-preview-$$"
bunx opennextjs-cloudflare preview -- --port "${port}" --var "ATOMI_BRANDING__APPNAME:${name}" &
preview_pid=$!
trap 'kill "${preview_pid}" 2>/dev/null || true' EXIT

for _ in $(seq 1 60); do
  if curl -fsSL "http://127.0.0.1:${port}/" >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

# -L follows the locale redirect (/ -> /en under always-prefixed routing).
body="$(curl -fsSL "http://127.0.0.1:${port}/")"
echo "${body}" | grep -q 'Welcome' || {
  echo "❌ workerd preview did not render the home page" >&2
  exit 1
}

# The guard sends a visitor without a session to sign-in: a 307, never a 500.
status="$(curl -sS -o /dev/null -w '%{http_code}' "http://127.0.0.1:${port}/en/profile")"
[[ ${status} == 307 ]] || {
  echo "❌ workerd preview answered ${status} instead of 307 for /en/profile, a page computed on request" >&2
  exit 1
}

manifest="$(curl -sS "http://127.0.0.1:${port}/api/manifest")"
[[ ${manifest} == *"${name}"* ]] || {
  echo "❌ /api/manifest does not carry the runtime setting ATOMI_BRANDING__APPNAME: ${manifest:0:200}" >&2
  exit 1
}

echo "✅ workerd preview smoke green"
