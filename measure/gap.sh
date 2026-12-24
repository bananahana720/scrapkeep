# gap.sh CONTROL: one number of one data row, three values, and CONTROL (a worktree in artifacts/local/control), four games at a time.
# Both trees must be imported. Answer: artifacts/local/gap-out/result.txt
set -uo pipefail
R=$PWD; export OUT=$R/artifacts/local/gap-out; mkdir -p "$OUT"
[ "$(git -C artifacts/local/control rev-parse HEAD)" = "$1" ] || { echo "the control is another commit"; exit 2; }
for g in 0.6 2.0 2.4; do t=$R/artifacts/local/gap-$g; [ -d "$t" ] || { mkdir -p "$t"; cp -r sketches/core-loop "$t/"; }
f=$t/core-loop/src/combat/landing_book.gd; sed -i "s/\"slow_gap\": [0-9.]*/\"slow_gap\": $g/" "$f"; grep -q "\"slow_gap\": $g," "$f" || { echo "no row in $f"; exit 2; }; done
for t in artifacts/local/gap-{0.6,2.0,2.4}/core-loop artifacts/local/control/sketches/core-loop; do cp measure/life.gd $t/tools/zz_life.gd; cp measure/ring.gd $t/tools/zz_ring.gd; done
one() { side=$1 what=$2 n=$3 pace=${4:-0}; G=artifacts/local/gap-$side/core-loop; [ $side = control ] && G=artifacts/local/control/sketches/core-loop
name=$side-$what$n; case $what in start) a="life --where=start --place=$n";; yard) a="life --where=yard --place=$n --yard=run_down --yard-seed=1";; roll) a="ring --yard=run_down --yard-seed=$n --pace=$pace"; name=$name-$pace;; esac
set -- $a; tool=$1; shift; mkdir -p "$OUT/home/$name"; l=$OUT/$name.log
XDG_DATA_HOME=$OUT/home/$name timeout 900 "$GODOT_BIN" --headless --audio-driver Dummy --fixed-fps 90 --path "$G" -s res://tools/zz_$tool.gd -- "$@" > "$l" 2>&1
echo "$name exit $?, script errors $(grep -c '^SCRIPT ERROR' "$l"), contact watch $(grep -c 'Solid contact' "$l"): $(grep '^LIFE END' "$l" | cut -d' ' -f4-) $( [ $what = roll ] && echo "hits $(grep -c '^RT HIT' "$l"), of them heat $(grep -c '^RT HIT.*heat' "$l"), near misses $(grep -c '^RT MISS' "$l")")"; }
export -f one
{ for n in 1 2 3 4 5 6; do for s in 2.4 0.6 2.0 control; do echo "$s start $n"; done; done
for p in 10 14; do for n in 1 4 7; do for s in 0.6 2.4; do echo "$s roll $n $p"; done; done; done
for n in 1 2 3 4 5 6; do for s in 2.4 0.6 2.0; do echo "$s yard $n"; done; done; } | xargs -P 4 -L 1 bash -c 'one "$@"' _ | tee "$OUT/result.txt"
{ echo "== rolling, 0.6 against 2.4: the same lines?"; for p in 10 14; do for n in 1 4 7; do diff <(grep '^RT' $OUT/0.6-roll$n-$p.log) <(grep '^RT' $OUT/2.4-roll$n-$p.log) > /dev/null && echo "pace $p seed $n identical" || echo "pace $p seed $n DIFFERENT"; done; done
echo "== who hit, start"; for f in $OUT/*-start*.log; do echo "$(basename $f .log): $(grep '^LIFE HIT' $f | sed 's/.* by //' | sort | uniq -c | tr '\n' ' ')"; done
echo "== longest stay in a state, start and yard together"; for s in 0.6 2.0 2.4 control; do grep -h '^LIFE STATE' $OUT/$s-{start,yard}*.log 2>/dev/null | sed -E 's/LIFE STATE (.*) longest ([0-9.]+) s, warning on the ground ([0-9]+) of ([0-9]+).*/\1|\2|\3|\4/' | awk -F'|' -v s=$s '{if($2>m[$1])m[$1]=$2; a[$1]+=$3; b[$1]+=$4} END{for(k in m) printf "%s %s: longest %.2f s, warning shown %d%% of the time\n",s,k,m[k],100*a[k]/b[k]}' | sort; done; } | tee -a "$OUT/result.txt"
