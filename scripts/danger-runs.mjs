#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";
import {
  buildGodotStateEnv,
  ensureGodotStateDirs,
  requireGodotBinary,
} from "./lib/godot-runtime.mjs";
import { load, page, placeTable } from "./danger-table.mjs";

const root = path.resolve(import.meta.dirname, "..");
const usage = `Usage: node scripts/danger-runs.mjs <folder> [--full] [--extras] [--no-check] [--only=<run>,...]
The recording check, then seven seeded bot runs one after another: to the end of the first park, or whole
with --full. <folder>/results gets the tables after every run, so a job cut short still leaves them, and a
run that is there already is not played again. --extras then measures steering and lead_aim.`;

// policy, seed, and whether the bot's stick weaves. The three skills come first.
export const RUNS = [
  ["completionist", 1],
  ["camper", 1],
  ["skipper", 1],
  ["completionist", 3, true],
  ["camper", 2, true],
  ["completionist", 2],
  ["skipper", 2],
];

export const runName = ([policy, seed, weave]) => `${policy}-${seed}${weave ? "-w" : ""}`;

export function runArgs(folder, [policy, seed, weave], full) {
  return [
    folder,
    `--policy=${policy}`,
    `--seed=${seed}`,
    ...(full ? [] : ["--self-play-until=exit1"]),
    ...(weave ? ["--self-play-weave"] : []),
  ];
}

const node = (script, args) =>
  spawnSync(process.execPath, [path.join(import.meta.dirname, script), ...args], {
    cwd: root,
    encoding: "utf8",
    maxBuffer: 1 << 26,
  });

// What Godot printed, from a measuring script with its own save folder.
function measure(folder, script, wanted) {
  const env = buildGodotStateEnv(path.join(folder, "state"), { baseEnv: process.env });
  ensureGodotStateDirs(env);
  const args = ["--headless", "--audio-driver", "Dummy", "--fixed-fps", "90"];
  const ran = spawnSync(
    requireGodotBinary(),
    [...args, "--path", "sketches/core-loop", "--script", script],
    { cwd: root, env, encoding: "utf8", maxBuffer: 1 << 26 },
  );
  const lines = `${ran.stdout}`.split("\n").filter((line) => wanted.test(line));
  return `${lines.join("\n")}\n`;
}

function tables(results) {
  const done = RUNS.filter((run) => existsSync(path.join(results, runName(run), "arc.ndjson")));
  if (!done.length) return;
  const rows = done.map((run) => load(path.join(results, runName(run))));
  const dam = placeTable(
    rows,
    "Dam",
    done.map((run) => run[2]),
  );
  writeFileSync(path.join(results, "dam.txt"), `${dam}\n`);
  writeFileSync(path.join(results, "table.txt"), `${page(rows)}\n`);
  console.log(dam);
}

function main(argv) {
  const [folder, ...flags] = argv;
  if (!folder || folder.startsWith("--")) throw new Error(usage);
  const out = path.resolve(folder);
  const results = path.join(out, "results");
  mkdirSync(results, { recursive: true });
  const check = path.join(results, "check.txt");
  if (!flags.includes("--no-check") && !existsSync(check)) {
    const same = path.join(out, "same");
    rmSync(same, { recursive: true, force: true });
    const ran = node("run-arc-check.mjs", [
      same,
      "--policy=completionist",
      "--seed=1",
      "--seconds=240",
      "--twice",
    ]);
    const said = `${ran.stdout}${ran.stderr}`
      .split("\n")
      .filter((line) => /PASS|FAIL|first difference|nudge|compared|failed/.test(line))
      .join("\n");
    writeFileSync(check, `${said}\nexit ${ran.status}\n`);
    console.log(said);
  }
  const only = flags
    .find((f) => f.startsWith("--only="))
    ?.slice(7)
    .split(",");
  if (only && !only.every((n) => RUNS.map(runName).includes(n))) throw new Error(usage);
  for (const run of RUNS) {
    const name = runName(run);
    if (only && !only.includes(name)) continue;
    const kept = path.join(results, name);
    if (existsSync(path.join(kept, "arc.ndjson"))) continue;
    const played = path.join(out, name);
    rmSync(played, { recursive: true, force: true });
    const ran = node("run-arc.mjs", runArgs(played, run, flags.includes("--full")));
    console.log(`${name}: ${ran.stdout.trim()}${ran.stderr.trim()}`);
    if (!existsSync(path.join(played, "arc.ndjson"))) continue;
    mkdirSync(kept, { recursive: true });
    copyFileSync(path.join(played, "play.log"), path.join(kept, "play.log"));
    const errors = readFileSync(path.join(kept, "play.log"), "utf8")
      .split("\n")
      .filter((line) => line.includes("SCRIPT ERROR"));
    console.log(`${name}: ${errors.length} script errors`);
    if (errors.length)
      writeFileSync(path.join(kept, "errors.txt"), `${errors.slice(0, 20).join("\n")}\n`);
    // Copied last: its presence says the run is done.
    copyFileSync(path.join(played, "arc.ndjson"), path.join(kept, "arc.ndjson"));
    tables(results); // after each run, so a job cut short still leaves them
  }
  tables(results);
  if (flags.includes("--extras")) {
    writeFileSync(
      path.join(results, "steer.txt"),
      measure(out, "res://tools/steer_cases.gd", /^(after|way|held)\|/),
    );
    writeFileSync(
      path.join(results, "lead.txt"),
      measure(out, "res://tools/lead_run.gd", /^lead\|/),
    );
  }
}

if (isMain(import.meta.url))
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
