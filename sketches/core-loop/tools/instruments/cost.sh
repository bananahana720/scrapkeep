#!/usr/bin/env bash
# What each look costs, in pairs against today's display in one game: graphics time while the game stands still,
# script time while the ball rests.   cost.sh OUT_DIR SIZE [rounds]      Run it through lookq, on a quiet PC.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=$(realpath -m "$1"); size=$2; rounds=${3:-5}
steps=$out/cost-$size.txt; mkdir -p "$out"
pairs() { for _ in $(seq "$rounds"); do for l in dash ball mast; do for w in today "$l"; do printf 'instruments %s\nwait 4\ninspect perf 60\n' "$w"; done; done; done; }
{
  printf 'seed 7\ncalm on\nrun 1\nwait 60\npick 1\nwait 200\ngod on\nfreeze\nwait 30\n'; pairs
  printf 'freeze\nwait 30\n'; pairs; printf 'quit\n'
} > "$steps"
cd "$root"
export XDG_DATA_HOME=$out/xdg
node scripts/dev-console.mjs run "@$steps" --drawn --live --size "$size" --out "$out/cost" --home "$out/home-cost" --timeout 1500000 || true
node - "$out/cost/steps.ndjson" "$rounds" <<'JS'
const fs = require("fs");
const [, , file, rounds] = process.argv;
const rows = fs.readFileSync(file, "utf8").trim().split("\n").map((l) => JSON.parse(l)).filter((r) => /^inspect perf/.test(r.cmd));
const mid = (a) => { const s = [...a].sort((x, y) => x - y); return s[s.length >> 1]; };
const looks = ["dash", "ball", "mast"];
[["graphics", "gpu_ms", 0], ["script", "process_ms", 1]].forEach(([name, key, half]) => {
  const part = rows.slice(half * rounds * 6, (half + 1) * rounds * 6);
  looks.forEach((look, i) => {
    const diffs = [], base = [];
    for (let r = 0; r < rounds; r++) {
      const at = (r * 3 + i) * 2;
      if (!part[at + 1]) continue;
      base.push(part[at].data[key]); diffs.push(part[at + 1].data[key] - part[at].data[key]);
    }
    console.log(`${name} ${look}: ${mid(diffs) >= 0 ? "+" : ""}${mid(diffs).toFixed(3)} ms against ${mid(base).toFixed(3)} (pairs ${diffs.map((d) => d.toFixed(2)).join(" ")})`);
  });
});
JS
