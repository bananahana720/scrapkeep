#!/usr/bin/env node
import { spawn } from "node:child_process";
import { closeSync, existsSync, mkdirSync, openSync, readFileSync, writeFileSync } from "node:fs";
import { once } from "node:events";
import os from "node:os";
import path from "node:path";
import { hardenGamescopeLaunch } from "./dev-console.mjs";
import { isMain } from "./lib/cli.mjs";
import { privateSink } from "./lib/film-sink.mjs";
import { buildGodotStateEnv, ensureGodotStateDirs } from "./lib/godot-runtime.mjs";
import { copySave, savePath, shareShaders, userDir } from "./lib/play-runtime.mjs";
import { claimState } from "./lib/run-state.mjs";

export const LIMIT = { p99: 12.5, worst: 16.7 };
export const LEAST_S = 20;
const PLACE_M = 25;
const KINDS = ["arrival", "play", "warden", "boss", "after"];
const WANTED = ["play", "warden"];

const HELP = `How fast the game is in every park and every boss fight, from one exported build.

  node scripts/speed-survey.mjs run <new folder> --exe=<core-loop.x86_64> [--stages=6] [--minutes=35] [--seeds=1,2] [--saves=<folder>] [--no-sound]
  node scripts/speed-survey.mjs read <speed.csv or folder> ...

The build has to carry tools/: npm run sketch:export -- --self-play
"run" lets the test player play whole games offscreen, one after the other, until the minutes are over. A park or a Warden that
no game has shown for ${LEAST_S} s is then entered on its own; --saves names a folder with runs called stage1, stage2 and so on for that.
Start it through the queue as a job that runs alone, with a limit above the minutes:
  ~/.local/bin/cpuq --cores 4 --kind timing --limit 40 --name speed -- node scripts/speed-survey.mjs run ...
Exits with 1 when a game did not end well or a part is missing; the table is written all the same.
Limits: 99 % of the pictures within ${LIMIT.p99} ms, none over ${LIMIT.worst} ms.`;

export function parse(text) {
  const lines = text.split("\n").filter((line) => line && !line.startsWith("#"));
  const head = lines.shift()?.split(",") ?? [];
  const rows = [];
  for (const line of lines) {
    const cells = line.split(",");
    if (cells.length !== head.length) continue;
    rows.push(
      Object.fromEntries(head.map((name, i) => [name, name === "kind" ? cells[i] : +cells[i]])),
    );
  }
  return rows;
}

const at = (sorted, share) => sorted[Math.max(0, Math.ceil(share * sorted.length) - 1)];
const mean = (rows, name) => rows.reduce((all, row) => all + row[name], 0) / (rows.length || 1);
const cut = (value) => Math.round(value * 10) / 10;

export function sum(rows) {
  const ms = rows.map((row) => row.ms).sort((a, b) => a - b);
  const slow = rows.filter((row) => row.ms >= at(ms, 0.99));
  return {
    pictures: rows.length,
    seconds: cut(ms.reduce((a, b) => a + b, 0) / 1000),
    p50: cut(at(ms, 0.5)),
    p99: cut(at(ms, 0.99)),
    worst: cut(ms.at(-1)),
    within: at(ms, 0.99) <= LIMIT.p99 && ms.at(-1) <= LIMIT.worst,
    over_limit: ms.filter((value) => value > LIMIT.worst).length,
    stops: ms.filter((value) => value > 50).length,
    slowest_1_percent: Object.fromEntries(
      ["physics_ms", "script_ms", "render_cpu_ms", "gpu_ms", "machines", "draws", "pipelines"].map(
        (name) => [name, cut(mean(slow, name))],
      ),
    ),
  };
}

export function survey(rows) {
  const parks = [];
  for (const stage of [...new Set(rows.map((row) => row.stage))].sort((a, b) => a - b))
    for (const kind of KINDS) {
      const own = rows.filter((row) => row.stage === stage && row.kind === kind);
      if (own.length) parks.push({ stage, kind, ...sum(own) });
    }
  const squares = new Map();
  for (const row of rows) {
    if (!["play", "warden", "boss"].includes(row.kind)) continue;
    const x = Math.round(row.x / PLACE_M) * PLACE_M;
    const z = Math.round(row.z / PLACE_M) * PLACE_M;
    const key = [row.stage, row.kind, x, z].join();
    if (!squares.has(key)) squares.set(key, { stage: row.stage, kind: row.kind, x, z, rows: [] });
    squares.get(key).rows.push(row);
  }
  const places = [...squares.values()]
    .map(({ rows: own, ...place }) => ({
      ...place,
      lost_ms: cut(own.reduce((lost, row) => lost + Math.max(0, row.ms - LIMIT.p99), 0)),
      ...sum(own),
    }))
    .filter((place) => place.lost_ms > 0)
    .sort((a, b) => b.lost_ms - a.lost_ms)
    .slice(0, 15);
  const stops = rows
    .filter((row) => row.kind !== "menu" && row.ms > 50)
    .sort((a, b) => b.ms - a.ms)
    .slice(0, 25);
  return { limit: LIMIT, parks, places, stops };
}

export function missing(rows, stages) {
  const out = [];
  for (let stage = 1; stage <= stages; stage++)
    for (const kind of WANTED) {
      const ms = rows
        .filter((row) => row.stage === stage && row.kind === kind)
        .reduce((all, row) => all + row.ms, 0);
      if (ms < LEAST_S * 1000) {
        out.push(stage);
        break;
      }
    }
  return out;
}

export function report({ parks, places, stops }) {
  const why = (one) => {
    const s = one.slowest_1_percent;
    return `${s.physics_ms} | ${s.script_ms} | ${s.render_cpu_ms} | ${s.gpu_ms} | ${s.machines} | ${s.draws}`;
  };
  const enough = (one) => (one.seconds < LEAST_S && one.kind !== "arrival" ? " (short)" : "");
  const good = (one) => (one.within ? "yes" : "no");
  return [
    "| Park | Part | Seconds | Middle ms | p99 ms | Longest ms | Over 16.7 | Within the limit | Physics | Script | Drawing, processor | Graphics card | Machines | Draws |",
    "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|",
    ...parks.map(
      (one) =>
        `| ${one.stage} | ${one.kind}${enough(one)} | ${one.seconds} | ${one.p50} | ${one.p99} | ${one.worst} | ${one.over_limit} | ${good(one)} | ${why(one)} |`,
    ),
    "",
    "The six columns on the right are means over the slowest 1 % of the pictures.",
    "",
    "Slowest places, by the time lost beyond 12.5 ms:",
    ...places.map(
      (one) =>
        `- park ${one.stage}, ${one.kind}, near x ${one.x} z ${one.z}: ${one.lost_ms} ms lost in ${one.seconds} s, p99 ${one.p99}, longest ${one.worst}`,
    ),
    "",
    "Pictures over 50 ms:",
    ...stops.map(
      (row) =>
        `- ${row.ms.toFixed(0)} ms in park ${row.stage}, ${row.kind}, at ${row.t_s.toFixed(1)} s, x ${row.x} z ${row.z}: physics ${row.physics_ms}, script ${row.script_ms}, new pipelines ${row.pipelines}`,
    ),
  ].join("\n");
}

export function options(argv) {
  const own = { stages: 6, minutes: 35, seeds: [1, 2], sound: true };
  const [folder, ...rest] = argv;
  if (!folder || folder.startsWith("--")) throw new Error(HELP);
  for (const arg of rest) {
    const [, name, value] = /^--([a-z-]+)(?:=(.+))?$/.exec(arg) ?? [];
    if (name === "exe" || name === "saves") own[name] = value;
    else if (name === "stages" || name === "minutes") own[name] = Number(value);
    else if (name === "seeds") own.seeds = value.split(",").map(Number);
    else if (name === "no-sound") own.sound = false;
    else throw new Error("Unknown argument " + arg);
  }
  if (!own.exe || !existsSync(own.exe)) throw new Error("No build at --exe=" + own.exe);
  if (!(own.stages > 0) || !(own.minutes > 0) || own.seeds.some(Number.isNaN))
    throw new Error("--stages, --minutes and --seeds want numbers");
  return { ...own, out: path.resolve(folder) };
}

export function gameArgs({ csv, seconds, seed, stage, saved }) {
  return [
    "--self-play",
    `--self-play-seed=${seed}`,
    `--self-play-speed=${csv}`,
    `--self-play-speed-seconds=${Math.floor(seconds)}`,
    "--self-play-hold=0",
    "--self-play-save=speed",
    ...(saved ? ["--self-play-continue=1"] : stage ? [`--self-play-from=${stage}`] : []),
    `--self-play-until=${stage ? "exit" + stage : "win"}`,
  ];
}

async function play(own, name, given) {
  const out = path.join(own.out, name);
  mkdirSync(out, { recursive: true });
  const csv = path.join(out, "speed.csv");
  const save = own.saves && given.stage ? path.join(own.saves, "stage" + given.stage) : null;
  const saved = Boolean(save && existsSync(save));
  claimState(path.join(out, "state"));
  const env = buildGodotStateEnv(path.join(out, "state"), { baseEnv: process.env });
  ensureGodotStateDirs(env);
  if (saved) copySave(savePath(save), path.join(userDir(out), "self-play-speed"));
  shareShaders(out, env);
  // quirk: with gamescope's own layer the driver has no picture without a limit, whatever the game asks for.
  env.DISABLE_GAMESCOPE_WSI = "1";
  // quirk: without a sound output the music is worked out in script, which costs time in every picture.
  const sink = own.sound ? await privateSink(env) : null;
  if (sink)
    Object.assign(env, { PULSE_SINK: sink.name, PULSE_PROP: "application.id=scrapkeep-capture" });
  const spec = hardenGamescopeLaunch(
    {
      command: "gamescope",
      wrapper: "gamescope",
      args: [
        ...["--backend", "headless", "-W", "1920", "-H", "1080", "-w", "1920", "-h", "1080"],
        ...["-r", "1000", "--immediate-flips", "--"],
        path.resolve(own.exe),
        ...[
          "--audio-driver",
          sink ? "PulseAudio" : "Dummy",
          "--resolution",
          "1920x1080",
          "--disable-vsync",
        ],
        ...["--", "--no-telemetry", ...gameArgs({ csv, saved, ...given })],
      ],
    },
    env,
  );
  const load = os.loadavg()[0];
  let ended;
  try {
    ended = await watch(spec.command, spec.args, {
      env: spec.env,
      log: path.join(out, "play.log"),
      seconds: given.seconds + 30,
      started: (pid) => sink?.own(pid),
    });
  } finally {
    await sink?.close();
  }
  const said = readFileSync(path.join(out, "play.log"), "utf8").split("\n");
  const last = said.filter((line) => line.startsWith("self-play:")).at(-1) ?? "";
  const limited = said.some((line) => line.includes("Falling back to V-Sync mode Enabled"));
  if (limited) console.log(`${name}: the picture limiter stayed on, so its times say nothing.`);
  console.log(`${name}: ${ended.how}, load before ${load.toFixed(1)}. ${last}`);
  return {
    ...ended,
    failed: ended.failed || limited,
    rows: existsSync(csv) ? parse(readFileSync(csv, "utf8")) : [],
  };
}
export async function watch(command, args, { env, log, seconds, started }) {
  const to = openSync(log, "w");
  let child = null;
  let stopped = false;
  let late = false;
  const end = () => {
    if (child?.pid && child.exitCode === null && child.signalCode === null)
      process.kill(-child.pid, "SIGTERM");
  };
  const stop = () => {
    stopped = true;
    end();
  };
  const clock = setTimeout(() => {
    late = true;
    end();
  }, seconds * 1000);
  for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, stop);
  try {
    child = spawn(command, args, { env, detached: true, stdio: ["ignore", to, to] });
    const exited = once(child, "exit");
    if (child.pid) started?.(child.pid);
    const [code, signal] = await exited;
    const how = stopped
      ? "stopped from outside"
      : late
        ? "ended by the clock"
        : `exit ${code ?? signal}`;
    return { stopped, failed: stopped || late || code !== 0, how };
  } finally {
    clearTimeout(clock);
    for (const signal of ["SIGINT", "SIGTERM"]) process.off(signal, stop);
    closeSync(to);
  }
}

async function run(argv) {
  const own = options(argv);
  if (existsSync(own.out)) throw new Error(own.out + " exists; name a new folder");
  const end = Date.now() + own.minutes * 60_000;
  const left = () => (end - Date.now()) / 1000 - 40;
  let rows = [];
  let stop = false;
  const failed = [];
  const go = async (name, given, most = Infinity) => {
    const seconds = Math.min(left(), most);
    if (stop || seconds < 90) return;
    const one = await play(own, name, { ...given, seconds });
    rows = rows.concat(one.rows);
    stop = one.stopped;
    if (one.failed) failed.push(name);
  };
  for (const seed of own.seeds) {
    if (missing(rows, own.stages).length === 0) break;
    if (rows.length === 0 || left() > 15 * 60) await go("game-" + seed, { seed });
  }
  for (const stage of missing(rows, own.stages))
    await go("park-" + stage, { seed: 1, stage }, 5 * 60);
  finish(own.out, rows);
  const open = missing(rows, own.stages);
  const halls = [...Array(own.stages).keys()].map((i) => i + 1).filter((stage) => stage % 2 === 0);
  const unseen = halls.filter((stage) => !rows.some((r) => r.stage === stage && r.kind === "boss"));
  const faults = [
    failed.length ? `Did not end well: ${failed.join(", ")}` : "",
    open.length
      ? `Not seen for ${LEAST_S} s in both play and Warden fight: park ${open.join(", ")}`
      : "",
    unseen.length ? `No boss hall seen after park ${unseen.join(", ")}` : "",
  ].filter(Boolean);
  if (faults.length === 0) return;
  console.log(faults.join("\n"));
  process.exitCode = 1;
}

function finish(out, rows) {
  const all = survey(rows);
  const text = report(all);
  if (out) {
    writeFileSync(path.join(out, "survey.json"), JSON.stringify(all, null, 1) + "\n");
    writeFileSync(path.join(out, "survey.md"), text + "\n");
  }
  console.log(text);
}

async function main([what, ...rest]) {
  if (what === "run") return run(rest);
  if (what !== "read" || rest.length === 0) return console.log(HELP);
  let rows = [];
  for (const one of rest) {
    const file = one.endsWith(".csv") ? one : path.join(one, "speed.csv");
    rows = rows.concat(parse(readFileSync(file, "utf8")));
  }
  finish(null, rows);
}

if (isMain(import.meta.url))
  main(process.argv.slice(2)).catch((error) => {
    console.error(error.message);
    process.exitCode = 1;
  });
