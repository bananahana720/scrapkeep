#!/usr/bin/env bash
# What the in-play display costs in script: its own stopwatch around its work and its drawing while the ball rolls.
#   cost.sh OUT_DIR SIZE [rounds]      Run it through cpuq --kind drawn.
# Ends with an error when the game run fails or fewer readings came back than were ordered.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=$(realpath -m "$1"); size=$2; rounds=${3:-5}
steps=$out/cost-$size.txt; mkdir -p "$out"
{
  printf 'seed 7\ncalm on\nrun 1\nwait 60\npick 1\nwait 200\ngod on\n'
  for _ in $(seq "$rounds"); do printf 'warp 122 190\npress forward\nspeed 20\nwait 120\ninstruments time\nwait 120\ninstruments time\nrelease all\n'; done
  printf 'quit\n'
} > "$steps"
cd "$root"
export XDG_DATA_HOME=$out/xdg
rm -f "$out/cost/steps.ndjson"
node scripts/dev-console.mjs run "@$steps" --drawn --live --size "$size" --out "$out/cost" --home "$out/home-cost" --timeout 840000 > "$out/cost.log" 2>&1 || { tail -3 "$out/cost.log"; echo "cost: the game run failed" >&2; exit 1; }
node - "$out/cost/steps.ndjson" "$rounds" <<'JS'
const fs = require("fs");
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map((l) => JSON.parse(l));
const mid = (a) => { const s = [...a].sort((x, y) => x - y); return s[s.length >> 1]; };
const times = rows.filter((r) => /^script ms/.test(r.text ?? "")).map((r) => r.text.split(":")[1].split(",").map((p) => p.trim().split(" ").slice(1).map(Number)));
const rounds = Number(process.argv[3]);
if (times.length !== rounds) {
  console.error(`cost: ${times.length} of ${rounds} stopwatch readings; no result`);
  process.exit(1);
}
const col = (part, n) => mid(times.map((t) => t[part][n]).filter((v) => !Number.isNaN(v))) ?? NaN;
const at60 = (n) => (col(0, n) + 11 * col(1, n)) / 12 + col(2, n);
console.log(`script: full ${col(0, 0)} light ${col(1, 0)} drawing ${col(2, 0)} ms; at rest at 60 a second ${at60(0).toFixed(3)}; with the PC to itself ${at60(1).toFixed(3)} (full ${col(0, 1)} light ${col(1, 1)} drawing ${col(2, 1)})`);
JS
