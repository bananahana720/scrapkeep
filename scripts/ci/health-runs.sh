#!/usr/bin/env bash
set -uo pipefail
s=$1
out=$PWD/artifacts/local/health
pilots=(runner_gunner pylon_engineer tarn remembered_cannon)
for cell in newcomer-old newcomer-new expert-old expert-new; do
  mkdir -p "$out/$cell" "$out/state-$cell"
  old=""
  [ "${cell#*-}" = old ] && old=1
  OLD_CROWDS=$old XDG_DATA_HOME=$out/state-$cell "$GODOT_BIN" --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/pace_log.gd -- \
    "--out=$out/$cell" --policy=skipper "--seeds=$s" "--pilot=${pilots[$(((s - 1) % 4))]}" --gate=1 --warm-band=1 "--band=${cell%-*}" \
    --attempt=1 --stage-limit=700 --hold-health=1 >"$out/$cell.log" 2>&1 &
done
wait
for cell in newcomer-old newcomer-new expert-old expert-new; do
  f=$out/$cell/pace-$s.ndjson
  echo "RUN $cell.$s $(grep -c 'SCRIPT ERROR' "$out/$cell.log") errors, $(wc -l <"$f") rows, $(grep -c '"k":"kill"' "$f") kills"
  grep -E '"k":"(run|blow|mend|paid|tick|beat|end)"' "$f" | gzip -9 | base64 -w 4000 | sed "s/^/ROWS $cell.$s /"
done
