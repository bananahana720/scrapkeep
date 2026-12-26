#!/usr/bin/env bash
# step-flip.sh [TICKS] [SEEDS] : forty machines in the Flume without a picture. Parts of the step are switched off for 128 steps and on
# again, all in one game, so a machine that slows down meets both alike. Then: python3 -I scripts/step-flip-sum.py artifacts/local/step-flip/TICKS-*/run.log
# To judge a change: put its old and new text under `ch` behind a static flag, set the flag in _set_off() of tools/step_flip.gd, name it in `flips`.
set -uo pipefail
T=$(git rev-parse --show-toplevel); ticks=${1:-7680}; cd "$T"
for seed in ${2:-1 2 3 4}; do d=$T/artifacts/local/step-flip/$ticks-$seed; mkdir -p $d/data
python3 - $d $seed $ticks <<'P'
import json,sys
d,seed,ticks=sys.argv[1],int(sys.argv[2]),int(sys.argv[3])
ch=[["res://src/combat/enemy.gd","const SAME_PLACE_M := 0.8\n","const SAME_PLACE_M := 0.8\nstatic var flip_iron := false\nstatic var flip_press := false\nstatic var flip_react := false\n"],
["res://src/combat/enemy.gd","\tvar before := velocity\n\tmove_and_slide()\n","\tvar before := velocity\n\tmove_and_slide()\n\tif flip_iron:\n\t\treturn\n"],
["res://src/combat/chaser.gd","const REAR_TURN := 4.0\n","const REAR_TURN := 4.0\nstatic var flip_turn := false\n"],
["res://src/combat/chaser.gd","func _turn_rear(dt: float) -> void:\n","func _turn_rear(dt: float) -> void:\n\tif flip_turn:\n\t\treturn\n"]]
ch+=[["res://src/combat/enemy.gd",'\telif row["react"] != "":\n','\telif row["react"] != "" and not flip_react:\n'],
["res://src/combat/enemy.gd",'\tif push <= 0.0 or _braced():\n','\tif push <= 0.0 or flip_press or _braced():\n'],
["res://src/combat/enemy.gd",'\tif float(row["slow"]) > 0.0 and bool(body["slows"]):\n','\tif float(row["slow"]) > 0.0 and not flip_press and bool(body["slows"]):\n']]
json.dump(dict(id="s4_horde60",stage=2,map="park_flume",packs=10,mobs=40,warmup_s=4,sample_s=8,parts=5,fight="undying",seed=seed,ticks=ticks,changes=ch,flips=["press","react","shot","back","all"]),open(d+'/target.json','w'))
P
[ $? = 0 ] || exit 1
XDG_DATA_HOME=$d/data godot --headless --audio-driver Dummy --path $T/sketches/core-loop --script res://tools/step_flip.gd -- $d/target.json > $d/run.log 2>&1; echo "seed $seed exit $?"
grep -E '^FLIP|NOT FOUND|SETUP OK' $d/run.log | cut -c1-200; grep -E 'SCRIPT ERROR|Parse Error' $d/run.log | sort | uniq -c | head -5
done
