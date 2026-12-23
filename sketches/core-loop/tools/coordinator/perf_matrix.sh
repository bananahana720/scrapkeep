#!/usr/bin/env bash
# Runs perf_bench.gd on the real renderer with real audio (muted sink), one run at a
# time behind the GPU lock, and writes one JSON receipt per run.
#
#   perf_matrix.sh <out-dir> [--runs N] [--scenes "a b"] [--ablations "x y"] [--extra "<bench args>"]
#
# Receipts land at <out-dir>/<scene>[+<ablation>]/run<k>.json. --ablations adds one
# series per listed switch on top of the plain series; "none" alone skips them.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=$(cd "$here/../.." && pwd)
out=$(realpath -m "$1"); shift
runs=5
scenes="s5_horde100 s6_cannon_boss p1 p2 p3"
ablations="none"
extra=""
while [ $# -gt 0 ]; do
	case "$1" in
		--runs) runs=$2; shift 2 ;;
		--scenes) scenes=$2; shift 2 ;;
		--ablations) ablations=$2; shift 2 ;;
		--extra) extra=$2; shift 2 ;;
		*) echo "perf_matrix: unknown flag $1" >&2; exit 2 ;;
	esac
done
state=${PERF_MATRIX_STATE:-$out/state}
made=""
[ -n "${PERF_MATRIX_STATE:-}" ] || [ -e "$state" ] || made=1
mkdir -p "$state"
failed=0
for k in $(seq 1 "$runs"); do
	for scene in $scenes; do
		for ablation in plain $ablations; do
			[ "$ablation" = "none" ] && continue
			dir="$out/$scene"
			flag=""
			if [ "$ablation" != "plain" ]; then
				dir="$out/$scene+$ablation"
				flag="--$ablation"
			fi
			mkdir -p "$dir"
			[ -s "$dir/run$k.json" ] && continue
			# shellcheck disable=SC2086
			"$here/gpu_queue.sh" --gpu 0 --need 3000 --name "perf-$scene" -- \
				env CLAUDE_OPEN_WAIT=1 claude-open env XDG_DATA_HOME="$state" godot --path "$project" \
				--resolution 1920x1080 --log-file "$dir/run$k.log" --script res://tools/perf_bench.gd -- \
				--scene="$scene" --out="$dir/run$k.json" $flag $extra >/dev/null 2>&1
			if [ ! -s "$dir/run$k.json" ]; then
				echo "perf_matrix: no receipt for $scene $ablation run $k" >&2
				failed=1
			fi
		done
	done
done
if [ "$failed" = 0 ] && [ -n "$made" ] && ! grep -rqE 'SCRIPT ERROR|SHADER ERROR' --include='run*.log' "$out"; then rm -rf "$state"; fi
exit "$failed"
