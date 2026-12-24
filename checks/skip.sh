#!/usr/bin/env bash
# A rising skip never covers a ball: the hoist as it is, then the hoist as it was before it was filled, as the control.
# Import first. Everything is written to artifacts/local/checks/report.txt.
set -uo pipefail
source "$(dirname "$0")/common.sh"
LABEL=solid one green 60 park_net_skip_rise_test --case=set_down &
LABEL=solid one green 60 park_net_skip_rise_test --case=corner &
wait
git apply checks/hollow.patch || { echo "THE OLD HOIST DID NOT GO IN" >> "$REPORT"; exit 2; }
LABEL=hollow one either 60 park_net_skip_rise_test --case=set_down &
LABEL=hollow one either 60 park_net_skip_rise_test --case=corner &
LABEL=hollow one red 60 park_net_skip_rise_test --case=set_down --rise=1.4 --plant-low &
wait
git apply -R checks/hollow.patch || exit 2
echo "== ALL DONE" >> "$REPORT"
cat "$REPORT"
