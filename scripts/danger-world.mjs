#!/usr/bin/env node
import { spawn, spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";
import { load, lows, ending, placeTable } from "./danger-table.mjs";
import { PARKS, runArgs, verdict, whereArgs } from "./danger-runs.mjs";

const root = path.resolve(import.meta.dirname, "..");
const usage = `Usage: node scripts/danger-world.mjs <folder> --world=<1|2|3> [--lanes=4] [--minutes=38] [--dry]
Both parks of one world and its boss fight, several bot runs side by side, with the ball carrying what
sketches/core-loop/tools/carry_rows.json says for that point. World 1 adds one Dam run with a new ball and
the recording check. No run lasts past --minutes. <folder>/results/world-<n>.txt is rewritten after every
run. --dry prints the plan and starts nothing. Exit 1 and RED when the ball did not carry its row, when no
attack is named or no health lost is recorded, or when the recording check fails.`;

export const TARGETS = {
  Dam: 65,
  Flume: 60,
  Pit: 55,
  Sinkhole: 45,
  Islands: 45,
  Crown: 35,
  Brindle: 45,
  Waking: 35,
  Mind: 20,
};

export const EQUIPPED = [
  { policy: "completionist", seed: 1, weave: false, pilot: "runner_gunner" },
  { policy: "camper", seed: 2, weave: true, pilot: "demolitions_caster" },
  { policy: "skipper", seed: 3, weave: false, pilot: "tarn" },
];

const ARENA_M = 40;
const COUNTED = ["reached its goal", "won", "health at zero"];
const MARGIN = 15;
const LEAST_MIN = 4;
const title = (word) => word[0].toUpperCase() + word.slice(1);
const median = (values) => {
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
};

export function plan(world) {
  const parks = Object.keys(PARKS).filter((park) => Math.ceil(PARKS[park] / 2) === world);
  if (!parks.length) throw new Error(usage);
  const one = (name, place, how, part, carry) => ({ name, place, ...how, part, carry });
  const equipped = EQUIPPED.flatMap((how, i) =>
    parks.map((park) => one(`${park}-${i + 1}`, title(park), how, { park, fresh: true }, true)),
  );
  const boss = one(`boss-${world}`, "boss", EQUIPPED[0], { boss: world }, true);
  const bare = world === 1 ? [one("dam-bare", "Dam", EQUIPPED[0], { park: "dam" }, false)] : [];
  return [...equipped, ...bare, boss];
}

export function gameArgs(folder, job, minutes) {
  return [
    ...runArgs(folder, [job.policy, job.seed, job.weave], whereArgs(job.part)),
    `--self-play-pilot=${job.pilot}`,
    ...(job.carry ? ["--self-play-carry"] : []),
    `--minutes=${minutes}`,
  ];
}

export function judge(lowest, deaths, target) {
  if (lowest.length < 2) return "too few runs to say";
  const middle = median(lowest);
  if (deaths >= 2 || middle <= target - MARGIN) return "too hard";
  if (middle >= target + MARGIN) return "too easy";
  return "not clearly off";
}

export function wardenFight(rows, place) {
  const seconds = rows.filter((r) => r.row === "s" && r.place === place);
  const first = seconds.findIndex((r) => r.fight && r.crowd);
  if (first < 0) return null;
  const during = seconds.slice(first).filter((r) => r.fight && r.crowd);
  const last = during.at(-1);
  const before = seconds.slice(0, first).findLast((r) => !r.fight) ?? during[0];
  const after = seconds.find((r) => !r.fight && r.t > last.t) ?? last;
  const all = during.map((r) => r.crowd.length);
  const outside = during.map((r) => r.crowd.filter((off) => off > ARENA_M).length);
  return {
    seconds: during.length,
    before: { cogs: before.cogs, hp: before.hp, max: before.max },
    after: { cogs: after.cogs, hp: after.hp, max: after.max },
    near: [median(all), Math.max(...all)],
    outside: [median(outside), Math.max(...outside)],
  };
}

const state = (at) => `${at.cogs} cogs, ${Math.round(at.hp)}/${Math.round(at.max)}`;

export function carried(rows) {
  const row = rows.find((r) => r.row === "carry");
  if (!row) return { wrong: "no record of what was carried", said: "nothing recorded" };
  const health = `${Math.round(row.max)} health (table ${row.table})`;
  return {
    wrong: row.missing.length ? `not carried: ${row.missing.join(", ")}` : "",
    said: `${row.parts.length} parts, ${health}, turns ${row.turns}, picks ${row.picks}`,
  };
}

export function report(world, done, commit) {
  const lines = [`${commit}, world ${world}, ball carries tools/carry_rows.json`];
  const wrong = [];
  const places = [...new Set(done.map((d) => d.job.place))];
  for (const wanted of places) {
    const group = done.filter((d) => d.job.place === wanted);
    const place =
      wanted !== "boss"
        ? wanted
        : (group[0].rows.findLast((r) => r.row === "s" && !PARKS[r.place?.toLowerCase()])?.place ??
          "boss");
    const lowest = [];
    let deaths = 0;
    const detail = [];
    for (const { job, rows } of group) {
      const here = lows(rows)[place];
      const how = ending(rows).how;
      if (job.carry) {
        const got = carried(rows);
        if (got.wrong) wrong.push(`${job.name} ${got.wrong}`);
        detail.push(`  ${job.name} carried: ${got.said}`);
      }
      const ball = job.carry ? "" : ", NEW ball";
      const who = `${job.pilot}${job.weave ? ", weaving" : ""}${ball}`;
      if (!here) {
        detail.push(`  ${job.name} (${who}): never reached ${place}; ${how}`);
        continue;
      }
      const counted = job.carry && COUNTED.includes(how);
      if (counted) {
        lowest.push(Math.round(here.low * 100));
        deaths += here.deaths ? 1 : 0;
      }
      const left = job.carry && !counted ? ", not counted: unfinished" : "";
      detail.push(`  ${job.name} (${who}): lowest ${Math.round(here.low * 100)} %; ${how}${left}`);
      const fight = wardenFight(rows, place);
      if (fight) {
        const split = ["Pit", "Sinkhole"].includes(place)
          ? `; more than ${ARENA_M} m from the Warden: ${fight.outside[0]} (max ${fight.outside[1]})`
          : "";
        detail.push(
          `    big fight ${fight.seconds} s: before ${state(fight.before)}; after ${state(fight.after)}`,
          `    machines within 60 m: ${fight.near[0]} (max ${fight.near[1]})${split}`,
        );
      }
    }
    const target = TARGETS[place.split(" ").find((word) => TARGETS[word])];
    const spread = lowest.length
      ? `lowest health median ${median(lowest)} %, from ${Math.min(...lowest)} to ${Math.max(...lowest)} %, ${deaths} died`
      : "no equipped run finished";
    lines.push(
      "",
      `${place}: ${target ? judge(lowest, deaths, target) : "no target"} (target ${target ?? "-"} %; ${spread})`,
      ...detail,
    );
  }
  for (const wanted of places.filter((p) => p !== "boss")) {
    const equipped = done.filter((d) => d.job.place === wanted && d.job.carry);
    if (equipped.length)
      lines.push(
        "",
        placeTable(
          equipped.map((d) => d.rows),
          wanted,
          equipped.map((d) => d.job.weave),
        ),
      );
  }
  const silent = done.length ? verdict(done.map((d) => d.rows)) : "nothing was played";
  if (silent) wrong.push(silent);
  return { text: lines.join("\n"), wrong };
}

function play(script, args) {
  return new Promise((resolve) => {
    const child = spawn(process.execPath, [path.join(import.meta.dirname, script), ...args], {
      cwd: root,
      stdio: ["ignore", "pipe", "pipe"],
    });
    let said = "";
    child.stdout.on("data", (chunk) => (said += chunk));
    child.stderr.on("data", (chunk) => (said += chunk));
    child.on("close", (status) => resolve({ status, said }));
  });
}

function keep(played, kept) {
  mkdirSync(kept, { recursive: true });
  copyFileSync(path.join(played, "arc.ndjson"), path.join(kept, "arc.ndjson"));
  copyFileSync(path.join(played, "play.log"), path.join(kept, "play.log"));
  const errors = readFileSync(path.join(kept, "play.log"), "utf8")
    .split("\n")
    .filter((line) => line.includes("SCRIPT ERROR"));
  if (errors.length)
    writeFileSync(path.join(kept, "errors.txt"), `${errors.slice(0, 20).join("\n")}\n`);
  return errors.length;
}

async function main(argv) {
  const started = Date.now();
  const [folder, ...flags] = argv;
  if (!folder || folder.startsWith("--")) throw new Error(usage);
  const value = (name, standard) =>
    Number(flags.find((f) => f.startsWith(`--${name}=`))?.slice(name.length + 3) ?? standard);
  const world = value("world", 0);
  const lanes = value("lanes", 4);
  const budget = value("minutes", 38);
  if (!(lanes >= 1 && budget > 0)) throw new Error(usage);
  const jobs = plan(world);
  const out = path.resolve(folder);
  if (flags.includes("--dry")) {
    for (const job of jobs) console.log(gameArgs(job.name, job, budget).join(" "));
    console.log(`${jobs.length} runs, ${lanes} at a time, ${budget} minutes`);
    return;
  }
  const results = path.join(out, "results");
  mkdirSync(results, { recursive: true });
  const commit = spawnSync("git", ["rev-parse", "--short=10", "HEAD"], {
    cwd: root,
    encoding: "utf8",
  }).stdout.trim();
  const left = () => budget - (Date.now() - started) / 60_000;
  const done = [];
  let check = "";
  const write = () => {
    const ordered = jobs.flatMap((job) => done.filter((d) => d.job === job));
    const { text, wrong } = report(world, ordered, commit);
    if (check.includes("FAIL")) wrong.push("the recording check failed");
    const unplayed = jobs.filter((job) => !done.some((d) => d.job === job)).map((j) => j.name);
    const tail = [
      ...(check ? ["", check] : []),
      ...(unplayed.length ? ["", `not (yet) played: ${unplayed.join(", ")}`] : []),
      "",
      wrong.length ? `RED: ${[...new Set(wrong)].join("; ")}` : "GREEN",
    ];
    writeFileSync(path.join(results, `world-${world}.txt`), `${[text, ...tail].join("\n")}\n`);
    return wrong;
  };
  const run = async (job) => {
    const played = path.join(out, job.name);
    rmSync(played, { recursive: true, force: true });
    const ran = await play("run-arc.mjs", gameArgs(played, job, Math.floor(left())));
    console.log(`${job.name}: ${ran.said.trim()}`);
    if (!existsSync(path.join(played, "arc.ndjson"))) return;
    const errors = keep(played, path.join(results, job.name));
    console.log(`${job.name}: ${errors} script errors`);
    done.push({ job, rows: load(path.join(results, job.name)) });
    write();
  };
  const recording = async () => {
    const same = path.join(out, "same");
    rmSync(same, { recursive: true, force: true });
    const flagsOfCheck = ["--policy=completionist", "--seed=1", "--seconds=240", "--twice"];
    const ran = await play("run-arc-check.mjs", [same, ...flagsOfCheck]);
    const said = ran.said.split("\n").filter((line) => /PASS|FAIL|first difference/.test(line));
    check = `recording check: ${ran.status ? "FAIL" : "PASS"}\n${said.join("\n")}`.trim();
    console.log(check);
  };
  const queue = [...jobs.map((job) => () => run(job))];
  if (world === 1) queue.splice(lanes - 1, 0, recording);
  const lane = async () => {
    while (queue.length && left() >= LEAST_MIN) await queue.shift()();
  };
  await Promise.all(Array.from({ length: lanes }, lane));
  const wrong = write();
  console.log(readFileSync(path.join(results, `world-${world}.txt`), "utf8"));
  if (wrong.length) process.exitCode = 1;
}

if (isMain(import.meta.url))
  main(process.argv.slice(2)).catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
