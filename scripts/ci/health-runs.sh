#!/usr/bin/env bash
set -uo pipefail
first=$1
out=$PWD/artifacts/local/health
pilots=(runner_gunner pylon_engineer tarn remembered_cannon)
for s in $(seq "$first" $((first + 3))); do
  mkdir -p "$out/$s" "$out/state-$s"
  XDG_DATA_HOME=$out/state-$s "$GODOT_BIN" --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/pace_log.gd -- \
    "--out=$out/$s" --policy=skipper "--seeds=$s" "--pilot=${pilots[$(((s - 1) % 4))]}" --gate=1 --warm-band=1 --band=newcomer \
    --attempt=1 --stage-limit=700 --hold-health=1 >"$out/$s.log" 2>&1 &
done
wait
for s in $(seq "$first" $((first + 3))); do
  echo "RUN $s $(grep -c 'SCRIPT ERROR' "$out/$s.log") errors, $(wc -l <"$out/$s/pace-$s.ndjson") rows"
  grep -E '"k":"(run|blow|mend|paid|tick|beat|end)"' "$out/$s/pace-$s.ndjson" | gzip -9 | base64 -w 4000 | sed "s/^/ROWS $s /"
done
