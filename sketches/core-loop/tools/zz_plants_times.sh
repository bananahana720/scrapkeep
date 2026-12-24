#!/usr/bin/env bash
# Headless on a Mac: what the park plants cost, in pieces and at the crossing. Run from the repository root.
set -u
{
H=$PWD/artifacts/local/plants-home
mkdir -p "$H"
export HOME=$H XDG_DATA_HOME=$H/d XDG_CONFIG_HOME=$H/c XDG_CACHE_HOME=$H/x
FLORA=sketches/core-loop/src/world/flora.gd
TERRAIN=sketches/core-loop/src/world/terrain.gd
trap 'git checkout -q -- $FLORA $TERRAIN sketches/core-loop/assets/park; rm -f sketches/core-loop/tests/zz_plant_crossing.gd*' EXIT
node scripts/import-stamp.mjs import > "$H/import.log" 2>&1 || { echo "DID NOT RUN: import failed"; tail -5 "$H/import.log"; exit 4; }
G() { perl -e 'alarm shift; exec @ARGV' "$LIMIT" "$GODOT_BIN" --headless --audio-driver Dummy --path sketches/core-loop "$@" 2>&1; }
LIMIT=600

echo "=== timings"
G -s res://tools/park_plant_frames.gd | grep -E "^park_plant_frames|SCRIPT ERROR|^ +at: " | cut -c1-900

echo "=== the crossing, in a bot's run (args: stage, hurried)"
cp sketches/core-loop/tools/zz_plant_crossing.gd.txt sketches/core-loop/tests/zz_plant_crossing.gd
for row in "1 0" "1 1" "5 0" "5 1"; do
	set -- $row
	out=$H/cross-$1-$2
	rm -rf "$out"
	mkdir -p "$out"
	export HURRY=$2
	G -s res://tests/zz_plant_crossing.gd -- --out="$out" --policy=completionist --seeds=1 \
		--from-stage="$1" --wall-clock=1 --threaded-stages=1 > "$out/run.log"
	echo "--- from stage $1 hurry=$2 exit=$? script_errors=$(grep -c 'SCRIPT ERROR' "$out/run.log")"
	grep -E "^plant_crossing|SCRIPT ERROR" "$out/run.log" | head -4
	tail -2 "$out/run.log" | cut -c1-200
done

exit 0
}
