#!/bin/sh
set -eu
[ $# -eq 2 ] || { echo "usage: sh added-comments.sh <base SHA> <head SHA>" >&2; exit 2; }
git diff -U0 "$1" "$2" -- '*.gd' '*.gdshader' '*.mjs' '*.py' '*.sh' | awk '
  /^\+\+\+ / { f = substr($2, 3); next }
  /^\+/ {
    line = substr($0, 2)
    if (line ~ /^[ \t]*(#|\/\/)/) {
      if (line !~ /^#!/ && line !~ /^[ \t]*(#|\/\/)[ \t]*(smoke:|fast-lane sources:|shellcheck|quirk:)/) { print f ": " line; n++ }
    } else if (line ~ /[ \t]#[ \t][A-Za-z]/ && line !~ /["'\''][^"'\'']*#[^"'\'']*["'\'']/) { print f ": (trailing) " line; n++ }
  }
  END { printf "added comments: %d\n", n + 0 }'
