#!/usr/bin/env bash
# Samples one perf_bench.gd scene with `perf record -F 999 -g` (user space only, which needs no privileges), attached once the menu
# is ready so boot stays out of the profile, and writes perf.data plus text reports.
#
#   GODOT_SYM=<godot built with symbols and frame pointers> perf_record.sh <out-dir> <scene>
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=$(cd "$here/../.." && pwd)
out=$(realpath -m "$1")
scene=$2
godot=${GODOT_SYM:?set GODOT_SYM to a Godot binary with symbols}
state=${PERF_MATRIX_STATE:-$out/state}
made=""
[ -n "${PERF_MATRIX_STATE:-}" ] || [ -e "$state" ] || made=1
mkdir -p "$out" "$state"
log="$out/$scene.log"
rm -f "$log"
exec 9>/tmp/scrapkeep-gpu0.lock
flock 9
env CLAUDE_OPEN_WAIT=1 claude-open env XDG_DATA_HOME="$state" "$godot" --path "$project" --resolution 1920x1080 \
	--log-file "$log" --script res://tools/perf_bench.gd -- --scene="$scene" --out="$out/$scene.json" >/dev/null 2>&1 9>&- &
waiter=$!
until grep -q SCRAPKEEP_MENU_READY "$log" 2>/dev/null; do
	kill -0 "$waiter" 2>/dev/null || { echo "perf_record: $scene exited before the menu" >&2; exit 1; }
	sleep 0.5
done
pid=""
for candidate in $(pgrep -f -- "--out=$out/$scene.json"); do
	[ "$(readlink "/proc/$candidate/exe")" = "$(realpath "$godot")" ] && pid=$candidate
done
[ -n "$pid" ] || { echo "perf_record: no $godot process for $scene" >&2; exit 1; }
perf record -e cycles:u -F 999 -g --user-callchains -p "$pid" -o "$out/$scene.perf.data" >/dev/null 2>&1
wait "$waiter"
ran=$?
if [ "$ran" = 0 ] && [ -n "$made" ] && ! grep -qE 'SCRIPT ERROR|SHADER ERROR' "$log"; then rm -rf "$state"; fi
perf report -i "$out/$scene.perf.data" --stdio --no-children --sort comm,dso 2>/dev/null | grep -v '^$' | head -60 >"$out/$scene.by-thread-dso.txt"
perf report -i "$out/$scene.perf.data" --stdio --no-children --sort symbol -g none --percent-limit 0.3 2>/dev/null | grep -v '^$' >"$out/$scene.self.txt"
perf report -i "$out/$scene.perf.data" --stdio --children --sort symbol -g none --percent-limit 1 2>/dev/null | grep -v '^$' >"$out/$scene.inclusive.txt"
