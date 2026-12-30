import { spawn, spawnSync } from "node:child_process";
import {
  accessSync,
  constants,
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  watch as watchFs,
  writeFileSync,
} from "node:fs";
import { cpus, tmpdir } from "node:os";
import path from "node:path";

import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { gitRun } from "./lib/git.mjs";
import { godotStateEnv } from "./lib/godot-runtime.mjs";
import {
  checkImportStamp,
  godotIdentity,
  hasValidUidCache,
  writeImportStamp,
} from "./import-stamp.mjs";
import { defaultLog } from "./run-summary.mjs";
import { binary, judge, sketchDirectories, testScripts } from "./sketch-smoke.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

const root = REPO_ROOT;
const tty = process.stdout.isTTY === true;

function paint(code, text) {
  if (tty) {
    return `\u001b[${code}m${text}\u001b[0m`;
  } else {
    return text;
  }
}

const dim = (text) => paint("2", text);
const bold = (text) => paint("1", text);
const green = (text) => paint("32", text);
const red = (text) => paint("31", text);
const cyan = (text) => paint("36", text);

export function worktrees(repoRoot) {
  const git = gitRun(["worktree", "list", "--porcelain"], { cwd: repoRoot });
  if (git.status !== 0) {
    return [{ path: repoRoot, branch: null, head: null }];
  } else {
    const list = [];
    let current = null;
    for (const line of git.stdout.split("\n")) {
      if (line.startsWith("worktree ")) {
        current = { path: line.slice(9).trim(), branch: null, head: null };
        list.push(current);
      } else if (line.startsWith("HEAD ") && current !== null) {
        current.head = line.slice(5).trim().slice(0, 7);
      } else if (line.startsWith("branch ") && current !== null) {
        current.branch = line.slice(7).trim().replace("refs/heads/", "");
      }
    }
    return list;
  }
}

export function pickPrimary(directories, treeName) {
  const named = directories.find((dir) => path.basename(dir) === treeName);
  const contained = directories
    .filter((dir) => treeName.includes(path.basename(dir)))
    .sort((a, b) => path.basename(b).length - path.basename(a).length);
  if (named !== undefined) {
    return named;
  } else if (contained.length > 0) {
    return contained[0];
  } else if (directories.some((dir) => path.basename(dir) === "core-loop")) {
    return directories.find((dir) => path.basename(dir) === "core-loop");
  } else if (directories.length === 1) {
    return directories[0];
  } else {
    return directories[0];
  }
}

function questionOf(directory) {
  const readme = path.join(directory, "README.md");
  if (!existsSync(readme)) {
    return "";
  } else {
    const text = readFileSync(readme, "utf8").slice(0, 2000);
    const asked = text.match(/\*\*([^*]{12,160}\?)\*\*/);
    if (asked !== null) {
      return asked[1].replace(/\s+/g, " ").trim();
    }
    const body = text.replace(/^#[^\n]*\n+/, "").split(/\n\s*\n/)[0] || "";
    const sentence = body.replace(/\s+/g, " ").trim().split(/\.\s/)[0];
    if (sentence.length > 10) {
      return sentence.slice(0, 150) + ".";
    } else {
      return "";
    }
  }
}

export function catalogue(repoRoot) {
  const entries = [];
  const trees = worktrees(repoRoot);
  const mainPath = trees[0].path;
  for (const tree of trees) {
    const directories = sketchDirectories(path.join(tree.path, "sketches"));
    const treeName = path.basename(tree.path);
    const primary = pickPrimary(directories, treeName);
    for (const directory of directories) {
      const sketch = path.basename(directory);
      const isPrimary = directory === primary;
      let id = `${treeName}/${sketch}`;
      if (isPrimary && tree.path === mainPath) {
        id = sketch;
      } else if (isPrimary) {
        id = treeName;
      }
      entries.push({
        id,
        directory,
        sketch,
        tree: treeName,
        branch: tree.branch,
        head: tree.head,
        primary: isPrimary,
        main: tree.path === mainPath,
        treePath: tree.path,
        question: questionOf(directory),
      });
    }
  }
  return entries.sort((a, b) => a.id.localeCompare(b.id));
}

export function currentTree(repoRoot, cwd) {
  let best = null;
  for (const tree of worktrees(repoRoot)) {
    const relative = path.relative(tree.path, cwd);
    const inside = relative === "" || (!relative.startsWith("..") && !path.isAbsolute(relative));
    if (inside && (best === null || tree.path.length > best.length)) {
      best = tree.path;
    }
  }
  return best;
}

export function resolve(entries, name, cwdTree = null) {
  const term = name.toLowerCase();
  const exact = entries.filter(
    (entry) =>
      entry.id.toLowerCase() === term || `${entry.tree}/${entry.sketch}`.toLowerCase() === term,
  );
  const local = entries.filter(
    (entry) =>
      entry.sketch.toLowerCase() === term && cwdTree !== null && entry.treePath === cwdTree,
  );
  if (exact.length === 1 && !(exact[0].sketch.toLowerCase() === term && local.length === 1)) {
    return { entry: exact[0] };
  }
  const named = entries.filter((entry) => entry.sketch.toLowerCase() === term);
  if (named.length > 0) {
    const inCurrent = named.filter((entry) => cwdTree !== null && entry.treePath === cwdTree);
    const inMain = named.filter((entry) => entry.main);
    if (inCurrent.length === 1) {
      return { entry: inCurrent[0] };
    } else if (inMain.length === 1) {
      return { entry: inMain[0] };
    } else if (named.length === 1) {
      return { entry: named[0] };
    } else {
      return { ambiguous: named };
    }
  }
  const rounds = [
    (entry) => entry.id.toLowerCase().startsWith(term),
    (entry) => entry.id.toLowerCase().includes(term),
    (entry) => entry.sketch.toLowerCase().includes(term),
  ];
  for (const matches of rounds) {
    const hits = entries.filter(matches);
    if (hits.length === 1) {
      return { entry: hits[0] };
    } else if (hits.length > 1) {
      const primaries = hits.filter((entry) => entry.primary);
      if (primaries.length === 1) {
        return { entry: primaries[0] };
      } else {
        return { ambiguous: hits };
      }
    }
  }
  return { ambiguous: [] };
}

export function playScratchEnv(dir, platform = process.platform) {
  return godotStateEnv(dir, { platform });
}

// quirk: PulseAudio and PipeWire remember a mute by this id, or by the game's name where there is none.
export function playerSoundEnv(env) {
  return { ...env, PULSE_PROP: env.PULSE_PROP || "application.id=scrapkeep-play" };
}

function makePlayScratchDir(prefix = "run-") {
  const base = path.join(root, "artifacts", "local", "play-home");
  mkdirSync(base, { recursive: true });
  return mkdtempSync(path.join(base, prefix));
}

function runHeadless(label, args) {
  return new Promise((resolveRun) => {
    const scratchDir = makePlayScratchDir("headless-");
    const cleanup = () => rmSync(scratchDir, { recursive: true, force: true });
    const child = spawn(binary, args, {
      env: { ...process.env, ...playScratchEnv(scratchDir) },
    });
    let output = "";
    let timedOut = false;
    let settled = false;
    const finish = (payload) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      cleanup();
      resolveRun(payload);
    };
    const timer = setTimeout(() => {
      timedOut = true;
      child.kill("SIGKILL");
    }, 120_000);
    child.stdout.on("data", (chunk) => (output += chunk));
    child.stderr.on("data", (chunk) => (output += chunk));
    child.on("error", (error) => {
      finish({
        label,
        ok: false,
        reason: error.message,
        status: -1,
        crashed: false,
        output: `${output}\n${error.message}`,
      });
    });
    child.on("close", (status, signal) => {
      const verdict = judge({ test: args.includes("--script"), status, output });
      finish({
        label,
        ok: verdict.ok,
        reason: verdict.reason,
        status,
        crashed: signal !== null && !timedOut,
        output,
      });
    });
  });
}

async function inPool(jobs, limit, onDone) {
  const results = [];
  let next = 0;
  const width = Math.max(1, Math.min(limit, jobs.length));
  await Promise.all(
    Array.from({ length: width }, async () => {
      while (next < jobs.length) {
        const index = next++;
        results[index] = await jobs[index]();
        try {
          onDone?.(results[index]);
        } catch {}
      }
    }),
  );
  return results;
}

const failureLog = path.join(root, "artifacts", "local", "sketch-tests");

function reportCheck(result) {
  if (result.ok) {
    console.log(
      `${green("PASS")} ${result.label}${result.reason === "cached" ? dim(" (cached)") : ""}`,
    );
  } else {
    console.log(
      `${red("FAIL")} ${result.label} exit=${result.status}${result.reason ? ` (${result.reason})` : ""}`,
    );
    console.log(result.output.split("\n").slice(-40).join("\n"));
    try {
      mkdirSync(failureLog, { recursive: true });
      const stamp = new Date().toISOString().replace(/[:.]/g, "-");
      const slug = result.label.replace(/[^a-z0-9]+/gi, "-");
      const file = path.join(failureLog, `${stamp}-${slug}.log`);
      writeFileSync(file, result.output);
      console.log(dim(`     full output: ${file}`));
    } catch {}
  }
  return result.ok;
}

function stampTarget(entry) {
  const entryRoot = entry?.treePath;
  if (!entryRoot || !entry?.directory) return null;
  const sketchRel = path.relative(entryRoot, entry.directory);
  if (!sketchRel || sketchRel.startsWith("..") || path.isAbsolute(sketchRel)) return null;
  return { entryRoot, sketchRel: sketchRel.split(path.sep).join("/") };
}

export async function testEntry(
  entry,
  limit,
  {
    stream = false,
    started = Date.now(),
    run = runHeadless,
    report = reportCheck,
    log = console.log,
    checkStamp,
    writeStamp,
    env = process.env,
  } = {},
) {
  const base = ["--headless", "--path", entry.directory];
  const target = stampTarget(entry);
  const useRealStamp = run === runHeadless && target !== null;
  const canCheckStamp = target !== null && (checkStamp !== undefined || useRealStamp);
  const godotId = useRealStamp ? godotIdentity(binary) : null;
  const effectiveCheckStamp =
    checkStamp ??
    ((repoRoot, sketchRel) => checkImportStamp(repoRoot, sketchRel, { godot: godotId }));
  const effectiveWriteStamp =
    writeStamp ??
    (useRealStamp
      ? (repoRoot, sketchRel) => {
          if (hasValidUidCache(repoRoot, sketchRel)) {
            writeImportStamp(repoRoot, sketchRel, { godot: godotId });
          }
        }
      : null);

  let importResult;
  const stampHit =
    canCheckStamp &&
    env.SMOKE_FORCE_IMPORT !== "1" &&
    Boolean(effectiveCheckStamp(target.entryRoot, target.sketchRel)?.ok);
  if (stampHit) {
    importResult = {
      label: `${entry.id} import`,
      ok: true,
      reason: "cached",
      status: 0,
      crashed: false,
      output: "",
    };
  } else {
    importResult = await run(`${entry.id} import`, [...base, "--import"]);
    if (importResult.ok && target !== null && effectiveWriteStamp) {
      effectiveWriteStamp(target.entryRoot, target.sketchRel);
    }
  }
  const results = [importResult];
  if (!report(importResult)) {
    return { ok: false, results };
  }
  const byName = new Map([
    ["boot", () => run(`${entry.id} boot`, [...base, "--quit-after", "300"])],
  ]);
  for (const script of testScripts(entry.directory)) {
    const name = script.replace("res://tests/", "");
    byName.set(name, () => run(`${entry.id} ${name}`, [...base, "--script", script]));
  }
  const jobs = [...byName.values()];
  let ok = true;
  let firstFail;
  const onDone = stream
    ? (result) => {
        ok = result.ok && ok;
        const firstHere = !result.ok && firstFail === undefined;
        if (firstHere) {
          firstFail = (Date.now() - started) / 1000;
        }
        report(result);
        if (firstHere) {
          log(`${red("  RED")} ${result.label} after ${firstFail.toFixed(1)} s`);
        }
      }
    : undefined;
  for (const result of await inPool(jobs, limit, onDone)) {
    if (!stream) {
      ok = report(result) && ok;
    }
    results.push(result);
  }
  return { ok, results, first_fail_s: firstFail };
}

async function runSuite(targets, limit) {
  let ok = true;
  const results = [];
  for (const entry of targets) {
    const entryResult = await testEntry(entry, limit);
    ok = entryResult.ok && ok;
    results.push(...entryResult.results);
  }
  return { ok, results };
}

export function jobLimit(words) {
  const flag = words.find((word) => word.startsWith("--jobs="));
  if (flag !== undefined) {
    return Math.max(1, Number.parseInt(flag.slice(7), 10) || 1);
  } else {
    return Math.max(2, Math.min(8, cpus().length - 2));
  }
}

export function repeatCount(words) {
  const flag = words.find((word) => word.startsWith("--repeat="));
  if (flag === undefined) {
    return 1;
  }
  return Math.max(1, Number.parseInt(flag.slice(9), 10) || 1);
}

export function slugLabel(text) {
  const slug = String(text)
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
  return slug === "" ? "run" : slug;
}

export function aggregateOutcomes(repeatResults) {
  const byLabel = new Map();
  for (const results of repeatResults) {
    for (const { label, ok } of results) {
      if (!byLabel.has(label)) {
        byLabel.set(label, []);
      }
      byLabel.get(label).push(ok ? "pass" : "fail");
    }
  }
  return byLabel;
}

export async function runTestSuite({
  targets,
  limit,
  repeats,
  runOnce = () => runSuite(targets, limit),
}) {
  const repeatResults = [];
  const repeatSeconds = [];
  const repeatOks = [];
  for (let i = 0; i < repeats; i++) {
    const started = Date.now();
    const { ok, results } = await runOnce();
    repeatSeconds.push((Date.now() - started) / 1000);
    repeatResults.push(results);
    repeatOks.push(ok);
  }
  const overallOk = repeatOks.every(Boolean);
  const totalSeconds = repeatSeconds.reduce((sum, s) => sum + s, 0);
  const checks = [...aggregateOutcomes(repeatResults)].map(([label, outcomes]) => ({
    label,
    outcomes,
  }));
  return { overallOk, totalSeconds, checks, repeatSeconds };
}

export function findOnPath(name, env = process.env) {
  const dirs = (env.PATH || "").split(path.delimiter).filter(Boolean);
  for (const dir of dirs) {
    const candidate = path.join(dir, name);
    try {
      accessSync(candidate, constants.X_OK);
      return candidate;
    } catch {
      continue;
    }
  }
  return null;
}

export function shotOutputPath(repoRoot, entry, requested, { tmpRoots = ["/tmp", tmpdir()] } = {}) {
  const shotsDir = path.join(repoRoot, "artifacts", "local", "shots");
  const name = requested || `${entry.sketch}-spawn.png`;
  const out = path.resolve(shotsDir, name);
  for (const tmp of tmpRoots.map((one) => path.resolve(one))) {
    if (out === tmp || out.startsWith(tmp + path.sep)) {
      throw new Error(
        `shot output "${name}" resolves to ${out}, which may not be under ${tmp} (audit A8)`,
      );
    }
  }
  return { shotsDir, out };
}

export const SHOT_TIMEOUT_MS = 60_000;
export const DEFAULT_SHOT_SCRIPT =
  "calm on; seed 7; run 1; wait 90; pick 1; wait 45; shot play_shot; quit";
const SHOT_VALUE_FLAGS = new Set([
  "--size",
  "--seed",
  "--table",
  "--ball-look",
  "--models",
  "--timeout",
  "--fps",
]);
const SHOT_MODE_FLAGS = new Set(["--drawn", "--headless", "--windowed"]);

export function parseShotInvocation(rest, afterDashes = []) {
  const positionals = [];
  const devFlags = [];
  let script = DEFAULT_SHOT_SCRIPT;
  let hasMode = false;
  let hasSize = false;
  let hasTable = false;
  const combined = [...rest, ...afterDashes];
  for (let i = 0; i < combined.length; i += 1) {
    const token = combined[i];
    if (token === "--script") {
      if (i + 1 >= combined.length) throw new Error("--script requires a command string");
      script = combined[++i];
      continue;
    }
    if (token.startsWith("--script=")) {
      script = token.slice("--script=".length);
      continue;
    }
    if (SHOT_MODE_FLAGS.has(token)) {
      hasMode = true;
      devFlags.push(token);
      continue;
    }
    if (token === "--live") {
      devFlags.push(token);
      continue;
    }
    if (SHOT_VALUE_FLAGS.has(token)) {
      if (i + 1 >= combined.length) throw new Error(`${token} requires a value`);
      if (token === "--size") hasSize = true;
      if (token === "--table") hasTable = true;
      devFlags.push(token, combined[++i]);
      continue;
    }
    const eqIndex = token.indexOf("=");
    if (eqIndex > 0 && SHOT_VALUE_FLAGS.has(token.slice(0, eqIndex))) {
      const flagName = token.slice(0, eqIndex);
      const flagValue = token.slice(eqIndex + 1);
      if (flagName === "--size") hasSize = true;
      if (flagName === "--table") hasTable = true;
      devFlags.push(flagName, flagValue);
      continue;
    }
    if (token.startsWith("--")) {
      throw new Error(`Unknown shot flag "${token}"`);
    }
    positionals.push(token);
  }
  if (!hasMode) devFlags.push("--drawn");
  if (!hasSize) devFlags.push("--size", "1280x720");
  if (!hasTable) devFlags.push("--table", "park");

  let sketchName = null;
  let requestedOut;
  if (positionals.length === 1) {
    if (positionals[0].toLowerCase().endsWith(".png")) {
      requestedOut = positionals[0];
    } else {
      sketchName = positionals[0];
    }
  } else if (positionals.length >= 2) {
    sketchName = positionals[0];
    requestedOut = positionals[1];
  }
  return { sketchName, requestedOut, script, devFlags };
}

export function buildShotDevConsoleArgs({
  devConsolePath,
  script = DEFAULT_SHOT_SCRIPT,
  devFlags = ["--drawn", "--size", "1280x720", "--table", "park"],
  runDir,
}) {
  return [devConsolePath, "run", script, ...devFlags, "--out", runDir];
}

function defaultShotEntry(entries, cwdTree) {
  const core = resolve(entries, "core-loop", cwdTree);
  if (core.entry !== undefined) return core.entry;
  const localPrimary = entries.find(
    (entry) => entry.primary && cwdTree !== null && entry.treePath === cwdTree,
  );
  if (localPrimary !== undefined) return localPrimary;
  return entries.find((entry) => entry.primary) ?? entries[0];
}

export function shotSpawnOptions({ timeoutMs = SHOT_TIMEOUT_MS } = {}) {
  return { stdio: "inherit", timeout: timeoutMs, killSignal: "SIGKILL" };
}

export function shotLaunchFailure(result, timeoutMs = SHOT_TIMEOUT_MS) {
  if (result.error?.code === "ETIMEDOUT") {
    return {
      code: 1,
      message: `the shot process did not exit within ${timeoutMs / 1000} s and was killed`,
    };
  } else if (result.error !== undefined && result.error !== null) {
    return {
      code: 1,
      message: `the shot process could not start: ${result.error.message}`,
    };
  } else if (result.status !== 0) {
    const how =
      result.status === null
        ? `was killed by ${result.signal}`
        : `exited with status ${result.status}`;
    return { code: result.status ?? 1, message: `the shot process ${how}` };
  }
  return null;
}

export async function waitUntil(
  check,
  {
    timeoutMs = 30_000,
    intervalMs = 250,
    now = Date.now,
    sleep = (ms) => new Promise((resolveSleep) => setTimeout(resolveSleep, ms)),
  } = {},
) {
  const deadline = now() + timeoutMs;
  for (;;) {
    if (await check()) {
      return true;
    }
    if (now() >= deadline) {
      return false;
    }
    await sleep(intervalMs);
  }
}

export async function waitForShot(out, options = {}) {
  const { exists = existsSync, ...rest } = options;
  return waitUntil(() => exists(out), rest);
}

// quirk: a play's own data folder is deleted when it ends, so its run logs go to the real one.
export function telemetryFlags(
  entry,
  extra,
  dir = path.join(path.dirname(defaultLog()), "telemetry"),
) {
  const records = existsSync(path.join(entry.directory, "src", "dev", "run_telemetry.gd"));
  if (!records || extra.includes("--no-telemetry")) {
    return [];
  }
  const build = entry.head === null ? [] : [`--telemetry-build=${entry.head}`];
  return ["--", "--telemetry", `--telemetry-dir=${dir}`, ...build];
}

const ignored = /(\.uid|\.import|\.godot\/|~$)/;

async function watch(targets, limit) {
  console.log(bold("\n  watching " + targets.map((e) => e.id).join(", ")));
  console.log(dim("  saves rerun that sketch's checks. Ctrl-C to stop.\n"));

  let running = false;
  let queued = null;

  async function fire(entry, reason) {
    if (running) {
      queued = entry;
      return;
    }
    running = true;
    const started = Date.now();
    console.log(`\n${cyan("→")} ${bold(entry.id)} ${dim(reason)}`);
    const result = await testEntry(entry, limit, { stream: true, started });
    const seconds = ((Date.now() - started) / 1000).toFixed(1);
    if (result.ok) {
      console.log(`${green("  GREEN")} ${entry.id} ${dim(seconds + "s")}`);
    } else {
      console.log(`${red("  RED")} ${entry.id} ${dim(seconds + "s")}`);
    }
    running = false;
    if (queued !== null) {
      const next = queued;
      queued = null;
      await fire(next, "queued while running");
    }
  }

  for (const entry of targets) {
    let debounce = null;
    watchFs(entry.directory, { recursive: true }, (_event, file) => {
      if (file === null || ignored.test(file)) {
        return;
      }
      clearTimeout(debounce);
      debounce = setTimeout(() => fire(entry, "changed " + file), 180);
    });
  }
  for (const entry of targets) {
    await fire(entry, "first run");
  }
  await new Promise(() => {});
}

function showList(entries, all) {
  let shown = entries;
  if (!all) {
    shown = entries.filter((entry) => entry.primary);
  }
  if (shown.length === 0) {
    console.log("No sketches found. Is a worktree missing?");
    return;
  }
  console.log(bold("\n  Scrapkeep sketches\n"));
  const width = Math.max(...shown.map((entry) => entry.id.length));
  for (const entry of shown) {
    const where = entry.branch === null ? dim("detached") : dim(`${entry.branch}@${entry.head}`);
    console.log(`  ${bold(entry.id.padEnd(width))}  ${where}`);
    if (entry.question !== "") {
      let line = entry.question;
      if (line.length > 92) {
        line = line.slice(0, 89) + "...";
      }
      console.log(`  ${" ".repeat(width)}  ${dim(line)}`);
    }
  }
  const hidden = entries.length - shown.length;
  if (hidden > 0) {
    console.log(dim(`\n  ${hidden} secondary copy(s) hidden; list --all shows them.`));
  }
  console.log(dim("\n  play <name> | test [name] | watch [name] | shot [name] [out.png] | list"));
  console.log(dim("  play writes a log of each run; --no-telemetry leaves it out"));
  console.log(dim("  Names match on any unambiguous prefix: play core-loop"));
  console.log(dim("\n  Headless checks prove the systems run. Feel needs your play.\n"));
}

function reportAmbiguity(name, hits, entries = []) {
  if (hits.length === 0) {
    const known = entries.filter((entry) => entry.primary).slice(0, 6);
    console.error(`No sketch matches "${name}". Run with no arguments to list them.`);
    for (const entry of known) {
      console.error(`  ${entry.id}`);
    }
  } else {
    const term = name.toLowerCase();
    const here = currentTree(root, process.cwd());
    const isExact = (entry) =>
      entry.id.toLowerCase() === term || entry.sketch.toLowerCase() === term;
    const nearness = (entry) => {
      if (here !== null && entry.treePath === here) {
        return 0;
      } else if (entry.main) {
        return 1;
      } else {
        return 2;
      }
    };
    const byNearness = (a, b) => nearness(a) - nearness(b);
    const ranked = [
      ...hits.filter(isExact).sort(byNearness),
      ...hits.filter((entry) => !isExact(entry)).sort(byNearness),
    ];
    console.error(`"${name}" matches more than one sketch:`);
    for (const entry of ranked.slice(0, 6)) {
      console.error(`  ${entry.id}`);
    }
    if (ranked.length > 6) {
      console.error(`  ...and ${ranked.length - 6} more`);
    }
    console.error(`Most likely: scrapkeep ${ranked[0].id}`);
  }
  process.exit(2);
}

function requireEntry(entries, name) {
  if (name === undefined) {
    console.error("Name a sketch. Run with no arguments to list them.");
    process.exit(2);
  }
  const found = resolve(entries, name, currentTree(root, process.cwd()));
  if (found.entry !== undefined) {
    return found.entry;
  } else {
    reportAmbiguity(name, found.ambiguous, entries);
  }
}

async function main(argv) {
  const passthrough = argv.indexOf("--");
  const afterDashes = passthrough === -1 ? [] : argv.slice(passthrough + 1);
  const words = passthrough === -1 ? argv : argv.slice(0, passthrough);
  const entries = catalogue(root);

  let command = words[0];
  let name = words[1];
  let launchWords = words.slice(2);
  const verbs = ["play", "test", "watch", "shot", "list", "help"];
  if (command !== undefined && command.startsWith("--")) {
    command = "list";
  } else if (command !== undefined && !verbs.includes(command)) {
    name = command;
    command = "play";
    launchWords = words.slice(1);
  }
  if (command === undefined) {
    command = "list";
  }

  if (!existsSync(binary)) {
    console.error(`Godot binary not found at ${binary}; set GODOT_BIN.`);
    process.exit(2);
  }

  if (command === "list" || command === "help") {
    showList(entries, words.includes("--all"));
    return;
  } else if (command === "play") {
    const entry = requireEntry(entries, name);
    console.log(`${cyan("▶")} ${bold(entry.id)} ${dim(entry.directory)}`);
    console.log(dim("  Controls are in the game; closing its window quits.\n"));
    const extra = [...launchWords, ...afterDashes];
    const scratchDir = makePlayScratchDir("play-");
    let exitCode = 1;
    try {
      const result = spawnSync(
        binary,
        ["--path", entry.directory, ...extra, ...telemetryFlags(entry, extra)],
        {
          stdio: "inherit",
          env: { ...playerSoundEnv(process.env), ...playScratchEnv(scratchDir) },
        },
      );
      exitCode = result.status === null ? 1 : result.status;
    } finally {
      rmSync(scratchDir, { recursive: true, force: true });
    }
    process.exit(exitCode);
  } else if (command === "test" || command === "watch") {
    let targets = entries;
    if (name !== undefined && !name.startsWith("--")) {
      targets = [requireEntry(entries, name)];
    }
    const limit = jobLimit(words);
    if (command === "test") {
      const repeats = repeatCount(words);
      const { overallOk, totalSeconds } = await runTestSuite({
        targets,
        limit,
        repeats,
      });
      const verdict = overallOk ? green("pass") : red("fail");
      const repeatNote = repeats > 1 ? `, ${repeats} repeats` : "";
      console.log(
        `\nsketch tests ${verdict} in ${totalSeconds.toFixed(1)}s across ${targets.length} sketch(es), ${limit} at a time${repeatNote}.`,
      );
      console.log(dim("Headless boot and tests only; feel needs your play."));
      process.exit(overallOk ? 0 : 1);
    } else {
      await watch(targets, limit);
      return;
    }
  } else if (command === "shot") {
    let parsedShot;
    try {
      parsedShot = parseShotInvocation(words.slice(1), afterDashes);
    } catch (error) {
      console.error(error.message);
      process.exit(2);
      return;
    }
    const cwdTree = currentTree(root, process.cwd());
    const entry = parsedShot.sketchName
      ? requireEntry(entries, parsedShot.sketchName)
      : defaultShotEntry(entries, cwdTree);
    if (entry === undefined) {
      console.error("No sketch found. Run with no arguments to list them.");
      process.exit(2);
      return;
    }
    let paths;
    try {
      paths = shotOutputPath(root, entry, parsedShot.requestedOut);
    } catch (error) {
      console.error(error.message);
      process.exit(2);
      return;
    }
    const { shotsDir, out } = paths;
    mkdirSync(shotsDir, { recursive: true });
    mkdirSync(path.dirname(out), { recursive: true });
    rmSync(out, { force: true });

    const treeDevConsole = path.join(entry.treePath ?? root, "scripts", "dev-console.mjs");
    const devConsolePath = existsSync(treeDevConsole)
      ? treeDevConsole
      : path.join(root, "scripts", "dev-console.mjs");
    const runBase = path.join(root, "artifacts", "local", "dev-console");
    mkdirSync(runBase, { recursive: true });
    const runDir = mkdtempSync(path.join(runBase, "play-shot-"));
    const shotTimeoutMs = Math.max(SHOT_TIMEOUT_MS, 120_000);
    const devArgs = buildShotDevConsoleArgs({
      devConsolePath,
      script: parsedShot.script,
      devFlags: parsedShot.devFlags,
      runDir,
    });

    let result;
    try {
      result = spawnSync(process.execPath, devArgs, {
        ...shotSpawnOptions({ timeoutMs: shotTimeoutMs }),
        env: process.env,
      });
      const failure = shotLaunchFailure(result, shotTimeoutMs);
      if (failure !== null) {
        console.error(failure.message);
        process.exit(failure.code);
        return;
      }
      const preferred = path.join(runDir, "play_shot.png");
      let captured = existsSync(preferred) ? preferred : null;
      if (captured === null && existsSync(runDir)) {
        const pngs = readdirSync(runDir)
          .filter((file) => file.toLowerCase().endsWith(".png"))
          .sort();
        if (pngs.length > 0) captured = path.join(runDir, pngs[0]);
      }
      if (captured !== null) {
        copyFileSync(captured, out);
      }
    } finally {
      rmSync(runDir, { recursive: true, force: true });
    }
    const saved = await waitForShot(out, { timeoutMs: 5_000 });
    if (saved) {
      console.log(`${green("saved")} ${out}`);
    } else {
      console.error(`dev-console did not write ${out} within the timeout.`);
      process.exit(1);
    }
  }
}

export function queueJob(argv) {
  const verb = argv.find((word) => !word.startsWith("--"));
  if (verb === "test") return { cores: CORES.fast, kind: "headless", label: "test" };
  if (verb === "shot") return { cores: CORES.drawn, kind: "drawn", label: "shot" };
  return null;
}

if (isMain(import.meta.url)) {
  const job = queueJob(process.argv.slice(2));
  if (job) await enterQueue(job);
  main(process.argv.slice(2));
}
