#!/usr/bin/env bash
# Builds the Godot that runs our headless tests: 4.7.2-stable plus parse-once.patch.
#   scripts/test-engine/build.sh [JOBS]
# Stock Godot parses each script again whenever its parse tree was let go, about 3.5 times per script when a test
# starts the whole game. With SCRAPKEEP_KEEP_PARSERS=2 in the environment this build parses every script once and
# writes no editor help. Without the variable it works like stock. Exports and drawn runs keep the stock engine.
# The result is ~/.cache/scrapkeep-engine/godot-tests. Delete that file to go back to stock.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); jobs=${1:-6}; tag=4.7.2-stable
home=$HOME/.cache/scrapkeep-engine; src=$home/build-$tag
mkdir -p "$home"
[ -d "$src" ] || git clone -q --depth 1 -b "$tag" https://github.com/godotengine/godot.git "$src"
git -C "$src" checkout -q -- modules/gdscript
git -C "$src" apply "$here/parse-once.patch"
[ -x "$home/venv/bin/scons" ] || { python3 -m venv "$home/venv"; "$home/venv/bin/pip" -q install scons; }
case $(uname -s) in
  Darwin) flags="platform=macos arch=arm64 vulkan=no angle=no accesskit=no"; out=godot.macos.editor.arm64 ;;
  *) flags="platform=linuxbsd"; out=godot.linuxbsd.editor.x86_64 ;;
esac
cd "$src"
# shellcheck disable=SC2086
nice -n 10 "$home/venv/bin/scons" $flags target=editor optimize=speed debug_symbols=no lto=none -j"$jobs"
cp "bin/$out" "$home/godot-tests.new"
"$home/godot-tests.new" --version
mv "$home/godot-tests.new" "$home/godot-tests"
echo "ready: $home/godot-tests"
