import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { onStock, pullTimeoutMs, runGodot } from "../sketch-fast.mjs";
import { binary, testEngine } from "../sketch-smoke.mjs";

const USAGE = `Usage: node scripts/test-engine/compare.mjs [--width N] name_test [name_test ...]

Runs tests on the stock engine and on the test engine, and says where their results differ. Every
check line counts, with its numbers left out, and so does the verdict, which an error line turns red.
Ends with 1 when a test ends or checks differently, or is not green on stock.
Build the test engine first: scripts/test-engine/build.sh`;
const project = "sketches/core-loop";
const out = path.resolve("artifacts/local/test-engine");
const args = process.argv.slice(2);
const width = args[0] === "--width" ? Number(args.splice(0, 2)[1]) : 2;
if (testEngine.binary === binary || args.length === 0) {
  console.error(USAGE);
  process.exit(2);
}
const unknown = args.filter((name) => !existsSync(path.join(project, "tests", `${name}.gd`)));
if (unknown.length > 0) {
  console.error(`no such test: ${unknown.join(", ")}`);
  process.exit(2);
}
mkdirSync(out, { recursive: true });

async function run(name, side) {
  const test = `tests/${name}.gd`;
  const limit = pullTimeoutMs(readFileSync(path.join(project, test), "utf8"));
  const play = side === "fast" ? runGodot : onStock;
  const { ok, exit, signal, ms, reason, output } = await play(project, test, limit);
  writeFileSync(path.join(out, `${name}.${side}.log`), output);
  const checks = output
    .split("\n")
    .filter((line) => /-> (PASS|FAIL)|SCRIPT ERROR|Parse Error/.test(line))
    .map((line) => line.replace(/-?\d+(\.\d+)?/g, "#"));
  return { ok, reason, end: signal ?? exit, seconds: ms / 1000, checks };
}

const queue = args.flatMap((name) => ["stock", "fast"].map((side) => ({ name, side })));
const results = new Map(args.map((name) => [name, {}]));
const total = { stock: 0, fast: 0 };
let differ = 0;
function report(name, { stock: a, fast: b }) {
  total.stock += a.seconds;
  total.fast += b.seconds;
  const lost = a.checks.filter((line) => !b.checks.includes(line));
  const extra = b.checks.filter((line) => !a.checks.includes(line));
  // quirk: two engines that both fail to start the game agree too, and that shows nothing.
  const green = a.ok && a.checks.length > 0;
  const same =
    green &&
    b.ok &&
    a.end === b.end &&
    a.checks.length === b.checks.length &&
    !lost.length &&
    !extra.length;
  if (!same) differ += 1;
  console.log(
    `${same ? "same" : green ? "DIFF" : "RED ON STOCK"} ${name} ${a.seconds.toFixed(1)} s -> ${b.seconds.toFixed(1)} s, exit ${a.end}/${b.end}, checks ${a.checks.length}/${b.checks.length}`,
  );
  if (!a.ok) console.log(`   stock is red: ${a.reason}`);
  if (!b.ok) console.log(`   the test engine is red: ${b.reason}`);
  for (const line of lost.slice(0, 3)) console.log(`   only stock: ${line.slice(0, 200)}`);
  for (const line of extra.slice(0, 3)) console.log(`   only fast:  ${line.slice(0, 200)}`);
}
await Promise.all(
  Array.from({ length: width }, async () => {
    for (let job = queue.shift(); job; job = queue.shift()) {
      const pair = results.get(job.name);
      pair[job.side] = await run(job.name, job.side);
      if (pair.stock && pair.fast) report(job.name, pair);
    }
  }),
);
console.log(
  `${args.length} tests, ${differ} differ or are red on stock, ${total.stock.toFixed(0)} s -> ${total.fast.toFixed(0)} s added up`,
);
process.exitCode = differ > 0 ? 1 : 0;
