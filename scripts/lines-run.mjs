#!/usr/bin/env node
// A bot run that writes down every line: sketches/core-loop/tools/lines_run.gd, with its own
// throwaway save folder, no window and no sound.
//
//   node scripts/lines-run.mjs --pilot=<class id> [--out=<file>] [--first=0] [--seed=<n>]
//     [--minutes=<n>] [--turn=bot]
import { spawnSync } from "node:child_process";
import { mkdirSync, rmSync } from "node:fs";
import path from "node:path";
import { isMain, REPO_ROOT } from "./lib/cli.mjs";
import { godotStateEnv, requireGodotBinary } from "./lib/godot-runtime.mjs";

const SKETCH = path.join(REPO_ROOT, "sketches/core-loop");

export function plan(argv, root = REPO_ROOT) {
  const args = new Map(argv.map((arg) => arg.replace(/^--/, "").split("=")));
  const pilot = args.get("pilot");
  if (!pilot) return null;
  const out = path.resolve(root, args.get("out") ?? `artifacts/local/lines/${pilot}.tsv`);
  args.set("out", out);
  return { out, state: `${out}.state`, user: [...args].map(([key, value]) => `--${key}=${value}`) };
}

function main(argv) {
  const run = plan(argv);
  if (!run) {
    console.error("usage: node scripts/lines-run.mjs --pilot=<class id> [--out=<file>] [--first=0] [--seed=<n>] [--minutes=<n>] [--turn=bot]");
    return 2;
  }
  mkdirSync(path.dirname(run.out), { recursive: true });
  // Every run starts from an empty save, so the pilot is new to it.
  rmSync(run.state, { recursive: true, force: true });
  const env = godotStateEnv(run.state, { baseEnv: process.env });
  const godot = requireGodotBinary();
  const result = spawnSync(
    godot,
    ["--headless", "--audio-driver", "Dummy", "--fixed-fps", "90", "--path", SKETCH, "--script", "res://tools/lines_run.gd", "--", ...run.user],
    { env, stdio: "inherit" },
  );
  rmSync(run.state, { recursive: true, force: true });
  return result.status ?? 1;
}

if (isMain(import.meta.url)) process.exitCode = main(process.argv.slice(2));
