#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { godotStateEnv, resolveGodotBinary } from "./lib/godot-runtime.mjs";

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const state = path.join(root, "artifacts/local/pipes-drive");
const env = godotStateEnv(state, { baseEnv: process.env });
const run = spawnSync(
  resolveGodotBinary(),
  [
    "--path",
    path.join(root, "sketches/core-loop"),
    "-s",
    "tools/pipes_drive.gd",
    "--",
    ...process.argv.slice(2),
  ],
  { stdio: "inherit", env },
);
process.exit(run.status ?? 1);
