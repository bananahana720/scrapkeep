#!/usr/bin/env bash
# The rides that press boost, with the trial's boost direction as the game's own: 0 roll, 1 key.
# The value is written into this checkout's tuning.gd, so that games a test starts by itself have it too.
# Only for a throw-away checkout: tools/boost_trial_rides.sh VALUE OUTDIR [together|alone]
set -euo pipefail
value=$1
out=$2
part=${3:-both}
cd "$(dirname "$0")/.."
command -v godot >/dev/null
mkdir -p "$out"
sed -i -E "/\"key\": \"boost_steer\"/ s/\"value\": [0-9.]+/\"value\": $value.0/" src/movement/tuning.gd
grep -q "\"key\": \"boost_steer\".*\"value\": $value.0" src/movement/tuning.gd

together="perch_roll traversal_measure camp_way_out camp_canyon view_frame pit_shaft input_buffer_responsiveness harpoon_canon
harpoon_line waking_rim_boost boss_ring_drive w45_combat_feel w45_verb_items contact_approach throw_line_game throw_line
throw_machines tube_mouth steer_at_speed tree_play bot_plant_climb bot_gate_leg_limit"
alone="flume_ram_only bot_flume_exit bot_highdraft_lift bot_basin_exit loop_bot crown_warden_bot"

one() {
	local name=$1 fps from=$SECONDS code=0
	fps=$(head -5 "tests/${name}_test.gd" | sed -nE 's/^# *smoke:.*fixed-fps=([0-9]+).*/--fixed-fps \1/p')
	# shellcheck disable=SC2086
	timeout 900 godot --headless --audio-driver Dummy $fps --path . -s "res://tests/${name}_test.gd" >"$2/$name.log" 2>&1 || code=$?
	printf '%s exit %s, %s s, %s failing, %s script errors\n' "$name" "$code" "$((SECONDS - from))" \
		"$(grep -c -- '-> FAIL' "$2/$name.log" || true)" "$(grep -c 'SCRIPT ERROR' "$2/$name.log" || true)" | tee -a "$2/summary.txt"
}
export -f one
# shellcheck disable=SC2086
[ "$part" = alone ] || printf '%s\n' $together | xargs -P 3 -I{} bash -c 'one "$1" "$2"' _ {} "$out"
[ "$part" = together ] || for name in $alone; do one "$name" "$out"; done
