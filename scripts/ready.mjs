#!/usr/bin/env node
import { spawn, spawnSync } from "node:child_process";
import {
  closeSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  openSync,
  readFileSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { DEFAULT_SKETCH, checkImportStamp } from "./import-stamp.mjs";
import { REPO_ROOT, isMain, parseCliArgs, writeJsonAtomic } from "./lib/cli.mjs";
import { godotStateEnv, resolveGodotBinary, testGodot } from "./lib/godot-runtime.mjs";
import { enterQueue } from "./lib/queue.mjs";
import { quietFile, quietUntil } from "./lib/quiet.mjs";
import { keyNow, readReceipt, rowsNow, writeReceipt } from "./lib/ready-state.mjs";
import { listScripts, slowdown } from "./load-check.mjs";

const HELP = `Usage: npm run sketch:ready [-- --again | --only <part> | --unfinished "<why>" | --shrink]

The check every piece of work that changed the game passes before it is called done. It plays the files as they
lie there, committed or not, in several headless games at once:
  scripts  every .gd file compiles, and none has a GDScript warning that scripts/ready-warnings.json does not list
  scenes   every .tscn and .tres loads, scenes instantiate, stored node paths, UIDs and exports lead somewhere;
           then the real game opens its screens and stands in every park of the run
  fight    ten seconds of game time against one machine of every kind, the same fight each time
A SCRIPT ERROR or an engine error in any of them is red, whatever the exit code says.

Ends with 0 when all of it passes, 1 when the game is broken, 3 when the check itself did not work (then nothing is
said about the game), 4 while this computer is measuring. A pass is kept for exactly these files; the same files
are not played twice.

  --again              play it even when these files have passed
  --only <part>        only the parts whose name begins with this; gives no pass
  --unfinished "<why>" let a turn end with work that has no pass; it is then reported as NOT DONE
  --shrink             take warnings that are gone out of the list; it never adds one
  --list-warnings      write the list anew, for the join of work that is older than this check`;

export const BROKEN = 3;
export const MEASURING = 4;
const SKETCH = DEFAULT_SKETCH;
const WARNINGS = "scripts/ready-warnings.json";
const LOADER = "tools/load_check.gd";
const FPS = 30;
const SHARDS = 3;
const PART_S = 120;
const GRACE_MS = 1500;
const GB = 2 ** 30;
const PART_GB = 2.5;
const QUEUE_CORES = 5;
const TARGET_S = 15;

const EXIT_LEFTOVERS =
  /^(?:\d+ (?:resources still in use|RID allocations of type .* were leaked) at exit|\d+ shaders of type \w+ were never freed)/;

export function warningKey({ file, message }) {
  return `${file}: ${message.replace(/\bline \d+/g, "line N")}`;
}

const HEAD =
  /^\s*(USER SCRIPT ERROR|SCRIPT ERROR|SHADER ERROR|USER ERROR|ERROR|USER WARNING|WARNING): (.*)$/;

// quirk: Every complaint in a log with the first place in our own files that its lines name.
export function readLog(log) {
  const lines = log.split("\n");
  const found = [];
  for (let at = 0; at < lines.length; at += 1) {
    const [, kind, message] = HEAD.exec(lines[at]) ?? [];
    if (!kind) continue;
    const under = [];
    for (let next = at + 1; next < lines.length && /^\s+\S/.test(lines[next]); next += 1) {
      if (HEAD.test(lines[next])) break;
      under.push(lines[next]);
    }
    const [, file = "", line = 0] = /\(?res:\/\/([^:()"']+):(\d+)/.exec(under.join("\n")) ?? [];
    const reload = /at: GDScript::reload \(res:\/\//.test(under[0] ?? "");
    found.push({ kind: kind.replace("USER ", ""), message, file, line: Number(line), reload });
  }
  return found;
}

const place = ({ file, line, message }) =>
  file ? `${SKETCH}/${file}:${line}  ${message}` : message;

// quirk: What one game said: its faults, its GDScript warnings, and whether it came to its end.
export function judge({ part, log, code, signal, timedOut }) {
  const faults = [];
  const warnings = [];
  for (const row of readLog(log)) {
    if (row.kind === "WARNING") {
      if (row.reload) warnings.push(row);
      else if (/invalid UID|Unrecognized UID/i.test(row.message)) faults.push(place(row));
    } else if (!(part.loads && EXIT_LEFTOVERS.test(row.message))) {
      faults.push(`${row.kind}: ${place(row)}`);
    }
  }
  for (const [, said] of log.matchAll(/^READY FAIL (.*)$/gm)) faults.push(said);
  const loaded = Number([...log.matchAll(/^LOADED (\d+)\s*$/gm)].at(-1)?.[1] ?? 0);
  const ended = part.loads ? loaded === part.loads : /^READY end, \d+ failed$/m.test(log);
  let broken = null;
  if (!faults.length && timedOut) broken = `it did not end within ${Math.round(timedOut)} s`;
  else if (!faults.length && (!ended || code !== 0)) {
    // quirk: an engine that never began says something about this computer, one that crashed on the way about the game.
    const began = part.loads ? loaded > 0 : /^READY /m.test(log);
    const how = signal ? `signal ${signal}` : `exit ${code}`;
    if (began) faults.push(`the game ended early (${how})`);
    else broken = `the engine did not start the check (${how})`;
  }
  return { name: part.name, faults: [...new Set(faults)], warnings, broken };
}

export function compareWarnings(warnings, listed) {
  const seen = new Map();
  for (const row of new Map(
    warnings.map((one) => [`${one.file}:${one.line}:${one.message}`, one]),
  ).values())
    seen.set(warningKey(row), [...(seen.get(warningKey(row)) ?? []), row]);
  const fresh = [...seen].flatMap(([key, rows]) =>
    rows.length > (listed[key] ?? 0)
      ? [`WARNING: ${place(rows.at(-1))} (${rows.length} here, ${listed[key] ?? 0} listed)`]
      : [],
  );
  const counts = Object.fromEntries(
    [...seen].map(([key, rows]) => [key, rows.length]).toSorted(([a], [b]) => (a < b ? -1 : 1)),
  );
  const gone = Object.entries(listed).reduce(
    (sum, [key, count]) => sum + Math.max(0, count - (counts[key] ?? 0)),
    0,
  );
  return { fresh, counts, gone };
}

export const shrunk = (listed, counts) =>
  Object.fromEntries(
    Object.entries(listed)
      .map(([key, count]) => [key, Math.min(count, counts[key] ?? 0)])
      .filter(([, count]) => count > 0),
  );

const uidOf = (file) => {
  const read = (name) => (existsSync(name) ? readFileSync(name, "utf8") : "");
  if (/\.(?:tscn|tres)$/.test(file)) return /^\[gd_\w+[^\]]*\buid="([^"]+)"/m.exec(read(file))?.[1];
  return read(`${file}.uid`).trim() || /^uid="([^"]+)"/m.exec(read(`${file}.import`))?.[1];
};

// quirk: the engine takes the path when a UID is wrong and may know a stale one from its cache, so both are read here.
export function brokenReferences(sketchDir, files) {
  const faults = [];
  for (const rel of files) {
    const text = readFileSync(path.join(sketchDir, rel), "utf8");
    for (const [line] of text.matchAll(/^\[ext_resource .*\]$/gm)) {
      const target = /\bpath="res:\/\/([^"]+)"/.exec(line)?.[1];
      const uid = /\buid="([^"]+)"/.exec(line)?.[1];
      if (!target) continue;
      const file = path.join(sketchDir, target);
      if (!existsSync(file))
        faults.push(`${SKETCH}/${rel}  names res://${target}, which is not there`);
      else if (uid && uidOf(file) && uid !== uidOf(file))
        faults.push(
          `${SKETCH}/${rel}  names ${uid} for res://${target}, whose UID is ${uidOf(file)}`,
        );
    }
  }
  return faults;
}

// quirk: Longest first, so that a computer with few cores ends them close together.
export function planParts(work, scripts, scenes) {
  const list = (name, files) => {
    const file = path.join(work, `${name}.txt`);
    writeFileSync(file, files.map((rel) => `res://${rel}`).join("\n"));
    return file;
  };
  const load = (name, files) => ({
    name,
    loads: files.length,
    args: ["-d", "--ignore-error-breaks", "-s", `res://${LOADER}`, "--"].concat([
      String(files.length),
      list(name, files),
      "1",
    ]),
  });
  const play = (name, tool, args = []) => ({
    name,
    args: [
      "--fixed-fps",
      String(FPS),
      "-s",
      `res://tests/support/${tool}.gd`,
      "--",
      "--table=park",
      ...args,
    ],
  });
  const tests = scripts.filter((rel) => rel.startsWith("tests/"));
  const files = `--files=${list("scenes", scenes)}`;
  return [
    play("fight", "ready_fight"),
    play("scenes-screens", "ready_scenes", [files, "--stages=1", "--screens"]),
    play("scenes-parks", "ready_scenes", ["--stages=2,3,4,5,6"]),
    load(
      "scripts-game",
      scripts.filter((rel) => !tests.includes(rel)),
    ),
    ...Array.from({ length: SHARDS }, (_, shard) =>
      load(
        `scripts-tests-${shard + 1}`,
        tests.filter((rel, at) => at % SHARDS === shard),
      ),
    ),
  ].filter((part) => part.loads !== 0);
}

function runPart(part, { work, sketchDir, engine, limitS }) {
  const logFile = path.join(work, `${part.name}.log`);
  const out = openSync(logFile, "w");
  const started = performance.now();
  return new Promise((resolve) => {
    const child = spawn(
      engine.binary,
      ["--headless", "--audio-driver", "Dummy", "--path", sketchDir, ...part.args],
      {
        stdio: ["ignore", out, out],
        env: godotStateEnv(path.join(work, `state-${part.name}`), {
          baseEnv: { ...process.env, ...engine.env },
        }),
      },
    );
    closeSync(out);
    let timedOut = 0;
    let erred = false;
    let read = 0;
    const stop = setTimeout(() => {
      timedOut = limitS;
      child.kill("SIGKILL");
    }, limitS * 1000);
    // quirk: a script error ends the function it is in, so a played part would wait for its end until the time is up.
    const watch = setInterval(() => {
      const size = statSync(logFile).size;
      if (part.loads || erred || size === read) return;
      read = size;
      if (!/^(?:SCRIPT ERROR|USER SCRIPT ERROR)\b/m.test(readFileSync(logFile, "utf8"))) return;
      erred = true;
      setTimeout(() => child.kill("SIGKILL"), GRACE_MS).unref();
    }, 250);
    const done = (code, signal) => {
      clearTimeout(stop);
      clearInterval(watch);
      const log = readFileSync(logFile, "utf8");
      const seconds = (performance.now() - started) / 1000;
      resolve({ ...judge({ part, log, code, signal, timedOut }), log, seconds });
    };
    child.on("error", (error) => {
      writeFileSync(logFile, `${error.message}\n`);
      done(error.code, null);
    });
    child.on("exit", done);
  });
}

export function widthFor({ cores, free, parts, platform = process.platform }) {
  // quirk: macOS counts only unused pages as free, so there the whole memory is the measure.
  const room = platform === "linux" ? free : os.totalmem() * 0.6;
  return Math.max(1, Math.min(parts, cores, Math.floor(room / (PART_GB * GB))));
}

async function runParts(parts, width, options) {
  const waiting = [...parts];
  const results = [];
  const lane = async () => {
    while (waiting.length) results.push(await runPart(waiting.shift(), options));
  };
  await Promise.all(Array.from({ length: width }, lane));
  return results;
}

// quirk: a stamp speaks for a commit. With uncommitted edits the import is good as long as nothing it reads has changed:
// quirk: of a script only its class lines, of every other file all of it.
function importDigest(root) {
  const lines = rowsNow(root)
    .filter(({ file }) => file.startsWith(SKETCH))
    .map(({ oid, file }) => {
      if (!file.endsWith(".gd")) return `${oid} ${file}`;
      const text = readFileSync(path.join(root, file), "utf8");
      return `${(text.match(/^\s*(?:@tool|@abstract|@icon|class_name|extends)\b.*$/gm) ?? []).join("|")} ${file}`;
    });
  return lines.toSorted().join("\n");
}

function bringImportUpToDate(root) {
  const kept = path.join(root, SKETCH, ".godot", "scrapkeep-ready-import.txt");
  if (checkImportStamp(root, SKETCH, { restoreSidecars: true }).ok) return null;
  if (existsSync(kept) && readFileSync(kept, "utf8") === importDigest(root)) return null;
  const from = performance.now();
  const ran = spawnSync(process.execPath, [path.join(root, "scripts/import-stamp.mjs"), "import"], {
    cwd: root,
    encoding: "utf8",
    env: { ...process.env, CPUQ_HELD: process.env.CPUQ_HELD || "ready" },
  });
  if (ran.status !== 0) return { error: `${ran.stdout}${ran.stderr}`.trim().slice(-2000) };
  writeFileSync(kept, importDigest(root));
  return { seconds: (performance.now() - from) / 1000 };
}

export function verdictOf(results, extra) {
  const faults = [
    ...extra.map((text) => ({ name: "files", text })),
    ...results.flatMap(({ name, faults: own }) => own.map((text) => ({ name, text }))),
  ];
  const broken = results.filter((result) => result.broken);
  if (faults.length) return { verdict: "red", faults, broken };
  return { verdict: broken.length ? "broken" : "pass", faults, broken };
}

function show({ verdict, faults, broken }, { seconds, width, partial, folder }) {
  const unique = [...new Map(faults.map((fault) => [fault.text, fault])).values()];
  for (const { name, text } of unique.slice(0, 40)) console.error(`  [${name}] ${text}`);
  if (unique.length > 40) console.error(`  and ${unique.length - 40} more`);
  for (const { name, broken: why } of broken) console.error(`  [${name}] NO VERDICT: ${why}`);
  const took = `${seconds.toFixed(1)} s, ${width} games at once`;
  if (verdict === "pass")
    console.log(
      `ready: ${partial ? "these parts pass, which is NO pass for the work" : "PASS"} (${took})`,
    );
  else if (verdict === "red")
    console.error(
      `ready: RED, ${unique.length} faults (${took}). The work is not done. Logs: ${folder}`,
    );
  else
    console.error(
      `ready: THE CHECK IS BROKEN and says nothing about the game (${took}). Logs: ${folder}\nStart it once more. If it stays broken, report that, with: npm run sketch:ready -- --unfinished "the check is broken: ..."`,
    );
}

async function main(argv) {
  const { values } = parseCliArgs(argv, {
    flags: ["help", "again", "shrink", "list-warnings"],
    values: ["only", "unfinished"],
  });
  if (values.help) return console.log(HELP) ?? 0;
  const root = REPO_ROOT;
  const before = keyNow(root);
  const kept = readReceipt(before);
  if (values.unfinished) {
    if (kept?.verdict === "pass") return console.log("ready: these files have passed.") ?? 0;
    writeReceipt(before, { verdict: "unfinished", why: values.unfinished, was: kept?.verdict });
    console.log(`ready: NOT DONE, without a pass (${values.unfinished}). Say so in the report.`);
    return 0;
  }
  const writes = values.shrink || values["list-warnings"];
  if (kept?.verdict === "pass" && !values.again && !values.only && !writes) {
    console.log(`ready: PASS, these files were played at ${kept.at}`);
    return 0;
  }
  const until = quietUntil(quietFile());
  if (until) {
    console.error(
      `ready: NOT RUN, this computer is measuring until ${until.toTimeString().slice(0, 5)}.`,
    );
    return MEASURING;
  }
  await enterQueue({ cores: QUEUE_CORES, kind: "headless", label: "ready" });

  const imported = bringImportUpToDate(root);
  if (imported?.error) {
    console.error(
      `${imported.error}\nready: THE CHECK IS BROKEN, the import did not end well. This says nothing about the game's scripts.`,
    );
    writeReceipt(before, { verdict: "broken" });
    return BROKEN;
  }
  if (imported) console.log(`ready: imported first (${imported.seconds.toFixed(1)} s)`);

  // quirk: an import writes missing .uid files, so what is played is named after it.
  const key = keyNow(root);
  const started = performance.now();
  const sketchDir = path.join(root, SKETCH);
  const files = rowsNow(root).map(({ file }) => file);
  const inSketch = (ending) =>
    files
      .filter((file) => file.startsWith(`${SKETCH}/`) && ending.test(file))
      .map((file) => file.slice(SKETCH.length + 1));
  const scripts = listScripts(sketchDir).filter((rel) => rel !== LOADER);
  const scenes = inSketch(/\.(?:tscn|tres)$/);
  const folder = path.join(root, "artifacts", "local", "ready-check");
  mkdirSync(folder, { recursive: true });
  const work = mkdtempSync(path.join(folder, "run-"));
  const slower = slowdown(os.loadavg()[0], os.availableParallelism());
  let results;
  let width;
  try {
    const parts = planParts(work, scripts, scenes).filter(
      ({ name }) => !values.only || name.startsWith(values.only),
    );
    if (!parts.length) throw new Error(`no part begins with ${values.only}`);
    width = widthFor({
      cores: os.availableParallelism(),
      free: os.freemem(),
      parts: parts.length,
    });
    results = await runParts(parts, width, {
      work,
      sketchDir,
      engine: testGodot(resolveGodotBinary()),
      limitS: PART_S * slower * (width < parts.length ? 2 : 1),
    });
    for (const { name, log } of results) writeFileSync(path.join(folder, `${name}.log`), log);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
  const listed = JSON.parse(readFileSync(path.join(root, WARNINGS), "utf8"));
  const { fresh, counts, gone } = compareWarnings(
    results.flatMap(({ warnings }) => warnings),
    listed,
  );
  const partial = Boolean(values.only);
  const extra = [...brokenReferences(sketchDir, scenes), ...(writes ? [] : fresh)];
  const outcome = verdictOf(results, extra);
  const seconds = (performance.now() - started) / 1000;
  for (const { name, seconds: own } of results) console.log(`  ${name} ${own.toFixed(1)} s`);
  const fight = /^READY fight .*$/m.exec(results.find(({ name }) => name === "fight")?.log ?? "");
  if (fight) console.log(`  ${fight[0].slice(6)}`);
  if (writes) {
    if (partial || outcome.verdict !== "pass") {
      show(outcome, { seconds, width, partial, folder });
      console.error(
        "ready: the list of warnings stays as it is; it is written only from a whole, clean run.",
      );
      return outcome.verdict === "red" ? 1 : BROKEN;
    }
    writeJsonAtomic(path.join(root, WARNINGS), values.shrink ? shrunk(listed, counts) : counts);
    console.log(
      `ready: ${WARNINGS} written; the list is part of the check, so run it again for a pass.`,
    );
    return 0;
  }
  if (gone && !partial)
    console.log(
      `  ${gone} listed warnings are gone: npm run sketch:ready -- --shrink takes them out`,
    );
  if (keyNow(root) !== key) {
    console.error("ready: NO VERDICT, files changed while the check ran. Run it again.");
    return BROKEN;
  }
  if (!partial) writeReceipt(key, { verdict: outcome.verdict, seconds });
  show(outcome, { seconds, width, partial, folder });
  if (outcome.verdict === "pass" && seconds > TARGET_S)
    console.log(`  over the ${TARGET_S} s it should take`);
  return { pass: 0, red: 1, broken: BROKEN }[outcome.verdict];
}

if (isMain(import.meta.url)) {
  try {
    process.exitCode = await main(process.argv.slice(2));
  } catch (error) {
    console.error(`ready: THE CHECK IS BROKEN and says nothing about the game: ${error.message}`);
    process.exitCode = BROKEN;
  }
}
