#!/usr/bin/env node
import { existsSync, readdirSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";
import { attackers, ending, load, lows } from "./danger-table.mjs";

const usage = `Usage: node scripts/danger-compare.mjs <label>=<results folder> <label>=<results folder> [...]
Puts the same part of danger-world.mjs, measured at several settings, side by side. Only runs that are in
every folder count, so each column rests on the same bots and seeds.`;

const median = (values) => {
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
};

export function side(sets) {
  const shared = Object.keys(sets[0].runs).filter((name) => sets.every((s) => s.runs[name]));
  const stuck = shared.filter((name) => sets.some((s) => ending(s.runs[name]).how === "stuck"));
  const cut = shared.filter((name) => sets.some((s) => !s.runs[name].some((r) => r.row === "end")));
  const names = shared.filter((name) => !stuck.includes(name) && !cut.includes(name));
  if (!names.length) return "no run is in every folder";
  const places = [...new Set(sets[0].runs[names[0]].map((r) => r.place))].filter(Boolean);
  const out = [`same ${names.length} runs in each column: ${names.join(", ")}`];
  if (stuck.length) out.push(`left out as stuck: ${stuck.join(", ")}`);
  if (cut.length) out.push(`left out, no complete result: ${cut.join(", ")}`);
  for (const place of places) {
    const columns = sets.map(({ runs }) => {
      const here = names.map((name) => runs[name]).filter((rows) => lows(rows)[place]);
      if (!here.length) return ["-", "-", "-", "-", "-", "-", "-"];
      const seen = attackers(here.map((rows) => rows.filter((r) => r.place === place)));
      const per = (key) => (seen.reduce((n, a) => n + a[key], 0) / here.length).toFixed(1);
      const low = here.map((rows) => Math.round(lows(rows)[place].low * 100));
      return [
        `${here.length}`,
        `${median(low)}`,
        `${Math.min(...low)}`,
        `${here.filter((rows) => lows(rows)[place].deaths).length}`,
        per("health"),
        per("found"),
        per("cost"),
      ];
    });
    const labels = [
      "runs that got there",
      "lowest health %, median",
      "lowest health %, worst",
      "runs that died",
      "health lost per run",
      "blows that found the ball, per run",
      "blows that cost health, per run",
    ];
    out.push("", [place.padEnd(36), ...sets.map((s) => s.label.padStart(10))].join(""));
    labels.forEach((label, i) =>
      out.push([label.padEnd(36), ...columns.map((c) => c[i].padStart(10))].join("")),
    );
    const how = sets.map(({ runs }) =>
      names.filter((name) => ending(runs[name]).how === "bot's time limit").join(" "),
    );
    how.forEach((list, i) => list && out.push(`${sets[i].label}: at the time limit: ${list}`));
  }
  return out.join("\n");
}

function read(argument) {
  const at = argument.indexOf("=");
  const [label, folder] = [argument.slice(0, at), path.resolve(argument.slice(at + 1))];
  if (at < 1 || !existsSync(folder)) throw new Error(usage);
  const runs = Object.fromEntries(
    readdirSync(folder)
      .filter((name) => existsSync(path.join(folder, name, "arc.ndjson")))
      .map((name) => [name, load(path.join(folder, name))]),
  );
  return { label, runs };
}

if (isMain(import.meta.url))
  try {
    const args = process.argv.slice(2);
    if (args.length < 2) throw new Error(usage);
    console.log(side(args.map(read)));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
