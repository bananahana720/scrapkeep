#!/usr/bin/env bash
# The same frozen moments of one run under every display look, one after the other, in one game.
#   moments.sh OUT_DIR SIZE [moment ...]      OUT_DIR under artifacts/local/. Run it through cpuq --kind drawn.
# Moments: forty (40 of 100 on pale sand, rolling, for readers: no key in it) dial (100 75 50 40 25 10 of 100, each also in grey) quiet crowd warden low won dark slam sand camp (the glass is changed; ends the run). Pictures are named <moment>-<look>-<SIZE>.png.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=$(realpath -m "$1"); size=$2; shift 2
want=("${@:-quiet}"); [ $# -gt 0 ] || want=(quiet crowd warden low won slam sand dark)
looks="${LOOKS:-today dash ball both}"
all() { echo "freeze"; for l in $looks; do printf 'instruments %s\nwait 3\nshot %s-%s-%s\n' "$l" "$1" "$l" "$size"; done; echo "instruments dash"; echo "freeze"; }
steps=$out/steps-$size.txt; mkdir -p "$out"
{
  printf 'seed 7\ncalm on\nrun 1\nwait 60\npick 1\nwait 60\ninstruments dash\n'
  for m in "${want[@]}"; do case $m in
    quiet) printf 'god on\npress forward\nwait 75\n'; all quiet; printf 'release all\n' ;;
    dial) printf 'god off\nheal\ninstruments both\nwait 40\ninspect player\nshot dial-100-%s\n' "$size"
      for at in 75:25 50:25 40:10 25:15 10:15; do printf 'damage %s\nwait 50\ninspect player\nshot dial-%s-%s\n' "${at#*:}" "${at%:*}" "$size"; done; printf 'heal\n' ;;
    crowd) printf 'god on\nkit take 1\nspawn chaser 4\nspawn lobber 2\nwait 40\npress forward\nwait 30\ngod off\ndamage 45\nwait 14\n'; all crowd; printf 'release all\ngod on\nclear hard\n' ;;
    low) printf 'god off\nheal\ndamage 82\nwait 3\ndamage 14\nwait 45\npress forward\nwait 20\n'; all low; printf 'release all\nheal\n' ;;
    won) printf 'god on\nheal\nwait 40\npress forward\nwait 45\n'
      for l in ${looks#today }; do printf 'instruments %s\nwait 5\ninstruments refit\nwait 4\nshot won-%s-a-%s\nwait 4\nshot won-%s-b-%s\nwait 14\nshot won-%s-c-%s\n' "$l" "$l" "$size" "$l" "$size" "$l" "$size"; done; printf 'release all\n' ;;
    warden) printf 'god on\nwarden engage\nretry\nwait 120\nunpause\npick 1\nwait 60\nwarp warden\nwait 20\nwarden engage\nwait 90\nwarden\n'; all warden ;;
    slam) printf 'calm on\ngod on\nheal\nwarp 122 176\nwait 30\nmouse 0 0\nvel 0 13 -5\nwait 24\ninspect player\n'; all slam ;;
    sand) printf 'stage pit\nwait 150\npick 1\nwait 60\nkit auto on\nheal\npress forward\nspeed 22\nwait 24\ndamage 50\nwait 20\n'; all sand; printf 'release all\n' ;;
    forty) printf 'stage pit\nwait 150\npick 1\nwait 60\ncalm on\nkit auto on\ngod off\nheal\ndamage 60\npress forward\nspeed 22\nwait 110\ninspect player\n'; all forty; printf 'release all\n' ;;
    dark) printf 'stage sinkhole\nwait 150\npick 1\nwait 60\nkit auto on\npick 1\nwait 60\nheal\nwarp 5 167\nwait 40\npress forward\nspeed 18\nwait 20\ninspect player\n'; all dark; printf 'release all\n' ;;
    camp) printf 'god off\nheal\ninstruments both\ndamage 82\nwait 10\ncamp on\n'
      for at in a:24 b:22 c:16 d:14 e:60; do printf 'wait %s\nshot camp-%s-%s\n' "${at#*:}" "${at%:*}" "$size"; done ;;
  esac; done
  printf 'inspect perf 15\nquit\n'
} > "$steps"
cd "$root"
export XDG_DATA_HOME=$out/xdg
node scripts/dev-console.mjs run "@$steps" --drawn --size "$size" --fps 30 --out "$out" --home "$out/home" --timeout 1500000
for f in "$out"/dial-*-"$size".png; do
  [ ! -e "$f" ] || magick "$f" -colorspace Gray "${f%.png}-grey.png"
done
