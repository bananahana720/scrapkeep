import { spawn } from "node:child_process";
import { writeFileSync } from "node:fs";
import { runPool } from "../lib/cli.mjs";
import { godotStateEnv } from "../lib/godot-runtime.mjs";

export { runPool as pool };

export function runProcess(godot, cwd, args, { env, timeout, logFile }) {
  return new Promise((resolve) => {
    const t0 = Date.now();
    const child = spawn(godot, args, { cwd, env: { ...process.env, ...env } });
    let text = "";
    let timedOut = false;
    child.stdout.on("data", (d) => (text += d));
    child.stderr.on("data", (d) => (text += d));
    const timer = setTimeout(() => {
      timedOut = true;
      child.kill("SIGKILL");
    }, timeout);
    child.on("close", (code, signal) => {
      clearTimeout(timer);
      if (logFile) writeFileSync(logFile, text);
      resolve({
        exit: code ?? (signal ? 128 : 1),
        signal,
        timedOut,
        text,
        wallS: (Date.now() - t0) / 1000,
      });
    });
  });
}

export function stateEnv(dir) {
  return godotStateEnv(dir);
}
