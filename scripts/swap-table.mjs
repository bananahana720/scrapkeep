#!/usr/bin/env node
import { spawn } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { parseArgs } from "node:util";
import { isMain, REPO_ROOT } from "./lib/cli.mjs";
import { requireGodotBinary, withXdgDataHome } from "./lib/godot-runtime.mjs";

const HELP = `The swap test: does each pilot do best with their own way to play?

  node scripts/swap-table.mjs --pilots demolitions_caster,tarn --ways ram,dive,kite,burst --seeds 1,2,3
  node scripts/swap-table.mjs --pilots demolitions_caster --ways dive,ram --set stoop:on,stoop_button:1

Every pilot plays every way against the same crowd on the same seeds, by keys and camera alone. Ways: ram (roll through
them), kite (keep away and shoot), dive (fall on them), burst (in, one blow, out). --set turns dials on, such as a rough
version that is off by default. --park plays in the first park in place of the flat yard. --seconds is game time per seed (40). --jobs runs at once (half the cores).
Prints machines beaten per minute, and the health each one cost. Writes table.json and, with --blind, one numbered
movement trace per run and the key beside them, for readers who must not know the pilot.
It proves that pilots differ. It doesn't prove that one is fun, and a robot may play a way badly.`;

export const WAYS = ["ram", "kite", "dive", "burst"];

export function rowsOf(log) {
  return [...log.matchAll(/^swap \| (\{.*\})$/gm)].map((found) => JSON.parse(found[1]));
}

/** One cell for each pilot and way: what the seeds say together. */
export function table(rows, seconds) {
  const cells = {};
  for (const row of rows) {
    cells[row.pilot] ??= {};
    (cells[row.pilot][row.way] ??= []).push(row);
  }
  const mean = (list, key) => list.reduce((sum, row) => sum + row[key], 0) / list.length;
  const spread = (list) => {
    const kills = list.map((row) => row.kills);
    return Math.max(...kills) - Math.min(...kills);
  };
  return Object.fromEntries(
    Object.entries(cells).map(([pilot, ways]) => [
      pilot,
      Object.fromEntries(
        Object.entries(ways).map(([way, list]) => [
          way,
          {
            perMinute: (mean(list, "kills") * 60) / seconds,
            spread: (spread(list) * 60) / seconds,
            hurtEach: mean(list, "hurt") / Math.max(1, mean(list, "kills")),
            speed: mean(list, "speed"),
            air: mean(list, "air"),
            close: mean(list, "close"),
            seeds: list.length,
          },
        ]),
      ),
    ]),
  );
}

/** The way that beats most machines for a pilot. */
export function bestWay(ways) {
  return Object.entries(ways).sort((a, b) => b[1].perMinute - a[1].perMinute)[0][0];
}

function play(job, folder, godot) {
  return new Promise((resolve) => {
    const home = path.join(folder, "saves", job.name);
    mkdirSync(home, { recursive: true });
    const args = [
      "--headless",
      "--fixed-fps",
      "90",
      "--path",
      path.join(REPO_ROOT, "sketches/core-loop"),
    ];
    args.push(
      "-s",
      "res://tools/swap_table.gd",
      "--",
      job.park ? "--park" : "--yard=one_chaser",
      `--pilot=${job.pilot}`,
      `--way=${job.way}`,
    );
    args.push(`--seeds=${job.seed}`, `--seconds=${job.seconds}`, `--set=${job.set}`);
    if (job.trace) args.push(`--trace=${job.trace}`);
    const child = spawn(godot, args, { env: withXdgDataHome(home, process.env) });
    let log = "";
    child.stdout.on("data", (data) => (log += data));
    child.stderr.on("data", (data) => (log += data));
    const limit = setTimeout(() => child.kill("SIGKILL"), 300_000);
    child.on("close", () => {
      clearTimeout(limit);
      writeFileSync(path.join(folder, `${job.name}.log`), log);
      resolve({
        job,
        rows: rowsOf(log),
        sound: log.includes("swap done") && !/SCRIPT ERROR/.test(log),
      });
    });
  });
}

async function main() {
  const { values } = parseArgs({
    options: {
      pilots: { type: "string", default: "demolitions_caster" },
      ways: { type: "string", default: WAYS.join(",") },
      seeds: { type: "string", default: "1,2,3" },
      seconds: { type: "string", default: "40" },
      set: { type: "string", default: "" },
      jobs: { type: "string", default: String(Math.max(1, Math.floor(os.cpus().length / 2))) },
      out: { type: "string", default: "artifacts/local/swap-table" },
      park: { type: "boolean", default: false },
      blind: { type: "boolean", default: false },
      help: { type: "boolean", default: false },
    },
  });
  if (values.help) return console.log(HELP);
  const wrong = values.ways.split(",").filter((way) => !WAYS.includes(way));
  if (wrong.length)
    throw new Error(`no way called ${wrong.join(", ")}; there are ${WAYS.join(", ")}`);
  const folder = path.resolve(REPO_ROOT, values.out);
  mkdirSync(folder, { recursive: true });
  const seconds = Number(values.seconds);
  const jobs = [];
  for (const pilot of values.pilots.split(","))
    for (const way of values.ways.split(","))
      for (const seed of values.seeds.split(","))
        jobs.push({
          pilot,
          way,
          seed,
          seconds,
          set: values.set,
          park: values.park,
          name: `${pilot}-${way}-${seed}`,
        });
  if (values.blind) {
    const numbers = jobs
      .map((_, i) => i + 1)
      .sort((a, b) => ((a * 7919) % 101) - ((b * 7919) % 101));
    jobs.forEach((job, i) => (job.trace = path.join(folder, `trace-${numbers[i]}.csv`)));
    const key = Object.fromEntries(
      jobs.map((job) => [path.basename(job.trace), { pilot: job.pilot, way: job.way }]),
    );
    writeFileSync(path.join(folder, "key-not-for-readers.json"), JSON.stringify(key, null, 2));
  }
  const godot = requireGodotBinary();
  const waiting = [...jobs];
  const done = [];
  const hand = async () => {
    for (let job = waiting.shift(); job; job = waiting.shift())
      done.push(await play(job, folder, godot));
  };
  await Promise.all(Array.from({ length: Number(values.jobs) }, hand));
  const bad = done.filter((one) => !one.sound || one.rows.length === 0);
  const result = table(
    done.filter((one) => one.sound).flatMap((one) => one.rows),
    seconds,
  );
  writeFileSync(path.join(folder, "table.json"), JSON.stringify(result, null, 2));
  for (const [pilot, ways] of Object.entries(result)) {
    console.log(`${pilot}: best with ${bestWay(ways)}`);
    for (const [way, cell] of Object.entries(ways))
      console.log(
        `  ${way.padEnd(6)} ${cell.perMinute.toFixed(1).padStart(6)} beaten a minute (seeds differ by ${cell.spread.toFixed(1)}), ` +
          `${cell.hurtEach.toFixed(0)} health each, ${cell.speed.toFixed(0)} m/s, ${Math.round(cell.air * 100)} % in the air, ${Math.round(cell.close * 100)} % close`,
      );
  }
  for (const one of bad)
    console.error(
      `did not play cleanly: ${one.job.name}, see ${path.join(folder, `${one.job.name}.log`)}`,
    );
  if (bad.length) process.exitCode = 3;
}

if (isMain(import.meta.url)) await main();
