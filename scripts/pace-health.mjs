#!/usr/bin/env node
import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";

const USAGE = `Who would live, with other blows or other mending? Plays recorded runs again on paper.
  Record:  tools/pace_log.gd with --hold-health=1 (the ball never dies, every blow and every mend is written down)
  node scripts/pace-health.mjs <folder with pace-<seed>.ndjson files> [--levers=<file.json>]
  A lever is a set of factors: size (every blow), calm and fight (mending outside and inside big fights), piece (health
  back for a piece knocked off a Warden).`;

const PIECE_SHARE = 0.15;
export const LEVERS = {
  "as recorded": {},
  "calm mending x0.5": { calm: 0.5 },
  "all mending x0.25": { calm: 0.25, fight: 0.5 },
  "no mending by itself": { calm: 0, fight: 0 },
  "piece gives x0.5": { piece: 0.5 },
  "piece gives nothing": { piece: 0 },
  "blows x1.25": { size: 1.25 },
  "blows x1.5": { size: 1.5 },
  "blows x1.75": { size: 1.75 },
  "blows x1.9": { size: 1.9 },
  "blows x2": { size: 2 },
  "blows x2, no blow over 2/3 before armour": { size: 2, cap: 2 / 3 },
  "blows x2.25": { size: 2.25 },
  "blows x2.25, no blow over 2/3 before armour": { size: 2.25, cap: 2 / 3 },
};

const SCRAP_PER_HP = 10;
const RIVETED_SCRAP_PER_HP = 2.5;
const MASS_PER_HEFT = 450;
const SPILL_SHARE = 0.75;

export function readRows(text) {
  return text
    .slice(0, text.lastIndexOf("\n") + 1)
    .split("\n")
    .filter(Boolean)
    .map((line) => JSON.parse(line));
}

export function replay(rows, { calm = 1, fight = 1, piece = 1, size = 1, cap = 0 } = {}) {
  let most = null;
  let hp = null;
  let mass = null;
  let owed = 0;
  const lowest = {};
  for (const row of rows) {
    if (row.max_hp) {
      most = row.max_hp;
      hp ??= most;
    }
    if (row.k === "tick" && row.heft) {
      mass = (row.heft - 1) * MASS_PER_HEFT;
      owed = Math.min(owed, mass);
    }
    if (hp === null) continue;
    if (row.k === "blow") {
      const armoured = row.armoured ?? 0;
      const price = armoured > row.hull * 2 ? RIVETED_SCRAP_PER_HP : SCRAP_PER_HP;
      const whole = row.hull + armoured;
      const grown = cap && whole ? Math.max(1, Math.min(size, (cap * most) / whole)) : size;
      const wanted = armoured * grown;
      const left = mass === null || grown <= 1 ? wanted : Math.max(0, mass - owed) / price;
      const paid = Math.min(wanted, left);
      if (mass !== null) mass = Math.max(0, mass - armoured * price);
      owed += Math.max(0, paid - armoured) * price * (1 - SPILL_SHARE);
      const hull = whole * grown - paid;
      hp = hp >= most - 0.001 && hull >= hp ? 1 : hp - hull;
      if (hp <= 0) return { dead: true, stage: row.stage, t: row.t, by: row, lowest };
    } else if (row.k === "mend") {
      const forPiece = Math.abs(row.amount - PIECE_SHARE * most) < 0.6;
      hp = Math.min(most, hp + row.amount * (forPiece ? piece : 1));
    } else if (row.k === "paid") hp = Math.max(1, hp - row.amount);
    else if (row.k === "tick" && row.mended)
      hp = Math.min(most, hp + row.mended[0] * calm + row.mended[1] * fight);
    lowest[row.stage] = Math.min(lowest[row.stage] ?? 1, hp / most);
  }
  return { dead: false, stage: rows.at(-1).stage, t: rows.at(-1).t, lowest };
}

export function range(wins, runs, z = 1.96) {
  if (runs === 0) return [0, 1];
  const p = wins / runs;
  const d = 1 + (z * z) / runs;
  const middle = p + (z * z) / (2 * runs);
  const half = z * Math.sqrt((p * (1 - p)) / runs + (z * z) / (4 * runs * runs));
  return [Math.max(0, (middle - half) / d), Math.min(1, (middle + half) / d)];
}

export function judge(runs, factors) {
  const ends = runs.map((rows) => replay(rows, factors));
  const count = (key) => {
    const out = {};
    for (const end of ends.filter((e) => e.dead)) out[key(end)] = (out[key(end)] ?? 0) + 1;
    return out;
  };
  const won = ends.filter((e) => !e.dead).length;
  return {
    won,
    runs: runs.length,
    range: range(won, runs.length),
    parks: count((e) => e.stage),
    killers: count((e) => [e.by.source, e.by.attack].filter(Boolean).join(":")),
  };
}

function files(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) return files(full);
    return /^pace-\d+\.ndjson$/.test(entry.name) ? [full] : [];
  });
}

function main(argv) {
  const dir = argv.find((a) => !a.startsWith("--"));
  if (!dir) {
    console.error(USAGE);
    process.exitCode = 2;
    return;
  }
  const given = argv.find((a) => a.startsWith("--levers="));
  const levers = given ? JSON.parse(readFileSync(given.slice(9), "utf8")) : LEVERS;
  const all = files(dir).map((file) => readRows(readFileSync(file, "utf8")));
  const whole = all.filter((rows) => rows.at(-1)?.outcome === "won");
  console.log(
    `${whole.length} whole runs, ${all.length - whole.length} left out (cut off or stuck)`,
  );
  const pct = (x) => `${Math.round(x * 100)} %`;
  const list = (o) =>
    Object.entries(o)
      .map(([k, n]) => `${k}: ${n}`)
      .join(", ");
  console.log(
    "\n| Lever | Won | Range, 95 % | Deaths by park | Last blow |\n|---|---|---|---|---|",
  );
  for (const [name, factors] of Object.entries(levers)) {
    const r = judge(whole, factors);
    console.log(
      `| ${name} | ${r.won} of ${r.runs}, ${pct(r.won / r.runs)} | ${r.range.map(pct).join(" to ")} | ${list(r.parks)} | ${list(r.killers)} |`,
    );
  }
}

if (isMain(import.meta.url)) main(process.argv.slice(2));
