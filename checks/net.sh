#!/usr/bin/env bash
# The proof of the net in three parts: the source as it is, the source before the change, the net's older tests.
# Import first. Everything is written to artifacts/local/checks/report.txt.
set -uo pipefail
source "$(dirname "$0")/common.sh"
for park in dam crown islands; do room_for 4; one green 60 park_net_kept_test --parks=park_$park & done
for stage in 1 2 5 6; do room_for 4; one green 60 park_net_memory_test --stage=$stage & done
for phase in 2 4; do room_for 4; one green 120 park_net_room_test --phase=$phase & done
room_for 4; one red 60 park_net_room_test --phase=2 --plant-open &
room_for 4; one red 60 park_net_kept_test --parks=park_dam --plant-shut &
room_for 4; one red 60 park_net_memory_test --stage=3 --plant-forget &
wait
git apply checks/old.patch || { echo "THE OLD SOURCE DID NOT GO IN" >> "$REPORT"; exit 2; }
LABEL=old one red 120 park_net_room_test --phase=2
git apply -R checks/old.patch || exit 2
args=(); for t in park_way_back park_rescue dam_gate_side dam_way_to_yard moment_watch park_dam_rim_roll invariant_runtime fight_watch park_trestle_under_rescue net_deck_fall isles_rescue catch_net park_park_sinkhole park_pockets flume_gate; do args+=(--test "${t}_test"); done
mkdir -p "$OUT/home-older"
XDG_DATA_HOME="$OUT/home-older" SMOKE_LONG_LIMITS=1 SMOKE_JOBS=2 node scripts/sketch-smoke.mjs --sketch core-loop "${args[@]}" > "$OUT/older.log" 2>&1
{ echo "== older tests, exit $?"; grep -aE "^(PASS|FAIL|NO VERDICT) |^  >> |SCRIPT ERROR" "$OUT/older.log" | cut -c1-600; grep -a -A12 "^skipped " "$OUT/older.log" | cut -c1-300; echo "== ALL DONE"; } >> "$REPORT"
cat "$REPORT"
