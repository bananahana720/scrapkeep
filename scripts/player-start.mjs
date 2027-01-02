#!/usr/bin/env node
import { spawn, spawnSync } from "node:child_process";
import { closeSync, existsSync, mkdirSync, openSync, readFileSync } from "node:fs";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { isMain, parseCliArgs, REPO_ROOT } from "./lib/cli.mjs";
import { firstError } from "./lib/exit-noise.mjs";
import { buildGodotStateEnv, ensureGodotStateDirs } from "./lib/godot-runtime.mjs";
import { shareShaders } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { claimState } from "./lib/run-state.mjs";

const HELP = `Starts an exported game as a player does: no flags, a fresh save, a window with pictures, and real key presses.

  node scripts/player-start.mjs --program=<core-loop.x86_64 or Scrapkeep AppImage> [--minutes=20] [--opengl] [--until=pilot]

From the title through the choice of a pilot into the first park, then it holds the key that drives the ball.
The window stands on a screen of its own (Xvfb) that no one sees, without sound. It needs Xvfb, xdotool and ImageMagick.
The pictures and the log stay under artifacts/local/player-start/. Ends with 1 when a step is not reached or its picture is empty.
A player gets Vulkan. Without a graphics card it needs more than 16 GB for a whole park: there, start once with
--until=pilot for Vulkan up to the choice of a pilot, and once with --opengl (5 GB) for the whole way.
It does not judge speed, feel or sound, and a processor draws far more slowly than a graphics card.`;

const SMALL = { width: 64, height: 36 };

export const difference = (a, b) =>
  a.reduce((sum, value, i) => sum + Math.abs(value - b[i]), 0) / a.length;

// An empty window, or one color with a line of text, is no picture of a game.
export function isEmptyPicture(gray) {
  const mean = gray.reduce((sum, value) => sum + value, 0) / gray.length;
  const spread = gray.reduce((sum, value) => sum + Math.abs(value - mean), 0) / gray.length;
  return spread < 4;
}

// Each step waits for its sign, takes its picture and then presses its key. A key that came too early is pressed again, as a player would.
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

// A screen that fades in is no picture of it yet, and a busy one never stands quite still.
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

// quirk: OpenGL on a processor has room for 4096 objects with values of their own. Vulkan, which a player gets, never says this.
const withoutSmallTable = (log) =>
  log.replace(/^ERROR: Too many instances using shader instance variables\..* is: 4096\.$/gm, "");

export async function follow(steps, { look, log, press, hold, alive, keep, wait, deadline }) {
  let before = null;
  let again = null;
  for (const step of steps) {
    for (let turn = 1; ; turn++) {
      const error = firstError(withoutSmallTable(log()), "linux");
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

export function missingTools(folders = (process.env.PATH ?? "").split(path.delimiter)) {
  const gone = ["Xvfb", "xdotool", "import"].filter(
    (name) => !folders.some((folder) => existsSync(path.join(folder, name))),
  );
  return gone.length ? `${gone.join(", ")} not installed` : null;
}

function tool(command, args, env, encoding) {
  const made = spawnSync(command, args, { env, encoding, timeout: 30_000 });
  if (made.error?.code === "ENOENT") throw new Error(`${command} is not installed`);
  return made.status === 0 ? made.stdout : null;
}

async function openScreen(size) {
  const screen = `${size}x24`;
  const args = ["-displayfd", "1", "-screen", "0", screen, "-nolisten", "tcp"];
  const server = spawn("Xvfb", args, { stdio: ["ignore", "pipe", "ignore"] });
  const number = await new Promise((resolve, reject) => {
    server.once("error", () => reject(new Error("Xvfb is not installed")));
    server.once("exit", () => reject(new Error("Xvfb ended at once")));
    server.stdout.once("data", (data) => resolve(String(data).trim()));
  });
  return { server, display: `:${number}` };
}

export async function playerStart(program, out, { minutes = 20, opengl = false, until } = {}) {
  const last = STEPS.findIndex(({ name }) => name === (until ?? "driving"));
  if (last < 0) throw new Error(`--until takes ${STEPS.map(({ name }) => name).join(", ")}`);
  mkdirSync(out, { recursive: true });
  claimState(path.join(out, "state"));
  const { server, display } = await openScreen(opengl ? "384x216" : "1280x720");
  // quirk: a container has no FUSE, and then an AppImage can only start from an unpacked copy.
  const unpacked = existsSync("/dev/fuse") ? {} : { APPIMAGE_EXTRACT_AND_RUN: "1", TMPDIR: out };
  const env = { ...buildGodotStateEnv(path.join(out, "state")), ...unpacked, DISPLAY: display };
  delete env.WAYLAND_DISPLAY;
  ensureGodotStateDirs(env);
  shareShaders(out, env);
  const logFile = path.join(out, "play.log");
  const fd = openSync(logFile, "w");
  // quirk: a processor draws a full window of the park in several seconds, and the game waits for each picture.
  const drawing = opengl ? ["--rendering-driver", "opengl3", "--resolution", "384x216"] : [];
  const game = spawn(program, [...drawing, "--audio-driver", "Dummy"], {
    env,
    cwd: out,
    detached: true,
    stdio: ["ignore", fd, fd],
  });
  closeSync(fd);
  const end = () => {
    try {
      process.kill(-game.pid, "SIGKILL");
    } catch (error) {
      if (error.code !== "ESRCH") throw error;
    }
    server.kill();
  };
  const stop = () => process.exit(143);
  process.on("exit", end).on("SIGINT", stop).on("SIGTERM", stop).on("SIGHUP", stop);
  const started = Date.now();
  const small = ["-window", "root", "-resize", `${SMALL.width}x${SMALL.height}!`];
  try {
    return await follow(STEPS.slice(0, last + 1), {
      look: () => tool("import", [...small, "-depth", "8", "gray:-"], env),
      log: () => readFileSync(logFile, "utf8"),
      press: (key) => tool("xdotool", ["key", "--delay", "200", key], env),
      hold: (key) => tool("xdotool", ["keydown", key], env),
      alive: () => game.exitCode === null && game.signalCode === null,
      keep: (name) => {
        tool("import", ["-window", "root", path.join(out, `${name}.png`)], env);
        console.log(`${name}: reached after ${Math.round((Date.now() - started) / 1000)} s`);
      },
      wait: () => sleep(2000),
      deadline: () => Date.now() - started > minutes * 60_000,
    });
  } finally {
    end();
    process.off("exit", end).off("SIGINT", stop).off("SIGTERM", stop).off("SIGHUP", stop);
  }
}

async function main() {
  const { values } = parseCliArgs(process.argv.slice(2), {
    flags: ["help", "opengl"],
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
    opengl: values.opengl,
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
