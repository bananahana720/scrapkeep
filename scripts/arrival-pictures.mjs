#!/usr/bin/env node
import { createHash } from "node:crypto";
import { once } from "node:events";
import { copyFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { parseArgs } from "node:util";

import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { launch } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { settleState } from "./lib/run-state.mjs";

export const PARKS = [
  "park_dam",
  "park_flume",
  "park_pit",
  "park_sinkhole",
  "park_islands",
  "park_crown",
];
export const BOSSES = ["brindle", "waking", "mind"];
const PICTURES = path.join(REPO_ROOT, "sketches/core-loop/assets/arrival");

const usage = `node scripts/arrival-pictures.mjs [name ...] [--out=<new folder>]
Draws the pictures a player sees behind the launch swipe and the first-start wait, from the game itself, and
writes down what they show (record.json). Without names it draws all nine: ${[...PARKS, ...BOSSES].join(", ")}.
--out only draws, into that folder, and leaves the game's pictures alone.
Run it after a bake or a change of light; arrival_pictures_test names the pictures that need it. Then import and commit.`;

// The parks share one game. A boss gets its own, because nothing leads out of an arena but its end.
export function sessions(names) {
  const wanted = names.length > 0 ? names : [...PARKS, ...BOSSES];
  const unknown = wanted.filter((name) => ![...PARKS, ...BOSSES].includes(name));
  if (unknown.length > 0) throw new Error(`Unknown picture: ${unknown.join(", ")}\n${usage}`);
  const parks = PARKS.filter((name) => wanted.includes(name));
  const bosses = BOSSES.filter((name) => wanted.includes(name));
  return [...(parks.length > 0 ? [parks] : []), ...bosses.map((name) => [name])];
}

export function merged(record, drawn) {
  const all = { ...record, ...drawn };
  const order = [...PARKS, ...BOSSES].filter((name) => name in all);
  return Object.fromEntries(order.map((name) => [name, all[name]]));
}

async function draw(names, out) {
  const child = launch(out, {
    size: "2560x1440",
    engine: ["--script", "res://tools/arrival_pictures.gd"],
    game: [`--out=${out}`, `--names=${names.join(",")}`],
  });
  const stop = () => {
    try {
      process.kill(-child.pid, "SIGTERM");
    } catch {}
    process.exit(143);
  };
  process.on("SIGTERM", stop);
  process.on("SIGINT", stop);
  const [code] = await once(child, "exit");
  process.off("SIGTERM", stop);
  process.off("SIGINT", stop);
  const log = readFileSync(path.join(out, "play.log"), "utf8");
  const lines = log.split("\n").filter((line) => /arrival_pictures|SCRIPT ERROR/.test(line));
  console.log(lines.join("\n"));
  const ok = code === 0 && log.includes("arrival_pictures: done") && !/SCRIPT ERROR/.test(log);
  settleState(path.join(out, "state"), { ok, text: log });
  if (!ok) throw new Error(`${names.join(", ")} not drawn, see ${path.join(out, "play.log")}`);
  return JSON.parse(readFileSync(path.join(out, `record-${names[0]}.json`), "utf8"));
}

async function main(argv) {
  const { values, positionals } = parseArgs({
    args: argv,
    allowPositionals: true,
    options: { out: { type: "string" }, help: { type: "boolean" } },
  });
  if (values.help) return console.log(usage);
  const groups = sessions(positionals);
  // The queue starts this command anew when its turn comes, so nothing is made before.
  await enterQueue({ cores: CORES.drawn, kind: "drawn", label: "arrival-pictures" });
  const stamp = new Date().toISOString().replace(/\D/g, "").slice(0, 14);
  const out = path.resolve(values.out ?? path.join(REPO_ROOT, "artifacts/local/arrival", stamp));
  if (existsSync(out)) throw new Error(`${out} exists already`);
  mkdirSync(out, { recursive: true });
  const drawn = {};
  const failed = [];
  for (const names of groups) {
    const folder = path.join(out, names[0]);
    const shown = await draw(names, folder).catch((error) => void failed.push(error.message));
    if (!shown) continue;
    for (const name of names) {
      const picture = readFileSync(path.join(folder, `${name}.jpg`));
      shown[name].picture = createHash("sha256").update(picture).digest("hex");
      copyFileSync(path.join(folder, `${name}.jpg`), path.join(out, `${name}.jpg`));
    }
    Object.assign(drawn, shown);
  }
  if (failed.length > 0) throw new Error(failed.join("\n"));
  if (values.out) return console.log(`arrival-pictures: ${Object.keys(drawn).length} in ${out}`);
  // Nothing is replaced before every picture is there.
  for (const name of Object.keys(drawn))
    copyFileSync(path.join(out, `${name}.jpg`), path.join(PICTURES, `${name}.jpg`));
  const file = path.join(PICTURES, "record.json");
  const record = existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : {};
  writeFileSync(file, `${JSON.stringify(merged(record, drawn), null, 2)}\n`);
  console.log(
    `arrival-pictures: ${Object.keys(drawn).join(", ")} replaced. Look at them, import, commit.`,
  );
}

if (isMain(import.meta.url))
  main(process.argv.slice(2)).catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
