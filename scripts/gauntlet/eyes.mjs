#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { randomBytes, randomInt } from "node:crypto";
import {
  closeSync,
  copyFileSync,
  existsSync,
  mkdirSync,
  openSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
export const FRAME = { width: 1280, height: 720, fps: 30 };
export const STRIP_FRAMES = 8;
export const SHEET_FRAMES = 16;
export const DETAIL_FRAMES = 6;
export const PACK_FILES = ["clip.mp4", "strip.png", "sheet.png"];
export const PERF_LOCK = "/tmp/scrapkeep-gpu-perf.lock";

export const PERF_LOCK_WAIT_S = 7200;
export const FILM_SLOTS = 4;
export const COORD_FILM_SLOTS = 2;
export const FILM_SLOT_BUSY = 211;
export const FILM_QUEUE_DIR = "/tmp/scrapkeep-film-queue";
export const COORD_FILM_QUEUE_DIR = "/tmp/scrapkeep-film-coord-queue";

export function filmSlotLock(i) {
  return `/tmp/scrapkeep-film-slot-${i}.lock`;
}

export function coordSlotLock(i) {
  return `/tmp/scrapkeep-film-coord-${i}.lock`;
}

const PERL_FILM_SLOT =
  'use Fcntl ":flock"; my $s = shift @ARGV; open(S, ">>", $s) or die "$s: $!\\n"; ' +
  `flock(S, LOCK_EX | LOCK_NB) or exit ${FILM_SLOT_BUSY}; ` +
  "my $r = system(@ARGV); exit($r == -1 ? 127 : $r & 127 ? 128 + ($r & 127) : $r >> 8)";
const PERL_FILM_SLOT_TICKET =
  'use Fcntl ":flock"; my ($s, $t) = splice(@ARGV, 0, 2); open(S, ">>", $s) or die "$s: $!\\n"; ' +
  `flock(S, LOCK_EX | LOCK_NB) or exit ${FILM_SLOT_BUSY}; ` +
  "unlink $t; my $r = system(@ARGV); exit($r == -1 ? 127 : $r & 127 ? 128 + ($r & 127) : $r >> 8)";
const PERL_SHARED_LOCK =
  'use Fcntl ":flock"; my ($l, $w) = splice(@ARGV, 0, 2); open(F, ">>", $l) or die "$l: $!\\n"; ' +
  '$SIG{ALRM} = sub { die "perf lock wait timed out\\n" }; alarm $w; flock(F, LOCK_SH) or die "$l: $!\\n"; ' +
  "alarm 0; my $r = system(@ARGV); exit($r == -1 ? 127 : $r & 127 ? 128 + ($r & 127) : $r >> 8)";

export function sharedLockCommand(
  command,
  args,
  {
    lock = null,
    waitS = PERF_LOCK_WAIT_S,
    slot = null,
    ticket = null,
    platform = process.platform,
    hasFlock = () => spawnSync("flock", ["--version"]).status === 0,
  } = {},
) {
  if (!lock) return { command, args };
  if (platform === "linux" && hasFlock()) {
    const shared = ["--shared", "--timeout", String(waitS), lock, command, ...args];
    if (!slot) return { command: "flock", args: shared };
    const busy = ["--conflict-exit-code", String(FILM_SLOT_BUSY)];
    const inner = ticket
      ? ["sh", "-c", 'rm -f "$1"; shift; exec "$@"', "_", ticket, "flock", ...shared]
      : ["flock", ...shared];
    return {
      command: "flock",
      args: ["--exclusive", "--nonblock", ...busy, slot, ...inner],
    };
  }
  if (platform === "darwin") {
    const shared = ["-e", PERL_SHARED_LOCK, lock, String(waitS), command, ...args];
    if (!slot) return { command: "perl", args: shared };
    if (ticket) {
      return {
        command: "perl",
        args: ["-e", PERL_FILM_SLOT_TICKET, slot, ticket, "perl", ...shared],
      };
    }
    return { command: "perl", args: ["-e", PERL_FILM_SLOT, slot, "perl", ...shared] };
  }
  return { command, args };
}

function isPidAlive(pid) {
  if (!Number.isInteger(pid) || pid <= 1) return false;
  try {
    process.kill(pid, 0);
    return true;
  } catch (err) {
    return err?.code === "EPERM";
  }
}

function createTicket(queueDir, priority = 1, pid = process.pid) {
  mkdirSync(queueDir, { recursive: true });
  const name = `${priority}-${String(Date.now()).padStart(14, "0")}-${String(pid).padStart(7, "0")}-${randomBytes(3).toString("hex")}.ticket`;
  const ticketPath = path.join(queueDir, name);
  const draft = `${ticketPath}.tmp`;
  writeFileSync(draft, String(pid));
  renameSync(draft, ticketPath);
  return { name, path: ticketPath };
}

export function isTicketHead(queueDir, myName, isAlive = isPidAlive) {
  let entries;
  try {
    entries = readdirSync(queueDir)
      .filter((f) => f.endsWith(".ticket"))
      .sort();
  } catch {
    return true;
  }
  for (const name of entries) {
    if (name === myName) return true;
    const full = path.join(queueDir, name);
    let pid;
    try {
      pid = Number(readFileSync(full, "utf8").trim());
    } catch {
      continue;
    }
    if (isAlive(pid)) return false;
    rmSync(full, { force: true });
  }
  return true;
}

const LOCK_TABLE = "/proc/locks";

function devicePair(dev) {
  const d = BigInt(dev);
  const hex = (n) => n.toString(16).padStart(2, "0");
  return `${hex((d >> 8n) & 0xfffn)}:${hex((d & 0xffn) | ((d >> 12n) & 0xfff00n))}`;
}

// quirk: Linux keeps granting shared flock holds while an exclusive request waits, so films read the queued ("->") readings from /proc/locks.
export function lockTableKey({ dev, ino }) {
  return `${devicePair(dev)}:${ino}`;
}

export function queuedReadings(table, file) {
  const key = lockTableKey(file);
  const pids = new Set();
  for (const line of table.split("\n")) {
    const match = /^\d+:\s+->\s+FLOCK\s+\S+\s+WRITE\s+(\d+)\s+(\S+)\s/.exec(line);
    if (match !== null && match[2] === key) pids.add(Number(match[1]));
  }
  return pids;
}

export function hasActiveReader(table, file) {
  const key = lockTableKey(file);
  for (const line of table.split("\n")) {
    const match = /^\d+:\s+FLOCK\s+\S+\s+READ\s+\d+\s+(\S+)\s/.exec(line);
    if (match !== null && match[1] === key) return true;
  }
  return false;
}

export function waitForWriterTurn(
  lock,
  {
    waitS = PERF_LOCK_WAIT_S,
    table = () => (existsSync(LOCK_TABLE) ? readFileSync(LOCK_TABLE, "utf8") : ""),
    now = Date.now,
    pauseMs = 2000,
  } = {},
) {
  closeSync(openSync(lock, "a"));
  const file = statSync(lock);
  const deadline = now() + waitS * 1000;
  for (;;) {
    const snapshot = table();
    if (!hasActiveReader(snapshot, file) || queuedReadings(snapshot, file).size === 0) break;
    if (now() >= deadline)
      throw new Error(`active readers stayed ahead of a queued writer on ${lock} for ${waitS}s`);
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, pauseMs);
  }
  return Math.max(1, Math.ceil((deadline - now()) / 1000));
}

export function waitForQueuedReadings(
  lock,
  {
    waitS = PERF_LOCK_WAIT_S,
    table = () => (existsSync(LOCK_TABLE) ? readFileSync(LOCK_TABLE, "utf8") : ""),
    now = Date.now,
    pauseMs = 2000,
    ahead = null,
  } = {},
) {
  closeSync(openSync(lock, "a"));
  const file = statSync(lock);
  const deadline = now() + waitS * 1000;
  const target = ahead ?? queuedReadings(table(), file);
  for (;;) {
    const queued = queuedReadings(table(), file);
    if (![...target].some((pid) => queued.has(pid))) break;
    if (now() >= deadline) throw new Error(`a perf reading stayed queued on ${lock} for ${waitS}s`);
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, pauseMs);
  }
  return Math.max(1, Math.ceil((deadline - now()) / 1000));
}

export function runFilm(
  command,
  args,
  options,
  {
    lock = PERF_LOCK,
    slots = FILM_SLOTS,
    slotLock = filmSlotLock,
    queueDir = slotLock === filmSlotLock ? FILM_QUEUE_DIR : null,
    priority = 1,
    waitS = PERF_LOCK_WAIT_S,
    pauseMs = 2000,
    platform = process.platform,
    table = () => (existsSync(LOCK_TABLE) ? readFileSync(LOCK_TABLE, "utf8") : ""),
    ahead = null,
    yieldOnActiveRead = false,
  } = {},
) {
  if (!lock) return spawnSync(command, args, options);
  const flockHere = platform === "linux" && spawnSync("flock", ["--version"]).status === 0;
  closeSync(openSync(lock, "a"));
  const queuedAhead = ahead ?? queuedReadings(table(), statSync(lock));
  const deadline = Date.now() + waitS * 1000;
  const initialLeft = Math.max(1, Math.ceil((deadline - Date.now()) / 1000));
  waitForQueuedReadings(lock, {
    waitS: initialLeft,
    table,
    pauseMs,
    ahead: queuedAhead,
  });
  const ticket = queueDir ? createTicket(queueDir, priority) : null;
  try {
    for (;;) {
      const left = Math.max(1, Math.ceil((deadline - Date.now()) / 1000));
      let lockWaitS = waitForQueuedReadings(lock, {
        waitS: left,
        table,
        pauseMs,
        ahead: queuedAhead,
      });
      if (yieldOnActiveRead) {
        lockWaitS = waitForWriterTurn(lock, { waitS: lockWaitS, table, pauseMs });
      }
      if (!ticket || isTicketHead(queueDir, ticket.name)) {
        for (let i = 0; i < slots; i++) {
          const launch = sharedLockCommand(command, args, {
            lock,
            waitS: lockWaitS,
            slot: slotLock(i),
            ticket: ticket?.path ?? null,
            platform,
            hasFlock: () => flockHere,
          });
          const res = spawnSync(launch.command, launch.args, options);
          if (res.status !== FILM_SLOT_BUSY) return res;
        }
      }
      if (Date.now() >= deadline)
        throw new Error(`all ${slots} film slots stayed busy for ${waitS}s`);
      const sleepMs = ticket
        ? isTicketHead(queueDir, ticket.name)
          ? Math.min(pauseMs, 250)
          : Math.min(pauseMs, 500)
        : pauseMs;
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, sleepMs);
    }
  } finally {
    if (ticket) rmSync(ticket.path, { force: true });
  }
}

const NORMALIZE = `scale=${FRAME.width}:${FRAME.height}:force_original_aspect_ratio=decrease,pad=${FRAME.width}:${FRAME.height}:(ow-iw)/2:(oh-ih)/2,fps=${FRAME.fps}`;

function run(cmd, args, opts = {}) {
  const res = spawnSync(cmd, args, { encoding: "utf8", maxBuffer: 64 * 1024 * 1024, ...opts });
  if (res.error) throw res.error;
  if (res.status !== 0) {
    const tail = `${res.stderr ?? ""}${res.stdout ?? ""}`.trim().split("\n").slice(-8).join("\n");
    throw new Error(`${cmd} exited ${res.status}: ${tail}`);
  }
  return res.stdout;
}

export function markWindow(receipt) {
  const marks = (receipt?.steps ?? [])
    .map((s) => s?.data)
    .filter(
      (d) =>
        d && typeof d === "object" && typeof d.label === "string" && Number.isInteger(d.process),
    );
  const start = marks.find((m) => m.label !== "end");
  if (!start) return { start: 0, end: null, label: null };
  const end = marks.find((m) => m.label === "end" && m.process > start.process);
  return { start: start.process, end: end ? end.process : null, label: start.label };
}

export function evenTimes(duration, count, margin = 0.02) {
  const span = Math.max(0, duration * (1 - 2 * margin));
  if (count <= 1) return [duration / 2];
  return Array.from(
    { length: count },
    (_, i) => +(duration * margin + (span * i) / (count - 1)).toFixed(3),
  );
}

export function probeDuration(file) {
  const out = run("ffprobe", [
    "-v",
    "error",
    "-show_entries",
    "format=duration",
    "-of",
    "csv=p=0",
    file,
  ]);
  const d = Number(out.trim());
  if (!Number.isFinite(d) || d <= 0) throw new Error(`could not read a duration from ${file}`);
  return d;
}

function grab(file, t, outPng, width) {
  run("ffmpeg", [
    "-v",
    "error",
    "-y",
    "-ss",
    String(t),
    "-i",
    file,
    "-frames:v",
    "1",
    "-vf",
    `scale=${width}:-2`,
    outPng,
  ]);
}

function tile(pngs, cols, outPng, labels = null) {
  const args = [];
  if (labels) {
    pngs.forEach((p, i) => args.push("-label", labels[i], p));
  } else {
    args.push(...pngs);
  }
  args.push(
    "-tile",
    `${cols}x`,
    "-geometry",
    "+3+3",
    "-background",
    "#111111",
    "-fill",
    "#dddddd",
    "-pointsize",
    "18",
    outPng,
  );
  run("magick", ["montage", ...args]);
}

export function buildSheets(clip, outDir) {
  mkdirSync(path.join(outDir, "frames"), { recursive: true });
  const work = path.join(outDir, ".work");
  mkdirSync(work, { recursive: true });
  const duration = probeDuration(clip);
  const stripTimes = evenTimes(duration, STRIP_FRAMES);
  const stripPngs = stripTimes.map((t, i) => {
    const p = path.join(work, `s${i}.png`);
    grab(clip, t, p, 480);
    return p;
  });
  tile(
    stripPngs,
    4,
    path.join(outDir, "strip.png"),
    stripTimes.map((t) => `${t.toFixed(1)}s`),
  );
  const sheetPngs = evenTimes(duration, SHEET_FRAMES).map((t, i) => {
    const p = path.join(work, `g${i}.png`);
    grab(clip, t, p, 320);
    return p;
  });
  tile(sheetPngs, 4, path.join(outDir, "sheet.png"));
  const detail = evenTimes(duration, DETAIL_FRAMES, 0.05).map((t, i) => {
    const p = path.join(outDir, "frames", `f${i + 1}.png`);
    grab(clip, t, p, FRAME.width);
    return { file: `frames/f${i + 1}.png`, t };
  });
  rmSync(work, { recursive: true, force: true });
  const meta = {
    duration: +duration.toFixed(3),
    fps: FRAME.fps,
    strip_times: stripTimes,
    frames: detail,
  };
  writeFileSync(path.join(outDir, "meta.json"), JSON.stringify(meta, null, 2) + "\n");
  return meta;
}

export function normalizeClip(input, outClip, { start = null, end = null, fps = null } = {}) {
  const args = ["-v", "error", "-y"];
  if (start !== null && fps) args.push("-ss", (start / fps).toFixed(4));
  else if (start !== null) args.push("-ss", String(start));
  args.push("-i", input);
  if (end !== null && start !== null) {
    const dur = fps ? (end - start) / fps : end - start;
    args.push("-t", dur.toFixed(4));
  }
  args.push(
    "-map_metadata",
    "-1",
    "-vf",
    NORMALIZE,
    "-c:v",
    "libx264",
    "-crf",
    "18",
    "-preset",
    "fast",
  );
  args.push(
    "-pix_fmt",
    "yuv420p",
    "-c:a",
    "aac",
    "-b:a",
    "128k",
    "-movflags",
    "+faststart",
    outClip,
  );
  run("ffmpeg", args);
}

export function captureArgs({
  script,
  out,
  ref,
  seed,
  table,
  size,
  fps,
  timeoutMs,
  root = REPO_ROOT,
}) {
  const args = [path.join(root, "scripts", "dev-console.mjs"), "run", script, "--drawn"];
  args.push("--movie", path.join(out, "raw.avi"), "--fps", String(fps ?? FRAME.fps));
  args.push(
    "--out",
    path.join(out, "run"),
    "--json",
    "--size",
    size ?? `${FRAME.width}x${FRAME.height}`,
  );
  args.push("--timeout", String(timeoutMs ?? 600_000));
  if (ref) args.push("--ref", ref);
  if (seed !== null && seed !== undefined) args.push("--seed", String(seed));
  if (table) args.push("--table", table);
  return args;
}

export function capture({
  script,
  out,
  ref = null,
  seed = null,
  table = null,
  size = null,
  fps = FRAME.fps,
  timeoutMs = null,
  keepRaw = false,
  root = REPO_ROOT,
  perfLock = PERF_LOCK,
  ahead = null,
  slots = FILM_SLOTS,
  slotLock = filmSlotLock,
  queueDir = undefined,
  yieldOnActiveRead = false,
}) {
  if (!script) throw new Error("capture needs --script <file|commands>");
  if (!out) throw new Error("capture needs --out <dir>");
  const absOut = path.resolve(out);
  mkdirSync(absOut, { recursive: true });
  const scriptArg = existsSync(script) ? `@${path.resolve(script)}` : script;
  const started = Date.now();
  const res = runFilm(
    process.execPath,
    captureArgs({ script: scriptArg, out: absOut, ref, seed, table, size, fps, timeoutMs, root }),
    { encoding: "utf8", cwd: root, maxBuffer: 64 * 1024 * 1024 },
    { lock: perfLock, ahead, slots, slotLock, queueDir, yieldOnActiveRead },
  );
  let payload = null;
  try {
    payload = JSON.parse(res.stdout);
  } catch {
    payload = null;
  }
  const raw = path.join(absOut, "raw.avi");
  if (!payload || !existsSync(raw)) {
    const why = `${res.stderr ?? ""}${res.stdout ?? ""}`.trim().split("\n").slice(-12).join("\n");
    throw new Error(`capture failed before any video was written:\n${why}`);
  }
  const window = markWindow(payload.receipt);
  normalizeClip(raw, path.join(absOut, "clip.mp4"), { start: window.start, end: window.end, fps });
  const meta = buildSheets(path.join(absOut, "clip.mp4"), absOut);
  if (!keepRaw) rmSync(raw, { force: true });
  const record = {
    ok: Boolean(payload.ok),
    ref: payload.ref ?? ref ?? "working tree",
    sha: payload.sha ?? null,
    window,
    duration: meta.duration,
    steps_failed: (payload.receipt?.steps ?? [])
      .filter((s) => s && s.ok === false)
      .map((s) => s.cmd),
    issues: payload.issues ?? [],
    ms: Date.now() - started,
  };
  writeFileSync(path.join(absOut, "capture.json"), JSON.stringify(record, null, 2) + "\n");
  return record;
}

function copyPack(src, dest) {
  mkdirSync(path.join(dest, "frames"), { recursive: true });
  for (const f of PACK_FILES) {
    const from = path.join(src, f);
    if (!existsSync(from)) throw new Error(`${src} is missing ${f}; run capture or sheets first`);
    copyFileSync(from, path.join(dest, f));
  }
  for (let i = 1; i <= DETAIL_FRAMES; i++) {
    const from = path.join(src, "frames", `f${i}.png`);
    if (existsSync(from)) copyFileSync(from, path.join(dest, "frames", `f${i}.png`));
  }
}

function montagePair(xStrip, yStrip, outPng) {
  run("magick", [
    "montage",
    "-label",
    "X",
    xStrip,
    "-label",
    "Y",
    yStrip,
    "-tile",
    "1x",
    "-geometry",
    "+4+8",
    "-background",
    "#111111",
    "-fill",
    "#ffffff",
    "-pointsize",
    "28",
    outPng,
  ]);
}

export function sealPair({ a, b, out, key, flip = null, montage = montagePair }) {
  if (!a || !b || !out || !key)
    throw new Error("pair needs --a <dir> --b <dir> --out <dir> --key <file>");
  const absOut = path.resolve(out);
  const absKey = path.resolve(key);
  const rel = path.relative(absOut, absKey);
  if (!rel.startsWith("..") && !path.isAbsolute(rel)) {
    throw new Error("the key must live outside the folder the judge reads");
  }
  const aFirst = flip === null ? randomInt(2) === 0 : !flip;
  const [x, y] = aFirst ? [a, b] : [b, a];
  rmSync(absOut, { recursive: true, force: true });
  copyPack(path.resolve(x), path.join(absOut, "X"));
  copyPack(path.resolve(y), path.join(absOut, "Y"));
  montage(
    path.join(absOut, "X", "strip.png"),
    path.join(absOut, "Y", "strip.png"),
    path.join(absOut, "pair.png"),
  );
  mkdirSync(path.dirname(absKey), { recursive: true });
  const sealed = {
    X: aFirst ? "a" : "b",
    Y: aFirst ? "b" : "a",
    a: path.resolve(a),
    b: path.resolve(b),
  };
  writeFileSync(absKey, JSON.stringify(sealed, null, 2) + "\n");
  return { out: absOut, key: absKey };
}

export function unseal({ key, pick }) {
  const sealed = JSON.parse(readFileSync(path.resolve(key), "utf8"));
  const want = String(pick ?? "").toUpperCase();
  if (want !== "X" && want !== "Y") throw new Error(`pick must be X or Y; got "${pick}"`);
  const winner = sealed[want];
  return { pick: want, winner, winner_dir: sealed[winner], loser: winner === "a" ? "b" : "a" };
}

export function loadLanes(file = path.join(REPO_ROOT, "scripts", "gauntlet", "lanes.json")) {
  const lanes = JSON.parse(readFileSync(file, "utf8")).lanes ?? [];
  for (const lane of lanes) {
    if (!/\bmark (?!end\b)\w+/.test(lane.script) || !/\bmark end\b/.test(lane.script)) {
      throw new Error(`lane ${lane.key} must mark a start and an end`);
    }
    if (!/;\s*quit\s*$/.test(lane.script)) throw new Error(`lane ${lane.key} must end with quit`);
    if (/(^|;)\s*time\b/.test(lane.script)) {
      throw new Error(
        `lane ${lane.key} must film at real speed, like its bar: drop its time command`,
      );
    }
  }
  return lanes;
}

export function findLane(key, lanes = loadLanes()) {
  const lane = lanes.find((l) => l.key === key);
  if (!lane) throw new Error(`unknown lane "${key}"; lanes: ${lanes.map((l) => l.key).join(", ")}`);
  return lane;
}

export function parseArgs(argv) {
  const [command, ...rest] = argv;
  const flags = {};
  const positionals = [];
  for (let i = 0; i < rest.length; i++) {
    const arg = rest[i];
    if (arg === "--keep-raw") flags.keepRaw = true;
    else if (arg === "--no-perf-lock") flags.noPerfLock = true;
    else if (arg.startsWith("--")) {
      if (i + 1 >= rest.length) throw new Error(`${arg} needs a value`);
      flags[arg.slice(2).replace(/-([a-z])/g, (_, c) => c.toUpperCase())] = rest[++i];
    } else positionals.push(arg);
  }
  return { command: command ?? "help", flags, positionals };
}

const HELP = `Usage: node scripts/gauntlet/eyes.mjs <command> [options]

  lane <key> --out <dir> [--ref <git-ref>]
      Film one gauntlet lane with its fixed script from scripts/gauntlet/lanes.json.
  lanes
      List the lanes, what each is judged on, and its bar.
  capture --script <file|"cmds"> --out <dir> [--ref <git-ref>] [--seed n] [--table t] [--keep-raw]
      Film the game offscreen. The clip runs from the first "mark <label>" to "mark end".
      Writes clip.mp4, strip.png, sheet.png, frames/f1..f6.png, meta.json, capture.json.
  cut <video> --out <dir> [--start s] [--end s]
      Normalize any footage (reference clips) to the same 1280x720 30 fps frame and sheets.
  sheets <clip.mp4> --out <dir>
      Rebuild strip, sheet and frames for an existing clip.
  pair --a <dir> --b <dir> --out <dir> --key <file>
      Blind A/B pack: a random side becomes X, the other Y. The key stays outside --out.
  unseal --key <file> --pick X|Y
      Say which source the judge picked.
  hold -- <command> [args...]
      Run a film you drive yourself the way lane and capture do: take one of the
      machine's four film slots, wait out any queued reading, then hold the perf lock shared.

  lane and capture take --no-perf-lock to film inside your own locked reading.`;

export function holdForFilm(command, { lock = PERF_LOCK, slotLock = filmSlotLock } = {}) {
  if (command.length === 0) throw new Error("hold -- <command> [args...]");
  const res = runFilm(command[0], command.slice(1), { stdio: "inherit" }, { lock, slotLock });
  if (res.error) throw res.error;
  return res.status ?? 1;
}

export function main(argv = process.argv.slice(2)) {
  if (argv[0] === "hold") return holdForFilm(argv.slice(argv[1] === "--" ? 2 : 1));
  const { command, flags, positionals } = parseArgs(argv);
  const num = (v) => (v === undefined ? null : Number(v));
  let result;
  if (command === "lane") {
    const lane = findLane(positionals[0]);
    if (!flags.out) throw new Error("lane <key> --out <dir>");
    result = capture({
      script: lane.script,
      out: flags.out,
      ref: flags.ref ?? null,
      seed: 7,
      timeoutMs: num(flags.timeout),
      keepRaw: Boolean(flags.keepRaw),
      perfLock: flags.noPerfLock ? null : PERF_LOCK,
    });
    result.lane = lane.key;
    writeFileSync(
      path.join(path.resolve(flags.out), "capture.json"),
      JSON.stringify(result, null, 2) + "\n",
    );
  } else if (command === "lanes") {
    result = loadLanes().map((l) => ({ key: l.key, name: l.name, judge: l.judge, bar: l.bar }));
  } else if (command === "capture") {
    result = capture({
      script: flags.script,
      out: flags.out,
      ref: flags.ref ?? null,
      seed: flags.seed ?? null,
      table: flags.table ?? null,
      size: flags.size ?? null,
      timeoutMs: num(flags.timeout),
      keepRaw: Boolean(flags.keepRaw),
      perfLock: flags.noPerfLock ? null : PERF_LOCK,
    });
  } else if (command === "cut") {
    if (!positionals[0] || !flags.out) throw new Error("cut <video> --out <dir>");
    mkdirSync(path.resolve(flags.out), { recursive: true });
    const clip = path.join(path.resolve(flags.out), "clip.mp4");
    normalizeClip(path.resolve(positionals[0]), clip, {
      start: num(flags.start),
      end: num(flags.end),
    });
    result = buildSheets(clip, path.resolve(flags.out));
  } else if (command === "sheets") {
    if (!positionals[0] || !flags.out) throw new Error("sheets <clip.mp4> --out <dir>");
    result = buildSheets(path.resolve(positionals[0]), path.resolve(flags.out));
  } else if (command === "pair") {
    result = sealPair({ a: flags.a, b: flags.b, out: flags.out, key: flags.key });
  } else if (command === "unseal") {
    result = unseal({ key: flags.key, pick: flags.pick });
  } else {
    console.log(HELP);
    return command === "help" ? 0 : 2;
  }
  console.log(JSON.stringify(result, null, 2));
  return 0;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    process.exitCode = main();
  } catch (err) {
    console.error(`eyes: ${err.message}`);
    process.exitCode = 1;
  }
}
