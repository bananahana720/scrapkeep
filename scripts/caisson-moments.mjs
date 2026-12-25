#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { once } from "node:events";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";

import { isMain } from "./lib/cli.mjs";
import { launch } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

const MOMENTS = ["knock", "win", "beaten", "lure", "reads", "open"];
const FPS = 30;
const usage = `node scripts/caisson-moments.mjs <${MOMENTS.join("|")}> <new folder>
Draws one moment of the Sinkhole Warden's fight without a window or a hand on the controls.
Leaves film.mp4 at normal speed, sheet.jpg (8 pictures a second, row by row) and grey.jpg in the folder.`;

function ffmpeg(...args) {
  const done = spawnSync("ffmpeg", ["-loglevel", "error", "-y", ...args], { stdio: "inherit" });
  if (done.status !== 0) throw new Error("ffmpeg failed");
}

async function main([moment, folder, ...rest]) {
  if (!MOMENTS.includes(moment) || !folder || rest.length > 0) {
    console.error(usage);
    return 2;
  }
  const out = path.resolve(folder);
  if (existsSync(out)) {
    console.error(`${out} exists; name a new folder`);
    return 2;
  }
  await enterQueue({ cores: CORES.drawn, kind: "drawn", label: `caisson-${moment}` });
  const raw = path.join(out, "raw.avi");
  const child = launch(out, {
    size: "1280x720",
    engine: [
      "--write-movie",
      raw,
      "--fixed-fps",
      String(FPS),
      "--script",
      "res://tools/caisson_moments.gd",
    ],
    game: [`--moment=${moment}`],
  });
  for (const signal of ["SIGTERM", "SIGINT"])
    process.once(signal, () => {
      try {
        process.kill(-child.pid, "SIGTERM");
      } catch {}
      process.exit(143);
    });
  await once(child, "exit");
  const log = readFileSync(path.join(out, "play.log"), "utf8");
  console.log(
    log
      .split("\n")
      .filter((line) => /^caisson_moments|SCRIPT ERROR|Parse Error/.test(line))
      .join("\n"),
  );
  const first = /frame (\d+) shot/.exec(log);
  if (!log.includes(`caisson_moments: ${moment} done`) || /SCRIPT ERROR/.test(log) || !first)
    return 1;
  const from = String(first[1] / FPS);
  const tiles = "fps=8,scale=480:-2,tile=6x12";
  ffmpeg("-ss", from, "-i", raw, "-crf", "22", "-pix_fmt", "yuv420p", path.join(out, "film.mp4"));
  for (const [name, filter] of [
    ["sheet.jpg", tiles],
    ["grey.jpg", `format=gray,${tiles}`],
  ])
    ffmpeg("-ss", from, "-i", raw, "-vf", filter, "-frames:v", "1", path.join(out, name));
  console.log(out);
  return 0;
}

if (isMain(import.meta.url)) process.exit(await main(process.argv.slice(2)));
