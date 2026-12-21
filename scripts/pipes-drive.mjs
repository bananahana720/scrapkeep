#!/usr/bin/env node
// One drive at the Dam's powerhouse pipes: a normal run with the ball placed on the canyon lip.
// The run has its own user folder, so it never reads or writes a real save.
//   npm run drive:pipes                 (lane x 135, which clears the gate on the lip)
//   npm run drive:pipes -- --lane=127
import { spawnSync } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { godotStateEnv } from "./lib/godot-runtime.mjs";

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const state = path.join(root, "artifacts/local/pipes-drive");
const env = godotStateEnv(state, { baseEnv: process.env });
const run = spawnSync(
  process.env.GODOT_BIN || "godot",
  ["--path", path.join(root, "sketches/core-loop"), "-s", "tools/pipes_drive.gd", "--", ...process.argv.slice(2)],
  { stdio: "inherit", env },
);
process.exit(run.status ?? 1);
