#!/usr/bin/env node
// Drawn check: what the player would feel as a hitch at the first rocket and at the ride into the Flume,
// and whether the renderer complains on the way.
// node scripts/crossing-check.mjs [--plant-cold] [--reject-ahead]
import { once } from "node:events";
import { mkdirSync, mkdtempSync, readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT } from "./lib/cli.mjs";
import { launch } from "./lib/play-runtime.mjs";
import { renderErrors } from "./lib/render-errors.mjs";

// New graphics pipelines allowed at each moment.
const LIMITS = { rocket: 4, crossing: 30 };
const WALL_MS = 900_000;

const parent = path.join(REPO_ROOT, "artifacts/local/crossing-check");
mkdirSync(parent, { recursive: true });
const out = mkdtempSync(path.join(parent, "run-"));
const child = launch(out, {
  size: "1600x900",
  game: [
    "--self-play",
    "--self-play-script=res://tools/crossing_check.gd",
    ...process.argv.slice(2),
  ],
});
const stop = setTimeout(() => process.kill(-child.pid, "SIGKILL"), WALL_MS);
await once(child, "exit");
clearTimeout(stop);

const log = readFileSync(path.join(out, "play.log"), "utf8");
console.log(
  log
    .split("\n")
    .filter((line) => /CROSSING_(?!FRAME)|SCRIPT ERROR|Parse Error/.test(line))
    .join("\n"),
);
const result = /CROSSING_RESULT rocket=(\d+) ride=\d+ crossing=(\d+)/.exec(log);
const found = result && { rocket: Number(result[1]), crossing: Number(result[2]) };
const over = found
  ? Object.entries(LIMITS)
      .filter(([name, limit]) => found[name] > limit)
      .map(([name, limit]) => `${name}: ${found[name]} new pipelines, limit ${limit}`)
  : ["the run ended without a result"];
const rendered = renderErrors(log);
if (rendered.errors) over.push(`${rendered.errors} renderer errors, first: ${rendered.first}`);
for (const reason of over) console.log(reason);
console.log(`crossing-check: ${over.length ? "FAIL" : "PASS"} (${out})`);
process.exit(over.length ? 1 : 0);
