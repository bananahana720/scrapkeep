#!/usr/bin/env node
import { once } from "node:events";
import { existsSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { setTimeout as pause } from "node:timers/promises";
import { parseArgs } from "node:util";

import { isMain } from "./lib/cli.mjs";
import { launch } from "./lib/play-runtime.mjs";

const usage = `node scripts/look-walk.mjs <new folder> --stage=1..6 [--every=90] [--at="x,z;x,z,heading"] [--turns=0,115] [--jitter=4] [--travel=4] [--hud] [--size=2560x1440] [--stay=600] [--after="roll in 8 28 -84 70 -70 118 5 164 80 207 at=5:beat; cost lake"]
node scripts/look-walk.mjs <same folder> --do="reload res://a.gdshaderinc; snap 0 3"
Draws the park through the chase camera at stops along the road to its Warden. --at names the places instead. --jitter=4 draws fractional shifts every fourth stop. --travel=4 adds millimetre probes and a 30 m pass every fourth stop. Use scripts/flicker.py to measure.
--after carries out orders after the stops and needs no --stay. A roll runs on a clock of 60 pictures a second.
--stay keeps the game open until no order came for that many seconds. Orders: reload <res path>, global <name> <value>, image <name> <file>, at <x> <z> [heading], snap [stop ...], view <x> <metres above ground> <z> <heading> <pitch> [fov], what <x> <y> [probe id] [half-metre step], roll <name> <seconds> <speed> <x> <z>... [at=<second>:<console line>], cost <label>, quit.`;

export function toolArgs(argv) {
  const { values, positionals } = parseArgs({
    args: argv,
    allowPositionals: true,
    options: {
      stage: { type: "string" },
      every: { type: "string" },
      at: { type: "string" },
      turns: { type: "string" },
      jitter: { type: "string" },
      travel: { type: "string" },
      hud: { type: "boolean" },
      size: { type: "string", default: "2560x1440" },
      stay: { type: "string" },
      after: { type: "string" },
      do: { type: "string" },
    },
  });
  if (positionals.length !== 1) throw new Error(usage);
  const out = path.resolve(positionals[0]);
  if (values.do) return { out, orders: values.do.split(/[;\n]/).map((line) => line.trim()) };
  if (!/^[1-6]$/.test(values.stage ?? "")) throw new Error(usage);
  const game = Object.entries(values).map(([key, value]) =>
    value === true ? `--${key}` : `--${key}=${value}`,
  );
  // A roll is filmed picture by picture, so its clock follows the pictures.
  const engine = /(^|;)\s*roll /.test(values.after ?? "") ? ["--fixed-fps", "60"] : [];
  return { out, size: values.size, engine, game: [...game, `--out=${out}`] };
}

async function hand(out, orders) {
  const answer = path.join(out, "done.txt");
  rmSync(answer, { force: true });
  writeFileSync(path.join(out, "do.txt.part"), `${orders.filter(Boolean).join("\n")}\n`);
  renameSync(path.join(out, "do.txt.part"), path.join(out, "do.txt"));
  for (let waited = 0; !existsSync(answer); waited += 0.2) {
    if (waited > 120) throw new Error(`no game answers in ${out}, start one with --stay`);
    await pause(200);
  }
  const text = readFileSync(answer, "utf8");
  console.log(text.trim());
  return /^failed/m.test(text) ? 1 : 0;
}

async function main(argv) {
  const { out, size, engine, game, orders } = toolArgs(argv);
  if (orders) return hand(out, orders);
  const child = launch(out, {
    size,
    engine: [...engine, "--script", "res://tools/look_walk.gd"],
    game,
  });
  const stop = () => {
    try {
      process.kill(-child.pid, "SIGTERM");
    } catch {}
    process.exit(143);
  };
  process.on("SIGTERM", stop);
  process.on("SIGINT", stop);
  await once(child, "exit");
  const log = readFileSync(path.join(out, "play.log"), "utf8");
  const done = log.split("\n").filter((line) => /look_walk|SCRIPT ERROR/.test(line));
  console.log(done.slice(-6).join("\n"));
  return /look_walk: \d+ stops/.test(log) ? 0 : 1;
}

if (isMain(import.meta.url)) process.exit(await main(process.argv.slice(2)));
