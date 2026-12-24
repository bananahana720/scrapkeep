# tests.sh CONTROL LIST: every test of the file LIST in this checkout, four at a time; then each one that is not green
# again on the commit CONTROL (a worktree in artifacts/local/control, imported), with the failing lines compared.
set -uo pipefail
R=$PWD; export OUT=$R/artifacts/local/measure-out; mkdir -p "$OUT"
run() { side=$1 tree=$2 t=$3 f=$2/sketches/core-loop/tests/$3_test.gd l=$OUT/$1-$3.log
[ -f "$f" ] || { echo "$side ABSENT $t"; return; }
fps=$(head -5 "$f" | grep -oE 'fixed-fps[ =][0-9]+' | head -1 | grep -oE '[0-9]+'); may=$(head -5 "$f" | grep -oE 'script-errors=[0-9]+' | head -1 | grep -oE '[0-9]+')
b=$SECONDS; mkdir -p "$OUT/home/$side-$t"
XDG_DATA_HOME=$OUT/home/$side-$t timeout ${LIMIT:-600} "$GODOT_BIN" --headless --audio-driver Dummy ${fps:+--fixed-fps $fps} --path "$tree/sketches/core-loop" -s res://tests/$3_test.gd > "$l" 2>&1; e=$?
n=$(grep -c 'SCRIPT ERROR' "$l"); v=RED; [ $e = 0 ] && [ "$n" -le "${may:-0}" ] && v=GREEN; [ $e = 124 ] && v=TIMEOUT
echo "$side $v $t exit $e, script errors $n, $((SECONDS-b)) s: $(grep -E '_test: ' "$l" | tail -1 | cut -c1-160)"; }
export -f run
xargs -P 4 -I{} bash -c "run mine '$R' {}" < "$2" | tee "$OUT/result.txt"
grep -E '^mine (RED|TIMEOUT)' "$OUT/result.txt" | cut -d' ' -f3 > "$OUT/reds.txt"
until [ -f "$OUT/control-ready" ]; do sleep 10; done
[ "$(git -C artifacts/local/control rev-parse HEAD)" = "$1" ] || { echo "the control is another commit"; exit 2; }
xargs -P 4 -I{} bash -c "run control '$R/artifacts/local/control' {}" < "$OUT/reds.txt" | tee -a "$OUT/result.txt"
bad() { grep -E 'FAIL|SCRIPT ERROR|Solid contact' "$1" 2>/dev/null | grep -v '_test: ' | sort; }
while read -r t; do echo "== $t: < only mine, > only control"; diff <(bad "$OUT/mine-$t.log") <(bad "$OUT/control-$t.log") > "$OUT/d"; if [ -s "$OUT/d" ]; then grep '^[<>]' "$OUT/d" | cut -c1-260 | head -40; else echo "same failing lines, $(bad "$OUT/mine-$t.log" | wc -l)"; fi; done < "$OUT/reds.txt" | tee -a "$OUT/result.txt"
