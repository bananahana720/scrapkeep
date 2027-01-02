#!/usr/bin/env bash
# Draws a small busy scene with the drawing on its own thread, in the plain engine and in the mended one.
#   scripts/drawing-thread/prove.sh <new folder> [STEPS]
# It ends well when the mended engine closes with exit 0, prints no error and never makes the game wait, with the drawing
# apart and without, and when the plain one still fails. PLAIN and MENDED name other engines. Takes about a minute.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); mkdir "$1"; out=$(cd "$1" && pwd); steps=${2:-900}; bad=0
plain=${PLAIN:-${GODOT_BIN:-godot}}; mended=${MENDED:-$HOME/.cache/scrapkeep-engine/drawing-thread/godot-mended}
# A hidden picture: an own screen on Linux, no window on a Mac. quirk: a hidden Godot on a Mac starts only with a debugger.
if [ "$(uname -s)" = Darwin ]; then screen=(); hidden=(--embedded --rendering-driver metal --debug --skip-breakpoints --ignore-error-breaks)
else screen=(xvfb-run -a); hidden=(); fi
# quirk: a Mac has no `timeout`.
limit=(); if command -v timeout >/dev/null; then limit=(timeout 120); fi
# Prints "exit errors waits".
draw() {
  local log=$out/$1-$3.log code=0
  env HOME="$out/own" XDG_DATA_HOME="$out/saves" ${limit[@]+"${limit[@]}"} ${screen[@]+"${screen[@]}"} "$2" ${hidden[@]+"${hidden[@]}"} --audio-driver Dummy \
    --resolution 320x180 --path "$here/proof" --render-thread "$3" --script proof.gd -- --steps="$steps" >"$log" 2>&1 || code=$?
  grep -q '^proof:' "$log" || code="$code, no answer"
  echo "$code, $(grep -c '^ERROR' "$log" || true) errors, $(grep -c 'RenderingServer synchronizations' "$log" || true) waits"
}
mkdir -p "$out/own" "$out/saves"
for mode in safe separate; do
  said=$(draw mended "$mended" "$mode"); echo "mended $mode: exit $said" | tee -a "$out/results.txt"
  [ "$said" = "0, 0 errors, 0 waits" ] || bad=1
done
said=$(draw plain "$plain" separate); echo "plain separate: exit $said" | tee -a "$out/results.txt"
if [ "$said" = "0, 0 errors, 0 waits" ]; then echo "  the plain engine did well too, so this proves nothing" | tee -a "$out/results.txt"; bad=1; fi
[ "$bad" = 0 ] && echo "the mended engine draws apart without a fault" || echo "NOT proven, see above"
exit "$bad"
