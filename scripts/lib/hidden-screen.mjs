import { spawn, spawnSync } from "node:child_process";
import {
  closeSync,
  copyFileSync,
  existsSync,
  mkdirSync,
  openSync,
  readFileSync,
  readdirSync,
} from "node:fs";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { hardenGamescopeLaunch } from "../dev-console.mjs";

const KEYS = path.join(import.meta.dirname, "press_key.py");
export const SMALL = { width: 64, height: 36 };
const TO_SMALL = ["-resize", `${SMALL.width}x${SMALL.height}!`, "-depth", "8", "gray:-"];
const NEEDS = {
  gamescope: ["gamescope", "gst-launch-1.0", "python3", "convert"],
  xvfb: ["Xvfb", "python3", "import"],
};

const onPath = (name) =>
  (process.env.PATH ?? "")
    .split(path.delimiter)
    .some((folder) => existsSync(path.join(folder, name)));

// quirk: gamescope draws with the true graphics card. Xvfb is the way for a container, which has none.
export function screenKind(has = onPath) {
  const kind = has("gamescope") ? "gamescope" : "xvfb";
  const gone = NEEDS[kind].filter((name) => !has(name));
  return { kind, missing: gone.length ? `${gone.join(", ")} not installed` : null };
}

function tool(command, args, env) {
  const made = spawnSync(command, args, { env, timeout: 30_000 });
  if (made.status === 0) return made.stdout;
  throw new Error(`${command} ${args[0]} failed: ${made.stderr ?? made.error}`);
}

export const keyArgs = (key, hold) => [KEYS, key, ...(hold ? ["hold"] : [])];

// quirk: the last picture may still be half written.
export const lastWhole = (names) => [...names].sort().at(-2) ?? null;

export const pictureArgs = (node, folder) =>
  `-q pipewiresrc path=${node} do-timestamp=true keepalive-time=100 ! videorate drop-only=true ! video/x-raw,framerate=2/1 ! videoconvert ! pngenc ! multifilesink max-files=4`
    .split(" ")
    .concat(`location=${folder}/%06d.png`);

const endWithScript = (stop) => {
  process.on("exit", stop);
  return () => {
    process.off("exit", stop);
    stop();
  };
};

async function openXvfb(size) {
  const args = ["-displayfd", "1", "-screen", "0", `${size}x24`, "-nolisten", "tcp"];
  const server = spawn("Xvfb", args, { stdio: ["ignore", "pipe", "ignore"] });
  const number = await new Promise((resolve, reject) => {
    server.once("error", reject);
    server.once("exit", () => reject(new Error("Xvfb ended at once")));
    server.stdout.once("data", (data) => resolve(String(data).trim()));
  });
  return { display: `:${number}`, close: endWithScript(() => server.kill()) };
}

const signalGroup = (child, signal) => {
  try {
    process.kill(-child.pid, signal);
    return true;
  } catch (error) {
    if (error.code !== "ESRCH") throw error;
    return false;
  }
};

// quirk: gamescope needs a moment to take its screen away. This also runs while the script ends, when nothing can be awaited.
const stopGroup = (child) => {
  signalGroup(child, "SIGTERM");
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 2000);
  signalGroup(child, "SIGKILL");
};

// quirk: when its X screen fails, the engine looks for a Wayland one, and without this name it finds the desktop of whoever is signed in.
const NO_DESKTOP = "no-desktop";

const launch = (command, args, { env, out, log }) => {
  const fd = openSync(log, "w");
  const child = spawn(command, args, {
    env,
    cwd: out,
    detached: true,
    stdio: ["ignore", fd, fd],
  });
  closeSync(fd);
  return { game: child, stop: endWithScript(() => stopGroup(child)) };
};

async function startInXvfb([command, ...args], { env, out, log, size }) {
  const { display, close } = await openXvfb(size);
  const own = { ...env, DISPLAY: display, WAYLAND_DISPLAY: NO_DESKTOP };
  const { game, stop } = launch(command, args, { env: own, out, log });
  const picture = ["-window", "root"];
  return {
    game,
    env: own,
    look: () => tool("import", [...picture, ...TO_SMALL], own),
    save: (file) => tool("import", [...picture, file], own),
    end: () => {
      stop();
      close();
    },
  };
}

async function startInGamescope(command, { env, out, log, size }) {
  const [width, height] = size.split("x");
  const displayFile = path.join(out, "display");
  const frames = path.join(out, "frames");
  mkdirSync(frames, { recursive: true });
  const spec = hardenGamescopeLaunch(
    {
      command: "gamescope",
      wrapper: "gamescope",
      args: `--backend headless -W ${width} -H ${height} -w ${width} -h ${height} -r 60 -- sh -c`
        .split(" ")
        .concat(
          `echo "$DISPLAY" > "$0"; export WAYLAND_DISPLAY=${NO_DESKTOP}; exec "$@"`,
          displayFile,
          command,
        ),
    },
    env,
  );
  const { game, stop } = launch(spec.command, spec.args, { env: spec.env, out, log });
  const seen = async (read, what) => {
    for (let i = 0; i < 60; i++) {
      const value = read();
      if (value) return value;
      await sleep(500);
    }
    stop();
    throw new Error(`gamescope showed no ${what}`);
  };
  const text = (file) => (existsSync(file) ? readFileSync(file, "utf8").trim() : "");
  const display = await seen(() => text(displayFile), "display");
  const node = await seen(() => /available on node ID: (\d+)/.exec(text(log))?.[1], "pictures");
  const camera = spawn("gst-launch-1.0", pictureArgs(node, frames), {
    env: { ...process.env, XDG_RUNTIME_DIR: spec.env.XDG_RUNTIME_DIR },
    stdio: "ignore",
  });
  const closeCamera = endWithScript(() => camera.kill());
  const last = () => {
    const name = lastWhole(readdirSync(frames));
    return name && path.join(frames, name);
  };
  return {
    game,
    env: { ...env, DISPLAY: display },
    look: () => last() && tool("convert", [last(), ...TO_SMALL], env),
    save: (file) => copyFileSync(last(), file),
    end: () => {
      closeCamera();
      stop();
    },
  };
}

export async function startHidden(command, options) {
  const { kind, missing } = screenKind();
  if (missing) throw new Error(missing);
  const start = kind === "gamescope" ? startInGamescope : startInXvfb;
  const env = { ...options.env, PATH: process.env.PATH };
  const screen = await start(command, { ...options, env });
  return {
    ...screen,
    press: (key) => tool("python3", keyArgs(key, false), screen.env),
    hold: (key) => tool("python3", keyArgs(key, true), screen.env),
  };
}
