#!/usr/bin/env bash
# Runs one step of the comparison and writes results/STEP.txt beside this file.
#   own       this commit: the hand's second strike with the ball free and held, what refuses a hit, the body push test
#   repaired  this commit: the attack body push test and the hand's test, each with its repaired set-up
#   bare      the same on the older state, unmixed
#   ring      a ball rolling round a pack for 60 s at 10 and 14 m/s, 8 seeds, on this commit and on the older state
#   part SHA  seven tests on one part of this commit
# Other commits get a checkout of their own under artifacts/local, so this one never moves. Four games at a time.
set -uo pipefail
D=$(cd "$(dirname "$0")" && pwd); top=$(git rev-parse --show-toplevel); cd "$top"; R=$D/results; L=$top/artifacts/local/cloud-logs; mkdir -p "$R" "$L"
OLD=160ed9cd837b453bb5da30cdfcc47d305e8762d3; : "${GODOT_BIN:?}"; test -x "$GODOT_BIN" || exit 2
SEVEN="enemy_mind_test enemy_prop_crew_test enemy_ground_contact_test pack_telegraph_record_test attack_facts_enemy_test enemy_body_push_test harpoon_break_test"
# Prints nothing. Leaves the checkout of commit $1, imported, in $at.
at() { at=$top/artifacts/local/at-${1:0:10}; [ -f "$at/.ready" ] && return
  git cat-file -e "$1^{commit}" 2>/dev/null || git fetch -q origin "$1" || exit 9
  [ -d "$at" ] || git worktree add -q --detach "$at" "$1" || exit 9
  [ -d "$at/sketches/core-loop/.godot" ] || cp -r sketches/core-loop/.godot "$at/sketches/core-loop/.godot"
  [ -e "$at/node_modules" ] || [ ! -d node_modules ] || ln -s "$top/node_modules" "$at/node_modules"
  mkdir -p "$at/artifacts/local/home"
  (cd "$at" && XDG_DATA_HOME="$at/artifacts/local/home" node scripts/import-stamp.mjs import) > "$L/import-${1:0:10}.log" 2>&1 || { echo "import of $1 failed"; tail -5 "$L/import-${1:0:10}.log"; exit 9; }
  touch "$at/.ready"; }
# play NAME FOLDER "FPS WORDS" SCRIPT ARGS...
play() { local n=$1 where=$2 fps=$3 s=$4 code=0 from=$SECONDS h=$top/artifacts/local/test-state/$1; shift 4; mkdir -p "$h"
  XDG_DATA_HOME=$h timeout 1500 "$GODOT_BIN" --headless --audio-driver Dummy $fps --path "$where/sketches/core-loop" -s "$s" -- "$@" > "$L/$n.log" 2>&1 || code=$?
  { echo "## $n | exit $code | $((SECONDS - from)) s | $(grep -c '^SCRIPT ERROR' "$L/$n.log") script errors"
    grep -E '^(RING|RT SUM|step4|pack|blow|mind) |^SCRIPT ERROR|Parse Error|Failed loading|-> FAIL|_test: |^ERROR: Parameter' "$L/$n.log" | uniq -c | cut -c1-330 | head -60; } > "$L/$n.sum"; }
rate() { sed -nE '1,5s/^# *smoke:.*fixed-fps=([0-9]+).*/--fixed-fps \1/p' "$1" | head -1; }
room() { while [ "$(jobs -rp | wc -l)" -ge "${GAMES:-4}" ]; do wait -n; done; }
step=${1:-}; from=$SECONDS; T=sketches/core-loop/tests; names=(); F90="--fixed-fps 90"
go() { room; names+=("$1"); play "$@" & }
case $step in
  own) go own-mind "$top" "" "$D/mind-trace.gd" plain; go own-mind-held "$top" "" "$D/mind-trace.gd" held
    go own-body "$top" "$(rate $T/enemy_body_push_test.gd)" res://tests/enemy_body_push_test.gd; go own-stand "$top" "$F90" "$D/step4b.gd" run_down 0 ;;
  repaired) go repaired "$top" "$(rate "$D/push-repaired.gd")" "$D/push-repaired.gd"; go mind-repaired "$top" "" "$D/mind-repaired.gd" ;;
  bare) at $OLD; cp $T/enemy_body_push_test.gd "$D/body-push.gd"
    go bare-stand "$at" "$F90" "$D/step4b.gd" run_down 0; go bare-roll "$at" "$F90" "$D/step4b.gd" run_down 10
    go bare-pack "$at" "$F90" "$D/pillar_pack.gd" lobber+chaser+chaser+chaser open sits 30
    go bare-mind "$at" "" "$D/mind-trace.gd" plain; go bare-mind-push "$at" "" "$D/mind-trace.gd" push
    go bare-body "$at" "$(rate "$D/body-push.gd")" "$D/body-push.gd" ;;
  ring) at $OLD
    for seed in 1 2 3 4 5 6 7 8; do for pace in 10 14; do
      go "ring-new-$pace-$seed" "$top" "$F90" "$D/ring.gd" --yard=run_down "--yard-seed=$seed" "--pace=$pace"
      go "ring-old-$pace-$seed" "$at" "$F90" "$D/ring.gd" --yard=run_down "--yard-seed=$seed" "--pace=$pace"; done; done ;;
  # three TRUNK STANDING "SEEDS": the ring at 10, 14 and 22 m/s on three states. At 10 m/s the seeds change nothing, so each starts elsewhere on the ring.
  three) at "$2"; old=$at; at "$3"; mid=$at; seeds=$4; step=three-${seeds// /}
    for seed in $seeds; do for pace in 10 14 22; do for state in trunk standing both; do
      case $state in trunk) w=$old ;; standing) w=$mid ;; both) w=$top ;; esac; turn=0; [ $pace = 10 ] && turn=$((seed * 45))
      go "$state-$pace-$seed" "$w" "$F90" "$D/ring.gd" --yard=run_down "--yard-seed=$seed" "--pace=$pace" "--start=$turn"; done; done; done ;;
  part) at "$2"; step=part-${2:0:10}
    for t in $SEVEN; do if [ -f "$at/$T/$t.gd" ]; then go "${2:0:10}-$t" "$at" "$(rate "$at/$T/$t.gd")" "res://tests/$t.gd"
      else echo "## ${2:0:10}-$t | this part does not have the test" > "$L/${2:0:10}-$t.sum"; names+=("${2:0:10}-$t"); fi; done ;;
  quick) go quick "$top" "$F90" "$D/ring.gd" --yard=run_down --yard-seed=1 --pace=14; true ;;
  quick10) go quick10 "$top" "$F90" "$D/ring.gd" --yard=run_down --yard-seed=1 --pace=10 --start=45 --seconds=${2:-30} ;;
  quick2) :; go quick-mind "$top" "" "$D/mind-trace.gd" plain; go quick-stand "$top" "$F90" "$D/step4b.gd" run_down 0 ;;
  *) sed -n '2,8s/^# *//p' "$0"; exit 2 ;;
esac
wait; { echo "# $step, $((SECONDS - from)) s in all"; for n in "${names[@]}"; do cat "$L/$n.sum"; done; } > "$R/$step.txt"; cat "$R/$step.txt"
