# final.sh CONTROL: the tests on this checkout, on CONTROL (a worktree in artifacts/local/control) and on copies of this checkout
# that each lack one repair and have to go red. Four at a time. Answer: artifacts/local/final-out/result.txt, rewritten after every test.
set -uo pipefail
R=$PWD; export OUT=$R/artifacts/local/final-out; mkdir -p "$OUT"; C=artifacts/local/control F=artifacts/local/fault
[ "$(git -C $C rev-parse HEAD)" = "$1" ] || { echo "the control is another commit"; exit 2; }
for f in no-exemption touch-holds no-queue-repair no-reach-limit; do mkdir -p $F/$f/sketches; cp -al sketches/core-loop $F/$f/sketches/core-loop; done
# The brute's test as it was before, on this checkout's game: says whether the longer wait alone makes it red.
mkdir -p $F/old-brute-test/sketches; cp -al sketches/core-loop $F/old-brute-test/sketches/core-loop; O=sketches/core-loop/tests/chaser_lobber_plated_brute_hooker_secondary_test.gd
rm $F/old-brute-test/$O; cp $C/$O $F/old-brute-test/$O
python3 - <<'P' || exit 3
import os
def cut(f,p,a,b):
    p='artifacts/local/fault/%s/sketches/core-loop/src/combat/%s'%(f,p); s=open(p).read(); assert s.count(a)==1,(f,a); os.remove(p); open(p,'w').write(s.replace(a,b))
cut('no-exemption','landing_book.gd','row().gap if _mounted else ','')
cut('touch-holds','combat.gd','	var mounted: bool = player.kit.mounted\n	LandingBook.watch','	var mounted: bool = player.kit.mounted or player.mount_ready()\n	LandingBook.watch')
cut('no-queue-repair','attack_budget.gd','	if LandingBook.passed(unit) and LandingBook.pending() >= _slow_cap(unit):\n		return false\n','')
cut('no-reach-limit','chaser.gd','.limit_length(LUNGE_RANGE * CIRCLED_REACH)','')
P
run() { side=$1 tree=$2 t=$3 a=${4:-} f=$2/sketches/core-loop/tests/$3_test.gd k=$3${4:-} l=$OUT/$1-$3${4:-}.log
fps=$(head -5 "$f" | grep -oE 'fixed-fps[ =][0-9]+' | head -1 | grep -oE '[0-9]+'); b=$SECONDS h=$OUT/state/$side-$k; mkdir -p "$h"
XDG_DATA_HOME=$h timeout 2400 "$GODOT_BIN" --headless --audio-driver Dummy ${fps:+--fixed-fps $fps} --path "$tree/sketches/core-loop" -s res://tests/${t}_test.gd ${a:+-- $a} > "$l" 2>&1; e=$?
n=$(grep -c 'SCRIPT ERROR' "$l"); v=RED; [ $e = 0 ] && [ "$n" = 0 ] && v=GREEN; [ $e = 124 ] && v=TIMEOUT
{ echo "$side $v $k exit $e, script errors $n, $((SECONDS-b)) s: $(grep -E '_test: ' "$l" | tail -1 | cut -c1-160)"
[ $v = GREEN ] || grep -E -A4 'SCRIPT ERROR|Solid contact|FAIL' "$l" | grep -E 'ERROR|contact|FAIL|\[[0-9]\]|at:' | cut -c1-240 | head -16; } > "$OUT/part-$side-$k.txt"; cat $OUT/part-*.txt > "$OUT/result.txt"; }
export -f run
B=chaser_lobber_plated_brute_hooker_secondary
{ for t in $B slow_gap overdue_booking stop_threat harpoon_rebound_cut; do echo "mine $R $t"; done
echo "control $R/$C $B"; echo "old-brute-test $R/$F/old-brute-test $B"; echo "no-exemption $R/$F/no-exemption slow_gap"; echo "touch-holds $R/$F/touch-holds slow_gap"; echo "no-queue-repair $R/$F/no-queue-repair overdue_booking"
for h in 60 90 120; do echo "mine $R chaser_circled --only=$h"; done; echo "no-reach-limit $R/$F/no-reach-limit chaser_circled --only=90"
for t in lone_attack attack_budget attack_budget_late landing_shockwave harpoon_break fight_attackers ram_survivor ram_finishes hurt_steps big_hit taking_turns attack_body_push; do echo "mine $R $t"; done; } | xargs -P 4 -L 1 bash -c 'run "$@"' _
