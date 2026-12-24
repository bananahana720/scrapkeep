#!/bin/bash
# Level rolls over six parks with the view turned up, for three versions of the camera. Nothing is drawn.
# From the root of a checkout: bash scratch/view-up.sh ANGLE [VERSION...]   (versions: before now trial)
# Results in $CLOUD_OUT, or artifacts/local/view-up. One line SUM per park and version.
set -u
R="$(cd "$(dirname "$0")/.." && pwd)"; cd "$R"
UP="${1:?the angle in degrees}"; shift; [ $# -gt 0 ] || set -- before now trial
export HOME="$R/artifacts/local/view-up-home"
OUT="${CLOUD_OUT:-$R/artifacts/local/view-up}"; case "$OUT" in /*) ;; *) OUT="$R/$OUT";; esac
export G="${GODOT_BIN:-godot}" R OUT UP; P="$R/sketches/core-loop"
export XDG_DATA_HOME="$HOME" XDG_CONFIG_HOME="$HOME" XDG_CACHE_HOME="$HOME"
mkdir -p "$HOME" "$OUT"
[ -d "$P/.godot/imported" ] || "$G" --headless --path "$P" --import > "$OUT/import.log" 2>&1
cp scratch/view-up/rolls.txt "$P/tools/view_up_rolls.gd"
git rev-parse HEAD > "$OUT/state.txt"
one() {
	export HOME="$R/artifacts/local/view-up-home/$2"; export XDG_DATA_HOME="$HOME" XDG_CONFIG_HOME="$HOME" XDG_CACHE_HOME="$HOME"
	mkdir -p "$HOME"; log="$OUT/up$UP-$1-$2.log"
	"$G" --headless --audio-driver Dummy --fixed-fps 60 --path "$R/sketches/core-loop" -s res://tools/view_up_rolls.gd -- --wide=$2 --up=$UP > "$log" 2>&1
	echo "up $UP $1 $2 exit $? $(grep -h '^SUM\|SCRIPT ERROR\|Parse Error' "$log" | head -3)" | tee -a "$OUT/state.txt"
}
export -f one
for v in "$@"; do
	cp "scratch/view-up/camera-$v.txt" "$P/src/movement/chase_camera.gd"
	printf '%s\n' dam flume pit sinkhole crown islands | xargs -P 4 -I{} bash -c "one $v {}"
done
git checkout -q -- "$P/src/movement/chase_camera.gd"
[ "$(grep -c 'SUM' "$OUT/state.txt")" -eq $((6 * $#)) ]
