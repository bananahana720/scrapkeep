#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { readFileSync, rmSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { launch, root } from "./lib/play-runtime.mjs";

const help = `Film one machine's attack from the player's camera, offscreen: on a standing ball, then on one at 25 m/s.

  node scripts/attack-film.mjs hooker --crowd 3

--side stands beside a slow and a fast roll over a pit jaw and writes the ball's speed under it.
--crowd puts that many chasers behind it in the ball's way, --shot sets the seconds per shot (5.4).
Leaves film.mp4, sheet.jpg (one row per shot) and play.log in artifacts/local/attack-film/<kind>
(<kind>-side with --side).`;

const FPS = 60;
const SIZE = "1280x720";
const COLUMNS = 9;

const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: {
    crowd: { type: "string", default: "0" },
    shot: { type: "string", default: "5.4" },
    side: { type: "boolean" },
    help: { type: "boolean" },
  },
});
const [kind] = positionals;
if (values.help || !kind) {
  console.log(help);
  process.exit(values.help ? 0 : 2);
}
const out = path.join(
  root,
  "artifacts/local/attack-film",
  kind.replace(/[^\w-]/g, "") + (values.side ? "-side" : ""),
);
rmSync(out, { recursive: true, force: true });
const raw = path.join(out, "raw.avi");

function ffmpeg(...args) {
  const done = spawnSync("ffmpeg", ["-loglevel", "error", "-y", ...args], {
    stdio: "inherit",
  });
  if (done.status !== 0) throw new Error("ffmpeg failed");
}

const child = launch(out, {
  size: SIZE,
  engine: [
    "--write-movie",
    raw,
    "--fixed-fps",
    String(FPS),
    "--script",
    "res://tools/attack_film.gd",
  ],
  game: [
    `--kind=${kind}`,
    `--crowd=${values.crowd}`,
    `--shot=${values.shot}`,
    ...(values.side ? ["--side"] : []),
  ],
});
child.on("exit", (code) => {
  const log = readFileSync(path.join(out, "play.log"), "utf8");
  console.log(
    log
      .split("\n")
      .filter((line) => /^film|SCRIPT ERROR|Parse Error/.test(line))
      .join("\n"),
  );
  const starts = [...log.matchAll(/^film shot .* at frame (\d+)$/gm)].map(
    (hit) => +hit[1],
  );
  if (code !== 0 || starts.length === 0) {
    console.error(`no film, log ${path.join(out, "play.log")}`);
    process.exitCode = 1;
    return;
  }
  const frames = Math.round(values.shot * FPS);
  const step = Math.floor(frames / COLUMNS);
  const picked = starts
    .flatMap((from) =>
      Array.from({ length: COLUMNS }, (_, i) => from + i * step),
    )
    .map((frame) => `eq(n\\,${frame})`)
    .join("+");
  ffmpeg(
    "-i",
    raw,
    "-vf",
    `select='${picked}',scale=480:-2,tile=${COLUMNS}x${starts.length}`,
    "-fps_mode",
    "vfr",
    "-frames:v",
    "1",
    path.join(out, "sheet.jpg"),
  );
  const from = String(starts[0] / FPS);
  ffmpeg(
    "-ss",
    from,
    "-i",
    raw,
    "-an",
    "-crf",
    "24",
    "-pix_fmt",
    "yuv420p",
    path.join(out, "film.mp4"),
  );
  rmSync(raw);
  console.log(`film ${path.join(out, "film.mp4")}`);
});
