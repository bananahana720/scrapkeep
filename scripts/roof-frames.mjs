#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import path from "node:path";
import { REPO_ROOT } from "./lib/cli.mjs";
import { resolveGodotBinary } from "./lib/godot-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

await enterQueue({ cores: CORES.drawn, kind: "drawn", label: "roof-frames" });
const script = path.join(REPO_ROOT, "sketches/core-loop/tools/roof_frames.sh");
const run = spawnSync("sh", [script, resolveGodotBinary()], { stdio: "inherit" });
process.exit(run.status ?? 1);
