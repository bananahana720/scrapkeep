#!/usr/bin/env bash
# The net in five whole parks, and the fight round the water tubes with 60 and 120 physics steps a second.
# Import first. Everything is written to artifacts/local/checks/report.txt.
set -uo pipefail
source "$(dirname "$0")/common.sh"
for park in dam flume pit islands crown; do room_for 3; one green 60 park_net_kept_test --parks=park_$park & done
for rate in 120 60; do for phase in 2 4; do room_for 3; one green "$rate" park_net_room_test --phase=$phase --rate=$rate & done; done
wait
grep -a "physics at" "$OUT"/*.log | sed 's/^.*checks.//' >> "$REPORT"
echo "== ALL DONE" >> "$REPORT"
cat "$REPORT"
