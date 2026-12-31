#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, rmSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { isMain, REPO_ROOT } from "./lib/cli.mjs";
import { launch, played } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { hasTrouble, settleState } from "./lib/run-state.mjs";

const HELP = `Look at one clip of one model slowly, from the front.

  node scripts/clip-look.mjs assets/models/pilot_rivet_craft.glb idle_loop
  node scripts/clip-look.mjs assets/models/pilot_rivet_craft.glb idle_loop --numbers
  node scripts/clip-look.mjs assets/models/pilot_rivet_craft.glb smash --at 0,0.1,0.18,0.3,0.6

The paths are inside sketches/core-loop. A wrong clip name prints the names there are.
Leaves in artifacts/local/clip-look/<model>-<clip>:
  slow.mp4   the clip and its new start at a quarter of the speed, while the view swings 40 degrees to each side of the front
  slow.jpg   16 pictures of that, in reading order
  keys.jpg   the moments of --at (seconds: start, wind-up, contact, follow-through, end), a row each: front, three-quarters, side.
             Without --at five moments spread evenly, which can miss the contact
  seam.jpg   nine steps of 1/60 s around the new start from straight ahead; the middle one is the first picture of the clip
  seam.json  the same in numbers
Prints one word about the new start:
  smooth     it moves on as it does before and after
  holds      a pose stands for two pictures: end the clip one picture before its first pose
  jumps      the last pose does not lead into the first
  rests      the clip stands still there anyway
--numbers draws nothing. You see its back? Add --front 0.
Ends with 1 for holds and jumps (only a fault if the game loops this clip), 3 when the tool itself failed.`;

const PICTURES = 16;

export function pick(count, wanted = PICTURES) {
  if (count <= wanted) return [...Array(count).keys()];
  return [...Array(wanted).keys()].map((i) => Math.round((i * (count - 1)) / (wanted - 1)));
}

function ffmpeg(...args) {
  const done = spawnSync("ffmpeg", ["-loglevel", "error", "-y", ...args], { stdio: "inherit" });
  if (done.status !== 0) throw new Error("ffmpeg failed");
}

async function main() {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      at: { type: "string", default: "" },
      front: { type: "string", default: "180" },
      numbers: { type: "boolean", default: false },
      help: { type: "boolean" },
    },
  });
  const [model, clip] = positionals;
  if (values.help || !clip) {
    console.log(HELP);
    process.exitCode = values.help ? 0 : 3;
    return;
  }
  const kind = values.numbers ? "headless" : "drawn";
  await enterQueue({ cores: CORES[kind], kind, label: "clip-look" });
  const name = `${path.basename(model, ".glb")}-${clip}`.replace(/[^\w-]/g, "_");
  const out = path.join(REPO_ROOT, "artifacts/local/clip-look", name);
  rmSync(out, { recursive: true, force: true });
  const child = launch(out, {
    size: "960x720",
    headless: values.numbers,
    engine: ["--fixed-fps", "60", "--script", "res://tools/clip_look.gd"],
    game: [
      `--glb=res://${model.replace(/^res:\/\//, "")}`,
      `--clip=${clip}`,
      `--out=${out}`,
      `--front=${values.front}`,
      `--at=${values.at}`,
    ],
  });
  const code = await played(child);
  const log = path.join(out, "play.log");
  const text = readFileSync(log, "utf8");
  const file = path.join(out, "seam.json");
  if (code !== 0 || hasTrouble(text) || !existsSync(file))
    throw new Error(
      /^clip_look: .*$/m.exec(text)?.[0] ?? `the game stopped with ${code}, see ${log}`,
    );
  settleState(path.join(out, "state"), { logs: [log] });
  const seam = JSON.parse(readFileSync(file, "utf8"));
  if (!values.numbers) {
    const count = Number(/clip_look: (\d+) pictures/.exec(text)?.[1]);
    if (!count) throw new Error(`no pictures, see ${log}`);
    const slow = path.join(out, "slow/%05d.jpg");
    const chosen = pick(count)
      .map((i) => `eq(n\\,${i})`)
      .join("+");
    ffmpeg("-framerate", "30", "-i", slow, "-pix_fmt", "yuv420p", path.join(out, "slow.mp4"));
    ffmpeg(
      "-i",
      slow,
      "-vf",
      `select=${chosen},scale=480:-1,tile=4x4:padding=2`,
      "-frames:v",
      "1",
      "-q:v",
      "2",
      path.join(out, "slow.jpg"),
    );
    ffmpeg(
      "-i",
      path.join(out, "seam/%d.jpg"),
      "-vf",
      "scale=640:-1,tile=3x3:padding=2",
      "-frames:v",
      "1",
      "-q:v",
      "2",
      path.join(out, "seam.jpg"),
    );
    const moments = /keys at (.*) s$/m.exec(text)[1].split(", ");
    ffmpeg(
      "-i",
      path.join(out, "keys/%d.jpg"),
      "-vf",
      `scale=640:-1,tile=3x${moments.length}:padding=2`,
      "-frames:v",
      "1",
      "-q:v",
      "2",
      path.join(out, "keys.jpg"),
    );
    console.log(`keys.jpg, from top to bottom: ${moments.join(", ")} s`);
    for (const folder of ["slow", "seam", "keys"])
      rmSync(path.join(out, folder), { recursive: true });
  }
  console.log(`${seam.verdict}: ${model} ${clip}`);
  console.log(
    `usual step ${seam.usual_step}, around the new start ${seam.steps_around_the_new_start.join(" ")}`,
  );
  console.log(out);
  process.exitCode = ["holds", "jumps"].includes(seam.verdict) ? 1 : 0;
}

if (isMain(import.meta.url))
  main().catch((err) => {
    console.error(err.message);
    process.exitCode = 3;
  });
