#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { closeSync, fstatSync, mkdirSync, openSync, readFileSync, readSync } from "node:fs";
import path from "node:path";
import { isMain, parseCliArgs, REPO_ROOT } from "./lib/cli.mjs";
import { globToRegExp } from "./lib/fs-walk.mjs";
import { gitExec } from "./lib/git.mjs";
import { godotStateEnv, requireGodotBinary } from "./lib/godot-runtime.mjs";
import { claimState, settleState } from "./lib/run-state.mjs";

const HELP = `Does an exported game hold every file it needs, and does it read its sounds like the source?

  node scripts/export-pack-check.mjs                 packs the shipped preset first (about 2 minutes after an import)
  node scripts/export-pack-check.mjs --pack=<file>   looks at a built program or a .pck

Everything stays under artifacts/local/. Ends with 1 and a list when something is missing or differs.`;

const SKETCH = "sketches/core-loop";
const PRESET = "Linux x64";

// quirk: what an export may lack. It does not follow the preset's exclude_filter, so a filter that takes too much is seen.
export const NOT_SHIPPED = [
  "tests/*",
  "tools/*",
  "design-*",
  "perf-lab/*",
  "formal/*",
  "native/*",
  "addons/*",
  "assets/music_ace/*",
  "licenses/*",
  "NOTICE",
  "project.godot",
  "export_presets.cfg",
  "*.uid",
  "*.gitignore",
  "*.gdignore",
  "*.LICENSE.txt",
  "*.PROVENANCE.txt",
  "*.recipe.py",
  // quirk: the export gets one file for each of its materials (scripts/lib/split-materials.mjs).
  "assets/generated/code_materials.tres",
  "src/dev/*",
];

const MAGIC = "GDPC";

export function packNames(file) {
  const fd = openSync(file, "r");
  try {
    const { size } = fstatSync(fd);
    const read = (at, length) => {
      const bytes = Buffer.alloc(length);
      if (readSync(fd, bytes, 0, length, at) !== length) throw new Error(`${file} is cut short`);
      return bytes;
    };
    let start = 0;
    if (read(0, 4).toString("latin1") !== MAGIC) {
      const tail = read(size - 12, 12);
      if (tail.toString("latin1", 8) !== MAGIC) throw new Error(`${file} holds no Godot pack`);
      start = size - 12 - Number(tail.readBigUInt64LE(0));
    }
    const head = read(start, 40);
    const format = head.readUInt32LE(4);
    if (format < 3 || format > 4) throw new Error(`${file} has pack format ${format}, not 3 or 4`);
    let at = start + Number(head.readBigUInt64LE(32));
    const count = read(at, 4).readUInt32LE(0);
    at += 4;
    const names = new Set();
    for (let i = 0; i < count; i++) {
      const length = read(at, 4).readUInt32LE(0);
      const name = read(at + 4, length)
        .toString("utf8")
        .replace(/\0+$/, "");
      names.add(name.replace(/^res:\/\//, ""));
      // quirk: behind the name stand offset, size, checksum and flags.
      at += 4 + length + 8 + 8 + 16 + 4;
    }
    return names;
  } finally {
    closeSync(fd);
  }
}

export function importedCopies(importText) {
  const list = /^dest_files=\[(.*)\]$/m.exec(importText)?.[1] ?? "";
  return [...list.matchAll(/"res:\/\/([^"]+)"/g)].map((match) => match[1]);
}

export function missingFromPack({ files, names, readImport, notShipped = NOT_SHIPPED }) {
  const free = notShipped.map((pattern) => globToRegExp(pattern));
  const missing = [];
  for (const file of files) {
    if (free.some((pattern) => pattern.test(file))) continue;
    if (file.endsWith(".import")) {
      const copies = importedCopies(readImport(file));
      if (copies.length > 0 && !copies.some((copy) => names.has(copy)))
        missing.push(`${file.slice(0, -".import".length)} (its imported copy)`);
      continue;
    }
    const held = [file, `${file}.import`, `${file}.remap`, file.replace(/\.gd$/, ".gdc")];
    if (!held.some((name) => names.has(name))) missing.push(file);
  }
  return missing;
}

export function probeDifferences(source, pack) {
  const lines = (text) => text.split("\n").filter((line) => line.startsWith("PROBE "));
  const [want, got] = [lines(source), new Set(lines(pack))];
  if (want.length === 0) return ["the probe said nothing on the source"];
  return want.filter((line) => !got.has(line)).map((line) => `only the source has "${line}"`);
}

function godot(out, name, args, options = {}) {
  const state = path.join(out, `state-${name}`);
  claimState(state);
  const env = godotStateEnv(state, { baseEnv: process.env, linkTemplates: name === "export" });
  const result = spawnSync(requireGodotBinary(), ["--headless", ...args], {
    encoding: "utf8",
    maxBuffer: 256 * 1024 * 1024,
    timeout: 600_000,
    env,
    ...options,
  });
  const text = (result.stdout ?? "") + (result.stderr ?? "");
  settleState(state, { ok: result.status === 0, text });
  if (result.status !== 0)
    throw new Error(`${name} ended with ${result.status}\n${text.slice(-2000)}`);
  return text;
}

export function checkPack(pack, { root = REPO_ROOT, out }) {
  const project = path.join(root, SKETCH);
  const files = gitExec(["ls-files", "-z"], { cwd: project }).split("\0").filter(Boolean);
  const names = packNames(pack);
  const readImport = (file) => readFileSync(path.join(project, file), "utf8");
  const missing = missingFromPack({ files, names, readImport });
  const probe = ["--script", path.join(root, "scripts/export-pack-probe.gd")];
  const source = godot(out, "source", ["--path", project, ...probe]);
  const packed = godot(out, "pack", ["--main-pack", pack, ...probe], { cwd: out });
  const problems = [
    ...missing.map((file) => `missing from the export: ${file}`),
    ...probeDifferences(source, packed),
  ];
  return { problems, held: names.size, files: files.length };
}

function main() {
  const { values: args } = parseCliArgs(process.argv.slice(2), {
    flags: ["help"],
    values: ["pack"],
  });
  if (args.help) return console.log(HELP);
  const stamp = new Date().toISOString().replace(/[-:]/g, "").replace(/\..*/, "");
  const out = path.join(REPO_ROOT, "artifacts/local/export-pack-check", stamp);
  mkdirSync(out, { recursive: true });
  const pack = args.pack ? path.resolve(args.pack) : path.join(out, "game.pck");
  if (!args.pack)
    godot(out, "export", ["--path", path.join(REPO_ROOT, SKETCH), "--export-pack", PRESET, pack]);
  const { problems, held, files } = checkPack(pack, { out });
  for (const problem of problems) console.log(`  ${problem}`);
  console.log(
    `export pack check: ${problems.length ? "FAIL" : "PASS"}, ${problems.length} problems, ${files} project files, ${held} in ${path.relative(REPO_ROOT, pack)}`,
  );
  process.exitCode = problems.length ? 1 : 0;
}

if (isMain(import.meta.url)) main();
