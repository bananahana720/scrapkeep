#!/usr/bin/env bash
# Builds the Godot that runs our headless tests: 4.7.2-stable plus parse-once.patch.
#   scripts/test-engine/build.sh [JOBS]
# Stock Godot reads and checks each script about three times when a test starts the whole game: for the scripts that use
# it, to compile it, and for the editor's list of exports. This build does it once, and looks up names where stock walks
# lists. It starts the game in a third of the processor time. Imports, exports and drawn runs keep the stock engine.
# The result is ~/.cache/scrapkeep-engine/godot-tests. Delete that file to go back to stock.
# GitHub builds the same file for its test machines: .github/workflows/test-engine.yml.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); jobs=${1:-6}; tag=4.7.2-stable
commit=$(sed -n 's/^commit=//p' "$here/source.txt")
home=$HOME/.cache/scrapkeep-engine; src=$home/build-$tag
mkdir -p "$home"
[ -d "$src" ] || git clone -q --depth 1 -b "$tag" https://github.com/godotengine/godot.git "$src"
[ "$(git -C "$src" rev-parse HEAD)" = "$commit" ] || { echo "$tag is not the commit in source.txt" >&2; exit 1; }
git -C "$src" checkout -q -- modules/gdscript
git -C "$src" apply "$here/parse-once.patch"
[ -x "$home/venv/bin/scons" ] || python3 -m venv "$home/venv"
"$home/venv/bin/pip" -q install --require-hashes --only-binary :all: -r "$here/requirements.txt"
case $(uname -s) in
  Darwin) flags="platform=macos arch=arm64 vulkan=no angle=no accesskit=no"; out=godot.macos.editor.arm64 ;;
  *) flags="platform=linuxbsd wayland=no"; out=godot.linuxbsd.editor.x86_64 ;;
esac
cd "$src"
# shellcheck disable=SC2086
nice -n 10 "$home/venv/bin/scons" $flags target=editor optimize=speed debug_symbols=no lto=none -j"$jobs"
cp "bin/$out" "$home/godot-tests.new"
"$home/godot-tests.new" --version
mv "$home/godot-tests.new" "$home/godot-tests"
echo "ready: $home/godot-tests"
