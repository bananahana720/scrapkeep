#!/bin/sh
if [ $# -eq 0 ]; then
  echo "usage, from a checkout's root: sh $0 tests/a_test.gd tests/b_test.gd ...  (JOBS=n sets how many run at once, 6 by default)" >&2
  exit 2
fi
export PATH=/opt/homebrew/bin:$PATH
GODOT_BIN="${GODOT_BIN:-$HOME/Applications/Godot_4.7.2.app/Contents/MacOS/Godot}"
OUT="$PWD/artifacts/local/gate-check"
if [ "$1" = "--one" ]; then
  n=$(basename "$2" .gd)
  H="$PWD/artifacts/local/mac-home/named-$n"
  mkdir -p "$H" "$OUT"
  env HOME="$H" "$GODOT_BIN" --headless --path sketches/core-loop -s "$2" > "$OUT/named-$n.log" 2>&1
  code=$?
  verdict="$(grep -E "^$n: (PASS|FAIL)" "$OUT/named-$n.log" | tail -1 | cut -c1-100)"
  case "$code:$verdict" in
    "0:$n: PASS"*) echo "$n PASS ${verdict#"$n: PASS"}" ;;
    *) echo "$n FAIL exit $code ${verdict:-printed no verdict; see $OUT/named-$n.log}" ;;
  esac
  exit 0
fi
for t in "$@"; do printf '%s\n' "$t"; done | xargs -P "${JOBS:-6}" -n 1 sh "$0" --one
