#!/usr/bin/env bash
set -euo pipefail

# Scans every commit of every branch for secrets. Locally each commit is read
# once: the ids of commits that were scanned clean are kept inside the git
# folder, per scanner, git version, git settings and ignore list. CI, and
# SECRET_HISTORY_FULL=1, read everything every time.
scanner="$(readlink -f "${1:?usage: secret-history.sh <path to infisical>}")"
self="$(readlink -f "$0")"
cd "$(git rev-parse --show-toplevel)"
store="$(git rev-parse --path-format=absolute --git-common-dir)"

# Cases that need more than the id of a commit to know what a scan of it would find.
special() {
  # rules in a file of the repo
  [[ -n ${INFISICAL_SCAN_CONFIG:-} || -e .infisical-scan.toml ]] && return
  # rewritten parents
  [[ -e ${store}/info/grafts || -n "$(git for-each-ref refs/replace)" ]] && return
  # attributes that turn a binary file into text; a search that fails counts as found
  local found=0
  [[ -n "$(git config --get-regexp '^diff\..*\.(textconv|binary)$')" ]] && return
  git -c submodule.recurse=false grep --untracked -qE '[[:space:]]diff([[:space:]]|$)' -- '*.gitattributes' || found=$?
  [[ ${found} != 1 ]]
}
if [[ -n ${CI:-} || -n ${SECRET_HISTORY_FULL:-} ]] || special; then
  exec "${scanner}" scan . -v --redact
fi

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
export LC_ALL=C
# Do not let .gitattributes hide a file from the scan: it changes without a new commit.
GIT_ATTR_SOURCE="$(git hash-object -t tree /dev/null)"
export GIT_ATTR_SOURCE
real_git="$(readlink -f "$(command -v git)")"

# Everything besides the commits that can change what a scan finds. The hook gives a Nix store path,
# so the path names the version. Deepening a shallow clone changes what its oldest commits show.
rules() {
  {
    echo "${scanner} ${real_git} $(git --version)"
    cat "${self}"
    git config --list | grep -vE '^(branch|remote|user)\.' || true
    for file in .infisicalignore "${store}/shallow" "${store}/info/attributes" "$(git var GIT_ATTR_GLOBAL)" "$(git var GIT_ATTR_SYSTEM)"; do
      echo "file ${file}"
      [[ ! -e ${file} ]] || cat "${file}"
    done
  } | git hash-object --stdin
}

rules="$(rules)"
memory="${store}/secret-history/${rules}"
mkdir -p "${memory%/*}" "${work}/bin"
find "${memory%/*}" -type f -mtime +30 -delete
[[ -e ${memory} ]] || : >"${memory}"

git rev-list --all | sort >"${work}/all"
sort "${memory}" | comm -13 - "${work}/all" >"${work}/new"
total="$(wc -l <"${work}/new")"

# The scanner ignores how its git ended, so a git killed half way looks clean.
cat >"${work}/bin/git" <<SHIM
#!/usr/bin/env bash
"${real_git}" "\$@" && code=0 || code=\$?
[[ " \$* " != *" log "* ]] || echo "\${code}" >>"${work}/ended"
exit "\${code}"
SHIM
chmod +x "${work}/bin/git"

# An argument may hold 128 KB: 2000 ids fit.
split -l 2000 "${work}/new" "${work}/part."
for part in "${work}"/part.*; do
  [[ -s ${part} ]] || break
  rm -f "${work}/ended"
  PATH="${work}/bin:${PATH}" "${scanner}" scan . -v --redact "--log-opts=--no-walk=unsorted --no-color --pretty=medium --date=default $(paste -sd' ' "${part}")" 2>&1 | tee "${work}/said"

  # The scanner counts the commits that show at least one text file that is not deleted.
  expected="$(git log --no-walk=unsorted --stdin -p -U0 --no-color --diff-filter=d --format='tformat:commit' <"${part}" | awk '
    function end_file() { seen = seen || file; file = 0 }
    /^commit$/ { end_file(); n += seen; seen = 0 }
    /^diff --git / { end_file(); file = 1 }
    /^Binary files / { file = 0 }
    END { end_file(); print n + seen }')"
  scanned="$(sed 's/\x1b\[[0-9;]*m//g' "${work}/said" | sed -n 's/.* \([0-9][0-9]*\) commits scanned\..*/\1/p')"
  if [[ "$(cat "${work}/ended")" != 0 || ${scanned} != "${expected}" ]]; then
    echo "❌ only ${scanned:-0} of ${expected} commits were scanned; run it again, or with SECRET_HISTORY_FULL=1" >&2
    exit 1
  fi
  if [[ "$(rules)" == "${rules}" ]]; then
    sort -u "${memory}" "${part}" >"${work}/memory"
    cp "${work}/memory" "${memory}.$$"
    mv "${memory}.$$" "${memory}"
  fi
done

echo "✅ secret history: ${total} new commits scanned, $(wc -l <"${work}/all") known clean"
