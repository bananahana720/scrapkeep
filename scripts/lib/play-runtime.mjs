import { spawn } from "node:child_process";
import {
  closeSync,
  cpSync,
  existsSync,
  lstatSync,
  mkdirSync,
  openSync,
  symlinkSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { buildGodotLaunchSpec, hardenGamescopeLaunch } from "../dev-console.mjs";
import { buildGodotStateEnv, ensureGodotStateDirs, requireGodotBinary } from "./godot-runtime.mjs";
import { claimState } from "./run-state.mjs";

export const root = path.resolve(import.meta.dirname, "../..");
export const local = path.join(root, "artifacts/local/first-player");

export function userDir(out) {
  return path.join(
    out,
    "state/data",
    process.platform === "darwin" ? "Library/Application Support" : "",
    "godot/app_userdata/core-loop",
  );
}

export function savePath(value) {
  const folder = path.resolve(value);
  const source =
    !existsSync(folder) && /^[a-zA-Z0-9][\w-]*$/.test(value)
      ? path.join(local, "saves", value)
      : folder;
  if (!lstatSync(source).isDirectory()) throw new Error("Expected a save folder");
  return source;
}

export function simpleName(value) {
  if (!/^[a-zA-Z0-9][\w-]*$/.test(value ?? ""))
    throw new Error("Use a simple name with letters, digits, - or _");
  return value;
}

// quirk: --save fills the top of the session's own save folder, and the game plays there under these flags only with --real-save.
export function agentPlayFlags(out, { yard, seed, ground, stage, beyond } = {}) {
  return [
    "--real-save",
    "--agent-play=" + out,
    ...(yard ? ["--yard=" + yard, "--yard-seed=" + seed] : []),
    ...(ground ? ["--ground=" + simpleName(ground)] : []),
    ...(stage ? ["--begin-stage=" + simpleName(stage)] : []),
    ...(beyond || stage ? ["--table=beyond"] : []),
  ];
}

export function copySave(source, target) {
  cpSync(source, target, {
    recursive: true,
    filter(file) {
      if (lstatSync(file).isSymbolicLink()) return false;
      return !["logs", "shader_cache", "vulkan", "metal"].includes(path.relative(source, file));
    },
  });
}

const shaderStore = path.join(
  os.homedir(),
  process.platform === "darwin" ? "Library/Caches" : ".cache",
  "scrapkeep-dev",
);

// quirk: a fresh state folder compiles every shader again, minutes on a busy machine. Both stores name files by content, so checkouts can share them.
// quirk: the driver empties a store that is over the limit of whichever game opens it, so a new limit needs a new folder name.
const DRIVER_STORE_GB = 16;

export function shareShaders(out, env, store = shaderStore) {
  const link = path.join(userDir(out), "shader_cache");
  const [godot, driver] = ["godot", `driver-${DRIVER_STORE_GB}g`].map((name) =>
    path.join(store, name),
  );
  for (const folder of [godot, driver, path.dirname(link)]) mkdirSync(folder, { recursive: true });
  if (!existsSync(link)) symlinkSync(godot, link);
  Object.assign(env, {
    __GL_SHADER_DISK_CACHE_PATH: driver,
    __GL_SHADER_DISK_CACHE_SIZE: String(DRIVER_STORE_GB * 1024 ** 3),
  });
}

export function launch(
  out,
  { size, game, engine = [], headless = false, sink, fps = 60, shaders },
) {
  mkdirSync(out, { recursive: true });
  claimState(path.join(out, "state"));
  const env = buildGodotStateEnv(path.join(out, "state"));
  ensureGodotStateDirs(env);
  if (!headless) shareShaders(out, env, shaders);
  const spec = buildGodotLaunchSpec({
    godotBin: requireGodotBinary(),
    mode: headless ? "headless" : "drawn",
    size,
    engineArgs: engine,
    userArgs: game,
  });
  if (!headless && process.platform === "linux" && spec.wrapper !== "gamescope")
    throw new Error("Headless gamescope required");
  if (sink) {
    if (spec.wrapper !== "gamescope") throw new Error("Live recording requires Linux gamescope");
    env.PULSE_SINK = sink;
    env.PULSE_PROP = "application.id=scrapkeep-capture";
    spec.args[spec.args.indexOf("--audio-driver") + 1] = "PulseAudio";
    spec.args.splice(
      spec.args.indexOf("--"),
      0,
      "-w",
      String(spec.size.width),
      "-h",
      String(spec.size.height),
      "-r",
      String(fps),
    );
  }
  const cmd = hardenGamescopeLaunch(spec, env);
  const log = openSync(path.join(out, "play.log"), "w");
  try {
    return spawn(cmd.command, cmd.args, {
      env: cmd.env,
      detached: true,
      cwd: root,
      stdio: ["ignore", log, log],
    });
  } finally {
    closeSync(log);
  }
}
