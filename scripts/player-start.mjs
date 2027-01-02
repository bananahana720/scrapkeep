#!/usr/bin/env node
import { existsSync, mkdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { isMain, parseCliArgs, REPO_ROOT } from "./lib/cli.mjs";
import { firstError } from "./lib/exit-noise.mjs";
import { buildGodotStateEnv, ensureGodotStateDirs } from "./lib/godot-runtime.mjs";
import { startHidden } from "./lib/hidden-screen.mjs";
import { shareShaders } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { claimState } from "./lib/run-state.mjs";

const HELP = `Starts an exported game as a player does: no flags, a fresh save, a window with pictures, and real key presses.

  node scripts/player-start.mjs --program=<core-loop.x86_64 or Scrapkeep AppImage> [--minutes=20] [--until=pilot]

From the title through the choice of a pilot into the first park, then it holds the key that drives the ball.
The window stands on a screen of its own that no one sees, without sound: gamescope where it is installed, which draws
with the graphics card (it also needs gst-launch-1.0), otherwise Xvfb. Both need ImageMagick, python3 and libXtst.
The pictures and the log stay under artifacts/local/player-start/. Ends with 1 when a step is not reached or its picture is empty.
Without a graphics card the park needs more than 16 GB: there, --until=pilot ends the check at the choice of a pilot.
It does not judge speed, feel or sound, and a processor draws far more slowly than a graphics card.`;

export const difference = (a, b) =>
  a.reduce((sum, value, i) => sum + Math.abs(value - b[i]), 0) / a.length;

export function isEmptyPicture(gray) {
  const mean = gray.reduce((sum, value) => sum + value, 0) / gray.length;
  const spread = gray.reduce((sum, value) => sum + Math.abs(value - mean), 0) / gray.length;
  return spread < 4;
}

// quirk: a key that comes too early is lost, so it is pressed again, as a player would.
const AGAIN_TURNS = 10;
export const STEPS = [
  { name: "title", sign: /^SCRAPKEEP_TITLE_INTERACTIVE /m },
  { name: "menu", sign: /^SCRAPKEEP_MENU_READY /m, press: "Return" },
  { name: "pilot", changed: 8, press: "Return", again: true },
  { name: "park", sign: /^SCRAPKEEP_FIRST_CONTROL /m, hold: "w" },
  { name: "driving", changed: 1 },
];

export const reached = (step, { log, picture, before }) =>
  step.sign ? step.sign.test(log) : difference(picture, before) >= step.changed;

// quirk: a processor can need several seconds for one picture of a full screen.
const SLOW_TURNS = 5;

async function settled(look, wait) {
  let last = look();
  for (let i = 0; i < 8; i++) {
    for (let turn = 0; turn < SLOW_TURNS; turn++) await wait();
    const now = look();
    if (!last || !now || difference(now, last) < 1) return now;
    last = now;
  }
  return last;
}

export async function follow(steps, { look, log, press, hold, alive, keep, wait, deadline }) {
  let before = null;
  let again = null;
  for (const step of steps) {
    for (let turn = 1; ; turn++) {
      const error = firstError(log(), "linux");
      if (error) return `${step.name}: the game says ${error}`;
      if (!alive()) return `${step.name}: the game ended before it got there`;
      if (deadline()) return `${step.name}: not reached in time`;
      const picture = look();
      if (picture && reached(step, { log: log(), picture, before })) break;
      if (again && turn % AGAIN_TURNS === 0) press(again);
      await wait();
    }
    before = await settled(look, wait);
    keep(step.name);
    if (!before || isEmptyPicture(before)) return `${step.name}: the picture is empty`;
    if (step.press) press(step.press);
    if (step.hold) hold(step.hold);
    again = step.again ? step.press : null;
  }
  return null;
}

export async function playerStart(program, out, { minutes = 20, until } = {}) {
  const last = STEPS.findIndex(({ name }) => name === (until ?? "driving"));
  if (last < 0) throw new Error(`--until takes ${STEPS.map(({ name }) => name).join(", ")}`);
  mkdirSync(out, { recursive: true });
  claimState(path.join(out, "state"));
  // quirk: a container has no FUSE, and then an AppImage can only start from an unpacked copy.
  const unpacked = existsSync("/dev/fuse") ? {} : { APPIMAGE_EXTRACT_AND_RUN: "1", TMPDIR: out };
  const env = { ...buildGodotStateEnv(path.join(out, "state")), ...unpacked };
  delete env.DISPLAY;
  delete env.WAYLAND_DISPLAY;
  ensureGodotStateDirs(env);
  shareShaders(out, env);
  const logFile = path.join(out, "play.log");
  const size = "1280x720";
  const command = [program, "--audio-driver", "Dummy"];
  const started = Date.now();
  const stop = () => process.exit(143);
  process.on("SIGINT", stop).on("SIGTERM", stop).on("SIGHUP", stop);
  const screen = await startHidden(command, { env, out, log: logFile, size });
  try {
    return await follow(STEPS.slice(0, last + 1), {
      look: screen.look,
      log: () => readFileSync(logFile, "utf8"),
      press: screen.press,
      hold: screen.hold,
      alive: () => screen.game.exitCode === null && screen.game.signalCode === null,
      keep: (name) => {
        screen.save(path.join(out, `${name}.png`));
        console.log(`${name}: reached after ${Math.round((Date.now() - started) / 1000)} s`);
      },
      wait: () => sleep(2000),
      deadline: () => Date.now() - started > minutes * 60_000,
    });
  } finally {
    screen.end();
    process.off("SIGINT", stop).off("SIGTERM", stop).off("SIGHUP", stop);
  }
}

async function main() {
  const { values } = parseCliArgs(process.argv.slice(2), {
    flags: ["help"],
    values: ["program", "minutes", "until"],
  });
  if (values.help) return console.log(HELP);
  if (!values.program) throw new Error("name the exported game with --program=<file>");
  if (process.platform !== "linux") throw new Error("this check runs on Linux only");
  await enterQueue({ cores: CORES.drawn, kind: "drawn", label: "player-start" });
  const stamp = new Date().toISOString().replace(/[:.]/g, "-");
  const out = path.join(REPO_ROOT, "artifacts/local/player-start", stamp);
  const fault = await playerStart(path.resolve(values.program), out, {
    minutes: Number(values.minutes ?? 20),
    until: values.until,
  });
  console.log(`player start: ${fault ? `FAIL, ${fault}` : "PASS"}\npictures: ${out}`);
  process.exitCode = fault ? 1 : 0;
}

if (isMain(import.meta.url))
  main().catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
