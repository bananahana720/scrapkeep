#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { godotStateEnv, resolveGodotBinary } from "./lib/godot-runtime.mjs";
import { claimState, settleState } from "./lib/run-state.mjs";

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const state = path.join(root, "artifacts/local/pipes-drive");
claimState(state);
const env = godotStateEnv(state, { baseEnv: process.env });
const run = spawnSync(
  resolveGodotBinary(),
  [
    "--audio-driver",
    "Dummy",
    "--path",
    path.join(root, "sketches/core-loop"),
    "-s",
    "tools/pipes_drive.gd",
    "--",
    ...process.argv.slice(2),
  ],
  { stdio: "inherit", env },
);
settleState(state, { ok: run.status === 0 });
process.exit(run.status ?? 1);
