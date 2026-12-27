#!/usr/bin/env bash
# Starts the test room with every prototype in it, with a save folder of its own.
# play-room.sh       from the first one
# play-room.sh 3     from number 3
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
export XDG_DATA_HOME="$root/artifacts/local/play-room-save"
mkdir -p "$XDG_DATA_HOME"
# The songs are not in git: borrow them, as links, from the checkout beside this one. Without them a stand-in band plays.
songs="${SONGS:-$root/../scrapkeep/sketches/core-loop/assets/music_ace}"
if [ -d "$songs" ]; then
  cp -rsn "$(cd "$songs" && pwd)/." "$root/sketches/core-loop/assets/music_ace/" 2>/dev/null || true
fi
# A name of its own for the sound system: a mute kept for other runs of the game does not silence this room.
export PULSE_PROP="${PULSE_PROP:-application.id=scrapkeep-play}"
exec "${GODOT:-godot}" --path "$root/sketches/core-loop" "${@:2}" -- --yard=sandbox --proto="${1:-1}"
