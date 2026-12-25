#!/bin/bash
# The Sinkhole's wall rock and roof before a lens in the wall: as it was, rock's rule, roof's rule too.
# From the root of a clean, imported checkout of the SHA in the message. One untracked tool, removed at the end.
set -u
R="$PWD"; P="$R/sketches/core-loop"; W="$R/artifacts/local/wallrock"; T="$P/tools/cam_wallrock.gd"
export HOME="$W/home" XDG_DATA_HOME="$W/home" XDG_CONFIG_HOME="$W/home" XDG_CACHE_HOME="$W/home"
[ -d "$P/.godot" ] || { echo "not an imported checkout: $R"; exit 1; }
[ -n "${GODOT_BIN:-}" ] || { echo "GODOT_BIN is not set"; exit 1; }
grep -q 'lies_in_rock(world)' "$P/src/presentation/cave_vault.gdshader" || { echo "this checkout has not both rules"; exit 1; }
[ ! -e "$T" ] || { echo "there already: $T"; exit 1; }
mkdir -p "$HOME"; trap 'rm "$T"; [ ! -e "$T.uid" ] || rm "$T.uid"' EXIT
base64 -d <<'TOOL' | gunzip -c > "$T" || exit 1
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
gtcaAAA=
TOOL
"$GODOT_BIN" --embedded --rendering-driver metal --debug --skip-breakpoints --ignore-error-breaks --audio-driver Dummy --fixed-fps 60 --resolution 1280x720 --path "$P" -s res://tools/cam_wallrock.gd -- --out="$W" > "$W/log.txt" 2>&1
echo "exit $?"; grep '^RULE\|^SKINS\|^BLACK\|^SHEET\|^DONE\|SCRIPT ERROR\|SHADER ERROR\|Parse Error' "$W/log.txt" | sort -u | head -40
ls -l "$W"/*.jpg
