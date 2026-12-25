#!/usr/bin/env bash
# Five silent seconds under each display look in a place that is hard to read against: `sand` (bright ground) and
# `dark` (the sinkhole's lake). The ball rolls, takes a blow and spends a tool.
#   place_clip.sh OUT_DIR SIZE PLACE [look ...]      Run it through cpuq --kind drawn. The raw film is deleted at once.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=$(realpath -m "$1"); size=$2; place=$3; shift 3
want=("$@"); [ $# -gt 0 ] || want=(today dash ball both)
case $place in
  sand) start='stage pit\nwait 150\npick 1\nwait 60\nkit auto on\nheal\npress forward\nspeed 22' ;;
  dark) start='stage sinkhole\nwait 150\npick 1\nwait 60\nkit auto on\npick 1\nwait 60\nheal\nwarp 5 167\nwait 60\npress forward\nspeed 18' ;;
  *) echo "place_clip: sand or dark, not $place" >&2; exit 2 ;;
esac
frames=300
mkdir -p "$out"; cd "$root"
export XDG_DATA_HOME=$out/xdg
for look in "${want[@]}"; do
  name=$place-$look
  printf "seed 7\ncalm on\nrun 1\nwait 60\npick 1\nwait 60\ninstruments $look\ngod off\n$start\nwait 20\nwait 60\ndamage 60\nwait 100\npress active\nwait 4\nrelease active\nwait 136\nquit\n" > "$out/clip-$name.txt"
  node scripts/dev-console.mjs run "@$out/clip-$name.txt" --drawn --size "$size" --fps 60 --movie "$out/$name.avi" --out "$out/clip-$name" --home "$out/home-$name" --timeout 1500000 | tail -4 || true
  [ -f "$out/$name.avi" ] || { echo "place_clip: no film of $name" >&2; exit 1; }
  long=$(ffprobe -v error -select_streams v -show_entries stream=nb_frames -of csv=p=0 "$out/$name.avi" | tr -dc 0-9)
  ffmpeg -v error -y -i "$out/$name.avi" -vf "trim=start_frame=$((long - frames)),setpts=PTS-STARTPTS,scale=${size/x/:}:flags=lanczos" -an -c:v libx264 -crf 19 -pix_fmt yuv420p "$out/$name.mp4"
  rm -f "$out/$name.avi"
done
