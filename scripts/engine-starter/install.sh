#!/bin/sh
# Puts the starter in front of an engine: install.sh ENGINE PLACE
#   scripts/engine-starter/install.sh /usr/bin/godot ~/.local/bin/godot
# Then GODOT_BIN and the `godot` of the agents name PLACE. The engine itself is not touched. An older file at PLACE is
# kept as PLACE.before-starter, and running jobs keep the file they opened.
set -eu
[ $# = 2 ] || { sed -n '2,5s/^# //p' "$0" >&2; exit 2; }
engine=$1 place=$2
case $engine in /*) ;; *) echo "install.sh: name the engine by its full path" >&2; exit 2 ;; esac
case $engine in *[\'\|\&\\]*) echo "install.sh: this path cannot be written into the starter" >&2; exit 2 ;; esac
[ -x "$engine" ] || { echo "install.sh: there is no engine at $engine" >&2; exit 2; }
# The engine must not be a starter, two of them would call each other.
[ "$(head -c 2 "$engine")" != '#!' ] || { echo "install.sh: $engine is a script, name the engine itself" >&2; exit 2; }
[ ! "$place" -ef "$engine" ] || { echo "install.sh: PLACE is the engine itself" >&2; exit 2; }
new=$place.new-$$
trap 'rm -f "$new"' EXIT
sed "s|@ENGINE@|$engine|" "$(dirname "$0")/godot" > "$new"
# Import stamps know an engine by its name and its size. With the engine's size no checkout imports again. The rest of
# the file is a hole and takes no room, and the shell never reads that far.
size=$(wc -c < "$engine" | tr -d ' ')
dd if=/dev/null of="$new" bs=1 seek="$size" 2>/dev/null
chmod 755 "$new"
"$new" --version > /dev/null
if [ -e "$place" ] && [ ! -e "$place.before-starter" ] && ! head -c 4096 "$place" | grep -aq "^engine='"; then
  cp -p "$place" "$place.before-starter"
fi
mv -f "$new" "$place"
echo "ready: $place starts $engine"
