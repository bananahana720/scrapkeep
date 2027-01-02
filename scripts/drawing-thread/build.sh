#!/usr/bin/env bash
# Builds Godot 4.7.2 with drawing-thread.patch, so that the game can run with --render-thread separate.
#   scripts/drawing-thread/build.sh [--count] [JOBS]
# Most of the patch is Godot's own later repairs, fitted to 4.7.2 (MIT licence, in Godot from 4.9; delete this folder then):
#   - closing hands the graphics card back to the main thread, so the game closes without an abort and saves its shaders
#   - moving batches are updated on the drawing thread, not beside it
#   - the drawing has a thread of its own and no longer takes turns with the worker threads
#   - a paint that is freed leaves the list of changed paints safely, and particles that appear no longer make the game wait
#   - a picture that is sent to the card again is copied first, as a font goes on drawing letters into it meanwhile; this
#     one is our own repair
# --count builds a second one that warns of every wait of the game for the drawing (tools/render_waits.gd lists them).
# The results are ~/.cache/scrapkeep-engine/drawing-thread/godot-mended and godot-counting. No start of the game uses them
# unless GODOT_BIN names one. scripts/drawing-thread/prove.sh compares the mended one with the plain one.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); tag=4.7.2-stable; name=godot-mended
if [ "${1:-}" = --count ]; then name=godot-counting; shift; fi
home=$HOME/.cache/scrapkeep-engine; out=$home/drawing-thread; src=$out/source-$tag
case "$(uname -s)" in
  Linux) jobs=${1:-$(( $(nproc) / 2 ))}; made=bin/godot.linuxbsd.editor.x86_64; options=(platform=linuxbsd) ;;
  Darwin) jobs=${1:-$(sysctl -n hw.perflevel0.logicalcpu)}; made=bin/godot.macos.editor.arm64; options=(platform=macos arch=arm64 vulkan=no angle=no) ;;
  *) echo "this builds on Linux and on a Mac" >&2; exit 1 ;;
esac
mkdir -p "$out"
[ -d "$src" ] || git clone -q --depth 1 -b "$tag" https://github.com/godotengine/godot.git "$src"
[ -x "$home/venv/bin/scons" ] || { python3 -m venv "$home/venv"; "$home/venv/bin/pip" -q --no-cache-dir install scons; }
cd "$src"
git checkout -q -- .
git apply "$here/drawing-thread.patch"
# On a Mac the picture needs the other repair too.
mac=$here/../mac-engine/wait-for-the-card.patch
if [ "$(uname -s)" = Darwin ] && [ -f "$mac" ]; then git apply "$mac"; fi
if [ "$name" = godot-counting ]; then
  check='Engine::get_singleton()->notify_frame_server_synced())) {'
  grep -qF "$check" servers/server_wrap_mt_common.h
  sed -i.was "s/Engine::get_singleton()->notify_frame_server_synced())) {/true)) {/" servers/server_wrap_mt_common.h
fi
nice -n 10 "$home/venv/bin/scons" "${options[@]}" target=editor optimize=speed debug_symbols=no lto=none accesskit=no -j"$jobs"
cp "$made" "$out/$name.new"
"$out/$name.new" --version
mv "$out/$name.new" "$out/$name"
echo "ready: $out/$name"
