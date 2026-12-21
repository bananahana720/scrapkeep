import { spawn } from "node:child_process";
import { closeSync, mkdirSync, openSync } from "node:fs";
import path from "node:path";
import { buildGodotLaunchSpec, hardenGamescopeLaunch } from "../dev-console.mjs";
import { buildGodotStateEnv, ensureGodotStateDirs, requireGodotBinary } from "./godot-runtime.mjs";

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

export function launch(out, { size, game, engine = [], headless = false, sink, fps = 60 }) {
  mkdirSync(out, { recursive: true });
  const env = buildGodotStateEnv(path.join(out, "state"));
  ensureGodotStateDirs(env);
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
