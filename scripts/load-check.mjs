#!/usr/bin/env node
import { spawnSync } from "node:child_process";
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
import path from "node:path";
import { unknownConstants } from "./asked-names.mjs";
import { lastPushed } from "./commit-identity.mjs";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { gitLines, gitOptional } from "./lib/git.mjs";
import { godotStateEnv, resolveGodotBinary } from "./lib/godot-runtime.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";
import { DEFAULT_SKETCH } from "./import-stamp.mjs";
import { defaultBase } from "./preflight.mjs";

const HELP = `Usage: npm run sketch:load [-- --base <ref>] [--all] [file.gd ...]

Loads every script you changed, then the scripts that use them, and names each one Godot cannot
compile. It needs no import cache and takes under 30 seconds. Run it after a merge or a join with
--base ORIG_HEAD. The push check runs it on the scripts you push.

  --base <ref>   check what differs from this commit (default: where your branch left its base)
  --all          load every script, and look for constants no script declares any more; this
                 takes a queue slot and a few minutes
  file.gd ...    check these files (paths from the repository root)`;

const BUDGET_S = 20;
const ALL_BUDGET_S = 900;
const BASE_BUDGET_S = 10;
const STARTUP_S = 9;
const ALONE_BUDGET_S = 45;
const LOADER = "tools/load_check.gd";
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
    const standIn = STAND_INS.find(([kind]) => kind.test(entry.name))?.[1];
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
  /^[ \t]*(?:@\w+(?:\([^)\n]*\))?\s+)*(?:static\s+)?(?:const|var|func|signal|class_name)\s+(\w+).*$/gm;
const declarations = (text) =>
  new Map([...text.matchAll(DECLARED)].map((match) => [match[1], match[0].trim()]));

// quirk: time can run out before the last user, so the users that can break are loaded first: those
// quirk: that ask for a name this change took out or declares differently.
export function atRiskFirst(users, texts, earlier) {
  const names = earlier.flatMap(([rel, text]) => {
    const now = declarations(texts.get(rel) ?? "");
    const gone = texts.has(rel) ? [] : [path.posix.basename(rel, ".gd")];
    return [...declarations(text)]
      .filter(([name, line]) => now.get(name) !== line)
      .map(([name]) => name)
      .concat(gone);
  });
  if (!names.length) return users;
  const asks = new RegExp(`\\b(?:${[...new Set(names)].join("|")})\\b`);
  const risky = new Set(users.filter((rel) => asks.test(texts.get(rel))));
  return [...risky, ...users.filter((rel) => !risky.has(rel))];
}

// quirk: Godot may print what it left behind at exit after the loader's last line.
export function readLoaded(out) {
  return Number([...out.matchAll(/^LOADED (\d+)\s*$/gm)].at(-1)?.[1] ?? 0);
}

function loadScripts({ work, name, sketchDir, texts, earlier, plan, godot, seconds }) {
  const shadow = path.join(work, name);
  if (!existsSync(shadow)) {
    buildShadow(sketchDir, shadow, texts);
    for (const [rel, text] of earlier ?? []) {
      rmSync(path.join(shadow, rel), { force: true });
      mkdirSync(path.dirname(path.join(shadow, rel)), { recursive: true });
      writeFileSync(path.join(shadow, rel), text);
    }
  }
  const list = path.join(work, `${name}.txt`);
  const steps = plan((scripts, group) => {
    writeFileSync(
      path.join(shadow, "_stand_in", `${group}.gd`),
      scripts.map((rel, i) => `const S${i} = preload("res://${rel}")\n`).join(""),
    );
    return `res://_stand_in/${group}.gd`;
  });
  writeFileSync(list, steps.map((step) => step.load).join("\n"));
  const ran = spawnSync(
    godot,
    ["--headless", "--audio-driver", "Dummy", "--path", shadow, "-s", `res://${LOADER}`].concat([
      "--",
      list,
      String(seconds),
    ]),
    {
      encoding: "utf8",
      env: godotStateEnv(path.join(work, "state"), { baseEnv: process.env }),
      timeout: (seconds + STARTUP_S) * 1000,
      maxBuffer: 256 * 1024 * 1024,
    },
  );
  const done = readLoaded(ran.stdout ?? "");
  const stopped = ran.error?.code === "ETIMEDOUT";
  if (ran.error && !stopped) throw new Error(`Godot did not start: ${ran.error.message}`);
  if (!stopped && ran.status !== 0) {
    const tail = String(ran.stderr).trim().split("\n").slice(-5).join("\n");
    throw new Error(`Godot ended with ${ran.status ?? ran.signal} while loading:\n${tail}`);
  }
  return {
    errors: readErrors(ran.stderr ?? ""),
    loaded: steps.slice(0, done).reduce((sum, step) => sum + step.scripts, 0),
  };
}

export function textsAt(root, base, files, sketch = DEFAULT_SKETCH) {
  return files.flatMap((rel) => {
    const text = gitOptional(["show", `${base}:${sketch}/${rel}`], { cwd: root, trim: false });
    return text === null ? [] : [[rel, text]];
  });
}

const key = ({ file, line, message }) => `${file}:${line}:${message}`;
const same = (a, b) => key(a) === key(b);

// quirk: a script nobody here touched may have been broken already; it is loaded once more with
// quirk: the touched files as they were at the base, and only what is new stops the run.
function sortOut(errors, touched, reload) {
  const others = [...new Set(errors.map(({ file }) => file))].filter((file) => !touched.has(file));
  if (!others.length) return { errors, already: [] };
  const before = new Set(reload(others).map(key));
  const old = (error) => !touched.has(error.file) && before.has(key(error));
  return { errors: errors.filter((error) => !old(error)), already: errors.filter(old) };
}

export function loadCheck(
  root,
  { changed, all = false, base, sketch = DEFAULT_SKETCH, godot = resolveGodotBinary(), budget },
) {
  const sketchDir = path.join(root, sketch);
  const { first, users, all: every, texts } = scriptsToLoad(sketchDir, changed);
  const earlier = base && !all ? textsAt(root, base, changed, sketch) : [];
  const list = all
    ? [...first, ...every.filter((rel) => !first.includes(rel) && rel !== LOADER)]
    : [...first, ...atRiskFirst(users, texts, earlier)];
  if (!list.length) return { errors: [], already: [], planned: 0, loaded: 0, changed: 0 };
  const scratch = path.join(root, "artifacts", "local", "load-check");
  mkdirSync(scratch, { recursive: true });
  const work = mkdtempSync(path.join(scratch, "run-"));
  try {
    const rest = list.slice(first.length);
    const size = all ? 100 : 25;
    // quirk: each separate load re-reads the tree behind it, so scripts are loaded in groups.
    // quirk: a script that fails as a preload prints no error of its own; loading it again does.
    const each = (rel) => ({ load: `res://${rel}`, scripts: 1 });
    const grouped = (bundle) => {
      const steps = first.length
        ? [{ load: bundle(first, "changed"), scripts: 0 }, ...first.map(each)]
        : [];
      for (let at = 0; at < rest.length; at += size) {
        const group = rest.slice(at, at + size);
        steps.push({ load: bundle(group, `users_${at}`), scripts: group.length });
      }
      return steps;
    };
    const seconds = budget ?? (all ? ALL_BUDGET_S : BUDGET_S + Math.ceil(first.length / 4));
    const run = (name, more) =>
      loadScripts({ work, sketchDir, texts, godot, seconds, name, ...more });
    const now = run("project", { plan: grouped });
    const alone = loadedAlone(texts, changed);
    const until = performance.now() + (budget ?? (all ? ALL_BUDGET_S : ALONE_BUDGET_S)) * 1000;
    let notAlone = 0;
    for (const rel of alone) {
      if (performance.now() > until) {
        notAlone += 1;
        continue;
      }
      const errors = run("project", { plan: () => [each(rel)], seconds: BASE_BUDGET_S }).errors;
      now.errors.push(...errors.filter((error) => !now.errors.some((seen) => same(seen, error))));
    }
    const sorted =
      base && !all
        ? sortOut(
            now.errors,
            new Set(changed),
            // quirk: a file this second look does not reach counts as newly broken.
            (others) =>
              run("base", { earlier, plan: () => others.map(each), seconds: BASE_BUDGET_S }).errors,
          )
        : { errors: now.errors, already: [] };
    return {
      errors: [...sorted.errors, ...(all ? unknownConstants(texts) : [])],
      already: sorted.already,
      planned: list.length,
      loaded: now.loaded,
      changed: first.length,
      all,
      notAlone,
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

export const notReached = (count) =>
  `load check: ${count} scripts NOT reached in the time there is; npm run sketch:load -- --all reads them all`;

export function render(
  { errors, already = [], planned, loaded, changed, all, notAlone = 0 },
  seconds,
  { sketch = DEFAULT_SKETCH, list } = {},
) {
  const lines = perFile(errors, sketch);
  const took = `(${seconds.toFixed(1)} s)`;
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
  } else if (unread) {
    lines.push(`load check: time ran out with ${unread} scripts not read ${took}`);
  } else {
    lines.push(
      `load check: ${changed} changed and ${Math.max(loaded - changed, 0)} using them load ${took}`,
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

export const passed = ({ errors, planned, loaded, changed, all }) =>
  !errors.length && loaded >= (all ? planned : changed);

export function changedSince(root, base, sketch = DEFAULT_SKETCH) {
  return [
    ...gitLines(["diff", "--no-renames", "--name-only", base, "--", sketch], { cwd: root }),
    ...gitLines(["ls-files", "--others", "--exclude-standard", "--", sketch], { cwd: root }),
  ];
}

async function main() {
  const { values, positionals } = parseCliArgs(process.argv.slice(2), {
    flags: ["help", "all"],
    values: ["base"],
    allowPositionals: true,
  });
  if (values.help) return console.log(HELP);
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
  const prefix = `${DEFAULT_SKETCH}/`;
  const changed = [...new Set(files)]
    .filter((file) => file.startsWith(prefix) && file.endsWith(".gd"))
    .map((file) => file.slice(prefix.length));
  if (!changed.length && !values.all) return console.log("load check: no script changed");
  const godot = resolveGodotBinary();
  if (path.isAbsolute(godot) && !existsSync(godot)) {
    return console.log("load check: NOT RUN, there is no Godot here (set GODOT_BIN)");
  }
  const result = loadCheck(root, { changed, all: values.all, base, godot });
  const list = result.errors.length ? writeErrors(root, result.errors) : undefined;
  console.log(render(result, (performance.now() - started) / 1000, { list }));
  process.exitCode = passed(result) ? 0 : 1;
}

if (isMain(import.meta.url)) await main();
