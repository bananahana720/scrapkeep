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
const usage = `Usage: node scripts/danger-runs.mjs <folder> [--park=<park> [--fresh] | --boss=<1|2|3>] [--full]
         [--minutes=<n>] [--only=<run>,...] [--extras] [--no-check] [--check-only]
The recording check, then seven seeded bot runs one after another. --park (dam when left out) is played from
the start to that park's end, or with --fresh from the park itself with a ball that has no upgrades. --boss
plays one world's boss fight with a fresh ball, --full the whole game. <folder>/results gets the table of
that park or boss and the full page after every run, and a run that is there already is not played again.
With --minutes no run is started that would likely end later than that, so the command ends by itself.
--extras then measures steering and lead_aim. --check-only plays four short fights first and ends with RED
and exit 1 when no attack is named or no health lost is recorded, then runs the recording check.`;

export const PARKS = { dam: 1, flume: 2, pit: 3, sinkhole: 4, islands: 5, crown: 6 };

export const BOSSES = {
  1: { from: 2, until: "3" },
  2: { from: 4, until: "5" },
  3: { from: 6, until: "win" },
};

export function whereArgs({ park = "dam", fresh = false, boss = 0, full = false }) {
  if (boss)
    return [
      `--self-play-from=${BOSSES[boss].from}`,
      "--self-play-boss=1",
      `--self-play-until=${BOSSES[boss].until}`,
    ];
  if (full) return [];
  const stage = PARKS[park];
  return [...(fresh ? [`--self-play-from=${stage}`] : []), `--self-play-until=exit${stage}`];
}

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

export function runArgs(folder, [policy, seed, weave], where) {
  return [
    folder,
    `--policy=${policy}`,
    `--seed=${seed}`,
    ...where,
    ...(weave ? ["--self-play-weave"] : []),
  ];
}

export const TINY = [
  ["pit", { park: "pit", fresh: true }],
  ["boss-1", { boss: 1 }],
  ["boss-2", { boss: 2 }],
  ["boss-3", { boss: 3 }],
];

export function verdict(rows) {
  const named = rows.flat().filter((r) => r.row === "hit" && r.attack);
  if (!named.length) return "no attack is named";
  if (!named.some((r) => r.lost > 0)) return "no health lost is recorded";
  return "";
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

const isPark = (place) => Object.keys(PARKS).includes(place.toLowerCase());
const title = (word) => word[0].toUpperCase() + word.slice(1);

export function partTable(rows, weaving, { park = "dam", boss = 0 }) {
  if (!boss) return placeTable(rows, title(park), weaving);
  const places = [...new Set(rows.flat().map((r) => r.place))].filter((p) => p && !isPark(p));
  if (!places.length) return `boss ${boss}: no run has reached the fight`;
  return places.map((place) => placeTable(rows, place, weaving)).join("\n\n");
}

export const ballNote = ({ park = "dam", fresh = false, boss = 0 }) =>
  boss || (fresh && park !== "dam")
    ? "fresh ball, overstates the danger"
    : "a ball that played from the start";

function heading(part) {
  const commit = spawnSync("git", ["rev-parse", "--short=10", "HEAD"], {
    cwd: root,
    encoding: "utf8",
  }).stdout.trim();
  return `${commit}, ${ballNote(part)}`;
}

function tables(results, part) {
  const done = RUNS.filter((run) => existsSync(path.join(results, runName(run), "arc.ndjson")));
  if (!done.length) return;
  const rows = done.map((run) => load(path.join(results, runName(run))));
  const one = `${heading(part)}\n${partTable(
    rows,
    done.map((run) => run[2]),
    part,
  )}`;
  const name = part.boss ? `boss-${part.boss}` : (part.park ?? "dam");
  writeFileSync(path.join(results, `${name}.txt`), `${one}\n`);
  writeFileSync(path.join(results, "table.txt"), `${heading(part)}\n${page(rows)}\n`);
  console.log(one);
}

function recordingCheck(out) {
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
  return { status: ran.status, said: `${said}\nexit ${ran.status}` };
}

function countOnTheNewGame(out) {
  const rows = [];
  const lines = [];
  let broken = "";
  for (const [name, part] of TINY) {
    const played = path.join(out, "tiny", name);
    rmSync(played, { recursive: true, force: true });
    const trace = [`--self-play-trace=${played}.trace`, "--self-play-trace-s=150"];
    node("run-arc.mjs", runArgs(played, RUNS[0], [...whereArgs(part), ...trace]));
    const read = (file) => {
      const full = path.join(played, file);
      return existsSync(full) ? readFileSync(full, "utf8") : "";
    };
    const errors = read("play.log")
      .split("\n")
      .filter((line) => line.includes("SCRIPT ERROR"));
    const got = read("arc.ndjson") ? load(played) : [];
    rows.push(got);
    const hits = got.filter((r) => r.row === "hit");
    const lost = hits.reduce((n, r) => n + r.lost, 0);
    const places = [...new Set(got.map((r) => r.place))].filter(Boolean).join("/");
    lines.push(
      `${name}: ${hits.length} hits, ${lost.toFixed(0)} health lost, in ${places || "nowhere"}, ${errors.length} script errors`,
    );
    lines.push(...errors.slice(0, 3));
    if (/(arc_log|danger_log)\.gd/.test(read("play.log")) && errors.length)
      broken = "the recorder has script errors";
  }
  return { why: broken || verdict(rows), lines };
}

function check(out, results) {
  const tiny = countOnTheNewGame(out);
  const said = [...tiny.lines];
  let why = tiny.why;
  if (!why) {
    const same = recordingCheck(out);
    said.push(same.said);
    if (same.status !== 0) why = "the recording check failed";
  }
  said.push(why ? `RED: ${why}. Do not start the other parts.` : "GREEN: start the other parts.");
  writeFileSync(path.join(results, "check.txt"), `${said.join("\n")}\n`);
  console.log(said.join("\n"));
  if (why) process.exitCode = 1;
}

function main(argv) {
  const started = Date.now();
  const [folder, ...flags] = argv;
  if (!folder || folder.startsWith("--")) throw new Error(usage);
  const value = (name) => flags.find((f) => f.startsWith(`--${name}=`))?.slice(name.length + 3);
  const part = {
    park: value("park") ?? "dam",
    fresh: flags.includes("--fresh"),
    boss: Number(value("boss") ?? 0),
    full: flags.includes("--full"),
  };
  const budget = Number(value("minutes") ?? 0);
  if (!PARKS[part.park] || (value("boss") && !BOSSES[part.boss]) || !(budget >= 0))
    throw new Error(usage);
  const out = path.resolve(folder);
  const results = path.join(out, "results");
  mkdirSync(results, { recursive: true });
  if (flags.includes("--check-only")) return check(out, results);
  const checked = path.join(results, "check.txt");
  if (!flags.includes("--no-check") && !existsSync(checked)) {
    const { said } = recordingCheck(out);
    writeFileSync(checked, `${said}\n`);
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
    const ran = node("run-arc.mjs", runArgs(played, run, whereArgs(part)));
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
    tables(results, part);
  }
  tables(results, part);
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
