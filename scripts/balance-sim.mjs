#!/usr/bin/env node

import { spawn } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { REPO_ROOT, isMain, runPool, writeJsonAtomic } from "./lib/cli.mjs";
import { gitOptional } from "./lib/git.mjs";
import { requireGodotBinary, withXdgDataHome } from "./lib/godot-runtime.mjs";

const SKETCH = path.join(REPO_ROOT, "sketches", "core-loop");
const HOME = path.join(REPO_ROOT, "artifacts", "local", "balance-sim");
const SCRIPT = "res://tests/balance_sim/balance_sim.gd";
const ROLLING = "res://tests/balance_sim/rolling_check.gd";
const STACKS = [1, 5, 15];
const PLANTED = ["sunforged_core", "sunforged_core", "clean_break"];
const GROUP = 10;
const SHARD_ROWS = 90;
const SHARD_LIMIT_MS = 20 * 60_000;
const MEMORY_LIMIT_BYTES = 4 * 1024 ** 3;
const MEMORY_LOOK_MS = 1000;
const NOTICEABLE = 0.03;

export const SIZES = {
  quick: { loadouts: 60, pairs: 60, drafts: 2 },
  nightly: { loadouts: 1000, pairs: 300, drafts: 5 },
  full: { loadouts: 1200, pairs: Infinity, drafts: 20 },
};

const RUNS = {
  low: { perPark: 1, heft: [1.0, 2.0, 3.0, 3.6, 6.0, 7.9] },
  average: { perPark: 2, heft: [1.0, 4.0, 7.1, 10.9, 19.4, 26.0] },
  high: { perPark: 4, heft: [1.0, 6.0, 11.2, 18.1, 32.8, 44.1] },
};

const CHECKED = [
  [],
  ["double_feed", "double_feed"],
  ["slag_rounds", "slag_rounds"],
  ["chain_arc", "chain_arc"],
  ["hairline_fracture", "hairline_fracture", "hairline_fracture"],
  ["slag_rounds", "double_feed", "chain_arc", "sunforged_core"],
];
const CHECK_SEEDS = [1, 2, 3];
const CHECK_SECONDS = 60;

export function parseArgs(argv) {
  const options = {
    size: "quick",
    seed: 1,
    out: "",
    jobs: Math.max(1, Math.min(6, os.cpus().length)),
  };
  for (const arg of argv) {
    const [key, value] = arg.split("=");
    if (key === "--size" && SIZES[value]) options.size = value;
    else if (key === "--seed" && /^\d+$/.test(value ?? "")) options.seed = Number(value);
    else if (key === "--jobs" && /^[1-9]\d*$/.test(value ?? "")) options.jobs = Number(value);
    else if (arg === "--check") options.check = true;
    else if (key === "--out" && value) options.out = path.resolve(value);
    else throw new Error(`unknown argument ${arg}`);
  }
  return options;
}

export function random(seed) {
  let state = seed >>> 0 || 1;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function shuffled(list, next) {
  const out = [...list];
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(next() * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

const copies = (id, count) => Array(count).fill(id);
export const mostOf = (item) => (item.most < 0 ? 15 : item.most);

export function coveringGroups(ids, size, next) {
  const open = new Set();
  const key = (a, b) => (a < b ? `${a}|${b}` : `${b}|${a}`);
  for (let i = 0; i < ids.length; i++)
    for (let j = i + 1; j < ids.length; j++) open.add(key(ids[i], ids[j]));
  const groups = [];
  while (open.size > 0) {
    const [first] = open;
    const group = first.split("|");
    for (const id of group) for (const other of group) open.delete(key(id, other));
    while (group.length < Math.min(size, ids.length)) {
      let best = null;
      let gain = -1;
      const free = ids.filter((other) => !group.includes(other));
      for (const id of shuffled(free, next)) {
        const gained = group.filter((held) => open.has(key(held, id))).length;
        if (gained > gain) [best, gain] = [id, gained];
      }
      for (const held of group) open.delete(key(held, best));
      group.push(best);
    }
    groups.push(group);
  }
  return groups;
}

export function planRows(catalogue, size, seed) {
  const next = random(seed);
  const { items, pilots, playable } = catalogue;
  const rows = [];
  const put = (pilot, id, parts, extra = {}) => rows.push({ pilot, id, parts, ...extra });
  const pilotIds = pilots.map((_, i) => i).filter((i) => playable[i]);
  const poolOf = (pilot) =>
    Object.keys(items).filter((id) => items[id].offered_to.includes(pilots[pilot]));
  for (const pilot of pilotIds) {
    put(pilot, "bare", []);
    for (const id of poolOf(pilot))
      for (const count of new Set([...STACKS, mostOf(items[id])]))
        put(pilot, `solo|${id}|${count}`, copies(id, count));
  }
  const hub = pilotIds[1] ?? pilotIds[0];
  const pool = poolOf(hub);
  const pairs = [];
  for (let i = 0; i < pool.length; i++)
    for (let j = i + 1; j < pool.length; j++) pairs.push([pool[i], pool[j]]);
  for (const [a, b] of shuffled(pairs, next).slice(0, size.pairs))
    put(hub, `pair|${a}|${b}`, [a, b]);
  for (let i = 0; i < size.loadouts; i++) {
    const pilot = pilotIds[i % pilotIds.length];
    const kinds = 3 + Math.floor(next() * 8);
    const parts = shuffled(poolOf(pilot), next)
      .slice(0, kinds)
      .flatMap((id) => copies(id, STACKS[Math.floor(next() * STACKS.length)]));
    put(pilot, `loadout|${i}`, parts);
  }
  for (const pilot of pilotIds)
    for (const [luck, run] of Object.entries(RUNS))
      for (let stage = 1; stage <= 6; stage++)
        for (let i = 0; i < size.drafts; i++)
          put(pilot, `run|${stage}|${luck}|${i}`, [], {
            heft: run.heft[stage - 1],
            draft: { counts: Array(stage - 1).fill(run.perPark), luck: seed * 1000 + i },
          });
  const live = pool.filter(
    (id) => items[id].trigger !== "" || items[id].effect.do || items[id].element,
  );
  coveringGroups(live, GROUP, next).forEach((group, i) => {
    const parts = group.flatMap((id) => copies(id, mostOf(items[id])));
    put(hub, `chain|${i}`, parts, { kind: "chain" });
  });
  put(hub, "planted", PLANTED, { kind: "chain", late_kills: true });
  return rows;
}

function memoryOf(pid) {
  try {
    return Number(/VmRSS:\s+(\d+) kB/.exec(readFileSync(`/proc/${pid}/status`, "utf8"))[1]) * 1024;
  } catch {
    return 0;
  }
}

function runEngine(godot, dir, name, args, { script = SCRIPT, fps = "12" } = {}) {
  const home = path.join(dir, "state", name);
  mkdirSync(home, { recursive: true });
  return new Promise((resolve, reject) => {
    const child = spawn(
      godot,
      ["--headless", "--fixed-fps", fps, "--path", SKETCH, "--script", script, "--", ...args],
      {
        env: withXdgDataHome(home, process.env),
        stdio: ["ignore", "pipe", "pipe"],
        timeout: SHARD_LIMIT_MS,
      },
    );
    let log = "";
    let greedy = false;
    const watch = setInterval(() => {
      if (memoryOf(child.pid) < MEMORY_LIMIT_BYTES) return;
      greedy = true;
      child.kill("SIGKILL");
    }, MEMORY_LOOK_MS);
    child.stdout.on("data", (chunk) => (log += chunk));
    child.stderr.on("data", (chunk) => (log += chunk));
    child.on("error", reject);
    child.on("close", (code) => {
      clearInterval(watch);
      writeFileSync(path.join(dir, `${name}.log`), log);
      const broken = log.match(/^.*SCRIPT ERROR.*$/m)?.[0];
      const reason = greedy ? "took all the memory" : code === null ? "never came back" : broken;
      if (code !== 0 || broken)
        reject(
          Object.assign(new Error(`${name}: exit ${code}, ${reason ?? "no reason given"}`), {
            runaway: code === null,
            reason,
          }),
        );
      else {
        rmSync(home, { recursive: true, force: true });
        resolve();
      }
    });
  });
}

export function compare(still, rolling) {
  const dps = (parts, seed) =>
    rolling.find((row) => row.seed === seed && row.parts.join() === parts.join()).dps;
  const seeds = [...new Set(rolling.map((row) => row.seed))];
  const bare = still.find((row) => row.parts.length === 0);
  return still
    .filter((row) => row !== bare)
    .map((row) => {
      const one = row.single / bare.single;
      const crowd = row.crowd / bare.crowd;
      const drives = seeds.map((seed) => dps(row.parts, seed) / dps([], seed));
      const real = drives.reduce((a, b) => a * b, 1) ** (1 / drives.length);
      return {
        parts: row.parts,
        one,
        crowd,
        real,
        drives,
        off_pct: 100 * (Math.sqrt(one * crowd) / real - 1),
      };
    });
}

async function check(godot, dir, jobs) {
  const pilot = 1;
  const rows = CHECKED.map((parts, i) => ({ pilot, id: `check|${i}`, parts }));
  const drives = CHECKED.flatMap((parts, i) =>
    CHECK_SEEDS.map((seed) => ({ parts, seed, name: `drive-${i}-${seed}` })),
  );
  const [{ rows: still }, ...rolling] = await runPool(
    [
      () => playRows(godot, dir, rows, 1, "check"),
      ...drives.map(({ parts, seed, name }) => async () => {
        const out = path.join(dir, `${name}.json`);
        const args = [
          `--parts=${parts.join(",")}`,
          `--seed=${seed}`,
          `--seconds=${CHECK_SECONDS}`,
          `--out=${out}`,
        ];
        await runEngine(godot, dir, name, args, { script: ROLLING, fps: "90" });
        return JSON.parse(readFileSync(out, "utf8"));
      }),
    ],
    jobs,
  );
  const compared = compare(still, rolling);
  const error = mean(compared.map((row) => Math.abs(row.off_pct)));
  const speed = mean(rolling.map((row) => row.speed));
  const rams = mean(rolling.map((row) => row.rams_per_second));
  writeJsonAtomic(path.join(dir, "check.json"), {
    error_pct: round(error, 1),
    speed,
    rams,
    compared,
    rolling,
  });
  for (const row of compared)
    console.log(
      `${row.parts.join(" + ")}: still ${row.one.toFixed(2)} one, ${row.crowd.toFixed(2)} crowd; rolling ${row.real.toFixed(2)}`,
    );
  console.log(
    `balance-sim: ${error.toFixed(1)} % off on average; bot at ${speed.toFixed(1)} m/s, ${rams.toFixed(2)} rams a second`,
  );
  return 0;
}

export async function playShard(play, shard) {
  const rows = [];
  const runaways = [];
  let left = shard.rows;
  for (let part = 0; left.length > 0; part++) {
    const { got, error } = await play({ pilot: shard.pilot, rows: left }, part);
    rows.push(...got.map((row) => ({ ...row, pilot: shard.pilot })));
    if (!error) {
      if (got.length !== left.length)
        throw new Error(`${got.length} of ${left.length} rows came back`);
      break;
    }
    const broke = left[got.length];
    if (!error.runaway || !broke) throw error;
    runaways.push({ pilot: shard.pilot, id: broke.id, parts: broke.parts, reason: error.reason });
    left = left.slice(got.length + 1);
  }
  return { rows, runaways };
}

async function playRows(godot, dir, rows, jobs, label) {
  const shards = [];
  for (const pilot of new Set(rows.map((row) => row.pilot))) {
    const mine = rows.filter((row) => row.pilot === pilot);
    for (let at = 0; at < mine.length; at += SHARD_ROWS)
      shards.push({ pilot, rows: mine.slice(at, at + SHARD_ROWS) });
  }
  const results = await runPool(
    shards.map((shard, i) => async () => {
      const done = await playShard(async (job, part) => {
        const name = part === 0 ? `${label}-${i}` : `${label}-${i}-${part}`;
        const file = path.join(dir, `${name}.json`);
        const out = path.join(dir, `${name}.ndjson`);
        writeFileSync(file, JSON.stringify(job));
        rmSync(out, { force: true });
        let error = null;
        try {
          await runEngine(godot, dir, name, [`--job=${file}`, `--out=${out}`]);
        } catch (caught) {
          error = caught;
        }
        const text = existsSync(out) ? readFileSync(out, "utf8").trim() : "";
        return { got: text ? text.split("\n").map((line) => JSON.parse(line)) : [], error };
      }, shard);
      console.log(`balance-sim: ${label}-${i} done (${done.rows.length} rows)`);
      return done;
    }),
    jobs,
  );
  return {
    rows: results.flatMap((done) => done.rows),
    runaways: results.flatMap((done) => done.runaways),
  };
}

const sum = (list) => list.reduce((a, b) => a + b, 0);
const mean = (list) => (list.length === 0 ? null : sum(list) / list.length);
const round = (value, digits = 3) => (value === null ? null : Number(value.toFixed(digits)));

export function percentile(values, share) {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.floor(share * sorted.length))];
}

export function touches(item) {
  const effect = item.effect?.do ?? "";
  const mods = Object.keys(item.mods ?? {});
  const row = JSON.stringify(item.row ?? {});
  return {
    status: item.element !== "" || /"(elements|links)"/.test(row),
    movement:
      /speed|dash|air_jump|vault|pin|relaunch|leash|surge/.test(effect) ||
      [
        "on_rebound",
        "on_vault",
        "on_land",
        "on_smash",
        "on_speed_tier_up",
        "on_grapple_release",
      ].includes(item.trigger) ||
      mods.some((mod) => /cruise|rope|reel|glide|jump|dash|air|sprint|dunk/.test(mod)),
    cooldown:
      /charge|cooldown|refund|echo/.test(effect) ||
      item.trigger === "on_charge_release" ||
      /"(charges|cooldown_scale)"/.test(row) ||
      mods.some((mod) => /recharge|recovery|cooldown/.test(mod)),
    kill: item.trigger === "on_kill",
    trigger: item.trigger !== "",
  };
}

export function density(items) {
  const offered = Object.entries(items).filter(([, item]) => item.offered_to.length > 0);
  const count = (test) => offered.filter(([, item]) => test(touches(item), item)).length;
  return {
    offered: offered.length,
    status: count((t) => t.status),
    movement: count((t) => t.movement),
    cooldown: count((t) => t.cooldown),
    kill: count((t) => t.kill),
    any_trigger: count((t) => t.trigger),
    two_or_more: count(
      (t) => [t.status, t.movement, t.cooldown, t.kill].filter(Boolean).length >= 2,
    ),
    numbers_only: count(
      (t, item) =>
        !t.trigger &&
        !item.effect?.do &&
        Object.keys(item.patterns ?? {}).length === 0 &&
        !t.status,
    ),
  };
}

export function silentGuns(rows) {
  return rows.filter((row) => row.id === "bare" && !(row.shots > 0)).map((row) => row.pilot);
}

export function readSolo(rows, items) {
  const bare = new Map(rows.filter((row) => row.id === "bare").map((row) => [row.pilot, row]));
  const table = {};
  for (const row of rows) {
    const [kind, id, count] = row.id.split("|");
    if (kind !== "solo") continue;
    const base = bare.get(row.pilot);
    const at = ((table[id] ??= {})[count] ??= {
      single: [],
      crowd: [],
      ram: [],
      ehp: [],
      other: [],
      procs: [],
    });
    at.single.push(row.single / base.single);
    at.crowd.push(row.crowd / base.crowd);
    at.ram.push(row.ram / base.ram);
    at.ehp.push(row.ehp / base.ehp);
    at.procs.push(sum(Object.values(row.procs)));
    const mods = Object.entries(row.mods).filter(
      ([key]) => !/damage|weapon_rate|ram_force/.test(key),
    );
    at.other.push(Math.max(0, ...mods.map(([, value]) => Math.abs(value - 1))));
  }
  return Object.entries(table).map(([id, counts]) => {
    const stacks = Object.fromEntries(
      Object.entries(counts).map(([count, at]) => [
        count,
        Object.fromEntries(Object.entries(at).map(([key, list]) => [key, round(mean(list))])),
      ]),
    );
    const most = stacks[mostOf(items[id])];
    const power = Math.max(most.single, most.crowd) * most.ehp;
    const moved = Math.max(
      ...["single", "crowd", "ram", "ehp"].map((key) => Math.abs(most[key] - 1)),
    );
    const silent = moved < NOTICEABLE && most.other < NOTICEABLE && most.procs === 0;
    return {
      id,
      rarity: items[id].rarity,
      most: items[id].most,
      stacks,
      power: round(power),
      moved: round(moved),
      silent,
    };
  });
}

export function readPairs(rows, solo) {
  const single = new Map(solo.map((row) => [row.id, row.stacks[1]]));
  const base = rows.find(
    (row) =>
      row.id === "bare" && rows.some((r) => r.id.startsWith("pair|") && r.pilot === row.pilot),
  );
  return rows
    .filter((row) => row.id.startsWith("pair|"))
    .map((row) => {
      const [, a, b] = row.id.split("|");
      const own = (id, key) => {
        const mine = rows.find((r) => r.pilot === row.pilot && r.id === `solo|${id}|1`);
        return mine ? mine[key] / base[key] : single.get(id)[key];
      };
      const lift = (key) => row[key] / base[key] / (own(a, key) * own(b, key));
      return {
        a,
        b,
        single: round(row.single / base.single),
        crowd: round(row.crowd / base.crowd),
        ehp: round(row.ehp / base.ehp),
        lift_single: round(lift("single")),
        lift_crowd: round(lift("crowd")),
        lift_ehp: round(lift("ehp")),
      };
    });
}

export function readPower(rows, pilots) {
  const cells = {};
  for (const row of rows) {
    const [kind, stage, luck] = row.id.split("|");
    if (kind === "run") (cells[`${row.pilot}|${stage}|${luck}`] ??= []).push(row);
  }
  const at = { low: 0.1, average: 0.5, high: 0.9 };
  return Object.entries(cells).map(([key, list]) => {
    const [pilot, stage, luck] = key.split("|");
    const pick = (field) =>
      round(
        percentile(
          list.map((row) => row[field]),
          at[luck],
        ),
        1,
      );
    return {
      stage: Number(stage),
      pilot: pilots[pilot],
      luck,
      parts: list[0].parts.length,
      heft: list[0].heft,
      speed_mps: 22,
      dps_single: pick("single"),
      dps_crowd: pick("crowd"),
      crowd: 4,
      ram_punch: pick("ram"),
      ehp: pick("ehp"),
    };
  });
}

function markdown(report) {
  const top = report.solo.slice(0, Math.ceil(report.solo.length * 0.1));
  const bottom = [...report.solo]
    .sort((a, b) => a.moved - b.moved)
    .slice(0, Math.ceil(report.solo.length * 0.2));
  const line = (row) =>
    `| ${row.id} | ${row.rarity} | ${row.most < 0 ? "no limit" : row.most} | ${STACKS.map((n) => `${row.stacks[n].single} / ${row.stacks[n].crowd} / ${row.stacks[n].ehp}`).join(" | ")} |`;
  const head =
    "| item | rarity | most copies | 1x one / crowd / health | 5x | 15x |\n|---|---|---|---|---|---|";
  const d = report.density;
  return `# Item economy, ${report.trunk.slice(0, 10)}, seed ${report.seed}, size ${report.size}

${report.rows} fights. Numbers are multiples of the pilot with no item. Ball held at 22 m/s.

## Chains without an end: ${report.chains.length}
${report.chains.map((chain) => `- ${chain.items.join(" + ")}`).join("\n") || "None found."}

## Builds that never came back: ${report.runaways.length}
${report.runaways.map((r) => `- pilot ${r.pilot}, ${r.id}, ${r.reason}: ${r.parts.join(" + ")}`).join("\n") || "None."}

## Strongest tenth
${head}
${top.map(line).join("\n")}

## Weakest fifth in this fight (what only moves the ball does not show here)
${head}
${bottom.map((row) => line(row) + (row.silent ? " nothing at all" : "")).join("\n")}

## Pairs worth more than their parts
${report.pairs
  .slice(0, 20)
  .map(
    (p) =>
      `- ${p.a} + ${p.b}: ${p.single} one, ${p.crowd} crowd, ${p.lift_crowd} times the product`,
  )
  .join("\n")}

## Without any item
${Math.round(100 * report.unasked)} % of the damage of a pilot who holds nothing is done by the rig that every park fits by itself.

## Reach
${d.offered} items on offer: ${d.any_trigger} answer an event, ${d.status} touch a status, ${d.movement} movement, ${d.cooldown} charges or cooldowns, ${d.kill} kills; ${d.two_or_more} touch two or more; ${d.numbers_only} only change a number.
`;
}

function checkedError() {
  const file = path.join(HOME, "check", "check.json");
  return existsSync(file) ? JSON.parse(readFileSync(file, "utf8")).error_pct : null;
}

export async function main(argv) {
  const options = parseArgs(argv);
  const godot = requireGodotBinary();
  const dir =
    options.out || path.join(HOME, options.check ? "check" : `${options.size}-${options.seed}`);
  mkdirSync(dir, { recursive: true });
  if (options.check) return check(godot, dir, options.jobs);
  const started = Date.now();
  const file = path.join(dir, "catalogue.json");
  await runEngine(godot, dir, "catalogue", [`--catalogue=${file}`]);
  const catalogue = JSON.parse(readFileSync(file, "utf8"));
  const plan = planRows(catalogue, SIZES[options.size], options.seed);
  console.log(`balance-sim: ${plan.length} fights, ${options.jobs} at once`);
  const { rows, runaways } = await playRows(godot, dir, plan, options.jobs, "rows");
  const solo = readSolo(rows, catalogue.items).sort((a, b) => b.power - a.power);
  const chains = rows
    .filter((row) => row.endless && row.id !== "planted")
    .map(({ smallest, opened, control }) => ({ items: smallest, strikes: opened, control }));
  const blind = !rows.find((row) => row.id === "planted")?.endless;
  const report = {
    trunk: gitOptional(["rev-parse", "HEAD"], { cwd: REPO_ROOT })?.trim() ?? "",
    seed: options.seed,
    size: options.size,
    rows: rows.length,
    minutes: round((Date.now() - started) / 60_000, 1),
    chains,
    runaways,
    solo,
    pairs: readPairs(rows, solo).sort((a, b) => b.lift_crowd - a.lift_crowd),
    loadouts: rows
      .filter((row) => row.id.startsWith("loadout|"))
      .map(({ parts, single, crowd, ram, ehp, strikes, pilot }) => ({
        pilot,
        parts,
        single,
        crowd,
        ram,
        ehp,
        strikes,
      })),
    density: density(catalogue.items),
    unasked: round(
      mean(rows.filter((row) => row.id === "bare").map((row) => row.synergy / row.crowd)),
    ),
  };
  writeJsonAtomic(path.join(dir, "report.json"), report);
  writeJsonAtomic(path.join(dir, "player_power.json"), {
    trunk: report.trunk,
    seed: options.seed,
    error_pct: checkedError(),
    rows: readPower(rows, catalogue.pilots),
  });
  writeFileSync(path.join(dir, "report.md"), markdown(report));
  const loose = rows.filter(
    (row) => !Object.values(row).every((v) => typeof v !== "number" || Number.isFinite(v)),
  );
  if (blind)
    console.log(
      "balance-sim: the planted chain was not found, so the hunt for chains proves nothing",
    );
  const mute = silentGuns(rows);
  if (mute.length > 0)
    console.log(
      `balance-sim: the gun of ${mute.join(", ")} never fired, so those numbers are wrong`,
    );
  const failed =
    blind || mute.length > 0 || runaways.length > 0 || chains.length > 0 || loose.length > 0;
  console.log(
    `balance-sim: ${failed ? "FAIL" : "PASS"} ${rows.length} fights in ${report.minutes} min, ${chains.length} endless chains, ${runaways.length} runaway builds, ${loose.length} broken numbers; ${path.join(dir, "report.md")}`,
  );
  return failed ? 1 : 0;
}

if (isMain(import.meta.url)) process.exitCode = await main(process.argv.slice(2));
