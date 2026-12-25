#!/usr/bin/env bash
# stamp.sh <name>   one line: name, clock in ms, processor time of the whole machine in ms, disk in use in MB; the first one also starts the memory watcher
d=$RUNNER_TEMP/speed; mkdir -p "$d"
if [ "$1" = begin ]; then : >"$d/on"; (peak=0; while [ -e "$d/on" ]; do u=$(awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{print int((t-a)/1024)}' /proc/meminfo); ((u > peak)) && peak=$u && echo "$peak" >"$d/peak"; sleep 0.2; done) >/dev/null 2>&1 & disown; fi
echo "$1 $(date +%s%3N) $(awk -v h="$(getconf CLK_TCK)" '$1=="cpu"{printf "%d", ($2+$3+$4+$7+$8)*1000/h}' /proc/stat) $(df --output=used -BM / | tail -1 | tr -dc 0-9)" >>"$d/stamps"
