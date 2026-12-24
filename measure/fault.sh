# fault.sh NAME: breaks one rule in a copy of the game. The test that holds it has to turn red.
set -uo pipefail
G=$PWD/artifacts/local/fault-$1; C=src/combat; L=$PWD/artifacts/local/measure-out/fault-$1.log; mkdir -p "${L%/*}"; [ -d "$G" ] || cp -r sketches/core-loop "$G"
case $1 in
finish) f=$C/combat.gd a='const FINISH_SHARE := 0.8' b='const FINISH_SHARE := 0.0' t='ram_finishes_test --only=chaser';;
strong) f=$C/combat.gd a='or not Grip.light(enemy) or _is_strong(enemy)' b='or not Grip.light(enemy)' t=ram_survivor_test;;
lone) f=$C/enemy.gd a='1)) > 1:' b='1)) > 0:' t=ram_survivor_test;;
never) f=$C/chaser.gd a='LUNGE_RANGE * 2.5' b='LUNGE_RANGE * 1000.0' t='chaser_circled_test --only=60';;
turn) f=$C/chaser.gd a=' and absf(_turned) >= CIRCLED_TURN' b='' t='chaser_circled_test --only=60';;
*) echo "no such fault"; exit 2;; esac
python3 - "$G/$f" "$a" "$b" <<'E' || exit 2
import sys
f,a,b=sys.argv[1:]; t=open(f).read(); assert t.count(a)==1,a; open(f,'w').write(t.replace(a,b))
E
set -- $t; XDG_DATA_HOME=$G-home timeout 900 "$GODOT_BIN" --headless --audio-driver Dummy --fixed-fps 90 --path $G -s res://tests/$1.gd -- ${2:-} > "$L" 2>&1; e=$?
grep -E -- '-> FAIL|_test: ' "$L" | cut -c1-250
# Only a verdict of the test itself counts, not a crash.
if [ $e != 0 ] && grep -q '_test: FAIL' "$L"; then echo "FAULT SEEN"; else echo "FAULT NOT SEEN, exit $e"; exit 1; fi
