#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { mkdirSync, readdirSync, readFileSync, rmSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { hasTrouble } from "./lib/run-state.mjs";
import { isMain } from "./lib/cli.mjs";
import { launch, played, root } from "./lib/play-runtime.mjs";

const help = `Film one machine's attack from the player's camera, offscreen: on a standing ball, then on one at 25 m/s.

  node scripts/attack-film.mjs hooker --crowd 3

--front looks at the machine itself: a quarter of the speed, the view goes from one side of its front to the other.
--side stands beside a pit jaw or a magnet and writes the ball's speed under it; the crowd stays calm.
--crowd puts that many chasers behind it in the ball's way, --shot sets the seconds per shot (5.4).
Leaves film.mp4, sheet.jpg (one row per shot, 16 pictures with --front) and play.log in artifacts/local/attack-film/<kind>
(<kind>-side with --side, <kind>-front with --front).`;

const FILM_FPS = 30;
const SLOW = 4;
const SIZE = "1280x720";

function ffmpeg(...args) {
  const done = spawnSync("ffmpeg", ["-loglevel", "error", "-y", ...args], {
    stdio: "inherit",
  });
  if (done.status !== 0) throw new Error("ffmpeg failed");
}

async function main() {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      crowd: { type: "string", default: "0" },
      shot: { type: "string" },
      side: { type: "boolean" },
      front: { type: "boolean" },
      help: { type: "boolean" },
    },
  });
  const [kind] = positionals;
  if (values.help || !kind) {
    console.log(help);
    process.exitCode = values.help ? 0 : 2;
    return;
  }
  const FPS = values.front ? FILM_FPS * SLOW : 60;
  const COLUMNS = values.front ? 16 : 9;
  const shot = Number(values.shot ?? (values.front ? 3 : 5.4));
  const out = path.join(
    root,
    "artifacts/local/attack-film",
    kind.replace(/[^\w-]/g, "") + (values.front ? "-front" : values.side ? "-side" : ""),
  );
  rmSync(out, { recursive: true, force: true });
  const raw = path.join(out, "raw.avi");
  const pictures = path.join(out, "pictures");
  if (values.front) mkdirSync(pictures, { recursive: true });

  const child = launch(out, {
    size: values.front ? "960x540" : SIZE,
    engine: [
      ...(values.front ? [] : ["--write-movie", raw]),
      "--fixed-fps",
      String(FPS),
      "--script",
      "res://tools/attack_film.gd",
    ],
    game: [
      `--kind=${kind}`,
      `--crowd=${values.crowd}`,
      `--shot=${shot}`,
      ...(values.side ? ["--side"] : []),
      ...(values.front ? [`--pictures=${pictures}`] : []),
    ],
  });
  const code = await played(child);
  const logged = readFileSync(path.join(out, "play.log"), "utf8");
  console.log(
    logged
      .split("\n")
      .filter((line) => /^film|SCRIPT ERROR|Parse Error/.test(line))
      .join("\n"),
  );
  const starts = [...logged.matchAll(/^film shot .* at frame (\d+)$/gm)].map((hit) => +hit[1]);
  if (code !== 0 || starts.length === 0 || hasTrouble(logged)) {
    console.error(`no film, log ${path.join(out, "play.log")}`);
    process.exitCode = 1;
    return;
  }
  const every = Number(/^film picks one picture in (\d+)$/m.exec(logged)?.[1] ?? 1);
  const input = values.front
    ? ["-framerate", String(FILM_FPS / every), "-i", path.join(pictures, "%05d.jpg")]
    : ["-i", raw];
  if (values.front) starts[0] = 0;
  const frames = values.front ? readdirSync(pictures).length : Math.round(shot * FPS);
  const step = Math.max(1, Math.floor(frames / COLUMNS));
  const picked = starts
    .flatMap((from) => Array.from({ length: COLUMNS }, (_, i) => from + i * step))
    .map((frame) => `eq(n\\,${frame})`)
    .join("+");
  const tile = values.front ? "4x4" : `${COLUMNS}x${starts.length}`;
  ffmpeg(
    ...input,
    "-vf",
    `select='${picked}',scale=480:-2,tile=${tile}`,
    "-fps_mode",
    "vfr",
    "-frames:v",
    "1",
    path.join(out, "sheet.jpg"),
  );
  ffmpeg(
    "-ss",
    String(starts[0] / FPS),
    ...input,
    "-an",
    "-crf",
    "24",
    "-pix_fmt",
    "yuv420p",
    path.join(out, "film.mp4"),
  );
  rmSync(values.front ? pictures : raw, { recursive: true });
  console.log(`film ${path.join(out, "film.mp4")}`);
}

if (isMain(import.meta.url))
  main().catch((err) => {
    console.error(err.message);
    process.exitCode = 3;
  });
