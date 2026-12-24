#!/usr/bin/env bash
# One sheet from the pictures of moments.sh: a row for every moment, a column for every look.
#   sheet.sh SHOTS_DIR SIZE OUT.jpg [column width] [moment ...]
set -euo pipefail
in=$1; size=$2; out=$3; wide=${4:-800}; shift $(( $# < 4 ? $# : 4 ))
want=("$@"); [ $# -gt 0 ] || want=(quiet low slam crowd sand dark night warden)
cells=()
for m in "${want[@]}"; do for l in ${LOOKS:-today dash ball both}; do
  f=$in/$m-$l-$size.png; [ -f "$f" ] && cells+=(-label "$m · $l" "$f")
done; done
[ ${#cells[@]} -gt 0 ] || { echo "sheet: no pictures of ${want[*]} at $size in $in" >&2; exit 1; }
magick montage "${cells[@]}" -tile 4x -resize "${wide}x" -geometry +6+6 -background '#1b1c1e' -fill '#e8dcc0' -pointsize 26 -quality 88 "$out"
