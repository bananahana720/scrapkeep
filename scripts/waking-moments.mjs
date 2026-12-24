#!/usr/bin/env node
import { once } from "node:events";
import { readFileSync } from "node:fs";
import path from "node:path";

import { isMain } from "./lib/cli.mjs";
import { launch } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

const MOMENTS = [
  "ramp",
  "field",
  "machine",
  "arrival",
  "ending",
  "marks",
  "open",
  "cracked",
  "rings",
  "cost",
  "rim",
  "bank",
  "win",
  "leave",
  "foot",
  "carriage",
  "push",
];
const usage = `node scripts/waking-moments.mjs <${MOMENTS.join("|")}> <new folder>
Draws one moment of the Waking with nobody at the controls: pictures and film.avi in the folder, and a line of numbers for every picture.`;

async function main([moment, folder, ...rest]) {
  if (!MOMENTS.includes(moment) || !folder || rest.length > 0) {
    console.error(usage);
    return 2;
  }
  const out = path.resolve(folder);
  await enterQueue({ cores: CORES.drawn, kind: "drawn", label: `waking-${moment}` });
  const child = launch(out, {
    size: "1600x900",
    engine: [
      "--write-movie",
      path.join(out, "film.avi"),
      "--fixed-fps",
      "30",
      "--script",
      "res://tools/waking_moments.gd",
    ],
    game: [`--moment=${moment}`, `--out=${out}`],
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
  console.log(
    log
      .split("\n")
      .filter((line) => /waking_moments|SCRIPT ERROR|Parse Error/.test(line))
      .join("\n"),
  );
  return log.includes(`waking_moments: ${moment} done`) && !/SCRIPT ERROR/.test(log) ? 0 : 1;
}

if (isMain(import.meta.url)) process.exit(await main(process.argv.slice(2)));
