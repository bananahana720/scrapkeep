#!/bin/sh
# The longest frames the Sinkhole's cave roof and scenery cost, before and after they were spread over frames.
# Run in any checkout of the repository. All it writes stays under artifacts/local/roof-frames. SHORT=1: one round.
# PREPARE=1: only the two checkouts and their imports.
#   git fetch origin && git worktree add --detach artifacts/local/roof-frames/after origin/t3/roof-in-steps &&
#     node artifacts/local/roof-frames/after/scripts/roof-frames.mjs
set -eu
ROOT=$(git rev-parse --show-toplevel)
OUT=$ROOT/artifacts/local/roof-frames
BEFORE=f3a5d6781c
AFTER=${AFTER:-origin/t3/roof-in-steps}
mkdir -p "$OUT/user/data" "$OUT/user/tmp"
for side in before after; do
	ref=$BEFORE
	[ $side = after ] && ref=$AFTER
	[ -d "$OUT/$side" ] || git -C "$ROOT" worktree add -q --detach "$OUT/$side" "$ref"
	# These are this script's own checkouts. -f: an import leaves untracked files a newer commit may hold.
	git -C "$OUT/$side" checkout -q -f --detach "$ref"
done
# Imports other checkouts have finished are taken from the store under the real home, not the one set below.
export SCRAPKEEP_IMPORT_STORE="${SCRAPKEEP_IMPORT_STORE:-$HOME/.cache/scrapkeep/import-store}"
export HOME="$OUT/user" XDG_DATA_HOME="$OUT/user/data" TMPDIR="$OUT/user/tmp"
# Which commit each checkout was last imported at. import-stamp's own check reads the .uid files an import leaves as edits.
for side in before after; do
	head=$(git -C "$OUT/$side" rev-parse HEAD)
	[ -d "$OUT/$side/sketches/core-loop/.godot" ] && [ "$(cat "$OUT/imported-$side" 2>/dev/null)" = "$head" ] && continue
	echo "importing $side"
	(cd "$OUT/$side" && node scripts/import-stamp.mjs import >"$OUT/import-$side.log" 2>&1) || {
		echo "the import of $side failed:"
		tail -20 "$OUT/import-$side.log"
		exit 1
	}
	echo "$head" >"$OUT/imported-$side"
done
# PREPARE=1 ends here, so that a later run in a quiet time imports nothing.
if [ "${PREPARE:-}" = 1 ]; then
	echo "prepared"
	exit 0
fi
# The same probe times both.
cp "$OUT/after/sketches/core-loop/tools/roof_frame_probe.gd" "$OUT/before/sketches/core-loop/tools/"
G=${1:-${GODOT_BIN:-godot}}
probe() {
	# $3, if given, goes to the probe.
	# Drawn, with no window: files then load behind the game as they do for a player.
	if [ "$(uname)" = Darwin ]; then
		"$G" --embedded --rendering-driver metal --debug --skip-breakpoints --ignore-error-breaks --audio-driver Dummy \
			--resolution 640x360 --path "$OUT/$1/sketches/core-loop" --script res://tools/roof_frame_probe.gd -- ${3:-}
	else
		gamescope --backend headless -W 640 -H 360 -- "$G" --audio-driver Dummy --resolution 640x360 \
			--path "$OUT/$1/sketches/core-loop" --script res://tools/roof_frame_probe.gd -- ${3:-}
	fi > "$OUT/$2.log" 2>&1 || echo "$2: the probe exited $?, see $OUT/$2.log"
}
probe before warmup-before
probe after warmup-after
# SHORT=1 takes one round, to see that all of it runs.
for n in $(seq 1 ${SHORT:-3}); do
	for side in before after; do
		probe $side $side$n
		probe $side covered-$side$n --covered
		for log in $side$n covered-$side$n; do
			echo "== $log"
			grep -h '^roof_frame_probe' "$OUT/$log.log" || echo "no result, see $OUT/$log.log"
			echo "  script errors: $(grep -c 'SCRIPT ERROR' "$OUT/$log.log" || true)"
		done
	done
done
