#!/bin/bash
# The ball 1, 2 and 4 m from walls and buildings of one park, the view turned all the way round. Nothing is drawn.
# From the root of a checkout: bash scratch/walls-check.sh STAGE...   (1 to 6)
# Results in $CLOUD_OUT, or artifacts/local/walls-check: SUM and WORST lines in stage-N.txt
set -u
R="$(cd "$(dirname "$0")/.." && pwd)"; cd "$R"
OUT="${CLOUD_OUT:-$R/artifacts/local/walls-check}"; case "$OUT" in /*) ;; *) OUT="$R/$OUT";; esac
export HOME="$R/artifacts/local/walls-check-home"; export XDG_DATA_HOME="$HOME" XDG_CONFIG_HOME="$HOME" XDG_CACHE_HOME="$HOME"
G="${GODOT_BIN:-godot}"; P="$R/sketches/core-loop"; mkdir -p "$HOME" "$OUT"
[ -d "$P/.godot/imported" ] || "$G" --headless --path "$P" --import > "$OUT/import.log" 2>&1
cp scratch/walls_check.txt "$P/tools/walls_check.gd"
git rev-parse HEAD > "$OUT/state.txt"; bad=0
for s in "$@"; do
	export HOME="$R/artifacts/local/walls-check-home/$s"; export XDG_DATA_HOME="$HOME" XDG_CONFIG_HOME="$HOME" XDG_CACHE_HOME="$HOME"; mkdir -p "$HOME"
	"$G" --headless --audio-driver Dummy --fixed-fps 60 --path "$P" -s res://tools/walls_check.gd -- --stage=$s ${MORE:-} > "$OUT/stage-$s.log" 2>&1
	echo "stage $s exit $?" >> "$OUT/state.txt"
	grep '^HEAD\|^PLACE\|^SLOPES\|^PARK\|^SUM\|^WORST\|^DONE\|SCRIPT ERROR\|Parse Error' "$OUT/stage-$s.log" | sort -u > "$OUT/stage-$s.txt"
	grep -q '^DONE' "$OUT/stage-$s.txt" || bad=1
done
rm "$P/tools/walls_check.gd"
cat "$OUT/state.txt"; cat "$OUT"/stage-*.txt; exit $bad
