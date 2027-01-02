#!/usr/bin/env node
import { once } from "node:events";
import { mkdirSync, mkdtempSync, readFileSync } from "node:fs";
import path from "node:path";
import { isMain, REPO_ROOT } from "./lib/cli.mjs";
import { launch } from "./lib/play-runtime.mjs";

const WALL_MS = 1_500_000;

async function main() {
  if (process.argv.includes("--help")) {
    console.log(
      "node scripts/parks-in-order.mjs [--parks=3] plays the first parks from the menu, a minute each, and names every picture over 50 ms: first on empty shader stores, then once more on the stores that run filled.",
    );
    process.exit(0);
  }
  const parent = path.join(REPO_ROOT, "artifacts/local/parks-in-order");
  mkdirSync(parent, { recursive: true });
  const dir = mkdtempSync(path.join(parent, "run-"));
  let whole = true;
  for (const stores of ["empty", "full"]) {
    const out = path.join(dir, stores);
    const child = launch(out, {
      size: "1920x1080",
      shaders: path.join(dir, "shaders"),
      game: [
        "--self-play",
        "--self-play-script=res://tools/parks_in_order.gd",
        ...process.argv.slice(2),
      ],
    });
    const stop = setTimeout(() => process.kill(-child.pid, "SIGKILL"), WALL_MS);
    await once(child, "exit");
    clearTimeout(stop);
    const log = readFileSync(path.join(out, "play.log"), "utf8");
    console.log(`== ${stores} shader stores`);
    console.log(
      log
        .split("\n")
        .filter((line) =>
          /^PARKS|^CROSSING_(?:BUTTON|FAIL)|FIRST_CONTROL|COVER_LEFT|first_start=|SCRIPT ERROR|Parse Error/.test(
            line,
          ),
        )
        .join("\n"),
    );
    whole &&= log.includes("PARKS_RESULT");
  }
  console.log(`parks-in-order: ${whole ? "done" : "a run ended early"} (${dir})`);
  process.exit(whole ? 0 : 1);
}

if (isMain(import.meta.url)) await main();
