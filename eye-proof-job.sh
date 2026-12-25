#!/bin/bash
# Stills, old beside new: loose pieces before the lens. About 7 minutes, drawn, one drawn game at a time (book 2 places).
# Run from the root of a clean, imported checkout of 4b9a96bac0. It writes artifacts/local/eye-proof, and one untracked tool that it takes away again.
E="$(pwd -P)"; OUT="$E/artifacts/local/eye-proof"; mkdir -p "$OUT/own" "$OUT/tmp"
TOOL="$E/sketches/core-loop/tools/eye_proof_tmp.gd"
export HOME="$OUT/own" TMPDIR="$OUT/tmp" XDG_DATA_HOME="$OUT/own/data" XDG_CONFIG_HOME="$OUT/own/config" XDG_CACHE_HOME="$OUT/own/cache"
no() { echo "VERDICT nothing started: $1"; exit 95; }
[ -n "$GODOT_BIN" ] || no "GODOT_BIN is not set"
[ "$(git rev-parse HEAD)" = 4b9a96bac0f85a0a1a294021dadd81d47bf3a19a ] || no "HEAD is not 4b9a96bac0"
git diff --quiet HEAD -- sketches/core-loop || no "sketches/core-loop has changes"
[ -d sketches/core-loop/.godot ] && [ ! -L sketches/core-loop/.godot ] || no "sketches/core-loop/.godot is missing or a link: import here first"
[ ! -e "$TOOL" ] || no "$TOOL is already there"
base64 -D <<'GD' 2>/dev/null | gunzip > "$TOOL"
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
2dHKadxw5x7SR/8HaTB0WpE+AAA=
GD
[ "$(shasum -a 256 "$TOOL" | cut -c1-16)" = 3f14cce02c11effb ] || rm -f "$TOOL"
[ -e "$TOOL" ] || no "the script did not arrive whole"
red=0
for c in ${CASES:-camp warden smash arrive windup}; do
  mkdir -p "$OUT/$c"
  perl -e 'alarm shift; exec @ARGV or die' 280 "$GODOT_BIN" --embedded --rendering-driver metal --debug --skip-breakpoints --ignore-error-breaks --audio-driver Dummy --resolution 1280x720 --path "$E/sketches/core-loop" \
    --fixed-fps 60 --script res://tools/eye_proof_tmp.gd -- --case=$c --out="$OUT/$c" > "$OUT/$c.log" 2>&1
  code=$?
  grep "^PAIR\|^PROOF\|^camp:\|^smash\|^LEFT\|^RED\|SCRIPT ERROR" "$OUT/$c.log" | cut -c1-200
  if [ $code -ne 0 ] || ! grep -q "^PROOF $c done" "$OUT/$c.log"; then red=1; echo "$c: exit $code"; tail -5 "$OUT/$c.log"; fi
done
[ $red = 0 ] && echo "VERDICT pictures are there: $OUT/camp, warden, smash, arrive, windup (name_old.png beside name_new.png)" || echo "VERDICT RED, see $OUT/*.log"
# Its own working files go, the pictures and logs stay.
rm -rf "$OUT/own" "$OUT/tmp"; rm -f "$TOOL" "$TOOL.uid"
exit $red
