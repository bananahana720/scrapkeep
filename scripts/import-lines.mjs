#!/usr/bin/env node
// Turns the writers' line sheets into the game's line rows.
//
//   node scripts/import-lines.mjs <folder or .tsv> [...] [--without <id,id>] [--starred] [--check] [--out <file>]
//
// A sheet is tab separated with a header row. Columns: id, speaker, moment, line, and any of
// act ("1" or "1,2,3"), needs ("fact", "fact>=3", "fact=value", joined with ";"), follows,
// star ("*"), rests, place (a map id), pilot, thing (what the line points at, see
// thing_rows.gd), family (one line of a family per run), special (one more fact the line needs,
// such as what kind of fight it was), words (ignored, counted here).
//   --without  leave these rows out
//   --starred  take only the rows marked with a star
//   --check    report problems and write nothing
import { readFileSync, readdirSync, statSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { isMain } from "./lib/cli.mjs";

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const CORE = path.join(ROOT, "sketches/core-loop/src/core");
export const ROWS_FILE = path.join(CORE, "line_rows.gd");
const WORD_CAP = 12;
const BANNED = ["!", "\u2014", "\u2013", "...", "\u2026", "\u00b7", "\u2018", "\u2019", "\u201c", "\u201d"];
const MARK = /^((once|near|gap|before|after|lead|not\d+|max\d+|all\d+):)?[a-z0-9_]+$/;
const NEED = /^[a-z][a-z0-9_]*((>=\d+)|(=[A-Za-z0-9_]+))?$/;

// The keys of a `const NAME := {` table in a GDScript file.
function tableKeys(file, name) {
  const source = readFileSync(path.join(CORE, file), "utf8");
  const block = source.split(`const ${name} := {`)[1]?.split("\n}")[0];
  if (!block) throw new Error(`no ${name} table in ${file}`);
  return new Set([...block.matchAll(/"([a-z0-9_]+)":/g)].map((m) => m[1]));
}

export function sheetsIn(target) {
  if (!statSync(target).isDirectory()) return [target];
  return readdirSync(target)
    .filter((name) => name.endsWith(".tsv"))
    .sort()
    .map((name) => path.join(target, name));
}

const list = (cell, by) =>
  cell
    .split(by)
    .map((part) => part.trim())
    .filter(Boolean);

// thing -> the parks it stands in; a thing the moment itself shows has none to give.
function things() {
  const source = readFileSync(path.join(CORE, "thing_rows.gd"), "utf8");
  const table = source.split("const THINGS := {")[1].split("\n}")[0];
  const shown = source.split("const SHOWN_BY_MOMENT := [")[1].split("]")[0];
  const out = new Map(
    [...table.matchAll(/"([a-z_]+)": \{([^}]*)\}/g)].map((m) => [m[1], [...m[2].matchAll(/"(park_[a-z_]+)":/g)].map((p) => p[1])]),
  );
  for (const m of shown.matchAll(/"([a-z0-9_]+)"/g)) out.set(m[1], null);
  return out;
}

// The longest line each moment takes.
function wordLimits() {
  const table = readFileSync(path.join(CORE, "moment_rows.gd"), "utf8").split("const ROWS := {")[1].split("\n}")[0];
  return new Map([...table.matchAll(/^\t"([a-z_]+)": \{[^}]*?"words": (\d+)/gm)].map((m) => [m[1], Number(m[2])]));
}

// The facts and moment details a need may name.
function factNames() {
  const carried = readFileSync(path.join(CORE, "moment_rows.gd"), "utf8").split("const CARRIED := [")[1].split("]")[0];
  return new Set([...tableKeys("run_facts.gd", "NAMES"), ...[...carried.matchAll(/"([a-z_]+)"/g)].map((m) => m[1])]);
}

// -> { rows, problems, skipped }. `sheets` is [{ name, text }].
export function readSheets(sheets, { speakers, moments, facts, stands, limits = new Map(), without = new Set(), starred = false }) {
  const rows = [];
  const problems = [];
  const skipped = [];
  const seen = new Map();
  const gone = new Set(without);
  for (const sheet of sheets) {
    const lines = sheet.text.split(/\r?\n/);
    const head = (lines.shift() ?? "").split("\t").map((cell) => cell.trim());
    const missing = ["id", "speaker", "moment", "line"].filter((column) => !head.includes(column));
    if (missing.length) {
      problems.push(`${sheet.name}: no column ${missing.join(", ")}`);
      continue;
    }
    lines.forEach((raw, index) => {
      if (!raw.trim()) return;
      const cells = raw.split("\t");
      const cell = (column) => (cells[head.indexOf(column)] ?? "").trim();
      const where = `${sheet.name}:${index + 2}`;
      if (starred && cell("star") !== "*") return;
      const [id, speaker, moment, text] = ["id", "speaker", "moment", "line"].map(cell);
      if (id === "id" && speaker === "speaker") return;
      if (without.has(id)) {
        skipped.push(`${where} ${id}: left out by --without`);
        return;
      }
      if (!speakers.has(speaker)) {
        skipped.push(`${where} ${id}: speaker "${speaker}" is not in the game yet`);
        return;
      }
      const bad = [];
      if (!id) bad.push("no id");
      if (seen.has(id)) bad.push(`id already at ${seen.get(id)}`);
      if (!moments.has(moment)) bad.push(`unknown moment "${moment}"`);
      const words = text.split(/\s+/).filter(Boolean).length;
      if (!words) bad.push("no line");
      const cap = limits.get(moment) ?? WORD_CAP;
      if (words > cap) bad.push(`${words} words, ${cap} at most`);
      const sign = BANNED.find((s) => text.includes(s));
      if (sign) bad.push(`has "${sign}"`);
      const needs = [...list(cell("needs"), ";"), ...list(cell("special"), ";")];
      const odd = needs.find((need) => !NEED.test(need));
      if (odd) bad.push(`need "${odd}" is not fact, fact>=3 or fact=value`);
      for (const need of needs) {
        const fact = need.split(/[>=]/)[0];
        if (!facts.has(fact) && !facts.has(fact.replace(/^last_/, ""))) bad.push(`nothing sets "${fact}"`);
      }
      const mark = list(cell("family"), ";").find((m) => !MARK.test(m));
      if (mark) bad.push(`mark "${mark}" is not a kind of mark line_director.gd knows`);
      const thing = cell("thing");
      if (thing && !stands.has(thing)) bad.push(`thing "${thing}" has no row in thing_rows.gd`);
      const act = list(cell("act"), ",").map(Number);
      if (act.some((n) => !Number.isInteger(n) || n < 1 || n > 4)) bad.push(`act "${cell("act")}"`);
      const rests = cell("rests");
      if (rests && !/^\d+$/.test(rests)) bad.push(`rests "${rests}"`);
      if (bad.length) {
        problems.push(`${where} ${id}: ${bad.join("; ")}`);
        return;
      }
      const parks = stands.get(thing);
      const place = cell("place");
      if (parks && (!parks.length || (place && !parks.includes(place)))) {
        skipped.push(`${where} ${id}: no ${thing} ${parks.length ? `in ${place}` : "anywhere yet"}`);
        gone.add(id);
        return;
      }
      seen.set(id, where);
      const row = { id, speaker, moment, text, words };
      if (act.length) row.act = act;
      if (needs.length) row.needs = needs;
      if (rests) row.rests = Number(rests);
      for (const column of ["follows", "place", "pilot", "thing", "family"]) if (cell(column)) row[column] = cell(column);
      rows.push(row);
    });
  }
  // A line that follows one left out could never be heard, so it stays out too.
  for (let left = 0; left < rows.length; ) {
    const row = rows[left];
    if (!gone.has(row.follows)) {
      left++;
      continue;
    }
    skipped.push(`${row.id}: follows "${row.follows}", which is left out`);
    gone.add(row.id);
    rows.splice(left, 1);
    left = 0;
  }
  for (const row of rows)
    if (row.follows && !seen.has(row.follows)) problems.push(`${row.id}: follows "${row.follows}", which no sheet has`);
  rows.sort((a, b) => (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
  return { rows, problems, skipped };
}

function literal(value) {
  if (Array.isArray(value)) return `[${value.map(literal).join(", ")}]`;
  return JSON.stringify(value);
}

export function render(rows) {
  const body = rows.map((row) => {
    const fields = Object.entries(row).map(([key, value]) => `"${key}": ${literal(value)}`);
    return `\t{${fields.join(", ")}},`;
  });
  return `extends RefCounted

# Written by scripts/import-lines.mjs from the writers' sheets. Change a sheet and import again.

const ROWS: Array = [
${body.join("\n")}
]
`;
}

function main(argv) {
  const flags = new Set();
  const targets = [];
  let out = ROWS_FILE;
  const without = new Set();
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--out") out = argv[++i];
    else if (argv[i] === "--without") for (const id of list(argv[++i], ",")) without.add(id);
    else if (argv[i].startsWith("--")) flags.add(argv[i]);
    else targets.push(argv[i]);
  }
  if (!targets.length) {
    console.error("usage: node scripts/import-lines.mjs <folder or .tsv> [...] [--without <ids>] [--starred] [--check] [--out <file>]");
    return 2;
  }
  const sheets = targets.flatMap(sheetsIn).map((file) => ({ name: path.basename(file), text: readFileSync(file, "utf8") }));
  const { rows, problems, skipped } = readSheets(sheets, {
    speakers: new Set([...tableKeys("lore_rows.gd", "SPEAKERS"), ...tableKeys("moment_rows.gd", "VOICES")]),
    moments: tableKeys("moment_rows.gd", "ROWS"),
    facts: factNames(),
    stands: things(),
    limits: wordLimits(),
    without,
    starred: flags.has("--starred"),
  });
  for (const note of skipped) console.log(`skipped ${note}`);
  for (const problem of problems) console.error(problem);
  if (problems.length) {
    console.error(`${problems.length} problem(s), nothing written`);
    return 1;
  }
  if (!flags.has("--check")) writeFileSync(out, render(rows));
  console.log(`${rows.length} lines from ${sheets.length} sheet(s)${flags.has("--check") ? " (checked only)" : ""}`);
  return 0;
}

if (isMain(import.meta.url)) process.exitCode = main(process.argv.slice(2));
