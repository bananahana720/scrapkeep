#!/usr/bin/env bash
# Throwaway: set n plays four whole games, one a core. Bands turn with the set, so twelve sets give sixteen of each.
set -uo pipefail
n=$1
out=$PWD/artifacts/local/health
pilots=(runner_gunner pylon_engineer demolitions_caster remembered_cannon)
bands=(expert newcomer novice)
cells=()
for i in 0 1 2 3; do
  k=$(((n - 1) * 4 + i))
  band=${bands[$((k % 3))]}
  s=$((k / 3 + 1))
  cell=$band-$s
  cells+=("$cell")
  mkdir -p "$out/$cell" "$out/state-$cell"
  XDG_DATA_HOME=$out/state-$cell timeout 9000 "$GODOT_BIN" --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/pace_log.gd -- \
    "--out=$out/$cell" --policy=skipper "--seeds=$s" "--pilot=${pilots[$((s % 4))]}" --gate=1 --warm-band=1 "--band=$band" \
    --attempt=1 --stage-limit=900 >"$out/$cell.log" 2>&1 &
done
wait
for cell in "${cells[@]}"; do
  f=$(ls "$out/$cell"/pace-*.ndjson)
  echo "RUN $cell $(grep -c 'SCRIPT ERROR' "$out/$cell.log") errors, $(wc -l <"$f") rows"
  grep 'SCRIPT ERROR' -A3 "$out/$cell.log" | head -8
  grep -E '"k":"(run|blow|mend|part|tick|beat|end)"' "$f" | gzip -9 | base64 -w 4000 | sed "s/^/ROWS $cell /"
done
