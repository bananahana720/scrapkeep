#!/usr/bin/env node
import { spawn, spawnSync } from "node:child_process";
import {
  accessSync,
  constants,
  existsSync,
  lstatSync,
  readFileSync,
  realpathSync,
  statfsSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { gitExec, gitOptional } from "./lib/git.mjs";
import { strayStateDirs } from "./lib/godot-runtime.mjs";
import {
  loadPrivateWords,
  scanChanges,
  scanCommits,
  suspectCommits,
} from "./lib/private-words.mjs";
import { findStates, gigabytes, measureState, statesDir } from "./lib/state-folders.mjs";
import { DEFAULT_SKETCH, checkImportStamp } from "./import-stamp.mjs";
import { lookWith } from "./look-with.mjs";
import { replayedFiles } from "./merge-replayed.mjs";
import { staleMaps } from "./park-bakes.mjs";

const HELP = `Usage: npm run preflight [-- --base <ref>] [--no-fetch] [file you will change ...]

Run it before you start anything. In under ten seconds it says what is wrong and the command that
repairs it: the base of your branch, the import cache, memory and /tmp, the queues, save folders,
baked maps, git hooks, private words in your changes, old private game folders, and whether a group being joined changed your
files too, and how to look at what your files change. Name the files you are about to change to hear that before you start.

  --base <ref>   the commit your branch must contain (default: origin/t3/trunk; while there is none,
                 any origin/t3/round35* branch will do)
  --no-fetch     compare with the last fetched copy of the base

It ends with exit 1 when something needs repair. A "note" line never fails it.`;

const BASE_PATTERNS = ["t3/trunk", "t3/round35"];
const GROUP_REFS = ["refs/heads/t3/join-*", "refs/remotes/origin/t3/morning-*"];
const GROUP_FRESH_SECONDS = 48 * 3600;
const GROUP_SHOWN = 6;
const OLD_BASE_SECONDS = 2 * 3600;
const GB = 1024 ** 3;
const STATES_LIMIT = 5e9;
const STATES_BUDGET_MS = 1500;

const ok = (name, text) => ({ level: "ok", name, text });
const note = (name, text, repair) => ({ level: "note", name, text, repair });
const fail = (name, text, repair) => ({ level: "FAIL", name, text, repair });

function run(command, args, { cwd, timeout }) {
  return new Promise((resolve) => {
    let stdout = "";
    const child = spawn(command, args, {
      cwd,
      detached: true,
      stdio: ["ignore", "pipe", "ignore"],
      env: { ...process.env, GIT_TERMINAL_PROMPT: "0" },
    });
    let done = false;
    const finish = (status) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      resolve({ status, stdout });
    };
    const timer = setTimeout(() => {
      try {
        process.kill(-child.pid, "SIGKILL");
      } catch {}
      child.stdout.destroy();
      finish(null);
    }, timeout);
    child.stdout.on("data", (chunk) => (stdout += chunk));
    child.on("error", () => finish(null));
    child.on("close", finish);
  });
}

function executable(file) {
  try {
    accessSync(file, constants.X_OK);
    return true;
  } catch {
    return false;
  }
}

export function queuePrograms(env = process.env, home = os.homedir()) {
  const cpuq = path.join(home, ".local", "bin", "cpuq");
  const macq = [...String(env.PATH ?? "").split(path.delimiter), path.join(home, ".local", "bin")]
    .filter(Boolean)
    .map((dir) => path.join(dir, "macq"))
    .find(executable);
  return { cpuq: executable(cpuq) ? cpuq : null, macq: macq ?? null };
}

export async function fetchBase(root, explicit) {
  const refs = [...BASE_PATTERNS, "t3/morning-"]
    .map((name) => `+refs/heads/${name}*:refs/remotes/origin/${name}*`)
    .concat(
      explicit?.startsWith("origin/")
        ? [`+refs/heads/${explicit.slice(7)}:refs/remotes/${explicit}`]
        : [],
    );
  const got = await run("git", ["fetch", "-q", "--no-tags", "origin", ...refs], {
    cwd: root,
    timeout: 4500,
  });
  return got.status === 0;
}

export function baseCandidates(root) {
  const has = (ref) =>
    gitOptional(["rev-parse", "--verify", "-q", `${ref}^{commit}`], { cwd: root });
  if (has("origin/t3/trunk")) return ["origin/t3/trunk"];
  const joined = gitOptional(
    [
      "for-each-ref",
      "--sort=-committerdate",
      "--format=%(refname:short)",
      "refs/remotes/origin/t3/round35*",
    ],
    { cwd: root },
  );
  return joined ? joined.split("\n") : ["origin/main"];
}

export function defaultBase(root) {
  const behind = (ref) =>
    Number(gitOptional(["rev-list", "--count", `HEAD..${ref}`], { cwd: root }));
  return baseCandidates(root)
    .map((ref) => ({ ref, missing: behind(ref) }))
    .sort((a, b) => a.missing - b.missing)[0].ref;
}

export function checkBase(root, { base, explicit = false, now = Date.now() / 1000 }) {
  if (gitOptional(["rev-parse", "--verify", "-q", `${base}^{commit}`], { cwd: root }) === null) {
    return fail("base", `there is no commit called ${base}`, "git fetch origin");
  }
  const behind = Number(gitOptional(["rev-list", "--count", `HEAD..${base}`], { cwd: root }));
  if (behind === 0) {
    const newest = baseCandidates(root)[0];
    const other =
      !explicit && newest !== base && newest !== "origin/main"
        ? `; ${newest} is newer and holds work you do not have`
        : "";
    return ok("base", `your branch contains ${base}${other}`);
  }
  const oldest = Number(
    gitOptional(["log", "--first-parent", "--format=%ct", `HEAD..${base}`], { cwd: root })
      .split("\n")
      .at(-1),
  );
  const hours = ((now - oldest) / 3600).toFixed(1);
  const text = `your branch misses ${behind} commit${behind === 1 ? "" : "s"} of ${base}, the oldest from ${hours} h ago`;
  const repair = `git merge --no-edit ${base}   (or --base <ref> if you build on another)`;
  if (!explicit && now - oldest < OLD_BASE_SECONDS) {
    return note("base", `${text}; it moved since you took it`, repair);
  }
  return fail("base", `${text}; work built on it may have to be redone`, repair);
}

export function checkModules(root) {
  return existsSync(path.join(root, "node_modules"))
    ? ok("tools", "node_modules is there")
    : fail(
        "tools",
        "node_modules is missing, so lint and push checks cannot run",
        "npm run worktree:deps",
      );
}

export function checkHooks(root) {
  return gitOptional(["config", "core.hooksPath"], { cwd: root }) === "scripts/hooks"
    ? ok("hooks", "the push checks are switched on")
    : fail("hooks", "git will push without any check", "npm run hooks:install");
}

export function checkImport(root, { cpuq = null, sketch = DEFAULT_SKETCH } = {}) {
  const importIt = `${cpuq ? `~/.local/bin/cpuq --cores 3 --name ${path.basename(root)}-import -- ` : ""}node scripts/import-stamp.mjs import`;
  const cache = path.join(root, sketch, ".godot");
  if (existsSync(cache) && lstatSync(cache).isSymbolicLink()) {
    return fail(
      "import",
      `${sketch}/.godot is a link to another checkout`,
      `rm ${sketch}/.godot && ${importIt}`,
    );
  }
  const stamp = checkImportStamp(root, sketch, { verifySidecars: true });
  if (stamp.ok) return ok("import", "the import cache fits this commit");
  if (/never imported|uncommitted (sketch )?edits that no import/.test(stamp.reason)) {
    return note("import", `${stamp.reason}. Only needed before you start a game`, importIt);
  }
  return fail("import", `${stamp.reason}, so a game would show old assets`, importIt);
}

export function availableMemory(platform = process.platform) {
  if (platform === "linux") {
    const found = /MemAvailable:\s+(\d+)/.exec(readFileSync("/proc/meminfo", "utf8"));
    return found ? Number(found[1]) * 1024 : os.freemem();
  }
  if (platform === "darwin") {
    const vm = spawnSync("vm_stat", { encoding: "utf8", timeout: 2000 });
    const text = !vm.error && vm.status === 0 ? (vm.stdout ?? "") : "";
    const page = Number(/page size of (\d+)/.exec(text)?.[1] ?? 16384);
    const pages = ["free", "inactive", "speculative", "purgeable"]
      .map((kind) => Number(new RegExp(`Pages ${kind}:\\s+(\\d+)`).exec(text)?.[1] ?? 0))
      .reduce((a, b) => a + b, 0);
    return pages * page || os.freemem();
  }
  return os.freemem();
}

export function diskRoom(dir) {
  const stats = statfsSync(dir);
  return {
    free: stats.bavail * stats.bsize,
    used: 1 - stats.bavail / stats.blocks,
  };
}

export function checkRoom({ memory, tmp, disk, platform = process.platform }) {
  const out = [];
  const gb = (bytes) => `${(bytes / GB).toFixed(0)} GB`;
  if (memory < 4 * GB) {
    out.push(
      fail("memory", `only ${gb(memory)} free, a game needs 6`, "wait for running games to end"),
    );
  } else if (memory < 14 * GB) {
    out.push(note("memory", `${gb(memory)} free; the queue starts no game below 14 GB`));
  } else out.push(ok("memory", `${gb(memory)} free`));
  const tmpText = `/tmp has ${gb(tmp.free)} free`;
  const clean =
    "du -xsh /tmp/* 2>/dev/null | sort -h | tail -5   then move films under artifacts/local/";
  if (tmp.free < 4 * GB || (platform === "linux" && tmp.used > 0.8)) {
    out.push(fail("/tmp", `${tmpText}${platform === "linux" ? " and it is memory" : ""}`, clean));
  } else if (platform === "linux" && tmp.used > 0.5) {
    out.push(note("/tmp", `${tmpText}; it is memory, keep films and copies out of it`, clean));
  } else out.push(ok("/tmp", tmpText));
  if (disk.free < 10 * GB) {
    out.push(
      fail(
        "disk",
        `only ${gb(disk.free)} free beside your worktree`,
        "delete captures that no longer prove anything",
      ),
    );
  }
  return out;
}

export function summarizeCpuq(listing, tree) {
  const lanes = {};
  let lane = "";
  for (const line of listing.split("\n")) {
    const head = /^(cpuq(?:-look)?) (held|wait):$/.exec(line);
    if (head) {
      lane = `${head[1]} ${head[2]}`;
      lanes[lane] = [];
    } else if (line.startsWith("Godot outside")) {
      lane = "outside";
      lanes[lane] = [];
    } else if (lane && line.startsWith("  ")) lanes[lane].push(line.trim());
  }
  const jobs = (key) => lanes[key] ?? [];
  const mine = [...jobs("cpuq held"), ...jobs("cpuq wait")].filter(
    (job) =>
      job
        .replace(/ \(\d+ s\)$/, "")
        .split(" ")
        .at(-1) === tree,
  ).length;
  const parts = [
    `${jobs("cpuq held").length} running, ${jobs("cpuq wait").length} waiting`,
    `look lane ${jobs("cpuq-look held").length} running, ${jobs("cpuq-look wait").length} waiting`,
  ];
  if (jobs("outside").length) parts.push(`${jobs("outside").length} games outside the queue`);
  if (mine >= 2) parts.push(`your worktree has ${mine} jobs there, the next one waits`);
  return parts.join("; ");
}

export async function checkQueue(root, programs) {
  const list = programs.cpuq ?? programs.macq;
  if (!list) return ok("queue", "this machine has no queue");
  const got = await run(list, ["--list"], { timeout: 4000 });
  if (!got.stdout) return note("queue", "the queue did not answer in 4 s", `${list} --list`);
  if (programs.cpuq) return note("queue", summarizeCpuq(got.stdout, path.basename(root)));
  const slots = got.stdout.split("\n").filter((line) => /^(running|waiting):/.test(line));
  return note("queue", slots.join("; "));
}

export function checkSaves(root, env = process.env) {
  const stray = strayStateDirs(env, root);
  if (stray.length) {
    return fail(
      "saves",
      `${stray.map(({ key, value }) => `${key}=${value}`).join(", ")} is outside this worktree; a direct game call is stopped by the safety hook or writes where you do not expect`,
      `unset ${stray.map(({ key }) => key).join(" ")}   (or point them under ${path.join(root, "artifacts", "local")})`,
    );
  }
  const local = path.join(root, "artifacts", "local");
  if (existsSync(local) && !realpathSync(local).startsWith(realpathSync(root) + path.sep)) {
    return fail(
      "saves",
      "artifacts/local leads out of this worktree, so test saves mix with others",
      "replace the link with a folder",
    );
  }
  return ok(
    "saves",
    "npm and node scripts isolate saves; a direct godot call needs XDG_*_HOME under artifacts/local/",
  );
}

export function checkMaps(root, { cpuq = null, sketch = DEFAULT_SKETCH } = {}) {
  const bake = `${cpuq ? `~/.local/bin/cpuq --cores 2 --name ${path.basename(root).slice(0, 11)}-bake -- ` : ""}npm run park:bake`;
  const stale = staleMaps(path.join(root, sketch));
  return stale.length
    ? fail(
        "maps",
        `baked maps are out of date for ${[...new Set(stale.map(({ id }) => id))].join(", ")}, so a player gets ground that does not match the layout`,
        bake,
      )
    : ok("maps", "baked maps are current");
}

export function checkPrivate(root, { base, env = process.env }) {
  const { words, problem } = loadPrivateWords(root, env);
  const from = gitOptional(["merge-base", base, "HEAD"], { cwd: root });
  if (!from)
    return [note("private", `no common commit with ${base}, so your changes were not read`)];
  const leaks = scanChanges(root, { base: from, words });
  const told = new Set(leaks.map(({ where, why }) => `${where.replace(/:\d+$/, "")} ${why}`));
  const unpublished = gitExec(["rev-list", "HEAD", "--not", "--remotes"], { cwd: root })
    .split("\n")
    .filter(Boolean);
  const suspects = suspectCommits(root, { commits: unpublished, words });
  const buried = unpublished
    .filter((commit) => suspects.has(commit))
    .flatMap((commit) =>
      scanCommits(root, { commits: [commit], words })
        .filter(({ where, why }) => !told.has(`${where.replace(/:\d+$/, "")} ${why}`))
        .map(({ where, why }) => ({ where: `commit ${commit.slice(0, 10)}, ${where}`, why })),
    );
  const out = [];
  if (problem) out.push(note("private", problem));
  if (leaks.length) {
    const shown = leaks.slice(0, 8).map(({ where, why }) => `\n          ${where} ${why}`);
    const more = leaks.length > 8 ? `\n          and ${leaks.length - 8} more` : "";
    out.push(
      fail(
        "private",
        `the repository is public and your changes would publish this:${shown.join("")}${more}`,
        "remove those lines or files before you commit; a pushed commit cannot be taken back",
      ),
    );
  }
  if (buried.length) {
    const shown = buried.slice(0, 8).map(({ where, why }) => `\n          ${where} ${why}`);
    const more = buried.length > 8 ? `\n          and ${buried.length - 8} more` : "";
    out.push(
      fail(
        "private",
        `your files are clean, but commits you have not pushed still hold this:${shown.join("")}${more}`,
        "a push publishes every commit: make a new branch from the last pushed commit and commit the clean files there",
      ),
    );
  }
  if (!leaks.length && !buried.length && !problem)
    out.push(
      ok("private", "nothing private in your changes or in the commits you have not pushed"),
    );
  return out;
}

export function checkGroup(root, { planned = [], now = Date.now() / 1000 } = {}) {
  const lines = (args) => (gitOptional(args, { cwd: root }) ?? "").split("\n").filter(Boolean);
  const groups = lines([
    "for-each-ref",
    "--sort=-committerdate",
    "--format=%(refname:short) %(committerdate:unix)",
    ...GROUP_REFS,
  ])
    .map((line) => line.split(" "))
    .filter(([, date]) => now - Number(date) < GROUP_FRESH_SECONDS);
  const seen = new Set();
  const files = new Map();
  for (const [ref] of groups) {
    const common = gitOptional(["merge-base", "HEAD", ref], { cwd: root });
    if (!common) continue;
    const mine = [...new Set([...lines(["diff", "--name-only", common]), ...planned])];
    if (!mine.length) continue;
    const log = lines([
      "log",
      "--no-merges",
      "--format=@%h",
      "--name-only",
      `HEAD..${ref}`,
      "--",
      ...mine,
    ]);
    let commit = "";
    const here = new Set();
    for (const line of log) {
      if (line.startsWith("@")) commit = line.slice(1);
      else if (!seen.has(commit)) {
        here.add(commit);
        if (!files.has(line)) files.set(line, { ref, commits: [] });
        files.get(line).commits.push(commit);
      }
    }
    for (const sha of here) seen.add(sha);
  }
  if (!files.size) return [];
  const shown = [...files].slice(0, GROUP_SHOWN).map(([file, { ref, commits }]) => {
    const more = commits.length > 3 ? ` +${commits.length - 3}` : "";
    return `\n          ${file}: ${commits.slice(0, 3).join(" ")}${more} in ${ref}`;
  });
  const rest = files.size > GROUP_SHOWN ? `\n          and ${files.size - GROUP_SHOWN} more` : "";
  const [first, { ref }] = [...files][0];
  return [
    note(
      "group",
      `files of yours were also changed in a group you do not have:${shown.join("")}${rest}`,
      `git log -p HEAD..${ref} -- ${first}   and build on their version`,
    ),
  ];
}

export function checkLook(root, { base, planned = [] }) {
  const lines = (args) => (gitOptional(args, { cwd: root }) ?? "").split("\n").filter(Boolean);
  const from = gitOptional(["merge-base", "HEAD", base], { cwd: root });
  const mine = from ? lines(["diff", "--name-only", from]) : [];
  const untracked = lines(["ls-files", "--others", "--exclude-standard"]);
  return lookWith(new Set([...mine, ...untracked, ...planned])).map(({ command, files }) =>
    note(
      "look",
      `no test sees what ${files[0]}${files.length > 1 ? ` and ${files.length - 1} more` : ""} looks or feels like`,
      command,
    ),
  );
}

export function checkMerge(root) {
  const files = replayedFiles(root);
  return files.length
    ? [
        note(
          "merge",
          `Git solved ${files.join(", ")} from memory of an old conflict; read before you commit the merge`,
        ),
      ]
    : [];
}

export function checkStates(root, { limit = STATES_LIMIT, budgetMs = STATES_BUDGET_MS } = {}) {
  const local = statesDir(root);
  if (!local) return [];
  const deadline = Date.now() + budgetMs;
  let bytes = 0;
  for (const { parts } of findStates(local)) {
    bytes += measureState(parts, deadline).bytes;
    if (bytes > limit || Date.now() >= deadline) break;
  }
  return bytes > limit
    ? [
        note(
          "states",
          `private game folders under artifacts/local hold more than ${gigabytes(limit)}`,
          "npm run states:clear   (it lists them; add -- --yes to remove the old ones)",
        ),
      ]
    : [];
}

export function checkSound(env = process.env) {
  const state = env.XDG_STATE_HOME || path.join(env.HOME || os.homedir(), ".local", "state");
  const file = path.join(state, "wireplumber", "stream-properties");
  if (!existsSync(file)) return [];
  const muted = readFileSync(file, "utf8")
    .split("\n")
    .some((line) => /:application\.name:Scrapkeep=.*"mute":true/.test(line));
  return muted
    ? [
        note(
          "sound",
          "the sound mixer has saved Scrapkeep as muted, so a player on this desktop hears nothing; it is the owner's setting, leave it as it is",
        ),
      ]
    : [];
}

export function render(results, seconds) {
  const lines = results.flatMap(({ level, name, text, repair }) => [
    `${level.padEnd(5)} ${name.padEnd(8)} ${text}`,
    ...(repair && level !== "ok"
      ? [`      ${level === "FAIL" ? "repair:  " : "when due:"} ${repair}`]
      : []),
  ]);
  const failed = results.filter((r) => r.level === "FAIL").length;
  lines.push(
    `preflight: ${failed ? `${failed} thing${failed === 1 ? "" : "s"} to repair` : "ready"} (${seconds.toFixed(1)} s)`,
  );
  return lines.join("\n");
}

async function guarded(name, check) {
  try {
    return await check();
  } catch (error) {
    return fail(name, `the check itself broke: ${error.message.split("\n")[0]}`);
  }
}

export async function preflight(
  root,
  { base: named, fetch = true, env = process.env, planned = [] } = {},
) {
  const programs = queuePrograms(env);
  const queued = guarded("queue", () => checkQueue(root, programs));
  const fetched = fetch ? await fetchBase(root, named) : true;
  const base = named ?? defaultBase(root);
  const results = [
    await guarded("base", () => checkBase(root, { base, explicit: Boolean(named) })),
    ...(fetched ? [] : [note("base", "could not fetch, compared with the last fetched copy")]),
    await guarded("tools", () => checkModules(root)),
    await guarded("hooks", () => checkHooks(root)),
    await guarded("import", () => checkImport(root, programs)),
    await guarded("maps", () => checkMaps(root, programs)),
    await guarded("saves", () => checkSaves(root, env)),
    await guarded("private", () => checkPrivate(root, { base, env })),
    await guarded("states", () => checkStates(root)),
    await guarded("sound", () => checkSound(env)),
    await guarded("merge", () => checkMerge(root)),
    await guarded("group", () => checkGroup(root, { planned })),
    await guarded("look", () => checkLook(root, { base, planned })),
    await guarded("memory", () =>
      checkRoom({ memory: availableMemory(), tmp: diskRoom("/tmp"), disk: diskRoom(root) }),
    ),
    await queued,
  ];
  return results.flat();
}

async function main() {
  const { values, positionals } = parseCliArgs(process.argv.slice(2), {
    flags: ["help", "no-fetch"],
    values: ["base"],
    allowPositionals: true,
  });
  if (values.help) return console.log(HELP);
  const started = performance.now();
  const root = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() }) ?? REPO_ROOT;
  const planned = positionals.map((file) => path.relative(root, path.resolve(file)));
  const results = await preflight(root, {
    base: values.base,
    fetch: !values["no-fetch"],
    planned,
  });
  console.log(render(results, (performance.now() - started) / 1000));
  process.exitCode = results.some((r) => r.level === "FAIL") ? 1 : 0;
}

if (isMain(import.meta.url)) await main();
