#!/usr/bin/env bash
# Two silent clips of one ride, as mp4: `ride` (10 s: rolling, three
# blows, little left, then a tool used up) and `slam` (4 s: up over the lid that only a slam breaks; no key is
# pressed, and the last picture stands still in the air).
#   clip.sh OUT_DIR SIZE      Run it through cpuq --kind drawn.
#   SCENES=slam clip.sh ...              films that scene alone.
# The player of `slam` has slammed once before, so only the display names the key. `slam-end` and
# `slam-end-grey` are its last picture. The raw film is deleted at once.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=$(realpath -m "$1"); size=$2
ride=(130 "damage 38" 90 "damage 40" 90 "damage 45" 130 "press active" 4 "release active" 60 "press active" 4 "release active" 92)
slam=(60 "vel 0 13 -5" 54)
hold_s=2; scenes=${SCENES:-ride slam}
case $scenes in "ride slam") ;; slam) ride=() ;; *) echo "clip: SCENES is 'ride slam' or 'slam'" >&2; exit 2 ;; esac
frames() { local n=0 s; for s in "$@"; do [[ $s =~ ^[0-9]+$ ]] && n=$((n + s)); done; echo "$n"; }
say() { local s; for s in "$@"; do if [[ $s =~ ^[0-9]+$ ]]; then echo "wait $s"; else echo "$s"; fi; done; }
gap=(  "release all" "god on" heal "used slam" "warp 122 176" 60 )
mkdir -p "$out"; cd "$root"
export XDG_DATA_HOME=$out/xdg
{
  say "seed 7" "calm on" "run 1" 60 "pick 1" 60 "kit auto on" "kit take 1" "god off" 120 "press forward" "speed 20" 60
  say "${ride[@]}"; say "${gap[@]}"; say "${slam[@]}" quit
} > "$out/clip.txt"
node scripts/dev-console.mjs run "@$out/clip.txt" --drawn --size "$size" --fps 60 --movie "$out/film.avi" --out "$out/clip" --home "$out/home" --timeout 1500000 | tail -4 || true
[ -f "$out/film.avi" ] || { echo "clip: no film" >&2; exit 1; }
long=$(ffprobe -v error -select_streams v -show_entries stream=nb_frames -of csv=p=0 "$out/film.avi" | tr -dc 0-9)
tail_s=$(frames "${slam[@]}"); gap_s=$(frames "${gap[@]}"); ride_s=$(frames "${ride[@]}")
cut() { ffmpeg -v error -y -i "$out/film.avi" -vf "trim=start_frame=$1:end_frame=$(($1 + $2)),setpts=PTS-STARTPTS,scale=${size/x/:}:flags=lanczos${4:+,tpad=stop_mode=clone:stop_duration=$4}" -an -c:v libx264 -crf 19 -pix_fmt yuv420p "$out/$3.mp4"; }
cut $((long - tail_s)) "$tail_s" slam "$hold_s"
[ "$ride_s" = 0 ] || cut $((long - tail_s - gap_s - ride_s)) "$ride_s" ride
ffmpeg -v error -y -i "$out/film.avi" -vf "trim=start_frame=$((long - 1)),scale=${size/x/:}:flags=lanczos" -frames:v 1 "$out/slam-end.png"
ffmpeg -v error -y -i "$out/slam-end.png" -vf format=gray "$out/slam-end-grey.png"
rm -f "$out/film.avi"
echo "clip: $long frames"
