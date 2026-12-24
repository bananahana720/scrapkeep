#!/usr/bin/env bash
# Headless on a Mac: the plants-over-frames test, three planted faults, the seating bake, the tests
# around the park build, timings, the crossing and old against new. Run from the repository root.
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

one() { # label
	out=$(G --script res://tests/flora_over_frames_test.gd --quit-after 200000); rc=$?
	echo "--- $1 exit=$rc script_errors=$(printf '%s\n' "$out" | grep -c 'SCRIPT ERROR')"
	printf '%s\n' "$out" | grep -E "_test: (PASS|FAIL)|FAIL|DID NOT RUN|SCRIPT ERROR|^ +at: " | cut -c1-220 | head -12
}
plant() { # label file old new
	node -e 'const fs=require("fs");const[p,a,b]=process.argv.slice(1);const t=fs.readFileSync(p,"utf8");if(t.split(a).length!==2)process.exit(1);fs.writeFileSync(p,t.split(a).join(b))' "$2" "$3" "$4" ||
		{ echo "--- $1: the fault did not go in"; return; }
	one "$1"
	git checkout -q -- "$2"
}

one "as committed"
plant "planted: use() does not finish" $TERRAIN '		_plants[target].finish()' '		pass'
plant "planted: one stand lost" $FLORA '_later(read[0], _keep.bind' '_later(read[0].slice(1), _keep.bind'
plant "planted: planting driven by the tree" $FLORA '	holder._read(path, ground, sky)
' '	holder._read(path, ground, sky)
	holder.set_process(false)
	parent.get_tree().process_frame.connect(func() -> void: holder.step())
'

echo "=== seating bake, all parks: it must change no file"
G --script res://tools/park_flora_seat.gd -- --all | grep -E "^park_flora_seat|SCRIPT ERROR" | cut -c1-200
echo "files changed by the bake: $(git status --porcelain --untracked-files=no sketches/core-loop/assets | wc -l | tr -d ' ')"
git checkout -q -- sketches/core-loop/assets/park

echo "=== the tests around the park build"
tests=""
for t in flora_drawn_ground under_the_net flora_roll park_prepare park_swap stage_entry_budget \
	stage_entry_stall_guard set_dressing_entry grapple_rigs park_anchors victory_sites \
	rivet_geometry_watch_guard park_prewarm_render_guard; do tests="$tests --test ${t}_test"; done
env SMOKE_LONG_LIMITS=1 SMOKE_JOBS=2 node scripts/sketch-smoke.mjs --sketch core-loop $tests 2>&1 |
	grep -E "PASS|FAIL|RED|DID NOT|NO VERDICT|SCRIPT ERROR|passed|failed" | cut -c1-220 | tail -30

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

echo "=== the lists of all six parks, old code against this one"
HERE=$(git rev-parse HEAD)
cp sketches/core-loop/tools/zz_plant_lists.gd.txt "$H/lists.gd"
OUTROOT=$H/plant-lists
rm -rf "$OUTROOT"
mkdir -p "$OUTROOT"
lists() { # commit tag
	git checkout -q "$1" || exit 5
	node scripts/import-stamp.mjs import > "$H/import-$2.log" 2>&1 || { echo "DID NOT RUN: import failed at $2"; tail -5 "$H/import-$2.log"; exit 4; }
	node -e 'const fs=require("fs"),p=process.argv[1];let n=0;fs.writeFileSync(p,fs.readFileSync(p,"utf8").replace(/^(\t+)multi\.instance_count = (feet|at)\.size\(\)$/gm,(line,tab,name)=>{n++;return line+"\n"+tab+"multi.set_meta(\"given\", "+(name==="at"?"[at, falls]":"[feet]")+")"}));process.exit(n===2?0:1)' $FLORA ||
		{ echo "DID NOT RUN: the tags did not go in at $2"; exit 6; }
	cp "$H/lists.gd" sketches/core-loop/tests/zz_plant_lists.gd
	export OUT=$OUTROOT/$2
	G -s res://tests/zz_plant_lists.gd --quit-after 200000 > "$H/$2.log"
	echo "--- $2 $(git rev-parse --short HEAD) exit=$? script_errors=$(grep -c 'SCRIPT ERROR' "$H/$2.log")"
	grep -E "^plant_lists|SCRIPT ERROR|^ +at: " "$H/$2.log" | cut -c1-200 | head -14
	rm -f sketches/core-loop/tests/zz_plant_lists.gd*
	git checkout -q -- $FLORA
}
lists 6b992618639bdea474696771b0ea2149e83ad0db old
lists "$HERE" new
(cd "$OUTROOT" && for f in old/*.txt; do
	park=${f#old/}
	differing=$(diff "old/$park" "new/$park" 2>&1 | grep -c '^[<>]')
	echo "$park: old $(wc -l < "old/$park" | tr -d ' ') lines, new $(wc -l < "new/$park" | tr -d ' ') lines, differing $differing"
	diff "old/$park" "new/$park" | head -3 | cut -c1-200
done)
exit 0
}
