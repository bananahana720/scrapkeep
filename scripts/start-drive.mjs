#!/usr/bin/env node
import { spawn } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";
import { isPidAlive, waitForReady } from "./dev-console.mjs";
import { isMain } from "./lib/cli.mjs";
import {
  buildGodotStateEnv,
  ensureGodotStateDirs,
  requireGodotBinary,
} from "./lib/godot-runtime.mjs";
import { fps } from "./lib/play-input.mjs";
import { claimState } from "./lib/run-state.mjs";
import { frames } from "./lib/play-movie.mjs";
import { launch, local, root } from "./lib/play-runtime.mjs";

export const STARTS = {
  lip: { from: [135, 215] },
  west: { from: [40, 505], toward: [100, 507] },
  warden: { from: [40, 575], toward: [100, 547] },
};

const help = `Start one drive at the Spillway powerhouse in the ordinary game.
The ball waits at the start until you touch a control, then leaves at 14 m/s.

Play it in a window, with its own save:
  node scripts/start-drive.mjs --window
Drive it offscreen, one act at a time (see agent-play.mjs --help for the keys):
  node scripts/start-drive.mjs --session one
  node scripts/agent-play.mjs act --session one "W 3"
  node scripts/agent-play.mjs stop --session one

--from ${Object.keys(STARTS).join(" | ")} | x,z   where the ball waits (default lip)
--toward x,z                   what it faces
--speed 14                     metres a second when it leaves
--wall wide | narrow           which moving wall the hall has
--smooth                       film at ${fps * 2} pictures a second; each act then lasts half as long as it says
--keep-state                   keep the session's state folder after agent-play stop`;

const point = (text) => {
  const pair = text.split(",").map(Number);
  if (pair.length !== 2 || pair.some(Number.isNaN)) throw new Error(`Expected x,z, got ${text}`);
  return pair;
};

export function driveFlag({ from = "lip", toward, speed = "14", wall = "wide" }) {
  const start = STARTS[from] ?? { from: point(from) };
  const facing = toward ? point(toward) : (start.toward ?? [start.from[0], start.from[1] + 100]);
  if (!(Number(speed) >= 0)) throw new Error(`Expected a speed, got ${speed}`);
  return `--start-drive=${[...start.from, Number(speed), wall, ...facing].join(",")}`;
}

async function main() {
  const { values } = parseArgs({
    options: {
      session: { type: "string" },
      window: { type: "boolean" },
      from: { type: "string" },
      toward: { type: "string" },
      speed: { type: "string" },
      wall: { type: "string" },
      smooth: { type: "boolean" },
      "keep-state": { type: "boolean" },
      size: { type: "string", default: "1600x900" },
      help: { type: "boolean" },
    },
  });
  if (values.help || (!values.window && !values.session)) return console.log(help);
  const drive = driveFlag(values);
  if (values.window) {
    const state = path.join(local, "start-drive-window/state");
    claimState(state, { keep: true });
    const env = buildGodotStateEnv(state);
    ensureGodotStateDirs(env);
    const args = ["--path", path.join(root, "sketches/core-loop"), "--", "--dev", drive];
    spawn(requireGodotBinary(), args, { env, stdio: "inherit" });
    return;
  }
  if (!/^[a-zA-Z0-9][\w-]*$/.test(values.session)) throw new Error("Use a simple session name");
  const out = path.join(local, values.session);
  mkdirSync(local, { recursive: true });
  mkdirSync(out);
  for (const file of ["inputs", "notes"]) writeFileSync(path.join(out, file + ".jsonl"), "");
  const child = launch(out, {
    size: values.size,
    engine: [
      "--write-movie",
      path.join(out, "play.avi"),
      "--fixed-fps",
      String(values.smooth ? fps * 2 : fps),
    ],
    game: ["--agent-play=" + out, "--dev", drive],
  });
  child.unref();
  try {
    await waitForReady(out, { timeoutMs: 300000, pid: child.pid });
    const first = frames(out, { size: values.size });
    writeFileSync(path.join(out, "cursor.json"), JSON.stringify(first));
    console.log(first.final);
  } catch (error) {
    if (isPidAlive(child.pid)) process.kill(-child.pid, "SIGTERM");
    throw error;
  }
}

if (isMain(import.meta.url)) await main();
