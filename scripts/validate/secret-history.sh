#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

# Scans the commits of every branch for secrets. Locally each commit is read
# once: the ids of commits that were scanned clean are kept inside the git
# folder, per scanner, git version, git settings and ignore list. CI,
# SECRET_HISTORY_FULL=1 and every case of doubt read everything again.
scanner="$(readlink -f "${1:?usage: secret-history.sh <path to infisical>}")"
real_git="$(readlink -f "$(command -v git)")"
self="$(readlink -f "$0")"
cd "$(git rev-parse --show-toplevel)"
store="$(git rev-parse --path-format=absolute --git-common-dir)"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
export LC_ALL=C
# git shows nothing for a merge by itself, so also not what only the merge holds. This shows all it brings.
show="--diff-merges=first-parent --no-color --pretty=medium --date=default"

# Says why the id of a commit does not tell all that a scan of it can show.
# Every question that gets no answer is a reason too.
doubt() {
  local answer name folders
  [[ -z ${CI:-}${GITHUB_ACTIONS:-}${SECRET_HISTORY_FULL:-} ]] || echo "CI, or asked for"
  [[ ${scanner} == /nix/store/* && ${real_git} == /nix/store/* ]] || echo "a tool without its version in its path"
  [[ -z ${INFISICAL_SCAN_CONFIG:-} && ! -e .infisical-scan.toml ]] || echo "scanner rules of its own"
  { answer="$(git for-each-ref refs/replace)" && [[ -z ${answer} && ! -e ${store}/info/grafts && ! -e ${store}/shallow ]]; } ||
    echo "a shallow clone, or replaced commits"
  # Variables that change what git shows. The ones named here do not, or git config shows them.
  answer="$(compgen -e GIT_ | grep -vE '^GIT_(DIR|WORK_TREE|INDEX_FILE|PREFIX|EXEC_PATH|(SEQUENCE_)?EDITOR|PAGER|REFLOG_ACTION|(AUTHOR|COMMITTER)_(NAME|EMAIL|DATE)|ASKPASS|TERMINAL_PROMPT|OPTIONAL_LOCKS|MERGE_AUTOEDIT|CHERRY_PICK_HELP|SSH(_COMMAND|_VARIANT)?|CONFIG_[A-Z0-9_]+)$' || true)"
  [[ -z ${answer} ]] || echo "${answer//$'\n'/, }"
  # Git attributes hide a file from the scan, or turn a binary file into text.
  for name in GIT_ATTR_SYSTEM GIT_ATTR_GLOBAL; do
    { answer="$(git var "${name}")" && [[ ! -e ${answer} ]]; } || echo "attributes for all repos (${name})"
  done
  [[ ! -e ${store}/info/attributes ]] || echo "attributes in ${store}/info"
  ! git config --get attr.tree >/dev/null || echo "attributes from attr.tree"
  # Files with attributes count at any depth, ignored ones too, and so do links to folders. They only speak for
  # files below them: in a folder that no commit ever had (node_modules) they say nothing.
  find . -path ./.git -prune -o -iname .gitattributes -printf ':(literal,icase)%h/\0' -o \
    -type l -xtype d -printf ':(literal,icase)%p/\0' >"${work}/folders" || echo "a folder that cannot be read"
  mapfile -d '' -t folders <"${work}/folders"
  [[ ${#folders[@]} == 0 ]] ||
    { answer="$(git rev-list --all --full-history --max-count=1 -- "${folders[@]}")" && [[ -z ${answer} ]]; } ||
    echo "a .gitattributes file or a linked folder"
}

# Everything besides the commits that can change what a scan finds.
rules() {
  local settings file
  settings="$(git config --list)"
  {
    echo "${scanner} ${real_git} $(git --version)"
    cat "${self}"
    sed -E '/^(branch|remote|user)\./d' <<<"${settings}"
    for file in .infisicalignore .infisical-scan.toml; do
      echo "file ${file}"
      [[ ! -e ${file} ]] || cat "${file}"
    done
  } >"${work}/rules"
  git hash-object --stdin <"${work}/rules"
}

# The scanner passes when its git was killed half way, and after some errors of its own. This does not.
mkdir "${work}/bin"
cat >"${work}/bin/git" <<SHIM
#!/usr/bin/env bash
before=
for arg in "\$@"; do
  [[ \${before} == -[Cc] || \${arg} == -* ]] || break
  before="\${arg}"
done
"${real_git}" "\$@" && code=0 || code=\$?
[[ \${arg:-} != log ]] || echo "\${code}" >>"${work}/ended"
exit "\${code}"
SHIM
chmod +x "${work}/bin/git"
scan() {
  : >"${work}/ended"
  PATH="${work}/bin:${PATH}" "${scanner}" scan . -v --redact "$@" 2>&1 | tee "${work}/colors"
  sed 's/\x1b\[[0-9;]*m//g' "${work}/colors" >"${work}/said"
  if [[ "$(<"${work}/ended")" != 0 ]] || grep -E '^[0-9:]+[AP]M (ERR|FTL|PNC) ' "${work}/said" >/dev/null; then
    echo "❌ the scan did not read everything; run it again" >&2
    exit 1
  fi
}

reasons="$(doubt)"
if [[ -n ${reasons} ]]; then
  echo "🔎 full scan: ${reasons//$'\n'/; }"
  scan "--log-opts=--full-history --all ${show}"
  exit
fi

rules="$(rules)"
memory="${store}/secret-history/${rules}"
mkdir -p "${memory%/*}"
# A list that did not grow for 30 days goes.
find "${memory%/*}" -type f -mtime +30 -delete
[[ -e ${memory} ]] || : >"${memory}"

git rev-list --all | sort >"${work}/all"
sort "${memory}" | comm -13 - "${work}/all" >"${work}/new"

# An argument may hold 128 KB: 2000 ids fit.
split -l 2000 "${work}/new" "${work}/part."
for part in "${work}"/part.*; do
  [[ -s ${part} ]] || break
  scan "--log-opts=--no-walk=unsorted ${show} $(paste -sd' ' "${part}")"

  # The scanner counts the commits that show at least one text file that is not deleted.
  expected="$(git log --no-walk=unsorted --stdin -p -U0 --diff-merges=first-parent --no-color --diff-filter=d --format='tformat:commit' <"${part}" | awk '
    function end_file() { seen = seen || file; file = 0 }
    /^commit$/ { end_file(); n += seen; seen = 0 }
    /^diff --git / { end_file(); file = 1 }
    /^Binary files / { file = 0 }
    END { end_file(); print n + seen }')"
  scanned="$(sed -n 's/.* \([0-9][0-9]*\) commits scanned\..*/\1/p' "${work}/said")"
  if [[ ${scanned} != "${expected}" ]]; then
    echo "❌ only ${scanned:-0} of ${expected} commits were scanned; run it again, or with SECRET_HISTORY_FULL=1" >&2
    exit 1
  fi
  if [[ -z "$(doubt)" && "$(rules)" == "${rules}" ]]; then
    sort -u "${memory}" "${part}" >"${work}/memory"
    cp "${work}/memory" "${memory}.$$"
    mv "${memory}.$$" "${memory}"
  fi
done

echo "✅ secret history: $(wc -l <"${work}/new") new commits scanned, $(wc -l <"${work}/all") known clean"
