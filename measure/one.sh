# one.sh SIDE TREE WHAT N: one measurement in TREE. WHAT: fair forced idle firing yard start. The log is OUT/SIDE-WHATN.log
set -uo pipefail
side=$1 tree=$2 what=$3 n=$4 G=$2/sketches/core-loop; l=$OUT/$side-$what$n.log h=$OUT/home/$side-$what$n; mkdir -p "$h"
case $what in
fair) a="ring --yard=run_down --yard-seed=$n";; forced) a="ring --yard=run_down --yard-seed=$n --forced";;
idle) a="stand --yard=run_down --yard-seed=$n --paces=0";; firing) a="stand --yard=run_down --yard-seed=$n --paces=0 --shoots";;
yard) a="life --where=yard --place=$n --yard=run_down --yard-seed=1";; start) a="life --where=start --place=$n";;
*) echo "no such measurement"; exit 2;; esac
set -- $a; tool=$1; shift
XDG_DATA_HOME=$h timeout 900 "$GODOT_BIN" --headless --audio-driver Dummy --fixed-fps 90 --path "$G" -s res://tools/zz_$tool.gd -- "$@" > "$l" 2>&1
echo "$side $what $n exit $?, script errors $(grep -c '^SCRIPT ERROR' "$l"), the contact watch spoke $(grep -c 'Solid contact' "$l") times"
if [ $tool = life ]; then grep -E '^LIFE (END|HIT|begins)' "$l" | sed "s/^/$side $what $n /" | cut -c1-180; fi
