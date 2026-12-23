import { execFileSync } from "node:child_process";
import path from "node:path";
import { zstdDecompressSync } from "node:zlib";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";

export const MOVED_M = 3;
const HELP = `Lists the places a new bake buries or leaves in the air.

  node scripts/park-places.mjs OLD NEW     compare the baked ground of two commits

  --map park_dam     look at one park only (repeatable)

A place is any [x, z] or [x, y, z] the code or the data of NEW names for a park:
mini-boss sites, hideouts, riding lines, layout rows. Props are left out, their
own tests measure them. Exit code 1 if the ground moved by more than ${MOVED_M} m
under at least one place. A line is a question, not always a fault: a layout row
that makes the new ground stands in the list as well.`;

const PROJECT = "sketches/core-loop";
const PARKS = ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"];
const CELL_M = 2;
// The bakes' own outputs name corners and heights, not places.
const BAKED = new Set([
  "bake.json",
  "cliffs.json",
  "graph.json",
  "rubble.json",
  "terrain3d_bake.json",
  "works.json",
  "world_fx.json",
]);
const NUMBER = String.raw`(-?\d+(?:\.\d+)?)`;
const PLACE = new RegExp(
  String.raw`(?:\[|Vector2\(|Vector3\()\s*${NUMBER}\s*,\s*${NUMBER}(?:\s*,\s*${NUMBER})?\s*[\])]`,
  "g",
);
const NO_PLACE = /"(?:size|box|bed|bore|mouth|lip)"\s*:\s*\[?$/;

function git(args, cwd) {
  return execFileSync("git", args, { cwd, maxBuffer: 1 << 28, stdio: ["ignore", "pipe", "pipe"] });
}

// Godot's compressed file: magic, mode, block size, length, the size of every block, the blocks.
export function readGround(file) {
  const block = file.readUInt32LE(8);
  const length = file.readUInt32LE(12);
  const count = Math.floor(length / block) + 1;
  const parts = [];
  let at = 16 + 4 * count;
  for (let i = 0; i < count; i++) {
    const size = file.readUInt32LE(16 + 4 * i);
    if (size > 0) parts.push(zstdDecompressSync(file.subarray(at, at + size)));
    at += size;
  }
  const bytes = Buffer.concat(parts).subarray(0, length);
  const side = Math.round(Math.sqrt(length / 4));
  const half = ((side - 1) * CELL_M) / 2;
  return {
    half,
    height(x, z) {
      const cell = Math.trunc((z + half) / CELL_M) * side + Math.trunc((x + half) / CELL_M);
      return bytes.readFloatLE(cell * 4);
    },
  };
}

function valueEnd(text, from) {
  let depth = 0;
  for (let i = from; i < text.length; i++) {
    if ("[{(".includes(text[i])) depth++;
    else if ("]})".includes(text[i])) {
      depth--;
      if (depth <= 0) return i + 1;
    } else if (text[i] === "," && depth === 0) return i;
  }
  return text.length;
}

function spansOf(name, text, park) {
  if (name.endsWith(`/${park}.json`) || name.includes(`/${park}/`)) return [[0, text.length]];
  const spans = [];
  for (const key of text.matchAll(new RegExp(`"${park}"\\s*:`, "g"))) {
    const from = key.index + key[0].length;
    spans.push([from, valueEnd(text, from)]);
  }
  let start = 0;
  for (const line of text.split("\n")) {
    if (line.includes(park) && !line.includes(`"${park}":`)) spans.push([start, start + line.length]);
    start += line.length + 1;
  }
  return spans;
}

export function movedPlaces({ name, text, park, before, after }) {
  const found = new Map();
  for (const [from, to] of spansOf(name, text, park)) {
    for (const hit of text.slice(from, to).matchAll(PLACE)) {
      const start = from + hit.index;
      const numbers = hit.slice(1).filter((value) => value !== undefined).map(Number);
      const [x, z] = [numbers[0], numbers.at(-1)];
      if (NO_PLACE.test(text.slice(Math.max(0, start - 14), start))) continue;
      if (Math.max(Math.abs(x), Math.abs(z)) >= Math.min(before.half, after.half)) continue;
      const [was, is] = [before.height(x, z), after.height(x, z)];
      if (Math.abs(is - was) <= MOVED_M) continue;
      const line = text.slice(0, start).split("\n").length;
      const row = text.split("\n")[line - 1].trim().slice(0, 80);
      found.set(`${line} ${x} ${z}`, { name, line, x, z, was, is, row });
    }
  }
  return [...found.values()];
}

function filesNaming(park, commit, root) {
  const maps = `${PROJECT}/assets/park/${park}/`;
  let named = "";
  try {
    named = git(["grep", "-l", park, commit, "--", `${PROJECT}/src`], root).toString();
  } catch (error) {
    if (error.status !== 1) throw error;
  }
  const code = named.split("\n").filter(Boolean).map((line) => line.slice(line.indexOf(":") + 1));
  const data = git(["ls-tree", "-r", "--name-only", commit, maps], root).toString().split("\n");
  return [...code, ...data.filter((name) => name.endsWith(".json"))].filter((name) => {
    const base = path.posix.basename(name);
    const otherLayout = /^park_\w+\.json$/.test(base) && base !== `${park}.json`;
    return !name.includes("/props/") && !BAKED.has(base) && !otherLayout;
  });
}

export function comparePark(park, old, now, root = REPO_ROOT) {
  const show = (commit, name) => git(["show", `${commit}:${name}`], root);
  const ground = `${PROJECT}/assets/park/${park}/ground.bin`;
  const [first, second] = [show(old, ground), show(now, ground)];
  if (first.equals(second)) return [];
  const [before, after] = [readGround(first), readGround(second)];
  return filesNaming(park, now, root)
    .flatMap((name) => movedPlaces({ name, text: show(now, name).toString(), park, before, after }))
    .sort((a, b) => b.is - b.was - (a.is - a.was));
}

function main() {
  const { values, positionals } = parseCliArgs(process.argv.slice(2), {
    flags: ["help"],
    multi: ["map"],
    allowPositionals: true,
  });
  if (values.help || positionals.length !== 2) {
    console.log(HELP);
    process.exit(values.help ? 0 : 2);
  }
  const [old, now] = positionals;
  let total = 0;
  for (const park of values.map.length > 0 ? values.map : PARKS) {
    const places = comparePark(park, old, now);
    total += places.length;
    for (const { name, line, x, z, was, is, row } of places) {
      const where = `${name.slice(PROJECT.length + 1)}:${line}`;
      console.log(`  ${was.toFixed(0)} -> ${is.toFixed(0)}  (${x}, ${z})  ${where}  ${row}`);
    }
    console.log(`${park}: ${places.length === 0 ? "nothing moved" : `${places.length} places moved`}`);
  }
  process.exit(total === 0 ? 0 : 1);
}

if (isMain(import.meta.url)) main();
