#!/usr/bin/env bash
# Runs the frame, draw and audio probes once each behind the GPU lock and keeps their
# raw output under <out-dir>. Real audio device on a muted sink throughout.
#
#   perf_probes.sh <out-dir>
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
project=$(cd "$here/../.." && pwd)
repo=$(cd "$project/../.." && pwd)
out=$(realpath -m "$1")
state=${PERF_MATRIX_STATE:-$out/state}
made=""
[ -n "${PERF_MATRIX_STATE:-}" ] || [ -e "$state" ] || made=1
mkdir -p "$out" "$state"
queue() {
	local name=$1; shift
	"$here/gpu_queue.sh" --gpu 0 --need 3000 --name "$name" "$@"
}
windowed() {
	local log=$1; shift
	queue "probe-$(basename "$log" .log)" -- env CLAUDE_OPEN_WAIT=1 claude-open env XDG_DATA_HOME="$state" \
		godot --path "$project" --resolution 1920x1080 --log-file "$log" "$@" >/dev/null 2>&1
}

# These two play their sound, because working it out is part of the time, into an output nobody hears.
pactl list short sinks | grep -q claude_silent || pactl load-module module-null-sink sink_name=claude_silent >/dev/null
(cd "$repo" && queue frametime --display -- env PULSE_SINK=claude_silent npm run sketch:frametime -- --scene=s5_horde100 --sound) >"$out/frametime.log" 2>&1
echo "frametime rc=$?" >>"$out/frametime.log"
last=$(/bin/ls -d "$repo"/artifacts/local/frametime/*/ 2>/dev/null | tail -1)
[ -n "$last" ] && cp -r "$last" "$out/frametime"

queue horde-audio -- env XDG_DATA_HOME="$out/audio-state" PULSE_SINK=claude_silent godot --display-driver headless \
	--path "$project" --script res://tools/horde_audio_probe.gd >"$out/horde_audio_probe.log" 2>&1
echo "horde_audio_probe rc=$?" >>"$out/horde_audio_probe.log"

ran=0
windowed "$out/draw_probe.log" --script res://tools/draw_probe.gd || ran=1
windowed "$out/self_play.log" -- --self-play --self-play-until=2 --self-play-probe="$out/frame_probe.tsv" || ran=1
if [ "$ran" = 0 ] && [ -n "$made" ] && ! grep -qE 'SCRIPT ERROR|SHADER ERROR' "$out/draw_probe.log" "$out/self_play.log"; then rm -rf "$state"; fi
