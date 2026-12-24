# long.sh PART CONTROL: the tests of one part on this checkout and on CONTROL (a worktree in artifacts/local/control), four at
# a time, each with 40 minutes. A test CONTROL does not have is copied there, so its answer says what that code does.
# A name with "x3" runs three times. Answer: artifacts/local/long-out/result.txt, rewritten after every test.
set -uo pipefail
R=$PWD; export OUT=$R/artifacts/local/long-out; mkdir -p "$OUT"; C=artifacts/local/control
[ "$(git -C $C rev-parse HEAD)" = "$2" ] || { echo "the control is another commit"; exit 2; }
case $1 in
a) list="attack_body_push attack_budget taking_turns harpoon_break landing_shockwave:1 harpoon_rebound_cut:1 slow_gap ram_survivor lone_attack landing_shockwave:2 harpoon_rebound_cut:2 ram_finishes landing_shockwave:3 harpoon_rebound_cut:3 stop_threat fight_attackers hurt_steps";;
b) list="alpha_posture_bands bot_fairness side_step crawling_ball archetype_synergies_elevation fight_places";;
esac
run() { side=$1 tree=$2 t=${3%%:*} k=$3 f=$2/sketches/core-loop/tests/${3%%:*}_test.gd l=$OUT/$1-$3.log
fps=$(head -5 "$f" | grep -oE 'fixed-fps[ =][0-9]+' | head -1 | grep -oE '[0-9]+'); may=$(head -5 "$f" | grep -oE 'script-errors=[0-9]+' | head -1 | grep -oE '[0-9]+')
b=$SECONDS h=$OUT/home/$side-$k; mkdir -p "$h"
XDG_DATA_HOME=$h timeout 2400 "$GODOT_BIN" --headless --audio-driver Dummy ${fps:+--fixed-fps $fps} --path "$tree/sketches/core-loop" -s res://tests/${t}_test.gd > "$l" 2>&1; e=$?
n=$(grep -c 'SCRIPT ERROR' "$l"); v=RED; [ $e = 0 ] && [ "$n" -le "${may:-0}" ] && v=GREEN; [ $e = 124 ] && v=TIMEOUT
{ echo "$side $v $k exit $e, script errors $n, $((SECONDS-b)) s: $(grep -E '_test: ' "$l" | tail -1 | cut -c1-160)"
[ $v = GREEN ] || grep -E -A7 'SCRIPT ERROR|Solid contact' "$l" | grep -E 'ERROR|contact|\[[0-9]\]|at:' | cut -c1-200 | head -12; } > "$OUT/part-$side-$k.txt"; cat $OUT/part-*.txt > "$OUT/result.txt"; }
export -f run
cp -n sketches/core-loop/tests/support/*.gd $C/sketches/core-loop/tests/support/
for t in $list; do n=${t%%:*}; [ -f $C/sketches/core-loop/tests/${n}_test.gd ] || { cp sketches/core-loop/tests/${n}_test.gd $C/sketches/core-loop/tests/; echo "copied to the control: $n" >> "$OUT/copied.txt"; }; done
for t in $list; do echo "mine $R $t"; echo "control $R/$C $t"; done | xargs -P 4 -L 1 bash -c 'run "$@"' _
bad() { grep -E 'FAIL|SCRIPT ERROR|Solid contact' "$1" 2>/dev/null | grep -v '_test: ' | sort; }
for t in $list; do grep -q "^mine GREEN $t " "$OUT/result.txt" && continue; echo "== $t: < only mine, > only control, same $(comm -12 <(bad $OUT/mine-$t.log) <(bad $OUT/control-$t.log) | wc -l)"; diff <(bad "$OUT/mine-$t.log") <(bad "$OUT/control-$t.log") | grep '^[<>]' | cut -c1-260 | head -40; done > "$OUT/compare.txt"
cat "$OUT/copied.txt" "$OUT/compare.txt" >> "$OUT/result.txt" 2>/dev/null
