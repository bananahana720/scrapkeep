#!/usr/bin/env bash
# The same ten seconds of one ride under one display look, silent, as mp4.
#   clip.sh OUT_DIR LOOK [SIZE]      LOOK: today dash ball mast. Run it through lookq. The raw film is deleted.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=$(realpath -m "$1"); look=$2; size=${3:-1600x900}
steps=$out/clip-$look.txt; mkdir -p "$out"
{
  printf 'seed 7\ncalm on\nrun 1\nwait 60\npick 1\nwait 60\ninstruments %s\nkit take 1\nwait 30\npress forward\nwait 60\n' "$look"
  printf 'speed 24\nwait 40\npress boost\nwait 4\nrelease boost\nwait 40\nspawn chaser 3\nwait 30\ndamage 40\nwait 60\npress jump\nwait 6\nrelease jump\nwait 40\ndamage 45\nwait 20\ndamage 20\nwait 90\nheal\nwait 60\nrelease all\nquit\n'
} > "$steps"
cd "$root"
export XDG_DATA_HOME=$out/xdg
node scripts/dev-console.mjs run "@$steps" --drawn --size "$size" --fps 60 --movie "$out/clip-$look.avi" --out "$out/clip-$look" --home "$out/home-$look" --timeout 1500000
length=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out/clip-$look.avi")
ffmpeg -v error -y -ss "$(awk -v l="$length" 'BEGIN { print (l > 11) ? l - 11 : 0 }')" -t 10 -i "$out/clip-$look.avi" -an -c:v libx264 -crf 20 -pix_fmt yuv420p "$out/clip-$look.mp4"
rm -f "$out/clip-$look.avi"
