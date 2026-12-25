#!/usr/bin/env bash
# What each look costs. Graphics: in pairs against today's display in one game that stands still. Script: the
# display's own stopwatch around its work and its drawing while the ball rolls; today's display is not taken off,
# so the figure is the most a look can add.   cost.sh OUT_DIR SIZE [rounds]      Run it through lookq.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=$(realpath -m "$1"); size=$2; rounds=${3:-5}
steps=$out/cost-$size.txt; mkdir -p "$out"
{
  printf 'seed 7\ncalm on\nrun 1\nwait 60\npick 1\nwait 200\ngod on\n'
  for _ in $(seq "$rounds"); do for l in dash ball both; do printf 'instruments %s\nwarp 122 190\npress forward\nspeed 20\nwait 10\npress active\nwait 2\nrelease active\ninstruments time\nwait 60\ninstruments time\nrelease all\n' "$l"; done; done
  printf 'freeze\nwait 30\n'
  for _ in $(seq "$rounds"); do for l in dash ball both; do for w in today "$l"; do printf 'instruments %s\nwait 4\ninspect perf 30\n' "$w"; done; done; done
  printf 'quit\n'
} > "$steps"
cd "$root"
export XDG_DATA_HOME=$out/xdg
node scripts/dev-console.mjs run "@$steps" --drawn --live --size "$size" --out "$out/cost" --home "$out/home-cost" --timeout 1500000 > "$out/cost.log" 2>&1 || tail -3 "$out/cost.log"
node - "$out/cost/steps.ndjson" <<'JS'
const fs = require("fs");
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map((l) => JSON.parse(l));
const mid = (a) => { const s = [...a].sort((x, y) => x - y); return s[s.length >> 1]; };
const looks = ["dash", "ball", "both"];
const times = rows.filter((r) => /^script ms/.test(r.text ?? "")).map((r) => r.text.match(/[\d.]+/g).map(Number));
const perf = rows.filter((r) => /^inspect perf/.test(r.cmd)).map((r) => r.data.gpu_ms);
looks.forEach((look, i) => {
  const mine = times.filter((_, n) => n % 3 === i);
  const col = (n) => mid(mine.map((t) => t[n])).toFixed(3);
  console.log(`script ${look}: work mean ${col(0)} ms, middle ${col(1)}, p95 ${col(2)}, drawing ${col(3)} (means ${mine.map((t) => t[0].toFixed(3)).join(" ")})`);
  const diffs = [], base = [];
  for (let at = i * 2; at + 1 < perf.length; at += 6) { base.push(perf[at]); diffs.push(perf[at + 1] - perf[at]); }
  console.log(`graphics ${look}: ${mid(diffs).toFixed(3)} ms against ${mid(base).toFixed(3)} (pairs ${diffs.map((d) => d.toFixed(2)).join(" ")})`);
});
JS
