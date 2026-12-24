#!/usr/bin/env node
import { readFileSync, rmSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { launch, root } from "./lib/play-runtime.mjs";
import { settleState } from "./lib/run-state.mjs";

const help = `Play one row of the yard without a picture and print what happened.
The yard is a flat test ground with one pack on it. Rows are in sketches/core-loop/src/dev/yard_table.gd.

  node scripts/yard.mjs run_down
  node scripts/yard.mjs run_down --drive still --seconds 20 --seed 3

--drive ram (default), past, circle or still. A clean row removes its state/ folder; --keep-state keeps it.
By hand, with pictures:
  node scripts/agent-play.mjs start --session yard1 --yard run_down`;

const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: {
    drive: { type: "string", default: "ram" },
    seconds: { type: "string", default: "30" },
    seed: { type: "string", default: "1" },
    help: { type: "boolean" },
    "keep-state": { type: "boolean" },
  },
});
const [row] = positionals;
if (values.help || !row) {
  console.log(help);
  process.exit(values.help ? 0 : 2);
}
const out = path.join(root, "artifacts/local/yard", `${row}-${values.drive}-${values.seed}`);
rmSync(out, { recursive: true, force: true });
const child = launch(out, {
  headless: true,
  engine: ["--fixed-fps", "90", "--script", "res://tools/yard_run.gd"],
  game: [
    `--yard=${row}`,
    `--yard-drive=${values.drive}`,
    `--yard-seconds=${values.seconds}`,
    `--yard-seed=${values.seed}`,
  ],
});
child.on("exit", (code) => {
  const log = readFileSync(path.join(out, "play.log"), "utf8").split("\n");
  const said = log.filter((line) => /^yard|SCRIPT ERROR|Parse Error/.test(line));
  console.log(said.join("\n"));
  console.log(`log ${path.join(out, "play.log")}`);
  settleState(path.join(out, "state"), { ok: code === 0, text: log.join("\n") });
  process.exitCode = code ?? 1;
});
