# one WANT HZ TEST ARGS...: one test with its own save folder. WANT is green, red or either.
: "${GODOT_BIN:?set GODOT_BIN}"
ROOT=$(git rev-parse --show-toplevel); cd "$ROOT" || exit 2
OUT=$ROOT/artifacts/local/checks; mkdir -p "$OUT"
REPORT=$OUT/report.txt; : > "$REPORT"
one() {
  local want=$1 hz=$2 name=$3; shift 3
  local tag; tag="${LABEL:-now}-$name-$hz-$(echo "$*" | tr -c 'a-z0-9.\n' '_')"
  local log="$OUT/$tag.log" code fails errors good=no
  mkdir -p "$OUT/home-$tag"
  XDG_DATA_HOME="$OUT/home-$tag" timeout 2400 "$GODOT_BIN" --headless --audio-driver Dummy --fixed-fps "$hz" --path sketches/core-loop -s "res://tests/$name.gd" -- "$@" > "$log" 2>&1
  code=$?
  fails=$(grep -ac -- "-> FAIL" "$log"); errors=$(grep -ac "SCRIPT ERROR" "$log")
  case $want in
    green) [ "$code" -eq 0 ] && [ "$fails" -eq 0 ] && [ "$errors" -eq 0 ] && good=yes ;;
    red) [ "$code" -eq 1 ] && [ "$fails" -gt 0 ] && [ "$errors" -eq 0 ] && good=yes ;;
    either) [ "$code" -le 1 ] && [ "$errors" -eq 0 ] && good=yes ;;
  esac
  { echo "AS WANTED: $good | source ${LABEL:-now} | $name $hz Hz $* | exit $code, $fails failing, $errors script errors, wanted $want"
    grep -aE "^\[(kept|memory|net|back)\]|-> FAIL|SCRIPT ERROR" "$log" | cut -c1-600 | head -25 | sed 's/^/    /'; } > "$log.sum"
  cat "$log.sum" >> "$REPORT"
}
room_for() { while [ "$(jobs -rp | wc -l)" -ge "$1" ]; do wait -n; done; }
