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
const usage = `Usage: node scripts/danger-runs.mjs <folder> [--park=dam|flume|pit] [--full] [--minutes=<n>] [--extras] [--no-check] [--only=<run>,...]
The recording check, then seven seeded bot runs one after another: from the start to the end of --park
(dam when left out), or whole with --full. <folder>/results gets that park's table and the full page after
every run, and a run that is there already is not played again. With --minutes no run is started that would
likely end later than that, so the command ends by itself. --extras then measures steering and lead_aim.`;

export const PARKS = { dam: 1, flume: 2, pit: 3 };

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

export function runArgs(folder, [policy, seed, weave], stage) {
  return [
    folder,
    `--policy=${policy}`,
    `--seed=${seed}`,
    ...(stage ? [`--self-play-until=exit${stage}`] : []),
    ...(weave ? ["--self-play-weave"] : []),
  ];
}

const node = (script, args) =>
  spawnSync(process.execPath, [path.join(import.meta.dirname, script), ...args], {
    cwd: root,
    encoding: "utf8",
    maxBuffer: 1 << 26,
  });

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

export const fits = (spentMin, longestMin, budgetMin) =>
  !budgetMin || spentMin + longestMin <= budgetMin;

function tables(results, park) {
  const done = RUNS.filter((run) => existsSync(path.join(results, runName(run), "arc.ndjson")));
  if (!done.length) return;
  const rows = done.map((run) => load(path.join(results, runName(run))));
  const place = park[0].toUpperCase() + park.slice(1);
  const one = placeTable(
    rows,
    place,
    done.map((run) => run[2]),
  );
  writeFileSync(path.join(results, `${park}.txt`), `${one}\n`);
  writeFileSync(path.join(results, "table.txt"), `${page(rows)}\n`);
  console.log(one);
}

function main(argv) {
  const started = Date.now();
  const [folder, ...flags] = argv;
  if (!folder || folder.startsWith("--")) throw new Error(usage);
  const value = (name) => flags.find((f) => f.startsWith(`--${name}=`))?.slice(name.length + 3);
  const park = value("park") ?? "dam";
  const budget = Number(value("minutes") ?? 0);
  if (!PARKS[park] || !(budget >= 0)) throw new Error(usage);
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
  const minutes = (since) => (Date.now() - since) / 60_000;
  let longest = 0;
  for (const run of RUNS) {
    const name = runName(run);
    if (only && !only.includes(name)) continue;
    const kept = path.join(results, name);
    if (existsSync(path.join(kept, "arc.ndjson"))) continue;
    if (!fits(minutes(started), longest, budget)) {
      console.log(`${name}: not played, no time left`);
      continue;
    }
    const began = Date.now();
    const played = path.join(out, name);
    rmSync(played, { recursive: true, force: true });
    const stage = flags.includes("--full") ? 0 : PARKS[park];
    const ran = node("run-arc.mjs", runArgs(played, run, stage));
    longest = Math.max(longest, minutes(began));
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
    copyFileSync(path.join(played, "arc.ndjson"), path.join(kept, "arc.ndjson"));
    tables(results, park);
  }
  tables(results, park);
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
