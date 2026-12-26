#!/usr/bin/env bash
# Starts the test room with every prototype in it, with a save folder of its own.
# play-room.sh       from the first one
# play-room.sh 3     from number 3
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
export XDG_DATA_HOME="$root/artifacts/local/play-room-save"
mkdir -p "$XDG_DATA_HOME"
exec "${GODOT:-godot}" --path "$root/sketches/core-loop" "${@:2}" -- --yard=sandbox --proto="${1:-1}"
