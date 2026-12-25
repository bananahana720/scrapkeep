#!/usr/bin/env bash
# What each look costs. Graphics: in pairs against today's display in one game that stands still. Script: the
# display's own stopwatch around its work and its drawing while the ball rolls; today's display is not taken off,
# so the figure is the most a look can add.   cost.sh OUT_DIR SIZE [rounds]      Run it through lookq.
# Ends with an error when the game run fails or fewer readings came back than were ordered.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=$(realpath -m "$1"); size=$2; rounds=${3:-5}
steps=$out/cost-$size.txt; mkdir -p "$out"
{
  printf 'seed 7\ncalm on\nrun 1\nwait 60\npick 1\nwait 200\ngod on\n'
  for _ in $(seq "$rounds"); do for l in dash ball both; do printf 'instruments %s\nwarp 122 190\npress forward\nspeed 20\nwait 120\ninstruments time\nwait 120\ninstruments time\nrelease all\n' "$l"; done; done
  printf 'freeze\nwait 30\n'
  for _ in $(seq "$rounds"); do for l in dash ball both; do for w in today "$l"; do printf 'instruments %s\nwait 4\ninspect perf 30\n' "$w"; done; done; done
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
const looks = ["dash", "ball", "both"];
const times = rows.filter((r) => /^script ms/.test(r.text ?? "")).map((r) => r.text.split(":")[1].split(",").map((p) => p.trim().split(" ").slice(1).map(Number)));
const perf = rows.filter((r) => /^inspect perf/.test(r.cmd)).map((r) => r.data?.gpu_ms);
const rounds = Number(process.argv[3]);
const read = perf.filter(Number.isFinite).length;
if (times.length !== 3 * rounds || perf.length !== 6 * rounds || read !== perf.length) {
  console.error(`cost: ${times.length} of ${3 * rounds} stopwatch readings, ${read} of ${6 * rounds} graphics readings; no result`);
  process.exit(1);
}
looks.forEach((look, i) => {
  const mine = times.filter((_, n) => n % 3 === i);
  const col = (part, n) => mid(mine.map((t) => t[part][n]).filter((v) => !Number.isNaN(v))) ?? NaN;
  const at60 = (n) => (col(0, n) + 11 * col(1, n)) / 12 + col(2, n);
  console.log(`script ${look}: full ${col(0, 0)} light ${col(1, 0)} drawing ${col(2, 0)} ms; at rest at 60 a second ${at60(0).toFixed(3)}; with the PC to itself ${at60(1).toFixed(3)} (full ${col(0, 1)} light ${col(1, 1)} drawing ${col(2, 1)})`);
  const diffs = [], base = [];
  for (let at = i * 2; at + 1 < perf.length; at += 6) { base.push(perf[at]); diffs.push(perf[at + 1] - perf[at]); }
  console.log(`graphics ${look}: ${mid(diffs).toFixed(3)} ms against ${mid(base).toFixed(3)} (pairs ${diffs.map((d) => d.toFixed(2)).join(" ")})`);
});
JS
