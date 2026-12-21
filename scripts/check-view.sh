#!/usr/bin/env bash
# Usage from the repo root
#   GODOT_BIN=/path/to/godot scripts/check-view.sh
#   VIEW_SAVE=/path/to/stage4 VIEW_SEED=254489352 scripts/check-view.sh --view-samples=60 --view-every=1
#   scripts/check-view.sh --view-samples=3 --view-plant=all    # expect exit 1 and three failures
# --view-out=/absolute/folder saves the sampled full-size pictures.
set -eu
state=$(mktemp -d "${TMPDIR:-/tmp}/scrapkeep-view.XXXXXXXX")
trap 'rm -rf "$state"' EXIT
export HOME="$state" XDG_DATA_HOME="$state/data" XDG_CONFIG_HOME="$state/config" XDG_CACHE_HOME="$state/cache"
driver=()
launcher=()
resume=0
case "$(uname -s)" in
  Darwin)
    driver=(--embedded --rendering-driver metal --debug --skip-breakpoints --ignore-error-breaks)
    saves="$HOME/Library/Application Support/godot/app_userdata/core-loop"
    ;;
  Linux)
    launcher=(gamescope --backend headless -w 960 -h 540 --)
    saves="$XDG_DATA_HOME/godot/app_userdata/core-loop"
    ;;
  *) echo 'Expected Mac or Linux' >&2; exit 2 ;;
esac
if [[ -n "${VIEW_SAVE:-}" ]]; then
  test -f "$VIEW_SAVE/run.json" || { echo 'VIEW_SAVE must contain run.json' >&2; exit 2; }
  mkdir -p "$saves/self-play-view"
  cp "$VIEW_SAVE"/*.json "$saves/self-play-view/"
  resume=1
fi
status=0
nice -n 10 ${launcher[@]+"${launcher[@]}"} "${GODOT_BIN:-godot}" ${driver[@]+"${driver[@]}"} \
  --audio-driver Dummy --resolution 960x540 --fixed-fps 20 --disable-vsync --path sketches/core-loop \
  --script res://tools/view_check.gd -- --self-play --self-play-keys=1 --self-play-eyes=1 \
  --self-play-policy=skipper --self-play-until=win --self-play-seed="${VIEW_SEED:-6}" \
  --self-play-save=view --self-play-continue="$resume" --self-play-film="$state/film" \
  --self-play-film-every=180 "$@" >"$state/log" 2>&1 || status=$?
# Godot can exit successfully on a script load error or a bot win before the last sample.
grep -E '^VIEW |^view_check:|^SCRIPT ERROR:|^SHADER ERROR:' "$state/log" || true
if ! grep -q '^view_check: [0-9]*/[0-9]* failed$' "$state/log" || grep -Eq '^(SCRIPT|SHADER) ERROR:' "$state/log"; then
  tail -20 "$state/log" >&2
  exit 2
fi
if grep -Eq "^view_check: [1-9]" "$state/log"; then exit 1; fi
exit "$status"
