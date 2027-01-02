import { spawn, spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmdirSync,
  rmSync,
  statSync,
  unlinkSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import { createInterface } from "node:readline";
import path from "node:path";
import { checkImportStamp, godotIdentity, writeImportStamp } from "./import-stamp.mjs";
import { REPO_ROOT, isMain, writeJsonAtomic } from "./lib/cli.mjs";
import { globToRegExp as compileGlob, parseTsv } from "./lib/fs-walk.mjs";
import { gitOptional } from "./lib/git.mjs";
import {
  resolveGodotBinary,
  scratchHomeEnv,
  testGodot,
  userDataEnv,
} from "./lib/godot-runtime.mjs";
import { noVerdictLine } from "./lib/no-verdict.mjs";
import { CORES, enterQueue } from "./lib/queue.mjs";

const root = REPO_ROOT;
const TIMINGS_FILE = path.join(root, "scripts", "sketch-fast.timings.json");
export const binary = resolveGodotBinary();
export const testEngine = testGodot(binary);
const errorLine = /^(SCRIPT ERROR|ERROR|FAIL)\b/m;
// quirk: headless Godot on macOS logs dummy-renderer RID/resource teardown noise at exit.
const TEARDOWN_NOISE =
  /^ERROR: \d+ (?:RID allocations of type '\w*RendererDummy\w*' were leaked|resources still in use) at exit\b.*\r?\n?/gm;
export const withoutTeardownNoise = (output, platform = process.platform) =>
  platform === "darwin" ? output.replace(TEARDOWN_NOISE, "") : output;
const EXIT_LEAK =
  /^(?:WARNING: [^\n]*ObjectDB instances? [^\n]*leaked at exit|ERROR: \d+ resources? still in use at exit)/m;
export const leakedAtExit = (output) => EXIT_LEAK.test(output ?? "");

export function leakLine(tests, warmBatches = 0) {
  if (!tests.length && !warmBatches) return null;
  const named = tests.slice(0, 10).map((test) => path.posix.basename(test, ".gd"));
  const more = tests.length > named.length ? `, +${tests.length - named.length} more` : "";
  const unnamed = warmBatches ? `; ${warmBatches} warm batches leaked too, tests not named` : "";
  return `${tests.length} tests left objects or resources behind at exit (a warning, not red): ${named.join(", ")}${more}${unnamed}`;
}
const TIMEOUT_MS = 180_000;
const SLOWEST = 10;
const RECEIPT_SCHEMA = "scrapkeep-smoke-receipt/1";
const NAMED_WIDTH = 2;

export function sketchDirectories(sketchRoot) {
  if (!existsSync(sketchRoot)) return [];
  return readdirSync(sketchRoot, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => path.join(sketchRoot, entry.name))
    .filter((directory) => existsSync(path.join(directory, "project.godot")))
    .sort();
}

export function testScripts(directory) {
  const tests = path.join(directory, "tests");
  if (!existsSync(tests)) return [];
  return readdirSync(tests)
    .filter((name) => name.endsWith(".gd"))
    .sort()
    .map((name) => "res://tests/" + name);
}

const SOLO_MARKER = /^#\s*smoke:\s*solo\b/;
const BOT_MARKER = /^#\s*smoke:\s*bots\b/;
const FIXED_FPS_MARKER = /^#\s*smoke:.*\bfixed-fps=(\d+)\b/;
const SCRIPT_ERRORS_MARKER = /^#\s*smoke:.*\bscript-errors=(\d+)\b/;
const MAX_FIXED_FPS = 1000;
export const MARKER_LINES = 5;

const TIMEOUT_MARKER = /^#\s*smoke:.*\btimeout=(\d+)s\b/;
const MAX_TIMEOUT_MS = 3_600_000;
const MAX_BOT_TIMEOUT_MS = 2_400_000;
const BOT_TIMEOUT_MS = 1_200_000;
const LONG_MIN_MS = 600_000;
const LONG_UNTIMED_MS = 1_200_000;
const LIMIT_FACTOR = 4;

export function isBot(source) {
  return source.split("\n", MARKER_LINES).some((line) => BOT_MARKER.test(line.replace(/\r$/, "")));
}

export function testFixedFps(source) {
  for (const line of source.split("\n", MARKER_LINES)) {
    const match = FIXED_FPS_MARKER.exec(line.replace(/\r$/, ""));
    if (match) {
      const fps = Number(match[1]);
      if (Number.isSafeInteger(fps) && fps >= 1 && fps <= MAX_FIXED_FPS) return fps;
    }
  }
  return null;
}

export function plantedScriptErrors(source) {
  for (const line of source.split("\n", MARKER_LINES)) {
    const match = SCRIPT_ERRORS_MARKER.exec(line.replace(/\r$/, ""));
    if (match) return Number(match[1]);
  }
  return 0;
}

export function settleScriptErrors(output, planted, timedOut = false) {
  if (!planted) return output;
  const seen = scriptErrorCount(output);
  if (seen === planted || (timedOut && seen < planted))
    return output.replace(/^SCRIPT ERROR\b/gm, "PLANTED SCRIPT ERROR");
  return `${output}\nFAIL: says it plants ${planted} script errors and ${seen} came\n`;
}

const MAX_TIME_SCALE = 4;

export function timeScale(env = process.env) {
  const text = env.SMOKE_TIME_SCALE;
  if (text === undefined || text === "") return 1;
  const scale = Number(text);
  if (!Number.isFinite(scale) || scale < 1 || scale > MAX_TIME_SCALE) {
    throw new Error(`SMOKE_TIME_SCALE must be a number from 1 to ${MAX_TIME_SCALE}`);
  }
  return scale;
}

export function askedTimeoutMs(source) {
  for (const line of source.split("\n", MARKER_LINES)) {
    const match = TIMEOUT_MARKER.exec(line.replace(/\r$/, ""));
    if (match) return Number(match[1]) * 1000;
  }
  return 0;
}

// quirk: macrun sets SMOKE_LONG_LIMITS, because a healthy test on a busy Mac outlasts the limits below and then has no verdict.
export function testTimeoutMs(source, scale = 1, timedMs, env = process.env) {
  const bots = isBot(source);
  let limit = bots ? BOT_TIMEOUT_MS : TIMEOUT_MS;
  const asked = askedTimeoutMs(source);
  if (asked)
    limit = Math.min(bots ? MAX_BOT_TIMEOUT_MS : MAX_TIMEOUT_MS, Math.max(TIMEOUT_MS, asked));
  const own = Math.round(limit * scale);
  if (env.SMOKE_LONG_LIMITS !== "1") return own;
  const long = Number.isFinite(timedMs)
    ? Math.max(LONG_MIN_MS, timedMs * LIMIT_FACTOR)
    : LONG_UNTIMED_MS;
  return Math.max(own, long);
}

// quirk: one engine runs a whole batch, so the sum of the single limits lets one hung test hold it for over an hour.
export function batchTimeoutMs(rows) {
  const sum = rows.reduce((total, row) => total + row.timeoutMs, 0);
  const longest = Math.max(...rows.map((row) => row.timeoutMs));
  const measured = rows.reduce(
    (total, row) => total + (Number.isFinite(row.timedMs) ? row.timedMs : SMOKE_BATCH_FALLBACK_MS),
    0,
  );
  return Math.min(sum, Math.max(longest, measured * LIMIT_FACTOR));
}

const marked = (source, marker) =>
  source.split("\n", MARKER_LINES).some((line) => marker.test(line.replace(/\r$/, "")));

// What a busy machine or a second game beside it can change in a test that counts its own frames.
const OF_THE_MACHINE = /get_ticks_|\bTime\.|\bOS\.(?!get_cmdline)|\bPerformance\.|Thread/;

// A test that counts its own frames needs no quiet machine, whatever its first line still asks for.
export function isSolo(source) {
  if (marked(source, BOT_MARKER)) return true;
  if (!marked(source, SOLO_MARKER)) return false;
  return !(
    testFixedFps(source) &&
    /^extends SceneTree$/.test(firstCode(source)) &&
    !OF_THE_MACHINE.test(codeOf(source)) &&
    !/\/support\/(?!t\.gd)/.test(source)
  );
}

export function isSoloScript(directory, script) {
  try {
    return isSolo(readFileSync(path.join(directory, script.replace(/^res:\/\//, "")), "utf8"));
  } catch {
    return false;
  }
}

export function jobCount(env = process.env, cpus = os.cpus().length, load = os.loadavg()[0]) {
  if (env.SMOKE_JOBS) return Math.max(1, Number(env.SMOKE_JOBS) || 1);
  const idle = cpus - load;
  return Math.min(16, Math.max(2, Math.floor(idle * 0.75)));
}

export function smokeWidth({
  bots = false,
  named = false,
  testCount = 0,
  env = process.env,
  jobs = jobCount(env),
} = {}) {
  if (bots) return Math.max(1, Number(env.SMOKE_BOT_JOBS) || 1);
  if (env.SMOKE_JOBS) return jobs;
  if (named && testCount <= NAMED_WIDTH) return Math.min(NAMED_WIDTH, jobs);
  return jobs;
}

const BATCH_SOLO =
  /get_ticks_|OS\.set_environment|ProjectSettings\.set|OS\.(execute|create_process|kill)|\b(warm|hitch|cold)\b|change_scene|take_over_path/;
export const BATCH_MAX_TESTS = 8;
export const BATCH_MAX_MS = 60_000;
export const BATCH_TEST_MAX_MS = 15_000;
export const SMOKE_BATCH_SIZE_DEFAULT = 24;
export const SMOKE_BATCH_TEST_MAX_MS = 120_000;
export const SMOKE_BATCH_MS_PER_PLACE = 20_000;
export const SMOKE_BATCH_FALLBACK_MS = 10_000;

export function smokeBatchSize(env = process.env) {
  const raw = env.SMOKE_BATCH_SIZE;
  if (raw === undefined || raw === "") return SMOKE_BATCH_SIZE_DEFAULT;
  const size = Number(raw);
  if (!Number.isSafeInteger(size) || size < 1) {
    throw new Error("SMOKE_BATCH_SIZE must be a positive integer");
  }
  return size;
}

// quirk: a shared start lasts as long as its longest limit, so beside a long test a hung short one would hold it as long.
const SHARED_LIMIT_MS = 360_000;

const firstCode = (source) =>
  source
    .split("\n")
    .map((line) => line.replace(/\r$/, "").trim())
    .find((line) => line !== "" && !line.startsWith("#")) ?? "";

// The code alone: a word in a comment or in a check's name says nothing of what the test does.
const codeOf = (source) =>
  source.replace(
    /"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|#.*/g,
    (found) => (found.startsWith("#") ? "" : '""'),
  );

const PARENT_TEST = /^extends\s+"res:\/\/(tests\/[^"]+\.gd)"/;

// A test with every test file it builds on, or null when the last of them is no SceneTree.
export function withParents(source, sourceOf = () => null) {
  const files = [source];
  for (;;) {
    const first = firstCode(files.at(-1));
    if (/^extends SceneTree$/.test(first)) return files;
    const parent = PARENT_TEST.exec(first)?.[1];
    const text = parent ? sourceOf(parent) : null;
    if (text === null || files.includes(text)) return null;
    files.push(text);
  }
}

export function batchable(source, sourceOf) {
  const files = withParents(source, sourceOf);
  return (
    files !== null &&
    !isSolo(source) &&
    !files.some((text) => BATCH_SOLO.test(codeOf(text))) &&
    !plantedScriptErrors(source) &&
    askedTimeoutMs(source) <= SHARED_LIMIT_MS
  );
}

// quirk: these ran out of their time limit even alone, so in a shared start they would cost it twice.
const OWN_START = new Set([
  "tests/card_win_hold_test.gd",
  // quirk: # old map: only its name stands here, this list starts no game
  "tests/on_the_hook_test.gd",
  "tests/run_continue_jobs_test.gd",
  // quirk: # old map: only its name stands here, this list starts no game
  "tests/structure_rows_test.gd",
]);

export function sharesStart(source, timedMs, rel = "", sourceOf = undefined) {
  return (
    !OWN_START.has(rel) &&
    (!Number.isFinite(timedMs) || timedMs <= SMOKE_BATCH_TEST_MAX_MS) &&
    batchable(source, sourceOf)
  );
}

export function takeBatch(queue, canBatch, maxTests = BATCH_MAX_TESTS, maxMs = BATCH_MAX_MS) {
  const batch = [];
  let ms = 0;
  while (
    queue.length > 0 &&
    batch.length < maxTests &&
    canBatch(queue[0]) &&
    (batch.length === 0 || ms + (queue[0].ms ?? 0) <= maxMs)
  ) {
    ms += queue[0].ms ?? 0;
    batch.push(queue.shift());
  }
  return batch;
}

export function takeBatchPacked(queue, canBatch, maxTests = BATCH_MAX_TESTS, maxMs = BATCH_MAX_MS) {
  if (queue.length === 0 || !canBatch(queue[0])) return [];
  const batch = [queue.shift()];
  let ms = batch[0].ms ?? 0;
  let index = 0;
  while (index < queue.length && batch.length < maxTests) {
    const row = queue[index];
    const rowMs = row.ms ?? 0;
    if (canBatch(row) && ms + rowMs <= maxMs) {
      batch.push(row);
      ms += rowMs;
      queue.splice(index, 1);
    } else {
      index++;
    }
  }
  return batch;
}

export function splitBatch(output, tests, elapsedMs = 0) {
  const done = [];
  const outsideLines = [];
  let open = null;
  let lines = [];
  for (const line of output.split("\n")) {
    const start = /^BATCH START (\S+)/.exec(line);
    const end = /^BATCH END (\S+) exit=(-?\d+) ms=(\d+)/.exec(line);
    if (start) {
      open = start[1];
      lines = [];
    } else if (end && open === end[1]) {
      done.push({ test: open, exit: Number(end[2]), ms: Number(end[3]), output: lines.join("\n") });
      open = null;
    } else if (open) {
      lines.push(line);
    } else if (!/^BATCH DONE\b/.test(line)) {
      outsideLines.push(line);
    }
  }
  return finishBatch(tests, done, open, lines.join("\n"), outsideLines.join("\n"), elapsedMs);
}

export function finishBatch(tests, done, open, output, outside, elapsedMs) {
  if (open && scriptErrorCount(output)) {
    const ms = Math.max(0, elapsedMs - done.reduce((sum, row) => sum + row.ms, 0));
    done.push({ test: open, exit: 1, ms, output });
    open = null;
  }
  const ended = new Set(done.map((row) => row.test));
  return {
    done,
    cut: open,
    rest: tests.filter((test) => !ended.has(test) && test !== open),
    outside,
  };
}

export function batchHasOutsideError(outside, platform = process.platform) {
  const clean = withoutTeardownNoise(outside ?? "", platform);
  return errorLine.test(clean);
}

export function soloWidth(env = process.env, cpus = os.cpus().length) {
  if (env.SMOKE_SOLO_JOBS !== undefined && env.SMOKE_SOLO_JOBS !== "") {
    const requested = Math.floor(Number(env.SMOKE_SOLO_JOBS));
    if (Number.isFinite(requested) && requested >= 1) {
      return Math.min(requested, Math.max(1, cpus));
    }
  }
  return 1;
}

const skipWord = /\bSKIP\b/;
const skippedCount = /\b([1-9]\d*) skipped\b/;

export function skipLines(output) {
  return output
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => skipWord.test(line) || skippedCount.test(line));
}

const verdictLine = /^([\w.-]+): (PASS|FAIL)\b/gm;

export function hasVerdictLine(output, script) {
  const name = script ? path.posix.basename(script, ".gd") : null;
  return [...output.replace(/\r/g, "").matchAll(verdictLine)].some(
    (match) => name === null || match[1] === name,
  );
}

export function countChecks(output) {
  const lines = output.split("\n");
  return {
    passes: lines.filter((line) => line.includes("-> PASS")).length,
    fails: lines.filter((line) => line.includes("-> FAIL")).length,
  };
}

export function globToRegExp(glob) {
  return compileGlob(glob, { stripSuffix: ".gd" });
}

export function matchesGlob(glob, name) {
  return globToRegExp(glob).test(name.replace(/\.gd$/, ""));
}

export function selectTests(scripts, globs) {
  return scripts.filter((script) => {
    const name = path.posix.basename(script);
    return globs.some((glob) => matchesGlob(glob, name));
  });
}

export function splitFlags(text) {
  return (text || "").split(/\s+/).filter(Boolean);
}

const FORM =
  'npm run sketch:smoke -- [--sketch NAME [--test NAME]] [--flags "part1 part2"] [--bots] [--receipt LABEL] [--strict-verdict] [--no-batch]';
const VALUED = ["--sketch", "--test", "--flags", "--receipt"];
const SWITCHES = ["--strict-verdict", "--bots", "--no-batch"];

function argumentProblem(argv) {
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--")
      return 'sketch:smoke does not read what follows "--"; give a test its parts with --flags "part1 part2"';
    if (VALUED.includes(arg)) {
      const value = argv[++i];
      if (value === undefined || (value === "" && arg !== "--flags"))
        return `sketch:smoke ${arg} needs a value; use: ${FORM}`;
    } else if (!SWITCHES.includes(arg)) {
      return `sketch:smoke does not know ${arg}; use: ${FORM}`;
    }
  }
  return null;
}

export function parseArgs(argv, env = {}) {
  const options = {
    sketches: [],
    tests: [],
    flags: null,
    receipt: null,
    strict: false,
    bots: false,
    batch: env.SMOKE_BATCH !== "0",
    problem: argumentProblem(argv),
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--sketch" && argv[i + 1]) options.sketches.push(argv[++i]);
    else if (arg === "--test" && argv[i + 1]) options.tests.push(argv[++i]);
    else if (arg === "--flags" && argv[i + 1] !== undefined) options.flags = argv[++i];
    else if (arg === "--receipt" && argv[i + 1]) options.receipt = argv[++i];
    else if (arg === "--strict-verdict") options.strict = true;
    else if (arg === "--bots") options.bots = true;
    else if (arg === "--no-batch") options.batch = false;
  }
  options.flags = splitFlags(options.flags ?? env.SMOKE_FLAGS);
  options.named = options.tests.length > 0;
  options.receipt ??= options.named ? "named" : options.bots ? "bots" : "smoke";
  return options;
}

export function validateRun(options, available) {
  if (options.named && options.sketches.length !== 1)
    return "sketch:smoke --test requires exactly one --sketch";
  if (options.receipt !== null && !/^[A-Za-z0-9._-]+$/.test(options.receipt))
    return `sketch:smoke --receipt takes a bare label for artifacts/local/receipts/<label>-<tree>-<stamp>.json, not a path (${options.receipt})`;
  const missing = options.sketches.filter((name) => !available.includes(name));
  if (missing.length > 0) return `sketch:smoke has no sketch named ${missing.join(", ")}`;
  return null;
}

export function noMatchMessage(sketch, globs) {
  return `sketch:smoke found no test in ${sketch} matching ${globs.join(", ")}`;
}

function slotRoot() {
  return path.join(process.env.SCRAPKEEP_LOCK_DIR || "/tmp", "scrapkeep-sketch-smoke.slots");
}

export function machineSlotCount(env = process.env, threads = os.availableParallelism()) {
  const slots = Number(env.SMOKE_SLOTS ?? Math.max(2, Math.floor(threads / 8)));
  if (!Number.isSafeInteger(slots) || slots < 1)
    throw new Error("SMOKE_SLOTS must be a positive integer");
  return slots;
}

export const FOREIGN_CLAIM_MAX_MS = 3 * 60 * 60 * 1000;
export const HEARTBEAT_MS = 15_000;
export const STALE_CLAIM_MS = 90_000;

function slotOwner(slot) {
  try {
    const owner = readdirSync(slot).find((name) => name.startsWith("claim-"));
    if (!owner) return null;
    const pid = Number(readFileSync(path.join(slot, owner), "utf8"));
    if (!Number.isSafeInteger(pid) || pid < 1) throw new Error(`invalid slot pid in ${slot}`);
    try {
      process.kill(pid, 0);
    } catch (error) {
      if (error.code === "ESRCH") return { owner, alive: false };
      if (error.code !== "EPERM") throw error;
    }
    const age = Date.now() - statSync(path.join(slot, owner)).mtimeMs;
    return { owner, alive: age < STALE_CLAIM_MS };
  } catch (error) {
    if (error.code === "ENOENT") return null;
    throw error;
  }
}

function releaseSlot(slot, owner) {
  try {
    unlinkSync(path.join(slot, owner));
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }
  try {
    rmdirSync(slot);
  } catch (error) {
    if (!["ENOENT", "ENOTEMPTY", "EEXIST"].includes(error.code)) throw error;
  }
}

function touch(target) {
  const now = new Date();
  try {
    utimesSync(target, now, now);
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }
}

function claimTicket(name) {
  const match = /^claim-\d+-t(\d+)-/.exec(name);
  return match ? Number(match[1]) : 0;
}

function waitersAhead(directory, own) {
  const mine = claimTicket(own);
  let ahead = 0;
  for (const name of readdirSync(directory)) {
    if (!name.startsWith("claim-") || name === own) continue;
    const ticket = claimTicket(name);
    if (ticket > mine || (ticket === mine && name > own)) continue;
    const dir = path.join(directory, name);
    try {
      if (Date.now() - statSync(dir).mtimeMs >= STALE_CLAIM_MS) continue;
      const pid = Number(readFileSync(path.join(dir, name), "utf8"));
      if (!Number.isSafeInteger(pid) || pid < 1) continue;
      process.kill(pid, 0);
      ahead++;
    } catch (error) {
      if (error.code === "EPERM") ahead++;
      else if (!["ENOENT", "ESRCH"].includes(error.code)) throw error;
    }
  }
  return ahead;
}

function freeSlots(directory, slots) {
  let free = 0;
  for (let index = 0; index < slots; index++) {
    if (!slotOwner(path.join(directory, `slot-${index}`))?.alive) free++;
  }
  return free;
}

function sweepStaleWaiters(directory, own) {
  for (const name of readdirSync(directory)) {
    if (!name.startsWith("claim-") || name === own) continue;
    const dir = path.join(directory, name);
    try {
      if (Date.now() - statSync(dir).mtimeMs < STALE_CLAIM_MS) continue;
      releaseSlot(dir, name);
    } catch (error) {
      if (error.code !== "ENOENT") throw error;
    }
  }
}

export const QUIET_HOLD = "scrapkeep-quiet-hold";
export const QUIET_MAX_MS = 2 * 60 * 60 * 1000;
const QUIET_LOCK_STALE_MS = 60 * 1000;

function quietRoot() {
  return process.env.SCRAPKEEP_QUIET_DIR || "/tmp";
}

export function quietHolder(directory = quietRoot()) {
  const file = path.join(directory, QUIET_HOLD);
  try {
    const pid = Number(readFileSync(file, "utf8"));
    if (!Number.isSafeInteger(pid) || pid < 1) return null;
    if (Date.now() - statSync(file).mtimeMs > QUIET_MAX_MS) return null;
    try {
      process.kill(pid, 0);
    } catch (error) {
      if (error.code === "ESRCH") return null;
      if (error.code !== "EPERM") throw error;
    }
    return pid;
  } catch (error) {
    if (error.code === "ENOENT") return null;
    throw error;
  }
}

export function holdQuietSync({
  directory = slotRoot(),
  quietDirectory = quietRoot(),
  pollMs = 2000,
  timeoutMs = 45 * 60 * 1000,
  pid = process.pid,
  log = console.log,
  sleepSync = (ms) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms),
} = {}) {
  mkdirSync(directory, { recursive: true });
  mkdirSync(quietDirectory, { recursive: true });
  const file = path.join(quietDirectory, QUIET_HOLD);
  const lock = file + ".lock";
  const started = Date.now();
  const late = () => Date.now() - started > timeoutMs;
  const release = () => {
    try {
      if (Number(readFileSync(file, "utf8")) === pid) unlinkSync(file);
    } catch (error) {
      if (error.code !== "ENOENT") throw error;
    }
  };
  const claim = () => {
    for (;;) {
      try {
        mkdirSync(lock);
        break;
      } catch (error) {
        if (error.code !== "EEXIST") throw error;
        if (late())
          throw new Error(`the quiet hold's lock (${lock}) is stuck; no frame reading taken`, {
            cause: error,
          });
        try {
          if (Math.abs(Date.now() - statSync(lock).mtimeMs) > QUIET_LOCK_STALE_MS)
            rmSync(lock, { recursive: true, force: true });
        } catch (gone) {
          if (gone.code !== "ENOENT") throw gone;
        }
        sleepSync(20);
      }
    }
    try {
      const other = quietHolder(quietDirectory);
      if (other !== null) return other;
      writeFileSync(file, String(pid));
      return pid;
    } finally {
      rmSync(lock, { recursive: true, force: true });
    }
  };
  for (;;) {
    let told = false;
    for (;;) {
      const other = claim();
      if (other === pid) break;
      if (late())
        throw new Error(
          `another frame reading (pid ${other}) still holds the machine after ${Math.round(timeoutMs / 60000)} min; no frame reading taken`,
        );
      if (!told)
        log(`waiting: another frame reading (pid ${other}) holds the machine quiet (${file})`);
      told = true;
      sleepSync(pollMs);
    }
    told = false;
    let lost = false;
    for (;;) {
      const busy = readdirSync(directory).filter(
        (name) => name.startsWith("slot-") && slotOwner(path.join(directory, name))?.alive,
      );
      if (quietHolder(quietDirectory) !== pid) {
        lost = true;
        break;
      }
      if (busy.length === 0) break;
      if (late()) {
        release();
        throw new Error(
          `${busy.length} test runner(s) still hold the machine after ${Math.round(timeoutMs / 60000)} min; no frame reading taken`,
        );
      }
      if (!told)
        log(`waiting for ${busy.length} test runner(s) to finish before the frame reading starts`);
      told = true;
      sleepSync(pollMs);
    }
    if (!lost) break;
  }
  touch(file);
  return { waitMs: Date.now() - started, release };
}

export async function acquireSlot({
  directory = slotRoot(),
  slots = machineSlotCount(),
  pollMs = 2000,
  heartbeatMs = HEARTBEAT_MS,
  sleep = (ms) => new Promise((r) => setTimeout(r, ms)),
  log = console.log,
  quietDirectory = quietRoot(),
  beforePublish = () => {},
} = {}) {
  if (!Number.isSafeInteger(slots) || slots < 1)
    throw new Error("slots must be a positive integer");
  mkdirSync(directory, { recursive: true });
  const started = Date.now();
  const claim = mkdtempSync(path.join(directory, `claim-${process.pid}-t${started}-`));
  const owner = path.basename(claim);
  let told = false;
  let toldQuiet = false;
  const quietWait = async () => {
    const holder = quietHolder(quietDirectory);
    if (holder === null) return false;
    if (!toldQuiet)
      log(
        `sketch:smoke waiting: a frame reading (pid ${holder}) holds the machine quiet (${path.join(quietDirectory, QUIET_HOLD)})`,
      );
    toldQuiet = true;
    await sleep(pollMs);
    return true;
  };
  try {
    writeFileSync(path.join(claim, owner), String(process.pid));
    for (;;) {
      sweepStaleWaiters(directory, owner);
      touch(claim);
      if (await quietWait()) continue;
      const myTurn = waitersAhead(directory, owner) < freeSlots(directory, slots);
      if (myTurn) {
        for (let index = 0; index < slots; index++) {
          const slot = path.join(directory, `slot-${index}`);
          const holder = slotOwner(slot);
          if (holder && !holder.alive) releaseSlot(slot, holder.owner);
          try {
            beforePublish();
            touch(path.join(claim, owner));
            renameSync(claim, slot);
            if (quietHolder(quietDirectory) !== null) {
              releaseSlot(slot, owner);
              mkdirSync(claim, { recursive: true });
              writeFileSync(path.join(claim, owner), String(process.pid));
              break;
            }
            let released = false;
            const claimFile = path.join(slot, owner);
            const beat = setInterval(() => touch(claimFile), heartbeatMs);
            beat.unref();
            return {
              slot,
              waitMs: Date.now() - started,
              release: () => {
                if (released) return;
                clearInterval(beat);
                releaseSlot(slot, owner);
                released = true;
              },
            };
          } catch (error) {
            if (!["EEXIST", "ENOTEMPTY"].includes(error.code)) throw error;
          }
        }
      }
      if (quietHolder(quietDirectory) !== null) continue;
      if (!told) log(`sketch:smoke waiting for a machine slot (${slots} occupied)`);
      told = true;
      await sleep(pollMs);
    }
  } finally {
    rmSync(claim, { recursive: true, force: true });
  }
}

export async function acquireMachine(pollMs = 2000) {
  const lease = await acquireSlot({ pollMs });
  process.once("exit", lease.release);
  return lease.waitMs;
}

export function namedRunMustWait({ directory = slotRoot(), slots = machineSlotCount() } = {}) {
  return Array.from({ length: slots }, (_, index) =>
    slotOwner(path.join(directory, `slot-${index}`)),
  ).every((holder) => holder?.alive);
}

export async function waitForMachine(options = {}) {
  const lease = await acquireSlot(options);
  process.once("exit", lease.release);
  return lease.waitMs;
}

function gitState() {
  const status = gitOptional(["status", "--porcelain"]);
  return {
    head: gitOptional(["rev-parse", "HEAD"]),
    tree: gitOptional(["rev-parse", "HEAD^{tree}"]),
    clean: status === null ? null : status === "",
    dirty_paths: status === null ? null : status.split("\n").filter(Boolean).slice(0, 20),
  };
}

function godotState() {
  const result = spawnSync(binary, ["--version"], { encoding: "utf8", timeout: 20_000 });
  return {
    binary,
    version: result.status === 0 ? result.stdout.trim() : null,
    ...(testEngine.binary === binary ? {} : { test_binary: testEngine.binary }),
  };
}

function countStems(directory) {
  const music = path.join(directory, "assets", "music_ace");
  if (!existsSync(music)) return 0;
  return readdirSync(music, { recursive: true }).filter((name) => String(name).endsWith(".ogg"))
    .length;
}

export function receiptFileName(label, tree, startedAt) {
  const stamp = startedAt.replace(/[:.]/g, "-");
  return `${label}-${tree ? tree.slice(0, 12) : "nogit"}-${stamp}.json`;
}

export function parseQuarantine(text) {
  return parseTsv(text, { trimCells: false }).rows.map(({ cells }) => {
    const [test, owner, reason, added, deadline] = cells;
    return { test, owner, reason, added, deadline };
  });
}

export function quarantinedNames(text) {
  return new Set(parseQuarantine(text).map((entry) => entry.test));
}

export function readQuarantine(directory) {
  return new Set(readQuarantineEntries(directory).map((entry) => entry.test));
}

export function readQuarantineEntries(directory) {
  const file = path.join(directory, "tests", "QUARANTINE.tsv");
  if (!existsSync(file)) return [];
  return parseQuarantine(readFileSync(file, "utf8"));
}

export function quarantineNote(entry) {
  return `quarantined: ${entry.test} (${entry.owner}: ${entry.reason})`;
}

export function expiredQuarantine(entries, today = new Date().toISOString().slice(0, 10)) {
  return entries.filter(
    (entry) => /^\d{4}-\d{2}-\d{2}$/.test(entry.deadline ?? "") && entry.deadline < today,
  );
}

export function expiredLine(entry) {
  return `quarantine expired: ${entry.test} (${entry.owner}) deadline ${entry.deadline}; fix the test or have the coordinator extend the row in tests/QUARANTINE.tsv`;
}

export function quarantineRecord(entry, { ok, exit, signal = null, failing }) {
  return {
    test: entry.test,
    owner: entry.owner,
    reason: entry.reason,
    deadline: entry.deadline,
    result: ok ? "green" : "red",
    exit: exit ?? null,
    signal,
    failing_checks: failing,
  };
}

export function quarantineRecords(results) {
  return results
    .filter((result) => result.quarantined && result.quarantine)
    .map((result) =>
      quarantineRecord(result.quarantine, {
        ok: result.ok,
        exit: result.exit,
        signal: result.signal,
        failing: result.fails,
      }),
    );
}

export function quarantineLines(records) {
  const how = (record) => (record.signal ? `signal ${record.signal}` : `exit ${record.exit}`);
  const red = records.filter((record) => record.result === "red");
  const green = records.filter((record) => record.result === "green");
  const lines = [];
  if (red.length > 0) {
    lines.push(`quarantined (red) ${red.length} (known red; not a failure):`);
    for (const record of red)
      lines.push(
        `  ${record.test}: ${record.failing_checks} failing checks, ${how(record)} (${record.owner}: ${record.reason}; deadline ${record.deadline})`,
      );
  }
  if (green.length > 0) {
    lines.push(`quarantined but green: remove from quarantine (${green.length}):`);
    for (const record of green)
      lines.push(`  ${record.test} (${record.owner}; deadline ${record.deadline})`);
  }
  return lines;
}

export function quarantineVerdict(results) {
  const label = (result) => result.label.replace(/^.* res:\/\/tests\//, "").replace(/\.gd$/, "");
  const quarantined = results.filter((result) => result.quarantined);
  return {
    failed: results.filter((result) => !result.ok && !result.quarantined),
    stopped: results.filter((result) => result.stopped && !result.quarantined).map(label),
    quarantined_red: quarantined.filter((result) => !result.ok && !result.stopped).map(label),
    quarantine_stale: quarantined.filter((result) => result.ok).map(label),
  };
}

export function runPasses(results) {
  return quarantineVerdict(results).failed.length === 0;
}

export function runOutcome({ ok, red }) {
  if (ok) return { word: "pass", exit: 0 };
  return red ? { word: "fail", exit: 1 } : { word: "NO VERDICT", exit: 124 };
}

export function gateFlagsError(options) {
  if (["gate", "gate-bots"].includes(options.receipt) && options.flags.length > 0) {
    return `sketch:smoke: a gate run (--receipt ${options.receipt}) refuses launch flags from --flags or SMOKE_FLAGS because a gate runs the shipping defaults`;
  }
  return null;
}

export function emitReceipt(receipt, write = writeReceipt, log = console.log) {
  const target = path.join(root, "artifacts", "local", "receipts");
  try {
    log(`receipt ${write(receipt)}`);
    return null;
  } catch (error) {
    log(`sketch:smoke could not write the receipt under ${target}: ${error.message}`);
    return 3;
  }
}

export function buildReceipt({
  label,
  argv,
  root: repoRoot,
  git: gitInfo,
  godot,
  sketches,
  flags,
  width,
  lockWaitMs,
  startedAt,
  wallMs,
  stems,
  results,
  botTierNotRun = [],
  expired = [],
  timeScale: scale = 1,
}) {
  const rows = results.map((result) => ({
    label: result.label,
    ok: result.ok,
    exit: result.exit,
    ms: result.ms,
    solo: Boolean(result.solo),
    passes: result.passes,
    fails: result.fails,
    verdict_line: result.verdict_line,
    skips: result.skips,
    ...(result.quarantined ? { quarantined: true } : {}),
    ...(result.stopped ? { stopped: true } : {}),
  }));
  const verdict = quarantineVerdict(results);
  const totals = {
    runs: rows.length,
    failed: verdict.failed.length,
    ...(verdict.stopped.length ? { no_verdict: verdict.stopped } : {}),
    skipped: rows.filter((row) => row.skips.length > 0).length,
    missing_verdict: rows.filter(
      (row) => row.verdict_line === false && (row.skips.length === 0 || row.passes + row.fails > 0),
    ).length,
    quarantined_red: verdict.quarantined_red,
    quarantine_stale: verdict.quarantine_stale,
  };
  return {
    schema: RECEIPT_SCHEMA,
    label,
    argv,
    root: repoRoot,
    head: gitInfo?.head ?? null,
    tree: gitInfo?.tree ?? null,
    clean: gitInfo?.clean ?? null,
    dirty_paths: gitInfo?.dirty_paths ?? null,
    godot,
    sketches,
    flags,
    ...(scale !== 1 ? { time_scale: scale } : {}),
    width,
    lock_wait_ms: lockWaitMs,
    started_at: startedAt,
    wall_ms: wallMs,
    stems,
    quarantined: quarantineRecords(results),
    quarantine_expired: expired.map((entry) => ({
      test: entry.test,
      owner: entry.owner,
      deadline: entry.deadline,
    })),
    results: rows,
    bot_tier_not_run: botTierNotRun,
    totals,
    ok: totals.failed === 0,
  };
}

export const MISSING_VERDICT = "no verdict line: the test ended early";
export const NOTHING_CHECKED =
  "passed without checking anything: every check sits in a loop or branch that never ran, so this test cannot fail. Check the size of what it loops over first";

const failVerdictLine = /^[\w.-]+: FAIL\b/m;
const emptyPassLine = /^([\w.-]+): PASS \(0 checks\)\s*$/m;

export function judge({ test, status, output: raw, platform = process.platform }) {
  const output = withoutTeardownNoise(raw, platform);
  const verdict = test ? hasVerdictLine(output, typeof test === "string" ? test : undefined) : null;

  const skips = skipLines(output);
  const { passes, fails } = countChecks(output);
  const missing = verdict === false && (skips.length === 0 || passes + fails > 0);
  const failVerdict = Boolean(test) && failVerdictLine.test(output.replace(/\r/g, ""));
  const empty = Boolean(test) && emptyPassLine.test(output.replace(/\r/g, "")) && !skips.length;
  const ok = status === 0 && !errorLine.test(output) && !missing && !failVerdict && !empty;
  let reason = null;
  if (status === null) reason = "the test was killed at the time limit or by a signal";
  else if (status !== 0) reason = `the test exited with code ${status}`;
  else if (missing) reason = MISSING_VERDICT;
  else if (failVerdict) reason = "the test printed a FAIL verdict";
  else if (errorLine.test(output)) reason = "the test printed an error line";
  else if (empty) reason = NOTHING_CHECKED;
  return { ok, verdict, skips, missing, reason };
}

const FAILING_LINE = /-> FAIL\b|^\s*(?:SCRIPT ERROR|ERROR|FAIL)\b|\btimed[ _]out\b/;
const PASSING_LINE = /-> PASS\b/;
const MAX_FAILING_LINES = 60;

export function failingLines(output, limit = MAX_FAILING_LINES, platform = process.platform) {
  const counts = new Map();
  for (const line of withoutTeardownNoise(output, platform)
    .split("\n")
    .map((text) => text.replace(/\r$/, ""))
    .filter((text) => FAILING_LINE.test(text) && !PASSING_LINE.test(text)))
    counts.set(line, (counts.get(line) ?? 0) + 1);
  const lines = [...counts].map(([line, count]) => (count > 1 ? `${line} (x${count})` : line));
  if (lines.length <= limit) return lines;
  return [
    ...lines.slice(0, limit),
    `... ${lines.length - limit} more failing lines (set SMOKE_LOG_DIR for the full output)`,
  ];
}

export function logFileName(label) {
  return (
    label
      .replace(/^.* res:\/\/tests\//, "")
      .replace(/\.gd$/, "")
      .replace(/[^\w.-]+/g, "_") + ".log"
  );
}

function keepOutput(job, output, env = process.env) {
  if (env.SMOKE_LOG_DIR) {
    mkdirSync(env.SMOKE_LOG_DIR, { recursive: true });
    writeFileSync(path.join(env.SMOKE_LOG_DIR, logFileName(job.label)), output);
  }
  if (env.SMOKE_FULL) console.log(output);
}

export function resultLines(job, status, output, ms, timedOut = false) {
  const judged = judge({ test: job.test, status, output });
  if (timedOut && !scriptErrorCount(output)) {
    const { fails } = countChecks(output);
    const earlier = fails ? ` (${fails} checks had failed before the stop)` : "";
    return { ...judged, ok: false, stopped: true, head: noVerdictLine(job.label, ms) + earlier };
  }
  const head = `${judged.ok ? "PASS" : "FAIL"} ${job.label} exit=${status} ${(ms / 1000).toFixed(1)}s`;
  return { ...judged, stopped: false, head };
}

function report(job, status, output, ms, signal = null, timedOut = false) {
  const { ok, verdict, skips, reason, stopped, head } = resultLines(
    job,
    status,
    output,
    ms,
    timedOut,
  );
  const quarantined = Boolean(job.quarantined);
  const { passes, fails } = countChecks(output);
  console.log(head);
  if (stopped) {
    if (!process.env.SMOKE_FULL)
      console.log(`last lines before the stop:\n${output.split("\n").slice(-15).join("\n")}`);
  } else if (!ok) {
    const failing = [...(reason ? [reason] : []), ...failingLines(output)];
    if (failing.length > 0)
      console.log(
        `failing lines (${passes} checks passed, ${fails} failed):\n${failing.map((line) => "  >> " + line).join("\n")}`,
      );
    if (!process.env.SMOKE_FULL) console.log(output.split("\n").slice(-40).join("\n"));
  }
  keepOutput(job, output);
  if (reason && !stopped) console.log(reason);
  if (process.env.SMOKE_DEBUG_ARGS) console.log(`  args: ${job.args.join(" ")}`);
  return {
    label: job.label,
    ok,
    exit: status,
    ms,
    solo: Boolean(job.solo),
    leak: job.test && leakedAtExit(output) ? job.test : null,
    passes,
    fails,
    verdict_line: verdict,
    skips,
    test: Boolean(job.test),
    quarantined,
    ...(stopped ? { stopped } : {}),
    signal: signal ?? null,
    ...(quarantined && job.quarantine ? { quarantine: job.quarantine } : {}),
  };
}

export const scriptErrorCount = (output) => (output.match(/^SCRIPT ERROR\b/gm) ?? []).length;

export function spawnCollect(command, args, { env = process.env, timeoutMs = TIMEOUT_MS } = {}) {
  return new Promise((resolve) => {
    const child = spawn(command, args, { env, stdio: ["ignore", "pipe", "pipe"] });
    let output = "";
    child.stdout.setEncoding("utf8");
    child.stderr.setEncoding("utf8");
    child.stdout.on("data", (chunk) => (output += chunk));
    child.stderr.on("data", (chunk) => (output += chunk));
    let kill = null;
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      child.kill("SIGTERM");
      kill = setTimeout(() => child.kill("SIGKILL"), 5_000);
    }, timeoutMs);
    child.on("error", (error) => {
      clearTimeout(timer);
      clearTimeout(kill);
      resolve({ status: null, signal: null, output: output + String(error.message) });
    });
    child.on("close", (status, signal) => {
      clearTimeout(timer);
      clearTimeout(kill);
      resolve({ status, signal, output, timedOut });
    });
  });
}

async function runImport(job) {
  const started = Date.now();
  const scratch = mkdtempSync(path.join(os.tmpdir(), "sketch-smoke-"));
  const result = await spawnCollect(binary, job.args, {
    env: { ...process.env, ...scratchHomeEnv(() => scratch) },
  });
  rmSync(scratch, { recursive: true, force: true });
  return {
    ...report(
      job,
      result.status,
      result.output,
      Date.now() - started,
      result.signal,
      result.timedOut,
    ),
    scriptErrors: scriptErrorCount(result.output),
  };
}

export const IMPORT_TRIES = 3;
const CRASH_SIGNALS = new Set(["SIGSEGV", "SIGABRT"]);
const CRASH_CODES = new Set([139, 134]);

// quirk: Godot 4.7.2 threaded font reimport can crash or log SCRIPT ERROR on the first pass before succeeding on retry.
export function importTry({ exit, signal = null, scriptErrors = 0 }) {
  if (exit === 0) return scriptErrors > 0 ? "script errors" : "ok";
  return CRASH_SIGNALS.has(signal) || CRASH_CODES.has(exit) ? "engine crash" : "failed";
}

export async function importWithRetry(name, base, run = runImport, log = console.log) {
  const tries = [];
  for (let attempt = 1; attempt <= IMPORT_TRIES; attempt++) {
    const result = await run({
      label: `${name} import${attempt > 1 ? ` (try ${attempt})` : ""}`,
      args: [...base, "--import"],
    });
    const outcome = importTry(result);
    tries.push({ ...result, outcome });
    if (outcome === "ok") return { ok: true, results: [result], tries };
    log(
      `${name} import try ${attempt} of ${IMPORT_TRIES}: ${outcome} (exit=${result.exit ?? result.signal ?? "none"})${attempt < IMPORT_TRIES ? "; trying again" : ""}`,
    );
  }
  return { ok: false, results: tries, tries };
}

// quirk: A GDScript exception can unwind the only coroutine that would quit the tree.
export function stopOnScriptError(child, planted = 0) {
  let failed = false;
  let seen = 0;
  for (const input of [child.stdout, child.stderr]) {
    createInterface({ input }).on("line", (line) => {
      if (!failed && /^SCRIPT ERROR:/.test(line) && ++seen > planted) {
        failed = true;
        child.kill("SIGKILL");
      }
    });
  }
  return () => failed;
}

function runAsync(job) {
  return new Promise((resolve) => {
    const started = Date.now();
    const dataHome = mkdtempSync(path.join(os.tmpdir(), "sketch-smoke-"));
    const child = spawn(testEngine.binary, job.args, {
      env: { ...process.env, ...testEngine.env, ...userDataEnv(dataHome) },
    });
    const scriptFailed = stopOnScriptError(child, job.planted);
    let output = "";
    child.stdout.on("data", (chunk) => (output += chunk));
    child.stderr.on("data", (chunk) => (output += chunk));
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      child.kill("SIGKILL");
    }, job.timeoutMs || TIMEOUT_MS);
    child.on("close", (code, signal) => {
      clearTimeout(timer);
      rmSync(dataHome, { recursive: true, force: true });
      const exit = scriptFailed() ? 1 : code;
      const settled = settleScriptErrors(output, job.planted, timedOut);
      resolve(report(job, exit, settled, Date.now() - started, signal, timedOut));
    });
  });
}

function readSmokeTimings(file = TIMINGS_FILE) {
  try {
    return JSON.parse(readFileSync(file, "utf8")).tests ?? {};
  } catch {
    return {};
  }
}

export const SHARED_RED = "RED IN A SHARED START, GREEN ALONE";

export function sharedRedLines(label, lines) {
  return [`${SHARED_RED} ${label}`, ...lines.map((line) => "  >> " + line)];
}

let warmBatchLeaks = 0;

async function runBatchJobs(batchJobs) {
  const directory = batchJobs[0].directory;
  const fixedFps = batchJobs[0].fixedFps ?? null;
  const fixedFpsArgs = fixedFps ? ["--fixed-fps", String(fixedFps)] : [];
  const rels = batchJobs.map((job) => job.rel);
  const limits = new Map(batchJobs.map((job) => [job.rel, job.timeoutMs]));
  const longest = Math.max(...limits.values());
  const dataHome = mkdtempSync(path.join(os.tmpdir(), "sketch-smoke-"));
  const started = Date.now();
  const result = await new Promise((resolve) => {
    const child = spawn(
      testEngine.binary,
      ["--headless", ...fixedFpsArgs, "--path", directory, "--script", "res://tools/test_batch.gd"],
      {
        env: {
          ...process.env,
          ...testEngine.env,
          ...userDataEnv(dataHome),
          SCRAPKEEP_TEST_BATCH: rels.join(","),
        },
      },
    );
    const scriptFailed = stopOnScriptError(child);
    let output = "";
    child.stdout.on("data", (chunk) => (output += chunk));
    child.stderr.on("data", (chunk) => (output += chunk));
    let hung = false;
    let timer;
    const allow = (ms) => {
      clearTimeout(timer);
      timer = setTimeout(() => {
        hung = true;
        child.kill("SIGKILL");
      }, ms);
    };
    allow(longest);
    // quirk: one limit for the whole engine would let a hung test hold it for the sum of all of them.
    createInterface({ input: child.stdout }).on("line", (line) => {
      const start = /^BATCH START (\S+)/.exec(line);
      if (start) allow(limits.get(start[1]) ?? longest);
      else if (/^BATCH END /.test(line)) allow(longest);
    });
    child.on("close", (code, signal) => {
      clearTimeout(timer);
      rmSync(dataHome, { recursive: true, force: true });
      resolve({ code, signal, output, hung, scriptFailed: scriptFailed() });
    });
  });
  const { done, cut, rest, outside } = splitBatch(result.output, rels, Date.now() - started);
  const outsideLeak = batchHasOutsideError(outside);
  if (!outsideLeak && leakedAtExit(outside)) warmBatchLeaks++;
  const unexpectedExit =
    result.signal !== null ||
    result.code === null ||
    (result.code !== 0 && done.every((row) => row.exit === 0));
  const stoppedAtTest = result.hung && (done.length > 0 || cut !== null);
  const sharedReds = new Map();
  for (const row of done) {
    const judged = judge({ test: `res://${row.test}`, status: row.exit, output: row.output });
    if (judged.ok) continue;
    const lines = [...(judged.reason ? [judged.reason] : []), ...failingLines(row.output)];
    sharedReds.set(row.test, lines.length > 0 ? lines : [`exit ${row.exit}`]);
  }
  if (cut)
    sharedReds.set(cut, [
      result.hung
        ? "ran into its time limit"
        : `the game ended in it (${result.signal ?? result.code})`,
    ]);
  const runAlone = async (job) => {
    const row = await runAsync(job);
    const lines = sharedReds.get(job.rel);
    if (!row.ok || !lines) return row;
    for (const line of sharedRedLines(job.label, lines)) console.log(line);
    return { ...row, shared_red: lines };
  };
  if (outsideLeak || (unexpectedExit && !result.scriptFailed && !stoppedAtTest)) {
    const soloResults = [];
    for (const job of batchJobs) soloResults.push(await runAlone(job));
    return soloResults;
  }
  const byRel = new Map(batchJobs.map((job) => [job.rel, job]));
  const out = [];
  const reruns = [];
  for (const row of done) {
    const job = byRel.get(row.test);
    if (!job) continue;
    const verdict = judge({ test: job.test, status: row.exit, output: row.output });
    if (verdict.ok || scriptErrorCount(row.output))
      out.push(report(job, row.exit, row.output, row.ms, null));
    else reruns.push(job);
  }
  for (const rel of [...(cut ? [cut] : []), ...(stoppedAtTest ? [] : rest)]) {
    const job = byRel.get(rel);
    if (job) reruns.push(job);
  }
  const again = stoppedAtTest ? rest.map((rel) => byRel.get(rel)).filter(Boolean) : [];
  for (const job of reruns) out.push(await runAlone(job));
  if (again.length === 1) out.push(await runAsync(again[0]));
  else if (again.length > 1) out.push(...(await runBatchJobs(again)));
  return out;
}

async function pool(
  jobs,
  width,
  { batchSize = SMOKE_BATCH_SIZE_DEFAULT, explicitBatchSize = false } = {},
) {
  const results = [];
  const queue = [...jobs];
  const batchableCount = jobs.filter((job) => job.canBatch).length;
  const effectiveBatchSize =
    batchSize <= 1
      ? 1
      : explicitBatchSize || width <= 1
        ? batchSize
        : Math.min(batchSize, Math.max(2, Math.ceil(batchableCount / width)));
  const effectiveBatchMaxMs = Math.max(BATCH_MAX_MS, effectiveBatchSize * SMOKE_BATCH_MS_PER_PLACE);
  async function worker() {
    while (queue.length > 0) {
      const first = queue[0];
      const batch =
        effectiveBatchSize > 1 && first?.canBatch
          ? takeBatchPacked(
              queue,
              (row) =>
                Boolean(row.canBatch) &&
                row.directory === first.directory &&
                (row.fixedFps ?? null) === (first.fixedFps ?? null),
              effectiveBatchSize,
              effectiveBatchMaxMs,
            )
          : [];
      if (batch.length > 1) {
        results.push(...(await runBatchJobs(batch)));
        continue;
      }
      const job = batch[0] ?? queue.shift();
      results.push(await runAsync(job));
    }
  }
  await Promise.all(Array.from({ length: Math.min(width, jobs.length) }, worker));
  return results;
}

export function writeReceipt(receipt) {
  const file = path.join(
    root,
    "artifacts",
    "local",
    "receipts",
    receiptFileName(receipt.label, receipt.tree, receipt.started_at),
  );
  writeJsonAtomic(file, receipt);
  return file;
}

async function main() {
  const argv = process.argv.slice(2);
  const options = parseArgs(argv, process.env);
  const refusal = gateFlagsError(options);
  if (refusal) {
    console.error(refusal);
    process.exit(2);
  }
  const all = sketchDirectories(path.join(root, "sketches"));
  const error = validateRun(
    options,
    all.map((directory) => path.basename(directory)),
  );
  if (error) {
    console.error(error);
    process.exit(2);
  }
  const sketches =
    options.sketches.length === 0
      ? all
      : all.filter((directory) => options.sketches.includes(path.basename(directory)));
  if (!existsSync(binary)) {
    console.error(`Godot binary not found at ${binary}; set GODOT_BIN`);
    process.exit(2);
  }
  if (sketches.length === 0) {
    console.log("sketch:smoke found no sketches/*/project.godot");
    return;
  }
  const named = options.named;
  const botTierNotRun = [];
  const plans = sketches.map((directory) => {
    const selected = named
      ? selectTests(testScripts(directory), options.tests)
      : testScripts(directory);
    const scripts = selected.filter((script) => {
      const bots = isBot(
        readFileSync(path.join(directory, script.replace(/^res:\/\//, "")), "utf8"),
      );
      if (options.bots) return bots;
      if (named || !bots) return true;
      botTierNotRun.push(path.posix.basename(script));
      return false;
    });
    return { directory, scripts };
  });
  if (named && plans[0].scripts.length === 0) {
    console.error(noMatchMessage(path.basename(plans[0].directory), options.tests));
    process.exit(2);
  }
  if (options.bots && plans.every((plan) => plan.scripts.length === 0)) {
    console.error("sketch:smoke found no bot-tier tests in the selected sketches");
    process.exit(2);
  }
  let scale;
  let batchSize;
  try {
    scale = timeScale();
    batchSize = smokeBatchSize();
  } catch (problem) {
    console.error(`sketch:smoke: ${problem.message}`);
    process.exit(2);
  }
  const explicitBatchSize = Boolean(process.env.SMOKE_BATCH_SIZE);
  if (scale !== 1) console.log(`sketch:smoke: time limits scaled by ${scale} (SMOKE_TIME_SCALE)`);
  const waited = await acquireMachine();
  if (waited > 0) console.log(`sketch:smoke waited ${(waited / 1000).toFixed(0)}s for the machine`);
  const totalTests = plans.reduce((sum, plan) => sum + plan.scripts.length, 0);
  const width = smokeWidth({
    bots: options.bots,
    named,
    testCount: totalTests,
    env: process.env,
  });
  const startedAt = new Date().toISOString();
  const started = Date.now();
  const results = [];
  const expired = [];
  const jobs = [];
  const solo = [];
  const userArgs = options.flags.length > 0 ? ["--", ...options.flags] : [];
  const timings = readSmokeTimings();
  for (const { directory, scripts } of plans) {
    const name = path.relative(root, directory);
    const base = ["--headless", "--path", directory];
    const quarantineRows = readQuarantineEntries(directory);
    const quarantine = new Set(quarantineRows.map((row) => row.test));
    expired.push(...expiredQuarantine(quarantineRows));
    const stampOk =
      process.env.SMOKE_FORCE_IMPORT !== "1" &&
      checkImportStamp(root, name, { godot: godotIdentity(binary) }).ok;
    if (stampOk) {
      const cached = {
        label: `${name} import`,
        ok: true,
        exit: 0,
        ms: 0,
        solo: false,
        passes: 0,
        fails: 0,
        verdict_line: null,
        skips: [],
        test: false,
        quarantined: false,
        signal: null,
      };
      console.log(`PASS ${cached.label} exit=0 0.0s (cached)`);
      results.push(cached);
    } else {
      const imported = await importWithRetry(name, base);
      results.push(...imported.results);
      if (!imported.ok) {
        console.error(
          `${name} import failed ${IMPORT_TRIES} times (${imported.tries.map((row) => row.outcome).join(", ")}); tests not run`,
        );
        process.exit(1);
      }
      writeImportStamp(root, name, { godot: godotIdentity(binary) });
    }
    const hasBatchDriver = existsSync(path.join(directory, "tools", "test_batch.gd"));
    if (!named && !options.bots)
      jobs.push({ label: `${name} boot`, args: [...base, "--quit-after", "300"] });
    for (const script of scripts) {
      const rel = script.replace(/^res:\/\//, "");
      const source = readFileSync(path.join(directory, rel), "utf8");
      const isSoloJob = isSolo(source);
      const fixedFps = testFixedFps(source);
      const fixedFpsArgs = fixedFps ? ["--fixed-fps", String(fixedFps)] : [];
      const timedMs = timings[rel];
      const timeoutMs = testTimeoutMs(source, scale, timedMs);
      const canBatch =
        options.batch &&
        batchSize > 1 &&
        userArgs.length === 0 &&
        hasBatchDriver &&
        !isSoloJob &&
        sharesStart(source, timedMs, rel, (parent) =>
          readFileSync(path.join(directory, parent), "utf8"),
        );
      const job = {
        label: `${name} ${script}`,
        args: [...base, ...fixedFpsArgs, "--script", script, ...userArgs],
        test: script,
        rel,
        directory,
        fixedFps,
        ms: Number.isFinite(timedMs) ? timedMs : SMOKE_BATCH_FALLBACK_MS,
        canBatch,
        planted: plantedScriptErrors(source),
        solo: isSoloJob,
        timeoutMs,
        timedMs,
        quarantined: quarantine.has(path.posix.basename(script, ".gd")),
        quarantine: quarantineRows.find((row) => row.test === path.posix.basename(script, ".gd")),
      };
      (isSoloJob ? solo : jobs).push(job);
    }
  }
  jobs.sort((a, b) => {
    const aBoot = a.test ? 1 : 0;
    const bBoot = b.test ? 1 : 0;
    if (aBoot !== bBoot) return aBoot - bBoot;
    return (b.ms ?? 0) - (a.ms ?? 0);
  });
  results.push(...(await pool(jobs, width, { batchSize, explicitBatchSize })));
  const soloStarted = Date.now();
  results.push(...(await pool(solo, soloWidth(), { batchSize: 1 })));
  const soloSeconds = (Date.now() - soloStarted) / 1000;
  const ok = runPasses(results) && expired.length === 0;
  const slowest = [...results].sort((a, b) => b.ms - a.ms).slice(0, SLOWEST);
  console.log(`slowest ${slowest.length}:`);
  for (const result of slowest) console.log(`  ${(result.ms / 1000).toFixed(1)}s ${result.label}`);
  const skipped = results.filter((result) => result.skips.length > 0);
  if (!named && !options.bots) {
    console.log(`bot tier: ${botTierNotRun.length} not run (npm run sketch:bots)`);
    for (const name of botTierNotRun) console.log(`  ${name}`);
  }
  console.log(`skipped ${skipped.length} (passed without running every check; not a failure):`);
  for (const result of skipped) {
    console.log(`  ${result.label}`);
    for (const line of result.skips.slice(0, 3)) console.log(`    ${line}`);
  }
  const sharedOnly = results.filter((result) => result.shared_red);
  if (sharedOnly.length > 0) {
    console.log(`${sharedOnly.length} tests were red in a shared start and green alone:`);
    for (const result of sharedOnly)
      for (const line of [result.label, ...result.shared_red.map((text) => "  >> " + text)])
        console.log(`  ${line}`);
  }
  const leaks = leakLine(results.map((result) => result.leak).filter(Boolean), warmBatchLeaks);
  if (leaks) console.log(leaks);
  for (const line of quarantineLines(quarantineRecords(results))) console.log(line);
  for (const entry of expired) console.log(expiredLine(entry));
  const unverdicted = results.filter(
    (result) => result.verdict_line === false && result.skips.length === 0 && !result.stopped,
  );
  const { failed, stopped } = quarantineVerdict(results);
  const outcome = runOutcome({ ok, red: failed.length - stopped.length + expired.length });
  if (stopped.length)
    console.log(`${stopped.length} tests have NO VERDICT, run them again: ${stopped.join(", ")}`);
  const names = unverdicted
    .slice(0, 10)
    .map((result) => result.label.replace(/^.* res:\/\/tests\//, ""));
  console.log(
    `${unverdicted.length} tests lack a verdict line${names.length > 0 ? ` (${names.join(", ")}${unverdicted.length > names.length ? ", ..." : ""})` : ""}`,
  );
  console.log(
    `sketch:smoke ${outcome.word}: ${sketches.length} sketches, ${results.length} runs, ${width} at a time, ${solo.length} solo (${soloSeconds.toFixed(0)}s), ${((Date.now() - started) / 1000).toFixed(0)}s. Headless boot and sketch tests only; feel needs Andrew's play.`,
  );
  const receipt = buildReceipt({
    label: options.receipt,
    argv,
    root,
    git: gitState(),
    godot: godotState(),
    sketches: sketches.map((directory) => path.relative(root, directory)),
    flags: options.flags,
    width,
    lockWaitMs: waited,
    startedAt,
    wallMs: Date.now() - started,
    stems: Object.fromEntries(
      sketches.map((directory) => [path.relative(root, directory), countStems(directory)]),
    ),
    results,
    botTierNotRun,
    expired,
    timeScale: scale,
  });
  const receiptFailure = emitReceipt(receipt);
  process.exit(receiptFailure ?? outcome.exit);
}

if (isMain(import.meta.url)) {
  const { problem } = parseArgs(process.argv.slice(2));
  if (problem) {
    console.error(problem);
    process.exit(2);
  }
  await enterQueue({ cores: CORES.fast, kind: "headless", label: "smoke" });
  main();
}
