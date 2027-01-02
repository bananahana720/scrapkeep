#!/usr/bin/env bash
# Keeps the graphics card late on purpose and reads back every mesh that was sent meanwhile, in both engines by turns.
#   scripts/mac-engine/prove.sh <new folder> [RUNS]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); mkdir "$1"; out=$(cd "$1" && pwd); runs=${2:-10}
engines=$HOME/.cache/scrapkeep-engine/mac
for run in $(seq "$runs"); do
  for engine in godot-as-it-is godot-mended; do
    HOME=$out/home "$engines/$engine" --embedded --rendering-driver metal --audio-driver Dummy --resolution 320x180 \
      --path "$here/proof" --script proof.gd >"$out/$engine-$run.log" 2>&1 || true
    echo "$engine $run: $(grep '^PROOF' "$out/$engine-$run.log" || echo 'no answer') waits=$(grep -c 'timeout waiting for fence' "$out/$engine-$run.log" || true)"
  done
done | tee "$out/results.txt"
