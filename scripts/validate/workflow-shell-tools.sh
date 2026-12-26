#!/usr/bin/env bash
set -euo pipefail

# A workflow job that runs a script in a Nix shell may only call tools that shell has. Without this gate the fault
# shows up on the first run of the job, and for the publish job that is after the version is already out.
env_file="nix/env.nix"
shells_file="nix/shells.nix"
workflows_dir=".github/workflows"
# Packages whose command has another name.
command_of() {
  case "$1" in
  go-task) echo task ;;
  *) echo "$1" ;;
  esac
}

[ ! -f "${env_file}" ] && echo "❌ '${env_file}' is missing" >&2 && exit 1
[ ! -f "${shells_file}" ] && echo "❌ '${shells_file}' is missing" >&2 && exit 1

# Tools of each list in nix/env.nix: "list tool" pairs.
pairs="$(awk '
  { sub(/#.*/, "") }
  /^[[:space:]]*[A-Za-z][A-Za-z0-9_-]*[[:space:]]*=[[:space:]]*\[/ { name = $1; inlist = 1; next }
  inlist && /\]/ { inlist = 0; next }
  inlist { for (i = 1; i <= NF; i++) { tool = $i; sub(/^(packages|pkgs)\./, "", tool); print name, tool } }
' "${env_file}")"
[ -z "${pairs}" ] && echo "❌ no tool list found in '${env_file}'" >&2 && exit 1

# Lists of each shell in nix/shells.nix: "shell list" pairs, read from buildInputs = a ++ b ++ c;
shell_lists="$(awk '
  { sub(/#.*/, "") }
  /^[[:space:]]*[A-Za-z][A-Za-z0-9_-]*[[:space:]]*=[[:space:]]*pkgs\.mkShell/ { shell = $1 }
  /buildInputs/ {
    line = $0
    sub(/.*=/, "", line)
    sub(/;.*/, "", line)
    n = split(line, parts, "[+][+]")
    for (i = 1; i <= n; i++) { gsub(/[[:space:]]/, "", parts[i]); if (parts[i] != "") print shell, parts[i] }
  }
' "${shells_file}")"
[ -z "${shell_lists}" ] && echo "❌ no shell found in '${shells_file}'" >&2 && exit 1

all_tools="$(awk '{ print $2 }' <<<"${pairs}" | sort -u)"

shell_tools() {
  local shell="$1" list
  while read -r s list; do
    if [ "${s}" = "${shell}" ]; then
      awk -v l="${list}" '$1 == l { print $2 }' <<<"${pairs}"
    fi
  done <<<"${shell_lists}" | sort -u
}

# Scripts a script calls by path, one level; the walk below repeats it.
calls() {
  grep -oE '(\./)?scripts/[A-Za-z0-9._/-]+\.(sh|awk)' "$1" 2>/dev/null | sed 's#^\./##' | sort -u || true
}

# Does the script run the file at that path as a command (also through bash, sh, source or a dot)? A path in a comment
# or in quoted text is not a call.
runs_file() {
  local script="$1" path="$2" start wrap
  start='(^|[;&|(!{]|[$][(]|`)[[:space:]]*'
  wrap='((if|elif|while|until|else|then|do|exec|env|command|time|xargs|nohup|bash|sh|source|[.]|!)[[:space:]]+|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*'
  sed -e 's/[[:space:]]#.*$//' -e '/^[[:space:]]*#/d' "${script}" |
    grep -qE "${start}${wrap}(\./)?${path//./[.]}([[:space:]]|$)"
}

# Does the script call the tool as a command? A command stands first on a line or after a shell operator, and may
# follow a keyword (if, elif, while, until, then, do, else, !), a wrapper (exec, env, command, time, xargs, nohup),
# "timeout N" or variable assignments (FOO=bar tool). Comments and text in quotes are not calls.
# Known limits: a tool that no list in nix/env.nix names is not seen at all; "timeout -k 5 60 tool" and a variable with a
# space in quotes before the tool are not seen either.
uses_tool() {
  local script="$1" tool="$2" start wrap
  start='(^|[;&|(!{]|[$][(]|`)[[:space:]]*'
  wrap='((if|elif|while|until|else|then|do|exec|env|command|time|xargs|nohup|!)[[:space:]]+|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+|timeout[[:space:]]+(-[A-Za-z-]+[[:space:]]+)*[0-9]+[smhd]?[[:space:]]+)*'
  sed -e 's/[[:space:]]#.*$//' -e '/^[[:space:]]*#/d' "${script}" |
    grep -qE "${start}${wrap}${tool}([[:space:]]|$)"
}

checked=0
shopt -s nullglob
for workflow in "${workflows_dir}"/*.yaml "${workflows_dir}"/*.yml; do
  # A step that runs a script file which is not there stops at its first line.
  while IFS= read -r path; do
    [ -n "${path}" ] && [ ! -f "${path}" ] && echo "❌ '${workflow}' runs '${path}', which does not exist" >&2 && exit 1
  done < <(sed -e '/^[[:space:]]*#/d' "${workflow}" | grep -E 'run:' | grep -oE '(^|[[:space:]])\./scripts/[A-Za-z0-9._/-]+\.(sh|awk)' | sed -e 's#^[[:space:]]*##' -e 's#^\./##' | sort -u || true)
  while IFS= read -r run; do
    [[ ${run} =~ nix[[:space:]]develop[[:space:]]+\.#([A-Za-z0-9_-]+)[[:space:]]+-c[[:space:]]+\./(scripts/[A-Za-z0-9._/-]+\.sh) ]] || continue
    shell="${BASH_REMATCH[1]}"
    entry="${BASH_REMATCH[2]}"
    have="$(shell_tools "${shell}")"
    [ -z "${have}" ] && echo "❌ '${workflow}' runs '${entry}' in shell '.#${shell}', which '${shells_file}' does not define" >&2 && exit 1
    [ ! -f "${entry}" ] && echo "❌ '${workflow}' runs missing script '${entry}'" >&2 && exit 1

    # Walk the scripts the entry point reaches, each once.
    seen=""
    queue="${entry}"
    while [ -n "${queue}" ]; do
      script="${queue%%$'\n'*}"
      [ "${queue}" = "${script}" ] && queue="" || queue="${queue#*$'\n'}"
      case $'\n'"${seen}"$'\n' in *$'\n'"${script}"$'\n'*) continue ;; esac
      seen="${seen}${script}"$'\n'
      [ ! -f "${script}" ] && continue
      case "${script}" in *.sh) ;; *) continue ;; esac
      while IFS= read -r tool; do
        [ -z "${tool}" ] && continue
        grep -qx "${tool}" <<<"${have}" && continue
        command_name="$(command_of "${tool}")"
        if uses_tool "${script}" "${command_name}"; then
          echo "❌ '${workflow}' runs '${entry}' in shell '.#${shell}', but '${script}' calls '${command_name}', which that shell does not have" >&2
          exit 1
        fi
      done <<<"${all_tools}"
      while IFS= read -r next; do
        [ -z "${next}" ] && continue
        if [ ! -f "${next}" ] && runs_file "${script}" "${next}"; then
          echo "❌ '${workflow}' runs '${entry}', but '${script}' calls '${next}', which does not exist" >&2
          exit 1
        fi
        queue="${queue}${next}"$'\n'
      done < <(calls "${script}")
    done
    checked=$((checked + 1))
  done < <(grep -hE 'nix develop' "${workflow}" || true)
done

[ "${checked}" -eq 0 ] && echo "❌ no workflow step runs a script in a Nix shell: nothing was checked" >&2 && exit 1
echo "✅ ${checked} workflow steps call only tools that their shell has"
