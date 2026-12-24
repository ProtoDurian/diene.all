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
# How git shows a commit, the same for every scan. --text: no attribute, from any place, can hide a file as binary.
# --root and the first parent: git may show nothing for a first commit, and shows nothing for a merge.
show="--root --text --no-ext-diff --diff-merges=first-parent --no-color --pretty=medium --date=default"

# Says why the id of a commit does not tell all that a scan of it can show.
# Every question that gets no answer is a reason too.
doubt() {
  local answer name
  [[ -z ${CI:-}${GITHUB_ACTIONS:-}${SECRET_HISTORY_FULL:-} ]] || echo "CI, or asked for"
  [[ ${scanner} == /nix/store/* && ${real_git} == /nix/store/* ]] || echo "a tool without its version in its path"
  [[ -z ${INFISICAL_SCAN_CONFIG:-} && ! -e .infisical-scan.toml ]] || echo "scanner rules of its own"
  { answer="$(git for-each-ref refs/replace)" && [[ -z ${answer} && ! -e ${store}/info/grafts && ! -e ${store}/shallow ]]; } ||
    echo "a shallow clone, or replaced commits"
  # Variables of git: these change nothing in what it shows. Any other is a reason.
  for name in "${!GIT_@}"; do
    [[ ${name} =~ ^GIT_(DIR|WORK_TREE|INDEX_FILE|PREFIX|EXEC_PATH|(SEQUENCE_)?EDITOR|PAGER|REFLOG_ACTION|(AUTHOR|COMMITTER)_(NAME|EMAIL|DATE)|ASKPASS|TERMINAL_PROMPT|OPTIONAL_LOCKS|MERGE_AUTOEDIT|CHERRY_PICK_HELP|SSH(_COMMAND|_VARIANT)?)$ ]] || echo "${name}"
  done
  # Settings that change how git shows a commit, a converter (textconv) above all. The ones named here do not.
  git config --list --name-only -z >"${work}/names" || echo "git settings that cannot be read"
  while IFS= read -r -d '' name; do
    [[ ! ${name} =~ ^(diff|log|i18n)\. ||
      ${name} =~ ^(diff\.(algorithm|colormoved(ws)?|guitool|indentheuristic|renamelimit|tool)|log\.(date|decorate))$ ]] || echo "${name}"
  done <"${work}/names"
}

# Everything besides the commits that can change what a scan finds.
rules() {
  local file
  git config --list -z >"${work}/settings"
  {
    echo "${scanner} ${real_git} $(git --version)"
    cat "${self}"
    # git adds one of these for each new branch, for push and pull only
    sed -z -E '/^branch\./d' "${work}/settings"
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
  # grep answers 1 for "no such line", and more than 1 when it can not read.
  local errors=0
  grep -E '^[0-9:]+[AP]M (ERR|FTL|PNC) |partial scan' "${work}/said" >/dev/null || errors=$?
  if [[ "$(<"${work}/ended")" != 0 || ${errors} != 1 ]]; then
    echo "❌ the scan did not read everything; run it again" >&2
    exit 1
  fi
}

# Asked before the scan and before every pass: a setting may change while the scanner runs.
rules=
full_if_in_doubt() {
  local reasons now
  reasons="$(doubt)"
  now="$(rules)"
  [[ ${now} == "${rules:=${now}}" ]] || reasons+=" settings changed during the scan"
  if [[ -n ${reasons} ]]; then
    echo "🔎 full scan: ${reasons//$'\n'/; }"
    scan "--log-opts=--full-history --all ${show}"
    exit
  fi
}
full_if_in_doubt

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
  scan "--log-opts=--no-walk=unsorted --no-textconv ${show} $(paste -sd' ' "${part}")"

  # The scanner counts the commits that show at least one text file that is not deleted.
  # shellcheck disable=SC2086
  expected="$(git log --no-walk=unsorted --stdin -p -U0 --no-textconv ${show} --diff-filter=d --format='tformat:commit' <"${part}" | awk '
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
  full_if_in_doubt
  sort -u "${memory}" "${part}" >"${work}/memory"
  cp "${work}/memory" "${memory}.$$"
  mv "${memory}.$$" "${memory}"
done
full_if_in_doubt

echo "✅ secret history: $(wc -l <"${work}/new") new commits scanned, $(wc -l <"${work}/all") known clean"
