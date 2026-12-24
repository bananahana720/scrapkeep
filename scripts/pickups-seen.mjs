#!/usr/bin/env node
// Draws every kind of pickup and counts its pixels (sketches/core-loop/tools/pickups_seen.gd). It needs a picture:
// without one it says NOT RUN and exits 2, never pass.
//   npm run pickups:seen [-- --plant-range] [-- --out=<folder>]
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync } from "node:fs";
import path from "node:path";

import { REPO_ROOT } from "./lib/cli.mjs";
import { requireGodotBinary, scratchHomeEnv } from "./lib/godot-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

const LIMIT_MS = 15 * 60_000;

function notRun(why) {
  console.log(`PICKUPS SEEN: NOT RUN, ${why}`);
  process.exit(2);
}

const flags = process.argv.slice(2);
const unknown = flags.filter((flag) => flag !== "--plant-range" && !flag.startsWith("--out="));
if (unknown.length) notRun(`unknown option ${unknown.join(" ")}`);
if (process.platform === "linux" && !process.env.DISPLAY && !process.env.WAYLAND_DISPLAY) {
  notRun("there is no display to draw on");
}
await enterQueue({ cores: CORES.drawn, kind: "drawn", label: "pickups-seen" });

let binary;
try {
  binary = requireGodotBinary();
} catch (error) {
  notRun(error.message);
}

const local = path.join(REPO_ROOT, "artifacts", "local");
mkdirSync(local, { recursive: true });
const home = mkdtempSync(path.join(local, "pickups-seen-home-"));
const drawing =
  process.platform === "darwin"
    ? ["--embedded", "--rendering-driver", "metal", "--debug", "--skip-breakpoints", "--ignore-error-breaks"]
    : [];
const run = spawnSync(
  binary,
  [
    ...["--path", path.join(REPO_ROOT, "sketches/core-loop"), ...drawing],
    ...["--audio-driver", "Dummy", "--fixed-fps", "60", "--resolution", "1600x900"],
    ...["--script", "res://tools/pickups_seen.gd", "--", ...flags],
  ],
  {
    env: { ...process.env, ...scratchHomeEnv(() => home) },
    encoding: "utf8",
    timeout: LIMIT_MS,
    maxBuffer: 64 * 1024 * 1024,
  },
);
rmSync(home, { recursive: true, force: true });

const output = `${run.stdout ?? ""}${run.stderr ?? ""}`;
for (const line of output.split("\n")) {
  if (/^(SEEN|PICKUPS SEEN|PLANTED)/.test(line)) console.log(line);
}
const errors = output.split("\n").filter((line) => /SCRIPT ERROR|SHADER ERROR|Parse Error/.test(line));
for (const line of errors.slice(0, 10)) console.log(line);
const verdict = /^PICKUPS SEEN: (PASS|FAIL|NOT RUN)/m.exec(output)?.[1];
if (!verdict) notRun(`the drawn run ended without a verdict (exit ${run.status ?? run.signal})`);
if (verdict === "NOT RUN") process.exit(2);
process.exit(verdict === "PASS" && run.status === 0 && errors.length === 0 ? 0 : 1);
