#!/usr/bin/env bash
# One sheet from the pictures of moments.sh: one cell for every moment.
#   sheet.sh SHOTS_DIR SIZE OUT.jpg [column width] [moment ...]
set -euo pipefail
in=$1; size=$2; out=$3; wide=${4:-800}; shift $(( $# < 4 ? $# : 4 ))
want=("$@"); [ $# -gt 0 ] || want=(quiet low slam crowd sand dark night warden)
cells=()
for m in "${want[@]}"; do
  f=$in/$m-$size.png; [ -f "$f" ] && cells+=(-label "$m" "$f")
done
[ ${#cells[@]} -gt 0 ] || { echo "sheet: no pictures of ${want[*]} at $size in $in" >&2; exit 1; }
magick montage "${cells[@]}" -tile 2x -resize "${wide}x" -geometry +6+6 -background '#1b1c1e' -fill '#e8dcc0' -pointsize 26 -quality 88 "$out"
