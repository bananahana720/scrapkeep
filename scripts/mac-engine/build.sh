#!/usr/bin/env bash
# Builds Godot 4.7.2 for an Apple processor twice with the same switches: as it is, and with wait-for-the-card.patch.
#   scripts/mac-engine/build.sh [JOBS]
# Stock Godot waits one second for the graphics card on a Mac, then uses memory again that the card still reads. Whatever
# was on its way then arrives broken: meshes, textures, anything. The patch is Godot's own repair, fitted to 4.7.2:
# https://github.com/godotengine/godot/pull/125941 by Stuart Carnie, MIT licence, in Godot from 4.9. Delete this folder then.
# The results are ~/.cache/scrapkeep-engine/mac/godot-as-it-is and godot-mended. Nothing else on the computer changes, and
# no start of the game uses them unless GODOT_BIN names one. scripts/mac-engine/prove.sh compares the two.
set -euo pipefail
[ "$(uname -s) $(uname -m)" = "Darwin arm64" ] || { echo "this needs a Mac with an Apple processor" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd); jobs=${1:-$(sysctl -n hw.perflevel0.logicalcpu)}; tag=4.7.2-stable
home=$HOME/.cache/scrapkeep-engine; out=$home/mac; src=$out/source-$tag
mkdir -p "$out"
[ -d "$src" ] || git clone -q --depth 1 -b "$tag" https://github.com/godotengine/godot.git "$src"
[ -x "$home/venv/bin/scons" ] || { python3 -m venv "$home/venv"; "$home/venv/bin/pip" -q --no-cache-dir install scons; }
build() {
  nice -n 10 "$home/venv/bin/scons" platform=macos arch=arm64 vulkan=no angle=no accesskit=no \
    target=editor optimize=speed debug_symbols=no lto=none -j"$jobs"
  cp bin/godot.macos.editor.arm64 "$out/$1.new"
  "$out/$1.new" --version
  mv "$out/$1.new" "$out/$1"
}
cd "$src"
git checkout -q -- drivers/metal
build godot-as-it-is
git apply "$here/wait-for-the-card.patch"
build godot-mended
echo "ready: $out/godot-as-it-is and $out/godot-mended"
