#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { closeSync, fstatSync, mkdirSync, openSync, readdirSync, readSync } from "node:fs";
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
  "licenses/*",
  "assets/music_ace/*",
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
  // quirk: the libraries stand beside the program; librariesMissing asks for them.
  "addons/*/bin/*",
  "addons/terrain_3d/brushes/*",
  "addons/terrain_3d/menu/*.txt",
  "addons/terrain_3d/LICENSE.txt",
  "addons/terrain_3d/plugin.cfg",
  "native/*/bin/*",
  "native/*.cpp",
  "native/*.h",
  "native/*.map",
  "native/*/SConstruct",
  "src/dev/run_telemetry*.gd",
  "src/dev/sandbox_*.gd",
  "src/dev/grounds/*",
];

const MAGIC = "GDPC";

// quirk: an entry's text is read only when asked for, so a pack of 1.5 GB costs no memory.
export function openPack(file) {
  const fd = openSync(file, "r");
  const read = (at, length) => {
    const bytes = Buffer.alloc(length);
    if (readSync(fd, bytes, 0, length, at) !== length) throw new Error(`${file} is cut short`);
    return bytes;
  };
  try {
    const { size } = fstatSync(fd);
    let start = 0;
    if (read(0, 4).toString("latin1") !== MAGIC) {
      const tail = read(size - 12, 12);
      if (tail.toString("latin1", 8) !== MAGIC) throw new Error(`${file} holds no Godot pack`);
      start = size - 12 - Number(tail.readBigUInt64LE(0));
    }
    const head = read(start, 40);
    const format = head.readUInt32LE(4);
    if (format < 3 || format > 4) throw new Error(`${file} has pack format ${format}, not 3 or 4`);
    const base = start + Number(head.readBigUInt64LE(24));
    let at = start + Number(head.readBigUInt64LE(32));
    const count = read(at, 4).readUInt32LE(0);
    at += 4;
    const entries = new Map();
    for (let i = 0; i < count; i++) {
      const length = read(at, 4).readUInt32LE(0);
      const row = read(at + 4, length + 16);
      const name = row.toString("utf8", 0, length).replace(/\0+$/, "");
      entries.set(name.replace(/^res:\/\//, ""), {
        at: base + Number(row.readBigUInt64LE(length)),
        size: Number(row.readBigUInt64LE(length + 8)),
      });
      // quirk: behind the size stand a checksum of 16 bytes and the flags.
      at += 4 + length + 8 + 8 + 16 + 4;
    }
    const text = (name) => {
      const entry = entries.get(name);
      return read(entry.at, entry.size).toString("utf8");
    };
    return { names: new Set(entries.keys()), text, close: () => closeSync(fd) };
  } catch (error) {
    closeSync(fd);
    throw error;
  }
}

export function missingFromPack({ files, names, notShipped = NOT_SHIPPED }) {
  const free = notShipped.map((pattern) => globToRegExp(pattern));
  return files.filter((file) => {
    if (file.endsWith(".import") || free.some((pattern) => pattern.test(file))) return false;
    const held = [file, `${file}.import`, `${file}.remap`, file.replace(/\.gd$/, ".gdc")];
    return !held.some((name) => names.has(name));
  });
}

// quirk: an .import or a .remap in the pack only says where the real file stands, once for each kind of graphics card.
export function emptySigns({ names, text }) {
  return [...names].filter((name) => {
    if (!/\.(import|remap)$/.test(name)) return false;
    const targets = [...text(name).matchAll(/^path(?:\.\w+)?="res:\/\/([^"]+)"/gm)];
    return targets.length > 0 && !targets.some(([, target]) => names.has(target));
  });
}

// quirk: a Mac app keeps its pack in Resources and its libraries in Frameworks, beside the folder of its program.
export function macPack(program) {
  const resources = path.join(path.dirname(program), "../Resources");
  return path.join(
    resources,
    readdirSync(resources).find((name) => name.endsWith(".pck")),
  );
}

function besideProgram(pack) {
  const folder = path.dirname(pack);
  if (path.basename(folder) === "Resources")
    return { system: "macos", beside: readdirSync(path.join(folder, "../Frameworks")) };
  return pack.endsWith(".pck") ? null : { system: "linux", beside: readdirSync(folder) };
}

export function librariesMissing({ names, text }, { system, beside }) {
  return [...names].filter((name) => {
    if (!name.endsWith(".gdextension")) return false;
    const libraries = [
      ...text(name).matchAll(new RegExp(`^${system}\\.[^=]*=\\s*"([^"]+)"`, "gm")),
    ];
    return !libraries.some(([, library]) => beside.includes(path.posix.basename(library)));
  });
}

// quirk: without this file an exported game wraps text only at spaces, not after a hyphen or a dash.
// quirk: no run from the source shows it. project.godot asks for the file with include_text_server_data.
const WORD_BREAKS = "icudt_godot.dat";
export const wordBreaksMissing = (names) => (names.has(WORD_BREAKS) ? [] : [WORD_BREAKS]);

export function probeDifferences(source, pack) {
  const lines = (text) => text.split("\n").filter((line) => line.startsWith("PROBE "));
  const [want, got] = [lines(source), lines(pack)];
  if (want.length === 0) return ["the probe said nothing on the source"];
  const only = (who, own, other) => {
    const held = new Set(other);
    return own.filter((line) => !held.has(line)).map((line) => `only the ${who} has "${line}"`);
  };
  return [...only("source", want, got), ...only("export", got, want)];
}

export function godot(out, name, args, options = {}) {
  const state = path.join(out, `state-${name}`);
  claimState(state);
  const env = godotStateEnv(state, { baseEnv: process.env, linkTemplates: name === "export" });
  const result = spawnSync(requireGodotBinary(), args, {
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
  const opened = openPack(pack);
  const libraries = besideProgram(pack);
  const gone = [
    ...missingFromPack({ files, names: opened.names }),
    ...wordBreaksMissing(opened.names),
    ...emptySigns(opened).map((name) => `what ${name} points to`),
    ...(libraries ? librariesMissing(opened, libraries) : []).map(
      (name) => `the library of ${name}, beside the program`,
    ),
  ];
  opened.close();
  const probe = ["--script", path.join(root, "scripts/export-pack-probe.gd")];
  const source = godot(out, "source", ["--headless", "--path", project, ...probe]);
  const packed = godot(out, "pack", ["--headless", "--main-pack", pack, ...probe], { cwd: out });
  const problems = [
    ...gone.map((file) => `missing from the export: ${file}`),
    ...probeDifferences(source, packed),
  ];
  return { problems, held: opened.names.size, files: files.length };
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
    godot(out, "export", [
      "--headless",
      "--path",
      path.join(REPO_ROOT, SKETCH),
      "--export-pack",
      PRESET,
      pack,
    ]);
  const { problems, held, files } = checkPack(pack, { out });
  for (const problem of problems) console.log(`  ${problem}`);
  console.log(
    `export pack check: ${problems.length ? "FAIL" : "PASS"}, ${problems.length} problems, ${files} project files, ${held} in ${path.relative(REPO_ROOT, pack)}`,
  );
  process.exitCode = problems.length ? 1 : 0;
}

if (isMain(import.meta.url)) main();
