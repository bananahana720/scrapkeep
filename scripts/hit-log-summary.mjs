#!/usr/bin/env node
// Sums up hit logs written by the game's --hit-log=<file> option, per fight:
// hits, lowest health, deaths, and how fast the ball was at each hit.
//   node scripts/hit-log-summary.mjs <log.jsonl> [more.jsonl ...] [--json]
import { readFileSync } from "node:fs";
import { basename } from "node:path";
import { pathToFileURL } from "node:url";

// The design calls a mark unfair when too many big hits land above this speed.
export const CRUISE_MPS = 14;

export function parseLog(text) {
  return text
    .split("\n")
    .filter((line) => line.trim() !== "")
    .map((line) => JSON.parse(line));
}

export function summarise(rows) {
  const fights = new Map();
  for (const row of rows) {
    const key = row.place;
    if (!fights.has(key))
      fights.set(key, {
        place: key,
        hits: 0,
        deaths: 0,
        lowest: 1,
        speeds: [],
        sources: {},
      });
    const fight = fights.get(key);
    fight.lowest = Math.min(fight.lowest, row.health);
    if (row.died) {
      fight.deaths += 1;
      continue;
    }
    fight.hits += 1;
    fight.speeds.push(row.speed);
    fight.sources[row.source] = (fight.sources[row.source] ?? 0) + 1;
  }
  return [...fights.values()].map(({ speeds, ...fight }) => {
    const sorted = [...speeds].sort((a, b) => a - b);
    return {
      ...fight,
      medianSpeed: sorted.length ? sorted[Math.floor(sorted.length / 2)] : null,
      fastShare: sorted.length
        ? sorted.filter((v) => v > CRUISE_MPS).length / sorted.length
        : 0,
      speeds: sorted.map((v) => Math.round(v)),
    };
  });
}

export function table(fights) {
  const lines = [
    "place            hits  lowest  deaths  median m/s  over 14 m/s  speed at each hit",
  ];
  for (const f of fights)
    lines.push(
      [
        f.place.padEnd(16),
        String(f.hits).padStart(4),
        `${Math.round(f.lowest * 100)}%`.padStart(7),
        String(f.deaths).padStart(7),
        (f.medianSpeed === null ? "-" : f.medianSpeed.toFixed(1)).padStart(11),
        `${Math.round(f.fastShare * 100)}%`.padStart(12),
        ` ${f.speeds.join(" ")}`,
      ].join(" "),
    );
  return lines.join("\n");
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const args = process.argv.slice(2);
  const files = args.filter((a) => !a.startsWith("--"));
  if (files.length === 0) {
    console.error(
      "usage: node scripts/hit-log-summary.mjs <log.jsonl> [more.jsonl ...] [--json]",
    );
    process.exit(2);
  }
  for (const file of files) {
    const fights = summarise(parseLog(readFileSync(file, "utf8")));
    if (args.includes("--json")) console.log(JSON.stringify({ file, fights }));
    else console.log(`== ${basename(file)}\n${table(fights)}`);
  }
}
