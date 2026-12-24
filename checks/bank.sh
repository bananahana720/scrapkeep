#!/usr/bin/env bash
# A lost ball never comes back under the skin of a tube's bank: green on the source as it is, red on the source before the
# net asked for room, and red with each fault. Import first. Everything is written to artifacts/local/checks/report.txt.
set -uo pipefail
source "$(dirname "$0")/common.sh"
S=sketches/core-loop/src/world/safe_ground.gd
one green 60 park_net_bank_test &
one green 120 park_net_bank_test &
one red 60 park_net_bank_test --plant-open &
wait
git apply checks/old.patch || { echo "THE OLD SOURCE DID NOT GO IN" >> "$REPORT"; exit 2; }
LABEL=old one red 60 park_net_bank_test
git apply -R checks/old.patch || exit 2
perl -0pi -e 's/if _room\.call\([^\n]*\):\n/if true:\n/' $S
if git diff --quiet -- $S; then echo "FAULT NOT PLANTED" >> "$REPORT"; exit 2; fi
LABEL=no-room-asked one red 60 park_net_bank_test
git checkout -- $S
grep -a "^\[bank\]" "$OUT"/*park_net_bank_test*.log | sed 's/^.*checks.//' | cut -c1-600 >> "$REPORT"
echo "== ALL DONE" >> "$REPORT"
cat "$REPORT"
