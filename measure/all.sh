# all.sh ring|stand CONTROL: measures this checkout ("mine") and the commit CONTROL ("control"), four games at a time.
# Both must be imported: CONTROL lives in artifacts/local/control, a worktree. The answer: artifacts/local/measure-out/result.txt
set -uo pipefail
R=$PWD; export OUT=$R/artifacts/local/measure-out; mkdir -p "$OUT"
[ -d artifacts/local/control/sketches/core-loop/.godot/imported ] || { echo "the control is not imported"; exit 2; }
[ "$(git -C artifacts/local/control rev-parse HEAD)" = "$2" ] || { echo "the control is another commit"; exit 2; }
for t in "$R" "$R/artifacts/local/control"; do for f in ring stand life; do cp measure/$f.gd "$t/sketches/core-loop/tools/zz_$f.gd"; done; done
if [ "$1" = ring ]; then kinds="fair forced" ns="1 2 3 4 5 6 7 8"; else kinds="start yard idle firing" ns="1 2 3 4 5 6"; fi
for k in $kinds; do for n in $ns; do echo "mine $R $k $n"; echo "control $R/artifacts/local/control $k $n"; done; done |
xargs -P 4 -L 1 bash measure/one.sh | tee "$OUT/result.txt"
python3 measure/sum.py "$OUT" | tee -a "$OUT/result.txt"
rm -f sketches/core-loop/tools/zz_{ring,stand,life}.gd artifacts/local/control/sketches/core-loop/tools/zz_{ring,stand,life}.gd
