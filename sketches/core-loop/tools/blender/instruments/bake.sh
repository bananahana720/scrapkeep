#!/usr/bin/env bash
# Bakes the display's instruments: bake.sh WORK_DIR [part ...]. Run it through cpuq, it starts Blender.
# WORK_DIR keeps the single passes; the packed parts land in assets/ui/instruments/.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(realpath -m "$1"); shift
target=$(realpath "$here/../../../assets/ui/instruments")
mkdir -p "$work"
node "$here/art.mjs" "$work"
magick -background none "$work/dial.svg" \( -size 2048x2048 -seed 5 plasma:fractal -colorspace gray -auto-level -blur 0x6 -level 0%,100%,0.6 +level 62%,108% \) \
  -compose multiply -composite -alpha off "$work/dial.png"
if [ $# -gt 0 ]; then parts=("$@"); else mapfile -t parts < <(grep -oP '^def \K[a-z]\w*(?=\(m\))' "$here/parts.py"); fi
# A lamp picture from an earlier size would push the others aside.
for p in "${parts[@]}"; do rm -f "$work/$p.lamp.png"; done
BAKE_ART=$work blender -b --factory-startup --python-exit-code 1 --python "$here/parts.py" -- "$work" "${parts[@]}" > "$work/blender.log" 2>&1 || { tail -20 "$work/blender.log"; exit 1; }
for p in "${parts[@]}"; do
  [ -e "$work/$p.lamp.png" ] || magick "$work/$p.left.png" -channel RGB -evaluate set 0 +channel "$work/$p.lamp.png"
  # The life ring glows a little by itself: what its lamp picture shows is the ring in the open, in fresh paint.
  [ "$p" != buoy ] || magick "$work/$p.sky.png" -channel RGB -evaluate multiply 1.36 +channel "$work/$p.lamp.png"
  # Four pictures of one part in one: left and right sun above, sky and its own lamp below.
  montage "$work/$p."{left,right,sky,lamp}.png -background none -tile 2x2 -geometry +0+0 PNG32:"$target/$p.png"
  # Parts that are also drawn on a canvas without the light shader come ready lit.
  case $p in key_cap|goal_lamp|speech_plate|tag|counter|counter_gear)
    lamp=0; [ "$p" = goal_lamp ] && lamp=1
    magick "$work/$p.sky.png" -alpha extract "$work/$p.mask.png"
    magick \( "$work/$p.left.png" -alpha off \) \( "$work/$p.sky.png" -alpha off \) \( "$work/$p.lamp.png" -alpha off -evaluate multiply $lamp \) \
      -set colorspace sRGB -colorspace RGB -background black -compose plus -layers flatten -colorspace sRGB "$work/$p.mask.png" -alpha off -compose CopyOpacity -composite PNG32:"$target/${p}_flat.png" ;;
  esac
done
