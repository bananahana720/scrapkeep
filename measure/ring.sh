# ring.sh CONTROL: a ball rolls round a pack for 60 s and loses speed on contacts, 8 seeds at 14 and 22 m/s, on this checkout ("mine")
# and on CONTROL (a worktree in artifacts/local/control). Four at a time. Answer: artifacts/local/ring-out/result.txt.
set -uo pipefail
R=$PWD; export OUT=$R/artifacts/local/ring-out; mkdir -p "$OUT"; C=artifacts/local/control
[ "$(git -C $C rev-parse HEAD)" = "$1" ] || { echo "the control is another commit"; exit 2; }
cp measure/ring.gd sketches/core-loop/tools/zz_ring.gd; cp measure/ring.gd $C/sketches/core-loop/tools/zz_ring.gd
game() { side=$1 tree=$2 p=$3 n=$4 l=$OUT/$1-$3-$4.log h=$OUT/state/$1-$3-$4; mkdir -p "$h"
XDG_DATA_HOME=$h timeout 900 "$GODOT_BIN" --headless --audio-driver Dummy --fixed-fps 90 --path "$tree/sketches/core-loop" -s res://tools/zz_ring.gd -- --yard=run_down --yard-seed=$n --pace=$p > "$l" 2>&1; echo "$1-$3-$4 exit $?" >> "$OUT/exits.txt"
python3 measure/ringsum.py "$OUT" > "$OUT/result.new" && mv "$OUT/result.new" "$OUT/result.txt"; }
export -f game
B=chaser_lobber_plated_brute_hooker_secondary; mkdir -p $OUT/state/brute
XDG_DATA_HOME=$OUT/state/brute timeout 900 "$GODOT_BIN" --headless --audio-driver Dummy $(head -5 $C/sketches/core-loop/tests/${B}_test.gd | grep -oE 'fixed-fps[ =][0-9]+' | head -1 | sed 's/fixed-fps[ =]/--fixed-fps /') --path $C/sketches/core-loop -s res://tests/${B}_test.gd > $OUT/brute-control.txt 2>&1 &
for n in 1 2 3 4 5 6 7 8; do for p in 14 22; do echo "mine $R $p $n"; echo "control $R/$C $p $n"; done; done | xargs -P 3 -L 1 bash -c 'game "$@"' _
wait; { echo "== the brute's test on the control"; grep -E 'FAIL|SCRIPT ERROR|_test: ' $OUT/brute-control.txt | cut -c1-240; } >> $OUT/result.txt
