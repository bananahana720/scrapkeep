// What a stay costs in both parks, for the machines the rows send now and for other sets of them, as one table.
//   GODOT_BIN=... node sketches/core-loop/tools/stay_cost_table.mjs [--jobs=2] [--minutes=36] [--passes=5] [--only=text]
// It goes through all rows once a pass: on seed 1, on seed 1 again (how much a row varies by itself), then on seed 2, 3
// and so on. After --minutes no new game is started, and what was not run is a dash. One cell is one headless game
// (tools/stay_cost_probe.gd). Each game has a home folder of its own, so no save is touched.
import { spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { userDataEnv } from "../../../scripts/godot-home.mjs";

const arg = (name, or) => process.argv.find((a) => a.startsWith(`--${name}=`))?.slice(name.length + 3) ?? or;
const jobs = Number(arg("jobs", 2)), minutes = Number(arg("minutes", 36)), passes = Number(arg("passes", 5)), only = arg("only", "");
const project = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const godot = process.env.GODOT_BIN;
if (!godot) throw new Error("set GODOT_BIN");

// Where each group comes from stays as in the rows. A set names what each step adds.
const PARKS = {
  islands: { stage: 5, from: { kite_drone: [350, -62], line_cutter: [318, -20], ballast_heavy: [316, 12] } },
  crown: { stage: 6, from: { kite_drone: [-110, 140], line_cutter: [113, 176], ballast_heavy: [60, 40] } },
};
// The ball swings past the place and turns, as someone does who hits it. Circling and resting are the two extremes.
const K = "kite_drone", CUT = "line_cutter", HEAVY = "ballast_heavy";
const SETS = [
  ["islands", "now", null, [0, 1, 2, 3]],
  ["islands", "now, circling ball", null, [3], "circle"],
  ["islands", "now, resting ball", null, [3], "rest"],
  ["islands", "A kites 3+3+3", [[K, 3], [K, 3], [K, 3]], [2, 3]],
  ["islands", "B kites 3, heavies 3, kites 6", [[K, 3], [HEAVY, 3], [K, 6]], [2, 3]],
  ["islands", "C kites 6+6+6", [[K, 6], [K, 6], [K, 6]], [1, 2, 3]],
  ["crown", "now", null, [0, 1, 2, 3]],
  ["crown", "now, circling ball", null, [3], "circle"],
  ["crown", "now, resting ball", null, [3], "rest"],
  ["crown", "A cutters 2, kites 3+3", [[CUT, 2], [K, 3], [K, 3]], [2, 3]],
  ["crown", "B cutters 2, heavies 3, kites 6", [[CUT, 2], [HEAVY, 3], [K, 6]], [2, 3]],
  ["crown", "C kites 1+1+2", [[K, 1], [K, 1], [K, 2]], [1, 2, 3]],
];

const rows = [];
for (const [park, set, groups, steps, ball = "swing"] of SETS) {
  for (const step of steps) {
    const extra = [`--ball=${ball}`];
    if (groups) extra.push(`--company=${JSON.stringify(groups.map(([kind, count], i) => ({
      from_step: i + 1, kind, count, from: PARKS[park].from[kind], every_s: 26 })))}`);
    rows.push({ park, set, step, extra, got: [] });
  }
}
// The guard itself: a circle over the edge of the deck has to come out as NOT USABLE.
const guard = { park: "islands", set: "GUARD, circle over the edge", step: 0, extra: ["--no-shift"], got: [] };
const wanted = [guard, ...rows].filter((r) => `${r.park} ${r.set} ${r.step}`.includes(only));
const SEED = [1, 1, 2, 3, 4, 5, 6].slice(0, passes);
const queue = SEED.flatMap((seed, pass) => wanted.filter((r) => r !== guard || pass === 0).map((row) => ({ row, seed, pass })));
const began = Date.now();
const homes = fs.mkdtempSync(path.join(os.tmpdir(), "stay-cost-"));
let count = 0;

function run({ row, seed, pass }) {
  return new Promise((done) => {
    const home = path.join(homes, String(count++));
    fs.mkdirSync(home);
    const child = spawn(godot, ["--headless", "--audio-driver", "Dummy", "--fixed-fps", "90", "--path", project,
      "--script", process.env.STAY_PROBE ?? "res://tools/stay_cost_probe.gd", "--", `--stage=${PARKS[row.park].stage}`, `--part=${row.step}`, "--seeds=1", `--first=${seed}`, ...row.extra],
      { env: { ...process.env, HOME: home, ...userDataEnv(home) }, stdio: ["ignore", "pipe", "pipe"], timeout: 8 * 60e3 });
    let text = "";
    child.stdout.on("data", (d) => (text += d));
    child.stderr.on("data", (d) => (text += d));
    child.on("error", (e) => (text += e));
    child.on("close", (code) => {
      const line = text.split("\n").find((l) => l.startsWith("ROW "));
      row.got[pass] = (line ? JSON.parse(line.slice(4)) : { failed: `exit ${code}: ${text.split("\n").filter((l) => /ERROR/.test(l))[0] ?? "no ROW line"}` });
      console.log(`${Math.round((Date.now() - began) / 1000)} s  ${row.park} step ${row.step} ${row.set}: ${line ?? row.got[pass].failed}`);
      done();
    });
  });
}

async function worker() {
  while (queue.length && Date.now() - began < minutes * 60e3) await run(queue.shift());
}
await Promise.all(Array.from({ length: jobs }, worker));
fs.rmSync(homes, { recursive: true, force: true });

const round = (n) => String(Math.round(n * 10) / 10);
const cost = (got) => (!got ? "-" : got.failed ? "FAILED" : got.usable ? round(got.cost) : "NOT USABLE");
// One game a seed: the second go on seed 1 only shows the scatter and is left out of the mean.
const mean = (row) => {
  const good = row.got.filter((got, pass) => pass !== 1 && got?.usable);
  return good.length ? round(good.reduce((sum, got) => sum + got.cost, 0) / good.length) : "-";
};
const range = (row, key) => {
  const all = row.got.filter((got) => got && !got.failed).map((got) => Math.round(got[key]));
  return all.length ? [...new Set([Math.min(...all), Math.max(...all)])].join("-") : "-";
};
const table = [["park", "step", "set", "COST", ...SEED.map((seed, pass) => `seed ${seed}${pass === 1 ? " again" : ""}`), "beside %", "called", "alive", "put back"],
  ...wanted.map((r) => [r.park, String(r.step), r.set, mean(r), ...SEED.map((_, pass) => cost(r.got[pass])), ...["beside", "called", "alive", "put_back"].map((k) => range(r, k))])];
const wide = table[0].map((_, i) => Math.max(...table.map((line) => line[i].length)));
console.log(`\nCOST: health lost in 20 s with the lightning, mean of the seeds, ${Math.round((Date.now() - began) / 6000) / 10} min`);
for (const line of table) console.log(line.map((text, i) => text.padEnd(wide[i])).join("  "));
const guardOk = !wanted.includes(guard) || guard.got[0]?.usable === false;
console.log(`GUARD ${guardOk ? "ok" : "BROKEN: a circle over the edge gave a number, trust no row"}`);
process.exitCode = guardOk && wanted.every((r) => r.got.every((g) => !g?.failed)) ? 0 : 1;
