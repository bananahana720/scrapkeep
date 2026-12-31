#!/usr/bin/env node
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { parseArgs } from "node:util";
import { isMain, REPO_ROOT } from "./lib/cli.mjs";
import { launch, played } from "./lib/play-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { hasTrouble, settleState } from "./lib/run-state.mjs";

const HELP = `Robot players roll through the parks without a screen and list the places where a ball gets caught.

  node scripts/robots.mjs --parks 1 --seconds 120          one park, three robots, some minutes
  node scripts/robots.mjs --parks 1,2,3,4,5,6 --seeds 1,2  all parks, 36 robots

Each robot is bot_run.gd in the parks the player gets. They play as skipper (heads for the goal), completionist
(visits everything) and random (rolls about); choose with --kinds skipper,random. --seconds is game time per robot (240).
--jobs is how many run at once (one per core, four at most). --from <folder> lists an earlier run again.
Prints the places, worst first, and leaves places.json and one folder per robot in artifacts/local/robots/<time>:
  stuck    within 3 m for 8 s        hung    at rest in the air
  wedged   at rest against a wall    fell    through the ground
  penned   rolling, but 25 s inside a circle of 25 m, with no fight or locked gate to hold it
A robot may also wait on purpose or play badly, so a place is a lead: go there and look before you change anything.
Ends with 0 when every robot played, also when it lists places; 3 when a robot crashed or logged an error.`;

const FAULTS = ["fell", "wedged", "hung", "stuck", "penned"];
const SAME_PLACE_M = 10;
const TICKS_PER_SECOND = 90;

export function places(rows) {
  const found = [];
  for (const row of rows.filter(({ kind }) => FAULTS.includes(kind))) {
    let place = found.find(
      ({ park, kind, at }) =>
        park === row.stage &&
        kind === row.kind &&
        Math.hypot(...at.map((v, i) => v - row.at[i])) < SAME_PLACE_M,
    );
    if (!place) {
      place = { park: row.stage, kind: row.kind, at: row.at, times: 0, robots: [], during: [] };
      found.push(place);
    }
    place.times++;
    if (!place.robots.includes(row.robot)) place.robots.push(row.robot);
    const during = [row.flow, row.goal].filter(Boolean).join(", ");
    if (!place.during.includes(during)) place.during.push(during);
  }
  return found.sort(
    (a, b) =>
      b.robots.length - a.robots.length ||
      FAULTS.indexOf(a.kind) - FAULTS.indexOf(b.kind) ||
      b.times - a.times,
  );
}

export function listed(found) {
  if (!found.length) return "No robot was caught anywhere.";
  return found
    .map(
      ({ park, kind, at, times, robots, during }) =>
        `park ${park}  ${kind.padEnd(6)} at ${at.join(", ")}  ${times}x by ${robots.join(", ")}  (${during.join("; ")})\n` +
        `        look: agent-play.mjs start --stage ${park}, and once it rolls: act --at=${at[0]},${at[2]},0 "wait 1"`,
    )
    .join("\n");
}

function readRows(dir, robot) {
  const file = path.join(dir, `qa-${robot.seed}.ndjson`);
  if (!existsSync(file)) return [];
  return readFileSync(file, "utf8")
    .split("\n")
    .filter(Boolean)
    .map((line) => ({ ...JSON.parse(line), robot: robot.name }));
}

async function play(out, robot, seconds) {
  const dir = path.join(out, robot.name);
  const child = launch(dir, {
    headless: true,
    size: "1280x720",
    engine: ["--fixed-fps", String(TICKS_PER_SECOND), "--script", "res://tools/bot_run.gd"],
    game: [
      `--out=${dir}`,
      `--policy=${robot.kind}`,
      `--seeds=${robot.seed}`,
      `--from-stage=${robot.park}`,
      `--stages=${robot.park}`,
      `--ticks=${Math.round(seconds * TICKS_PER_SECOND)}`,
      "--table=park",
      "--qa-log=1",
      "--gate=1",
    ],
  });
  const log = path.join(dir, "play.log");
  // quirk: a game whose scripts do not load, or that hangs, never ends by itself.
  const until = Date.now() + (600 + seconds * 20) * 1000;
  const guard = setInterval(() => {
    if (Date.now() > until || /(Parse|Compile) Error/.test(readFileSync(log, "utf8")))
      process.kill(-child.pid, "SIGTERM");
  }, 5000);
  const code = await played(child);
  clearInterval(guard);
  const text = readFileSync(log, "utf8");
  const logged = existsSync(path.join(dir, `qa-${robot.seed}.ndjson`));
  const ok = code === 0 && logged && !hasTrouble(text);
  settleState(path.join(dir, "state"), { ok, logs: [log] });
  console.error(`${robot.name}: ${ok ? "played" : `FAILED (${code}), see ${log}`}`);
  return ok;
}

const list = (text) => text.split(",").filter(Boolean);

async function main() {
  const { values } = parseArgs({
    options: {
      parks: { type: "string", default: "1" },
      seeds: { type: "string", default: "1" },
      kinds: { type: "string", default: "skipper,completionist,random" },
      seconds: { type: "string", default: "240" },
      jobs: { type: "string", default: String(Math.min(4, os.availableParallelism())) },
      from: { type: "string" },
      help: { type: "boolean" },
    },
  });
  if (values.help) return console.log(HELP);
  let robots = [];
  let out = values.from && path.resolve(values.from);
  let failed = 0;
  if (out) robots = JSON.parse(readFileSync(path.join(out, "robots.json"), "utf8"));
  else {
    for (const park of list(values.parks))
      for (const seed of list(values.seeds))
        for (const kind of list(values.kinds))
          robots.push({ name: `park${park}-${kind}-${seed}`, park, seed, kind });
    if (!robots.length || !(Number(values.seconds) > 0) || !(Number(values.jobs) >= 1))
      throw new Error("Give at least one park, seed and kind, and --seconds and --jobs above 0");
    const jobs = Math.floor(Number(values.jobs));
    await enterQueue({ cores: Math.max(jobs, CORES.headless), kind: "headless", label: "robots" });
    out = path.join(
      REPO_ROOT,
      "artifacts/local/robots",
      new Date().toISOString().replace(/[:.]/g, "-"),
    );
    mkdirSync(out, { recursive: true });
    writeFileSync(path.join(out, "robots.json"), JSON.stringify(robots, null, 1));
    const waiting = [...robots];
    const lane = async () => {
      for (let robot = waiting.shift(); robot; robot = waiting.shift())
        if (!(await play(out, robot, Number(values.seconds)))) failed++;
    };
    await Promise.all(Array.from({ length: jobs }, lane));
  }
  const found = places(robots.flatMap((robot) => readRows(path.join(out, robot.name), robot)));
  writeFileSync(path.join(out, "places.json"), JSON.stringify(found, null, 1));
  console.log(listed(found));
  console.log(out);
  if (failed)
    throw new Error(`${failed} of ${robots.length} robots failed, so the list is not whole`);
}

if (isMain(import.meta.url))
  main().catch((err) => {
    console.error(err.message);
    process.exitCode = 3;
  });
