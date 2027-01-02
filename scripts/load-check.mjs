#!/usr/bin/env node
import { execFile, spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { unknownConstants } from "./asked-names.mjs";
import { lastPushed } from "./commit-identity.mjs";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { gitLines, gitOptional } from "./lib/git.mjs";
import { goneNames, renderGone } from "./gone-names.mjs";
import {
  engineBehind,
  godotStateEnv,
  resolveGodotBinary,
  testGodot,
} from "./lib/godot-runtime.mjs";
import { quietFile, quietUntil } from "./lib/quiet.mjs";
import { CORES, enterQueue, queueTicket } from "./lib/queue.mjs";
import { DEFAULT_SKETCH } from "./import-stamp.mjs";
import { loadInputs, openProofs } from "./lib/load-proofs.mjs";
import { defaultBase } from "./preflight.mjs";

const HELP = `Usage: npm run sketch:load [-- --base <ref>] [--all] [--fresh] [file.gd ...]

Loads every script you changed, then the scripts that use them, and names each one Godot cannot
compile. It needs no import cache. Run it after a merge or a join with --base ORIG_HEAD: it reads
every script that uses a changed one, which takes seconds for a few scripts and minutes after a big
join. The push check runs it on the scripts you push, and there the time limit leaves out only
scripts that name nothing you changed (above 100 changed scripts, any that use one).

An untyped use of a name that was removed loads without a word. So it also names each line that still
uses one, see scripts/gone-names.mjs; the push check runs that for itself.

A script that loaded before is not loaded again while it, everything it names and Godot are the same,
in whichever checkout that was. The line says how many were known.

Ends with 0 when all is read and loads, 1 when a script does not load, 3 when nothing read is broken
but a script that uses a changed one was not read, 4 when this computer is measuring: then no engine
starts and nothing is said about the scripts.

  --base <ref>   check what differs from this commit (default: where your branch left its base)
  --all          load every script, and look for constants no script declares any more; this
                 takes a queue slot and a few minutes; it trusts no earlier check
  --fresh        load every script this run asks for, also those that loaded before
  file.gd ...    check these files (paths from the repository root)`;

const BUDGET_S = 20;
const ALL_BUDGET_S = 900;
const BASE_BUDGET_S = 10;
const STARTUP_S = 9;
const ALONE_BUDGET_S = 45;
const ALONE_AT_ONCE = 3;
const MEMORY_FOR_MORE = 12 * 2 ** 30;
const LARGE_PUSH = 100;
// quirk: the slowest rate a busy computer may read at before a load that must finish is taken for hung,
// quirk: and how long a few scripts that must be read may take.
const SLOWEST_PER_S = 4;
const HUNG_S = 120;
const SLOWEST = 4;
export const NOT_COMPLETE = 3;
export const MEASURING = 4;
// quirk: the time on a file can lag the clock by some milliseconds.
const CLOCK_GRAIN_MS = 20;
const LOADER = "tools/load_check.gd";
// quirk: a proof is good only for the way of loading that made it.
const RULES = [import.meta.filename, path.join(import.meta.dirname, "lib", "load-proofs.mjs")];
const GROUPS = ["src", "tools", "tests"];
const STAND_INS = [
  [/\.(png|webp|jpe?g|svg|exr|hdr|bmp|tga)$/i, "texture.tres"],
  [/\.(glb|gltf|fbx|blend)$/i, "scene.tscn"],
  [/\.(wav|ogg|mp3)$/i, "sound.tres"],
  [/\.(ttf|otf)$/i, "font.tres"],
  [/\.obj$/i, "mesh.tres"],
];
const resource = (type) => `[gd_resource type="${type}" format=3]\n\n[resource]\n`;
const STAND_IN_FILES = {
  "texture.tres": resource("PlaceholderTexture2D"),
  "scene.tscn": '[gd_scene format=3]\n\n[node name="StandIn" type="Node3D"]\n',
  "sound.tres": resource("AudioStreamWAV"),
  "font.tres": resource("FontFile"),
  "mesh.tres": resource("ArrayMesh"),
};

export function listScripts(sketchDir, dir = "") {
  return readdirSync(path.join(sketchDir, dir), { withFileTypes: true }).flatMap((entry) => {
    if (entry.name.startsWith(".")) return [];
    const rel = dir ? `${dir}/${entry.name}` : entry.name;
    if (entry.isDirectory()) return listScripts(sketchDir, rel);
    return entry.name.endsWith(".gd") ? [rel] : [];
  });
}

const standInFor = (name) => STAND_INS.find(([kind]) => kind.test(name))?.[1];

const className = (text) =>
  /^(?:@\w+(?:\([^)]*\))?\s+)*class_name\s+(\w+)/m.exec(text)?.[1] ?? null;

export function scriptsToLoad(sketchDir, changed) {
  const all = listScripts(sketchDir);
  const texts = new Map(all.map((rel) => [rel, readFileSync(path.join(sketchDir, rel), "utf8")]));
  const touched = new Set(changed);
  const names = changed.map((rel) => texts.has(rel) && className(texts.get(rel))).filter(Boolean);
  const named = names.length ? new RegExp(`\\b(${names.join("|")})\\b`) : null;
  const uses = (rel, text) =>
    named?.test(text) ||
    [...text.matchAll(/["']((?:res:\/\/)?[\w./-]+\.gd)["']/g)].some(([, ref]) =>
      touched.has(
        ref.startsWith("res://") ? ref.slice(6) : path.posix.join(path.posix.dirname(rel), ref),
      ),
    );
  const rank = (rel) => {
    const at = GROUPS.indexOf(rel.split("/")[0]);
    return at < 0 ? GROUPS.length : at;
  };
  const first = changed.filter((rel) => texts.has(rel));
  const users = all
    .filter((rel) => !touched.has(rel) && uses(rel, texts.get(rel)))
    .sort((a, b) => rank(a) - rank(b));
  return { first, users, all, texts };
}

const EXTENDS = /^[ \t]*(?:class(?:_name)?\s+\w+\s+)?extends\s+(?:["']([^"']+)["']|(\w+))/gm;
const ALIAS = /const\s+(\w+)\s*:?=\s*preload\(\s*["']([^"']+\.gd)["']/g;

// quirk: an inner class extends too, mostly a script it holds under a constant: class Probe extends Natural.
function parentsOf(rel, text, classes) {
  const at = (ref) =>
    ref.startsWith("res://") ? ref.slice(6) : path.posix.join(path.posix.dirname(rel), ref);
  const held = new Map([...text.matchAll(ALIAS)].map(([, name, ref]) => [name, at(ref)]));
  return [...text.matchAll(EXTENDS)]
    .map(([, ref, name]) => (ref ? at(ref) : (held.get(name) ?? classes.get(name))))
    .filter(Boolean);
}

// quirk: Godot reports a script that cannot be used as a base class only to what it compiles first. Behind
// quirk: another script, and inside a group, the one that extends it loads without a word, yet fails when it is run
// quirk: by itself. So for each changed or newly extending script one that extends it is loaded alone.
export function loadedAlone(texts, changed) {
  const classes = new Map(
    [...texts].flatMap(([rel, text]) => (className(text) ? [[className(text), rel]] : [])),
  );
  const parents = new Map([...texts].map(([rel, text]) => [rel, parentsOf(rel, text, classes)]));
  const extending = new Map();
  for (const [rel, bases] of parents)
    for (const base of bases) extending.set(base, [...(extending.get(base) ?? []), rel]);
  const touched = new Set(changed);
  const bases = [...changed, ...changed.flatMap((rel) => parents.get(rel) ?? [])];
  const rank = (rel) => (touched.has(rel) ? 0 : rel.startsWith("tests/") ? 1 : 2);
  return [
    ...new Set(
      bases.flatMap((base) =>
        (extending.get(base) ?? []).toSorted((a, b) => rank(a) - rank(b)).slice(0, 1),
      ),
    ),
  ];
}

function mirror(from, to) {
  mkdirSync(to, { recursive: true });
  for (const entry of readdirSync(from, { withFileTypes: true })) {
    const source = path.resolve(from, entry.name);
    if (entry.name.startsWith(".") || entry.name.endsWith(".import")) continue;
    if (entry.isDirectory()) {
      mirror(source, path.join(to, entry.name));
      continue;
    }
    const standIn = standInFor(entry.name);
    if (standIn) {
      writeFileSync(
        path.join(to, `${entry.name}.remap`),
        `[remap]\n\npath="res://_stand_in/${standIn}"\n`,
      );
    } else symlinkSync(source, path.join(to, entry.name));
  }
}

export function buildShadow(sketchDir, shadow, texts) {
  mirror(sketchDir, shadow);
  mkdirSync(path.join(shadow, "_stand_in"));
  for (const [name, body] of Object.entries(STAND_IN_FILES)) {
    writeFileSync(path.join(shadow, "_stand_in", name), body);
  }
  const classes = [];
  for (const [rel, text] of texts) {
    const name = className(text);
    if (!name) continue;
    const base = /(?:^|\s)extends\s+([\w."/:]+)/m.exec(text)?.[1] ?? "RefCounted";
    classes.push(
      `{"base": &"${base.replaceAll('"', "")}", "class": &"${name}", "icon": "", "is_abstract": ${/^@abstract/m.test(text)}, "is_tool": ${/^@tool/m.test(text)}, "language": &"GDScript", "path": "res://${rel}"}`,
    );
  }
  mkdirSync(path.join(shadow, ".godot"));
  writeFileSync(
    path.join(shadow, ".godot", "global_script_class_cache.cfg"),
    `list=Array[Dictionary]([${classes.join(", ")}])\n`,
  );
  const extensions = [];
  const find = (dir) => {
    for (const entry of readdirSync(path.join(sketchDir, dir), { withFileTypes: true })) {
      if (entry.isDirectory()) find(`${dir}/${entry.name}`);
      else if (entry.name.endsWith(".gdextension")) extensions.push(`res://${dir}/${entry.name}`);
    }
  };
  for (const dir of ["addons", "native"]) if (existsSync(path.join(sketchDir, dir))) find(dir);
  writeFileSync(path.join(shadow, ".godot", "extension_list.cfg"), `${extensions.join("\n")}\n`);
}

export function readErrors(log) {
  const found = new Map();
  const pattern =
    /SCRIPT ERROR: (?:Parse|Compile) Error: (.*)\n\s+at: [^\n(]*\(res:\/\/([^:)]+):(\d+)\)/g;
  for (const [, message, file, line] of log.matchAll(pattern)) {
    found.set(`${file}:${line}:${message}`, { file, line: Number(line), message });
  }
  const errors = [...found.values()].filter(({ file }) => !file.startsWith("_stand_in/"));
  const follows = /^(Failed to compile depended|Could not (resolve|preload)|Cannot infer the type)/;
  const causes = errors.filter(({ message }) => !follows.test(message));
  return causes.length ? causes : errors;
}

const DECLARED =
  /^([ \t]*)(?:@\w+(?:\([^)\n]*\))?\s+)*(?:static\s+)?(const|var|func|signal|class_name|class|enum|extends)\b[ \t]*([\w."/:]*)/;

const depthOf = (line) =>
  [...line.replace(/"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|#.*$/g, "")].reduce(
    (sum, char) => sum + ("([{".includes(char) ? 1 : ")]}".includes(char) ? -1 : 0),
    0,
  );

// quirk: a signature, an enum or a table may run over many lines; an indented const or var is a local.
function declarations(text) {
  const lines = text.split("\n");
  const found = new Map();
  for (let at = 0; at < lines.length; at += 1) {
    const [, indent, kind, name] = DECLARED.exec(lines[at]) ?? [];
    if (!kind || (indent && (kind === "const" || kind === "var"))) continue;
    const whole = [lines[at].trim()];
    for (let depth = depthOf(lines[at]); depth > 0 && at + 1 < lines.length;) {
      at += 1;
      whole.push(lines[at].trim());
      depth += depthOf(lines[at]);
    }
    const key = kind === "extends" || kind === "class_name" ? `${kind} ${name}` : name;
    found.set(key, `${found.get(key) ?? ""}${whole.join(" ")}\n`);
  }
  return found;
}

// quirk: the names a user can break on: what this change took out or declares differently. A script
// quirk: that is gone, or stands on another base or name, is asked for by its file and class name.
function changedNames(texts, earlier) {
  return earlier.flatMap(([rel, text]) => {
    const now = declarations(texts.get(rel) ?? "");
    const changed = [...declarations(text)].filter(([name, whole]) => now.get(name) !== whole);
    const itself = !texts.has(rel) || changed.some(([name]) => name.includes(" "));
    const own = itself ? [path.posix.basename(rel, ".gd"), className(text) ?? []].flat() : [];
    return changed
      .map(([name]) => name)
      .filter((name) => /^\w+$/.test(name))
      .concat(own);
  });
}

export function atRisk(users, texts, earlier) {
  const names = changedNames(texts, earlier);
  if (!names.length) return [];
  const asks = new RegExp(`\\b(?:${[...new Set(names)].join("|")})\\b`);
  return users.filter((rel) => asks.test(texts.get(rel)));
}

export function atRiskFirst(users, texts, earlier) {
  const risky = new Set(atRisk(users, texts, earlier));
  return [...risky, ...users.filter((rel) => !risky.has(rel))];
}

// quirk: Godot may print what it left behind at exit after the loader's last line.
export function readLoaded(out) {
  return Number([...out.matchAll(/^LOADED (\d+)\s*$/gm)].at(-1)?.[1] ?? 0);
}

// quirk: a busy computer is slower by about its load for each thread; more than four times is not waited for.
export const slowdown = (load, threads) => Math.min(SLOWEST, Math.max(1, load / threads));

// quirk: one start takes up to 1.5 GB, and the desktop ends programs when memory runs out. Only Linux says how much a
// quirk: new program could have; macOS counts just the unused pages.
export const roomForMore = (free, platform = process.platform) =>
  platform !== "linux" || free >= MEMORY_FOR_MORE;

// quirk: when the whole Godot is stopped. With scripts that must be read it only catches a hang.
export function hangGuard(seconds, needed, slower) {
  const reading = needed ? Math.max(seconds, HUNG_S * slower, needed / SLOWEST_PER_S) : seconds;
  return reading + STARTUP_S * slower;
}

class Measuring extends Error {}

function refuseWhileMeasuring(file = quietFile()) {
  const until = quietUntil(file);
  if (!until) return;
  const time = until.toTimeString().slice(0, 5);
  throw new Measuring(
    `load check: NOT RUN, this computer is measuring until ${time}. This is no pass; run it again after that time.`,
  );
}

const godotRun = (binary, args, options) =>
  new Promise((resolve) => {
    execFile(binary, args, options, (error, stdout, stderr) => resolve({ error, stdout, stderr }));
  });

// quirk: `must` scripts are read however long it takes; the time limit cuts only what comes after them.
async function loadScripts({
  work,
  name,
  job = name,
  sketchDir,
  texts,
  earlier,
  plan,
  godot,
  seconds,
  must = 0,
  slower = 1,
}) {
  const shadow = path.join(work, name);
  if (!existsSync(shadow)) {
    buildShadow(sketchDir, shadow, texts);
    for (const [rel, text] of earlier ?? []) {
      rmSync(path.join(shadow, rel), { force: true });
      mkdirSync(path.dirname(path.join(shadow, rel)), { recursive: true });
      writeFileSync(path.join(shadow, rel), text);
    }
  }
  const list = path.join(work, `${job}.txt`);
  const steps = plan((scripts, group) => {
    writeFileSync(
      path.join(shadow, "_stand_in", `${group}.gd`),
      scripts.map((rel, i) => `const S${i} = preload("res://${rel}")\n`).join(""),
    );
    return `res://_stand_in/${group}.gd`;
  });
  writeFileSync(list, steps.map((step) => step.load).join("\n"));
  let held = 0;
  let needed = 0;
  for (; needed < must && held < steps.length; held += 1) needed += steps[held].scripts;
  const engine = testGodot(godot);
  const ran = await godotRun(
    engine.binary,
    ["--headless", "--audio-driver", "Dummy", "--path", shadow, "-s", `res://${LOADER}`].concat([
      "--",
      String(held),
      list,
      String(seconds),
    ]),
    {
      encoding: "utf8",
      env: godotStateEnv(path.join(work, `state-${job}`), {
        baseEnv: { ...process.env, ...engine.env },
      }),
      timeout: Math.ceil(hangGuard(seconds, needed, slower) * 1000),
      maxBuffer: 256 * 1024 * 1024,
    },
  );
  const done = readLoaded(ran.stdout);
  if (typeof ran.error?.code === "string")
    throw new Error(`Godot did not start: ${ran.error.message}`);
  if (ran.error && !ran.error.killed) {
    const tail = ran.stderr.trim().split("\n").slice(-5).join("\n");
    throw new Error(
      `Godot ended with ${ran.error.code ?? ran.error.signal} while loading:\n${tail}`,
    );
  }
  return {
    errors: readErrors(ran.stderr),
    // quirk: readErrors leaves out what only the group itself says; for a proof that is already too much.
    clean: !ran.error && !/(?:Parse|Compile) Error:|Failed to load script/.test(ran.stderr),
    loaded: steps.slice(0, done).reduce((sum, step) => sum + step.scripts, 0),
  };
}

export function textsAt(root, base, files, sketch = DEFAULT_SKETCH) {
  if (!files.length) return [];
  const specs = files.map((rel) => `${base}:${sketch}/${rel}`);
  const ran = spawnSync("git", ["cat-file", "--batch"], {
    cwd: root,
    input: `${specs.join("\n")}\n`,
    encoding: null,
    maxBuffer: 256 * 1024 * 1024,
  });
  if (ran.error || ran.status !== 0 || !Buffer.isBuffer(ran.stdout)) return [];
  const buf = ran.stdout;
  const out = [];
  let off = 0;
  for (let i = 0; i < files.length && off < buf.length; i += 1) {
    const nl = buf.indexOf(10, off);
    if (nl < 0) break;
    const header = buf.subarray(off, nl).toString("utf8");
    off = nl + 1;
    if (header.endsWith(" missing") || header.endsWith(" ambiguous")) continue;
    const parts = header.split(" ");
    const type = parts[1];
    const size = Number(parts[2]);
    if (!Number.isFinite(size) || size < 0 || off + size > buf.length) break;
    if (type === "blob") out.push([files[i], buf.subarray(off, off + size).toString("utf8")]);
    off += size + 1;
  }
  return out;
}

const key = ({ file, line, message }) => `${file}:${line}:${message}`;
const same = (a, b) => key(a) === key(b);

// quirk: a script nobody here touched may have been broken already; it is loaded once more with
// quirk: the touched files as they were at the base, and only what is new stops the run.
async function sortOut(errors, touched, reload) {
  const others = [...new Set(errors.map(({ file }) => file))].filter((file) => !touched.has(file));
  if (!others.length) return { errors, already: [] };
  const before = new Set((await reload(others)).map(key));
  const old = (error) => !touched.has(error.file) && before.has(key(error));
  return { errors: errors.filter((error) => !old(error)), already: errors.filter(old) };
}

export async function loadCheck(
  root,
  {
    changed,
    all = false,
    base,
    push = false,
    planned = () => {},
    sketch = DEFAULT_SKETCH,
    godot = resolveGodotBinary(),
    budget,
    load = os.loadavg()[0],
    threads = os.availableParallelism(),
    room = () => roomForMore(os.freemem()),
    quiet = quietFile(),
    proofs = null,
    fresh = false,
  },
) {
  const begun = Date.now();
  const slower = slowdown(load, threads);
  const sketchDir = path.join(root, sketch);
  const { first, users, all: every, texts } = scriptsToLoad(sketchDir, changed);
  // quirk: the loader stays as it is now; its old self would read other arguments.
  const old = changed.filter((rel) => rel !== LOADER);
  const earlier = base && !all ? textsAt(root, base, old, sketch) : [];
  const risky = all ? [] : atRisk(users, texts, earlier);
  const riskySet = new Set(risky);
  const list = all
    ? [...first, ...every.filter((rel) => !first.includes(rel) && rel !== LOADER)]
    : [...first, ...riskySet, ...users.filter((rel) => !riskySet.has(rel))];
  // quirk: what the time limit may not cut: the changed scripts, always. After a merge also every script
  // quirk: that uses one; a push of a few scripts, those that name something the change declares.
  let must = first.length;
  if (!all && !push) must = list.length;
  else if (!all && first.length <= LARGE_PUSH) must += risky.length;
  if (!list.length) return { errors: [], already: [], planned: 0, loaded: 0, changed: 0 };
  const read = () =>
    loadInputs(sketchDir, texts, {
      engine: engineBehind(testGodot(godot).binary),
      classOf: className,
      standIn: standInFor,
      rules: [LOADER, ...RULES].map((file) =>
        readFileSync(file === LOADER ? path.join(sketchDir, file) : file, "utf8"),
      ),
    });
  // quirk: whatever goes wrong with the proofs, the scripts are loaded as if there were none.
  const orElse = (instead, work) => {
    try {
      return work();
    } catch {
      return instead;
    }
  };
  const inputs = proofs ? orElse(null, read) : null;
  // quirk: the key is worked out before the engine starts, also when no proof counts: only a file that was read by then
  // quirk: can be seen to change during the run.
  const known = (kind, rel) => {
    const proof = orElse(null, () => inputs?.key(kind, rel));
    return Boolean(proof) && !all && !fresh && orElse(false, () => proofs.has(proof));
  };
  const prove = (kind, scripts) =>
    orElse(null, () => {
      if (!inputs?.unchangedSince(begun - CLOCK_GRAIN_MS)) return;
      proofs.add(scripts.map((rel) => inputs.key(kind, rel)).filter(Boolean));
    });
  // quirk: a script that cannot be used as a preload prints no error in a group, only when it is loaded by itself. So
  // quirk: what a group proved never stands in for a changed script.
  const changedOnes = new Set(first);
  const unknown = list.filter(
    (rel) => !known("own", rel) && (changedOnes.has(rel) || !known("group", rel)),
  );
  const alone = loadedAlone(texts, changed).filter((rel) => !known("alone", rel));
  const news = first.filter((rel) => unknown.includes(rel));
  must = list.slice(0, must).filter((rel) => unknown.includes(rel)).length;
  const knownCount = list.length - unknown.length;
  if (!unknown.length && !alone.length) {
    const count = list.length;
    return {
      errors: [],
      already: [],
      planned: count,
      loaded: count,
      changed: first.length,
      known: count,
    };
  }
  planned(unknown.length);
  const scratch = path.join(root, "artifacts", "local", "load-check");
  mkdirSync(scratch, { recursive: true });
  const work = mkdtempSync(path.join(scratch, "run-"));
  try {
    const rest = unknown.slice(news.length);
    // quirk: small groups lose less when time runs out, large ones are read about twice as fast.
    const size = all || !push ? 100 : 25;
    // quirk: each separate load re-reads the tree behind it, so scripts are loaded in groups.
    // quirk: a script that fails as a preload prints no error of its own; loading it again does.
    const each = (rel) => ({ load: `res://${rel}`, scripts: 1 });
    const grouped = (bundle) => {
      const steps = news.length
        ? [{ load: bundle(news, "changed"), scripts: 0 }, ...news.map(each)]
        : [];
      for (let at = 0; at < rest.length; at += size) {
        const group = rest.slice(at, at + size);
        steps.push({ load: bundle(group, `users_${at}`), scripts: group.length });
      }
      return steps;
    };
    const seconds =
      budget ?? (all ? ALL_BUDGET_S : (BUDGET_S + Math.ceil(news.length / 4)) * slower);
    // quirk: a measurement may begin while this check waits or between two of its engine starts.
    const run = (name, more) => {
      refuseWhileMeasuring(quiet);
      return loadScripts({ work, sketchDir, texts, godot, seconds, slower, name, ...more });
    };
    const now = unknown.length
      ? await run("project", { plan: grouped, must })
      : { errors: [], loaded: 0, clean: true };
    const limit = budget ?? (all || !push ? ALL_BUDGET_S : ALONE_BUDGET_S * slower);
    const until = performance.now() + limit * 1000;
    const waiting = [...alone.entries()];
    const found = [];
    const startNext = async (_, lane) => {
      while (waiting.length) {
        if (lane > 0 && !room()) return;
        const [at, rel] = waiting.shift();
        if (performance.now() > until && !changed.includes(rel)) continue;
        found[at] = await run("project", {
          job: `alone-${at}`,
          plan: () => [each(rel)],
          seconds: BASE_BUDGET_S * slower,
          must: 1,
        });
      }
    };
    await Promise.all(Array.from({ length: ALONE_AT_ONCE }, startNext));
    prove(
      "alone",
      alone.filter((_, at) => found[at]?.loaded && found[at].clean),
    );
    const notAlone = alone.filter((_, at) => !found[at]?.loaded).length;
    if (now.clean && alone.every((_, at) => found[at]?.loaded && found[at].clean)) {
      prove("own", news.slice(0, now.loaded));
      prove("group", unknown.slice(news.length, now.loaded));
    }
    for (const error of found.flatMap((one) => one?.errors ?? []))
      if (!now.errors.some((seen) => same(seen, error))) now.errors.push(error);
    const sorted =
      base && !all
        ? await sortOut(
            now.errors,
            new Set(changed),
            // quirk: a file this second look does not reach counts as newly broken.
            async (others) =>
              (
                await run("base", {
                  earlier,
                  plan: () => others.map(each),
                  seconds: BASE_BUDGET_S * slower,
                  must: others.length,
                })
              ).errors,
          )
        : { errors: now.errors, already: [] };
    return {
      errors: [...sorted.errors, ...(all ? unknownConstants(texts) : [])],
      already: sorted.already,
      planned: list.length,
      // quirk: as long as a changed script is unread, what is known of the others must not hide it.
      loaded:
        now.loaded < news.length
          ? first.length - news.length + now.loaded
          : knownCount + now.loaded,
      changed: first.length,
      known: knownCount,
      all,
      notAlone,
      load,
      slower,
    };
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
}

const at = ({ file, line, message }, sketch) => `${sketch}/${file}:${line}  ${message}`;

export function writeErrors(root, errors, sketch = DEFAULT_SKETCH) {
  const file = path.join(root, "artifacts", "local", "load-check", "errors.txt");
  mkdirSync(path.dirname(file), { recursive: true });
  writeFileSync(file, `${errors.map((error) => at(error, sketch)).join("\n")}\n`);
  return file;
}

function perFile(errors, sketch) {
  return [...Map.groupBy(errors, ({ file }) => file).values()].map(
    ([first, ...rest]) => `  ${at(first, sketch)}${rest.length ? `  (+${rest.length} more)` : ""}`,
  );
}

// quirk: a long direct run holds a place the queue counts as a game started around it.
export function queueHint(count, base, options) {
  if (count <= LARGE_PUSH) return null;
  const job = { cores: CORES.headless, kind: "headless", label: "load" };
  if (!queueTicket(job, options)) return null;
  return `load check: ${count} scripts to load, which takes minutes; a run this size belongs in the queue: cpuq --cores ${job.cores} --name load -- npm run sketch:load -- --base ${base}`;
}

export const notReached = (count) =>
  `load check: ${count} scripts NOT reached in the time there is; npm run sketch:load -- --all reads them all`;

export function render(
  {
    errors,
    already = [],
    planned,
    loaded,
    changed,
    all,
    notAlone = 0,
    load,
    slower = 1,
    known = 0,
  },
  seconds,
  { sketch = DEFAULT_SKETCH, list } = {},
) {
  const lines = perFile(errors, sketch);
  const busy =
    slower > 1 ? ` at load ${load.toFixed(0)}, time limits ${slower.toFixed(1)} times as long` : "";
  const took = `(${seconds.toFixed(1)} s${busy})`;
  const unread = all && loaded < planned ? planned - loaded : 0;
  if (errors.length) {
    lines.unshift("load check: a game with these scripts does not start or breaks on the way:");
    if (list) lines.push(`Every error: ${list}`);
    if (unread) lines.push(`Time ran out, so ${unread} scripts were not read.`);
    lines.push(`Repair them, then run npm run sketch:load ${took}`);
  } else if (loaded < changed) {
    lines.push(
      `load check: time ran out after ${loaded} of ${changed} changed scripts; run npm run sketch:load -- --all ${took}`,
    );
  } else if (!loaded && planned) {
    lines.push(`load check: time ran out before any of ${planned} scripts was read ${took}`);
  } else if (unread) {
    lines.push(`load check: time ran out with ${unread} scripts not read ${took}`);
  } else {
    if (planned > loaded || notAlone) {
      const count = planned - loaded || notAlone;
      lines.push(
        `load check: NOT COMPLETE, ${count} scripts NOT reached that use a changed one; run npm run sketch:load -- --all`,
      );
    }
    const before = known ? `, ${known} of them known from an earlier check of the same files` : "";
    lines.push(
      `load check: ${changed} changed and ${Math.max(loaded - changed, 0)} using them load ${took}${before}`,
    );
  }
  if (already.length) {
    const files = new Set(already.map(({ file }) => file));
    lines.push(
      `load check: ${files.size} other scripts were broken before this change and do not stop it:`,
      ...perFile(already, sketch),
    );
  }
  if (notAlone) {
    lines.push(
      `load check: ${notAlone} scripts that others extend were NOT checked on their own in the time there is`,
    );
  }
  if (!all && planned > loaded) lines.push(notReached(planned - loaded));
  return lines.join("\n");
}

export function exitCode({ errors, planned, loaded, changed, all, notAlone }) {
  if (errors.length || loaded < (all ? planned : changed) || (planned && !loaded)) return 1;
  return planned > loaded || notAlone ? NOT_COMPLETE : 0;
}

export const passed = (result) => exitCode(result) === 0;

export function changedSince(root, base, sketch = DEFAULT_SKETCH) {
  return [
    ...gitLines(["diff", "--no-renames", "--name-only", base, "--", sketch], { cwd: root }),
    ...gitLines(["ls-files", "--others", "--exclude-standard", "--", sketch], { cwd: root }),
  ];
}

async function main() {
  const { values, positionals } = parseCliArgs(process.argv.slice(2), {
    flags: ["help", "all", "fresh"],
    values: ["base"],
    allowPositionals: true,
  });
  if (values.help) return console.log(HELP);
  refuseWhileMeasuring();
  if (values.all) await enterQueue({ cores: CORES.headless, kind: "headless", label: "load" });
  const started = performance.now();
  const root = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() }) ?? REPO_ROOT;
  let files = positionals;
  // quirk: the push hook names files and no base, so what was there before is the last pushed commit.
  const base =
    values.base ??
    (files.length
      ? lastPushed("HEAD", { cwd: root })
      : gitOptional(["merge-base", defaultBase(root), "HEAD"], { cwd: root }));
  if (!files.length) {
    if (!base) throw new Error("no common commit with a base; name one with --base <ref>");
    files = changedSince(root, base);
  }
  // quirk: the push hook names files and runs this check for itself, a merge without a script of its own too.
  const gone = !positionals.length && !values.all && base ? goneNames(root, { base }) : [];
  if (gone.length) {
    console.log(renderGone(gone));
    process.exitCode = 1;
  }
  const prefix = `${DEFAULT_SKETCH}/`;
  const changed = [...new Set(files)]
    .filter((file) => file.startsWith(prefix) && file.endsWith(".gd"))
    .map((file) => file.slice(prefix.length));
  if (!changed.length && !values.all) return console.log("load check: no script changed");
  const godot = resolveGodotBinary();
  if (path.isAbsolute(godot) && !existsSync(godot)) {
    return console.log("load check: NOT RUN, there is no Godot here (set GODOT_BIN)");
  }
  const push = positionals.length > 0;
  const planned = (count) => {
    if (push || values.all) return;
    const hint = queueHint(count, gitOptional(["rev-parse", "--short=10", base], { cwd: root }));
    if (hint) console.log(hint);
  };
  const result = await loadCheck(root, {
    changed,
    all: values.all,
    fresh: values.fresh,
    base,
    push,
    godot,
    planned,
    proofs: openProofs(path.join(path.dirname(quietFile()), "load-proofs")),
  });
  const list = result.errors.length ? writeErrors(root, result.errors) : undefined;
  console.log(render(result, (performance.now() - started) / 1000, { list }));
  process.exitCode = exitCode(result) || (gone.length ? 1 : 0);
}

if (isMain(import.meta.url)) {
  try {
    await main();
  } catch (error) {
    if (!(error instanceof Measuring)) throw error;
    console.error(error.message);
    process.exitCode = MEASURING;
  }
}
