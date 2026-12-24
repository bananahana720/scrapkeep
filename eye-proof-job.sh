#!/bin/bash
# Stills, old beside new: loose pieces before the lens. About 7 minutes, drawn, one drawn game at a time (book 2 places).
# Run from the root of a clean, imported checkout of 21591a6f2f. It changes nothing in the checkout but artifacts/local/eye-proof.
E="$(pwd -P)"; OUT="$E/artifacts/local/eye-proof"; mkdir -p "$OUT/own" "$OUT/tmp"
export HOME="$OUT/own" TMPDIR="$OUT/tmp" XDG_DATA_HOME="$OUT/own/data" XDG_CONFIG_HOME="$OUT/own/config" XDG_CACHE_HOME="$OUT/own/cache"
no() { echo "VERDICT nothing started: $1"; exit 95; }
[ -n "$GODOT_BIN" ] || no "GODOT_BIN is not set"
[ "$(git rev-parse HEAD)" = 21591a6f2ff22a9955f78ac11e83b7dffdfa663b ] || no "HEAD is not 21591a6f2f"
git diff --quiet HEAD -- sketches/core-loop || no "sketches/core-loop has changes"
base64 -D <<'GD' 2>/dev/null | gunzip > "$OUT/proof.gd"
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
AKYzNwAA
GD
[ "$(shasum -a 256 "$OUT/proof.gd" | cut -c1-16)" = e4f5458d64f95739 ] || no "the script did not arrive whole"
red=0
for c in camp warden smash arrive windup; do
  mkdir -p "$OUT/$c"
  perl -e 'alarm shift; exec @ARGV or die' 280 "$GODOT_BIN" --embedded --rendering-driver metal --debug --skip-breakpoints --ignore-error-breaks --audio-driver Dummy --resolution 1280x720 --path "$E/sketches/core-loop" \
    --fixed-fps 60 --script "$OUT/proof.gd" -- --case=$c --out="$OUT/$c" > "$OUT/$c.log" 2>&1
  code=$?
  grep "^PAIR\|^PROOF\|^camp:\|^smash\|SCRIPT ERROR" "$OUT/$c.log" | cut -c1-200
  if [ $code -ne 0 ] || ! grep -q "^PROOF $c done" "$OUT/$c.log"; then red=1; echo "$c: exit $code"; tail -5 "$OUT/$c.log"; fi
done
[ $red = 0 ] && echo "VERDICT pictures are there: $OUT/camp, warden, smash, arrive, windup (name_old.png beside name_new.png)" || echo "VERDICT RED, see $OUT/*.log"
# Its own working files go, the pictures and logs stay.
rm -rf "$OUT/own" "$OUT/tmp" "$OUT/proof.gd"
exit $red
