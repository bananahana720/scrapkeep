#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SKETCH="$(cd "$HERE/../../.." && pwd)"
OUT="${1:-$SKETCH/assets/models/ambient}"
mkdir -p "$OUT"
LOG="$(mktemp)"
for path in "$HERE"/*.py; do
  recipe="$(basename "$path" .py)"
  case "$recipe" in _*|registry_fragment) continue ;; esac
  REC_LOG="$(mktemp)"
  if ! nice -n 10 blender -b --threads 2 --python-exit-code 1 -P "$path" -- --out "$OUT/$recipe.glb" > "$REC_LOG" 2>&1; then
    cat "$REC_LOG" >> "$LOG"
    grep -E "^AMBIENT_EXPORT|Error|Traceback" "$REC_LOG" || true
    rm -f "$REC_LOG"
    echo "recipe $recipe failed; see $LOG" >&2
    exit 1
  fi
  cat "$REC_LOG" >> "$LOG"
  grep -E "^AMBIENT_EXPORT|Error|Traceback" "$REC_LOG" || true
  rm -f "$REC_LOG"
  if grep -q "Traceback" "$LOG"; then
    echo "recipe $recipe failed; see $LOG" >&2
    exit 1
  fi
done
if [ "$OUT" = "$SKETCH/assets/models/ambient" ]; then
  python3 "$HERE/registry_fragment.py" "$LOG" > "$SKETCH/assets/registry.d/nb3_wildlife.json"
  echo "wrote assets/registry.d/nb3_wildlife.json"
fi
rm -f "$LOG"
