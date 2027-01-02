#!/usr/bin/env bash
# Keeps the graphics card late on purpose and reads back every mesh that was sent meanwhile, in both engines by turns.
#   scripts/mac-engine/prove.sh <new folder> [RUNS]
# It ends well when the card was late in every run and the mended engine lost nothing. How often the engine as it is loses
# something is the other half of the answer. card_failed above 0: the system stopped the work itself, so that run says nothing. Only the
# mended engine reports that; it stands in for the other one, which gets the same work.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); mkdir "$1"; out=$(cd "$1" && pwd); runs=${2:-10}
engines=$HOME/.cache/scrapkeep-engine/mac; bad=0
count() { grep -c "$1" "$log" || true; }
# quirk: without a debugger a hidden Godot on a Mac crashes as it starts, and --debug is one.
hidden="--embedded --rendering-driver metal --debug --skip-breakpoints --ignore-error-breaks"
for run in $(seq "$runs"); do
  for engine in godot-as-it-is godot-mended; do
    log=$out/$engine-$run.log
    # shellcheck disable=SC2086
    HOME=$out/home "$engines/$engine" $hidden --audio-driver Dummy --resolution 320x180 \
      --path "$here/proof" --script proof.gd >"$log" 2>&1 || true
    if ! grep -q '^PROOF' "$log"; then
      echo "$engine $run: no answer, neither lost nor kept: $(grep -m1 -iE 'crashed|signal|error' "$log" || echo 'see its log')" | tee -a "$out/results.txt"
      bad=1
      continue
    fi
    waits=$(count 'timeout waiting for fence'); failed=$(count 'Metal command buffer failed')
    echo "$engine $run: $(grep '^PROOF' "$log") waits=$waits card_failed=$failed" | tee -a "$out/results.txt"
    [ "$waits" -gt 0 ] || { echo "  the card was not late, this run proves nothing" | tee -a "$out/results.txt"; bad=1; }
    [ "$failed" = 0 ] || bad=1
    [ "$engine" = godot-as-it-is ] || grep -q '^PROOF lost: 0 of [0-9]* meshes from loader threads, 0 of ' "$log" || bad=1
  done
done
[ "$bad" = 0 ] && echo "the mended engine lost nothing" || echo "NOT proven, see above"
exit "$bad"
