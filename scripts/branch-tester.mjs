#!/usr/bin/env node

import { execFileSync, spawn } from "node:child_process";
import {
  appendFileSync,
  existsSync,
  mkdirSync,
  openSync,
  closeSync,
  readdirSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmSync,
  statfsSync,
  unlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { createHash } from "node:crypto";
import { isMain } from "./lib/cli.mjs";
import { withGodotBin } from "./lib/godot-runtime.mjs";

export const CONTEXT = "Game tests, early answer";
export const BASE = "t3/trunk";
const SKETCH = "sketches/core-loop";
const TICK_MS = 60_000;
const RUN_LIMIT_MS = 45 * 60_000;
const TRIES = 2;
const LEAST_FREE_GB = 25;
const FRESH_MS = 24 * 3_600_000;
const PUT_OFF_MS = 10 * 60_000;
const LOGS_KEPT = 60;
const SHA = /^[0-9a-f]{40}$/;
const HELP = `Usage: node scripts/branch-tester.mjs --repo <owner/name> --dir <folder> --godot <file> [flags]

Tests the open pull requests of a repository on this computer, one after another, and posts each result as a commit
status. It takes only branches of the repository itself, never a fork's. Fetching and posting happen outside the
sandbox; whatever comes from the branch runs inside it, without a network and without this account's files.

  --queue <file>       the program that hands out game places here, called as: <file> --slots N --name X -- command
  --slots <n>          games at once (default 8)
  --test-godot <file>  the engine for headless tests
  --only <number>      test this pull request once and stop
  --no-post            write the result to results.tsv and post nothing

A file named "off" in <folder> pauses it. <folder>/repo is its own clone and must exist.`;

const newestFirst = (a, b) => (a.updated_at < b.updated_at ? 1 : -1);

export function pickPull(
  pulls,
  { repo, done = {}, putOff = {}, now = Date.now(), freshMs = FRESH_MS },
) {
  return (
    pulls
      .filter(
        (pull) =>
          pull.state === "open" &&
          pull.head?.repo?.full_name === repo &&
          pull.base?.repo?.full_name === repo &&
          pull.base.ref === BASE &&
          SHA.test(pull.head.sha) &&
          Number.isSafeInteger(pull.number) &&
          (done[pull.head.sha] ?? 0) < TRIES &&
          (putOff[pull.number] ?? 0) <= now &&
          now - Date.parse(pull.updated_at) < freshMs,
      )
      .sort((a, b) => Number(a.draft) - Number(b.draft) || newestFirst(a, b))[0] ?? null
  );
}

// quirk: only a verdict is posted. A run that was cut off says nothing about the change, so it stays silent.
export function verdictOf(receipt, { sha }) {
  if (receipt?.head !== sha || !Array.isArray(receipt.stages) || !receipt.wall_ms) return null;
  const minutes = Math.max(1, Math.round(receipt.wall_ms / 60_000));
  const count = Array.isArray(receipt.results) ? receipt.results.length : 0;
  const red = receipt.stages.filter((row) => row.ok !== true && row.no_verdict !== true);
  if (red.length) {
    const said = red.map((row) => `${row.name}${row.pr_red ? `: ${row.pr_red}` : ""}`).join("; ");
    return { state: "failure", description: plain(`Red after ${minutes} min. ${said}`) };
  }
  if (receipt.ok !== true || receipt.stages.some((row) => row.ok !== true)) return null;
  if (count === 0) return null;
  return { state: "success", description: `${count} game tests green in ${minutes} min` };
}

// quirk: the text comes from a file that branch code can write, and it is published.
const plain = (text) => text.replace(/[^\w ./:;,()-]/g, " ").slice(0, 139);

const quoted = (file) => JSON.stringify(file);

export function sandboxProfile({ dir, home, readable }) {
  const repo = path.join(dir, "repo");
  const git = path.join(repo, ".git");
  const writable = [repo, path.join(dir, "home"), path.join(dir, "tmp")];
  const subpaths = (files) => files.map((file) => `(subpath ${quoted(file)})`).join(" ");
  const parents = new Set();
  for (const file of [dir, ...readable])
    for (let at = path.dirname(file); at.startsWith(home); at = path.dirname(at)) parents.add(at);
  return `(version 1)
(allow default)
(deny network*)
(deny signal)
(allow signal (target same-sandbox))
(deny process-exec (literal "/usr/bin/open") (literal "/usr/bin/osascript") (literal "/bin/launchctl") (literal "/usr/bin/security") (literal "/usr/bin/crontab") (literal "/usr/bin/at"))
(deny mach-lookup (global-name "com.apple.SecurityServer") (global-name "com.apple.securityd.xpc") (global-name "com.apple.coreservices.appleevents") (global-name "com.apple.coreservices.launchservicesd") (global-name "com.apple.pasteboard.1"))
(deny file-read* (subpath ${quoted(home)}) (subpath "/Volumes"))
(allow file-read-metadata ${[...parents].map((file) => `(literal ${quoted(file)})`).join(" ")})
(allow file-read* ${subpaths([...writable, ...readable])})
(deny file-write*)
(allow file-write* (subpath "/dev") ${subpaths(writable)})
(deny file-write* ${[...writable, git].map((file) => `(literal ${quoted(file)})`).join(" ")} (literal ${quoted(path.join(git, "config"))}) ${subpaths([path.join(git, "hooks"), path.join(git, "info")])})
`;
}

export function testCommand({ dir, profile, node, godot, testGodot, slots, pathText }) {
  const env = withGodotBin(godot, {
    HOME: path.join(dir, "home"),
    TMPDIR: path.join(dir, "tmp"),
    PATH: pathText,
    LANG: "en_US.UTF-8",
    CI: "1",
    SMOKE_SLOTS: String(slots),
    ...(testGodot ? { SCRAPKEEP_TEST_GODOT: testGodot } : {}),
  });
  return [
    "/usr/bin/sandbox-exec",
    "-f",
    profile,
    "/usr/bin/env",
    "-i",
    ...Object.entries(env).map(([key, value]) => `${key}=${value}`),
    node,
    "scripts/sketch-fast.mjs",
    "--base",
    "HEAD^1",
    "--budget",
    String(260 * 4),
    "--width",
    String(slots),
    "--ci-godot-only",
  ];
}

function parseFlags(argv) {
  const flags = { slots: 8, post: true };
  const names = {
    "--repo": "repo",
    "--dir": "dir",
    "--godot": "godot",
    "--test-godot": "testGodot",
    "--queue": "queue",
    "--slots": "slots",
    "--only": "only",
  };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--no-post") flags.post = false;
    else if (names[argv[i]] && argv[i + 1]) flags[names[argv[i]]] = argv[++i];
    else throw new Error(`unknown flag: ${argv[i]}`);
  }
  flags.slots = Number(flags.slots);
  if (flags.only) flags.only = Number(flags.only);
  if (!/^[\w.-]+\/[\w.-]+$/.test(flags.repo ?? "") || !flags.dir || !flags.godot)
    throw new Error("--repo, --dir and --godot are needed; see --help");
  return flags;
}

function makeTester(flags) {
  const dir = realpathSync(flags.dir);
  const repoDir = path.join(dir, "repo");
  const stateFile = path.join(dir, "state.json");
  const logs = path.join(dir, "logs");
  // quirk: git and npm run outside the sandbox, so their home is a folder that branch code cannot write.
  const outer = path.join(dir, "outer-home");
  for (const folder of [logs, outer, path.join(dir, "home")])
    mkdirSync(folder, { recursive: true });
  const say = (line) => console.log(`${new Date().toISOString()} ${line}`);

  const gh = (args) =>
    JSON.parse(execFileSync("gh", ["api", ...args], { encoding: "utf8", maxBuffer: 1 << 28 }));
  const openPulls = () => {
    const found = [];
    for (let page = 1; ; page++) {
      const rows = gh([`repos/${flags.repo}/pulls?state=open&per_page=100&page=${page}`]);
      found.push(...rows);
      if (rows.length < 100) return found;
    }
  };

  // quirk: branch code could have written into .git, so no hook, watcher, filter or login of this account is offered to it.
  const git = (...args) =>
    execFileSync(
      "git",
      ["-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false", "-c", "credential.helper="]
        .concat(["--git-dir", path.join(repoDir, ".git"), "--work-tree", repoDir])
        .concat(args),
      {
        cwd: repoDir,
        encoding: "utf8",
        maxBuffer: 1 << 28,
        stdio: ["ignore", "pipe", "inherit"],
        env: {
          PATH: process.env.PATH,
          HOME: outer,
          GIT_CONFIG_GLOBAL: "/dev/null",
          GIT_TERMINAL_PROMPT: "0",
          GIT_CONFIG_NOSYSTEM: "1",
        },
      },
    ).trim();

  const readState = () => {
    try {
      return JSON.parse(readFileSync(stateFile, "utf8"));
    } catch {
      return { done: {} };
    }
  };
  const count = (sha, tries) => {
    const state = readState();
    state.done[sha] = tries ?? (state.done[sha] ?? 0) + 1;
    state.done = Object.fromEntries(Object.entries(state.done).slice(-2000));
    writeFileSync(`${stateFile}.new`, JSON.stringify(state));
    renameSync(`${stateFile}.new`, stateFile);
  };

  // quirk: GitHub's own merge of the branch into the trunk, as its machines test it: first parent the trunk, second the branch.
  const checkOut = (pull) => {
    git("fetch", "-q", "--no-tags", "origin", `+refs/pull/${pull.number}/merge:refs/tester/merge`);
    const [, , second] = git("rev-list", "--parents", "-n", "1", "refs/tester/merge").split(" ");
    if (second !== pull.head.sha) return false;
    git("checkout", "-q", "--force", "--detach", "refs/tester/merge");
    const kinds = ["png", "jpg", "webp", "res", "import"];
    git("clean", "-fdq", ...kinds.flatMap((kind) => ["-e", `*.${kind}`]));
    // quirk: branch code can turn a folder into a link that leads out of the clone.
    const artifacts = path.join(repoDir, "artifacts");
    if (existsSync(artifacts) && realpathSync(artifacts) !== artifacts)
      throw new Error("artifacts leads out of the clone");
    rmSync(path.join(artifacts, "local"), { recursive: true, force: true });
    rmSync(path.join(dir, "tmp"), { recursive: true, force: true });
    mkdirSync(path.join(dir, "tmp"));
    git("worktree", "prune");
    const ignored = git("ls-files", "-z", "--others", "--ignored", "--exclude-standard", SKETCH);
    for (const file of ignored.split("\0")) {
      if (!file.endsWith(".import") || file.includes("/.godot/")) continue;
      const full = path.join(repoDir, file);
      if (!existsSync(full.slice(0, -".import".length))) unlinkSync(full);
    }
    return true;
  };

  const installPackages = () => {
    const lock = readFileSync(path.join(repoDir, "package-lock.json"));
    const want = createHash("sha256").update(lock).digest("hex");
    const mark = path.join(dir, "packages.sha256");
    if (existsSync(mark) && readFileSync(mark, "utf8") === want) return;
    execFileSync("npm", ["ci", "--ignore-scripts", "--no-audit", "--no-fund"], {
      cwd: repoDir,
      stdio: ["ignore", "ignore", "inherit"],
      env: { PATH: process.env.PATH, HOME: outer },
    });
    writeFileSync(mark, want);
  };

  const readReceipt = () => {
    const folder = path.join(repoDir, "artifacts", "local", "receipts");
    try {
      const name = readdirSync(folder).find((file) => /^fast-[\w-]+\.json$/.test(file));
      return JSON.parse(readFileSync(path.join(folder, name), "utf8"));
    } catch {
      return null;
    }
  };

  const stillWanted = (pull) => {
    try {
      const now = gh([`repos/${flags.repo}/pulls/${pull.number}`]);
      return now.state === "open" && now.head.sha === pull.head.sha;
    } catch {
      return true;
    }
  };

  const play = (pull, logFile) =>
    new Promise((resolve) => {
      const profile = path.join(dir, "sandbox.sb");
      const readable = [
        flags.godot.replace(/\.app\/.*$/, ".app"),
        ...(flags.testGodot ? [flags.testGodot] : []),
      ].map((file) => realpathSync(file));
      writeFileSync(profile, sandboxProfile({ dir, home: realpathSync(os.homedir()), readable }));
      const command = testCommand({
        dir,
        profile,
        node: process.execPath,
        godot: flags.godot,
        testGodot: flags.testGodot,
        slots: flags.slots,
        pathText: process.env.PATH,
      });
      const line = flags.queue
        ? [flags.queue, "--slots", String(flags.slots), "--name", `pr-${pull.number}`, "--"]
        : [];
      const [program, ...args] = [...line, ...command];
      const out = openSync(logFile, "a");
      let why = null;
      let child = null;
      const end = (signal) => {
        if (!child?.pid) return;
        try {
          process.kill(-child.pid, signal);
        } catch (error) {
          // quirk: macOS answers EPERM for a group whose last processes have just ended.
          if (!["ESRCH", "EPERM"].includes(error.code)) throw error;
        }
      };
      const stop = (reason) => {
        if (why) return;
        why = reason;
        end("SIGTERM");
        setTimeout(() => end("SIGKILL"), 15_000).unref();
      };
      const leave = () => {
        end("SIGTERM");
        process.exit(143);
      };
      process.on("SIGTERM", leave);
      child = spawn(program, args, {
        cwd: repoDir,
        detached: true,
        stdio: ["ignore", out, out],
      });
      closeSync(out);
      const limit = setTimeout(() => stop("time limit"), RUN_LIMIT_MS);
      const look = setInterval(() => {
        if (!stillWanted(pull)) stop("a newer push");
      }, TICK_MS);
      child.on("error", (error) => {
        why ??= error.message;
      });
      child.on("close", () => {
        end("SIGKILL");
        process.off("SIGTERM", leave);
        clearTimeout(limit);
        clearInterval(look);
        resolve(why);
      });
    });

  const post = (sha, { state, description }) =>
    gh([
      "-X",
      "POST",
      `repos/${flags.repo}/statuses/${sha}`,
      ...["-f", `state=${state}`, "-f", `context=${CONTEXT}`, "-f", `description=${description}`],
    ]);

  const testOne = async (pull) => {
    const { sha } = pull.head;
    if (!checkOut(pull)) throw new Error(`GitHub has no merge of ${sha} with the trunk yet`);
    count(sha);
    const merge = git("rev-parse", "HEAD");
    installPackages();
    const began = Date.now();
    const logFile = path.join(logs, `${new Date().toISOString().replace(/[:.]/g, "-")}-${sha}.log`);
    say(`#${pull.number}: ${sha} starts`);
    const why = await play(pull, logFile);
    const receipt = why ? null : readReceipt();
    const verdict = verdictOf(receipt, { sha: merge });
    if (verdict || receipt?.ok === true) count(sha, TRIES);
    const row = [
      new Date(began).toISOString(),
      pull.number,
      sha,
      Math.round((Date.now() - began) / 1000),
      verdict?.state ?? "no verdict",
      verdict?.description ?? why ?? "see the log",
    ];
    appendFileSync(path.join(dir, "results.tsv"), `${row.join("\t")}\n`);
    say(`#${pull.number}: ${row.slice(3).join(", ")}`);
    if (verdict && flags.post) post(sha, verdict);
    for (const file of readdirSync(logs).sort().slice(0, -LOGS_KEPT)) rmSync(path.join(logs, file));
  };

  const putOff = {};
  const tick = async () => {
    if (existsSync(path.join(dir, "off"))) return false;
    const disk = statfsSync(dir);
    if ((disk.bavail * disk.bsize) / 2 ** 30 < LEAST_FREE_GB) return false;
    const pull = pickPull(openPulls(), { repo: flags.repo, done: readState().done, putOff });
    if (!pull) return false;
    // quirk: a branch that conflicts with the trunk has no merge to test, and must not hold up the others.
    putOff[pull.number] = Date.now() + PUT_OFF_MS;
    await testOne(pull);
    delete putOff[pull.number];
    return true;
  };
  const only = async (number) => {
    const pulls = openPulls().filter((pull) => pull.number === number);
    const pull = pickPull(pulls, { repo: flags.repo, freshMs: Infinity });
    if (!pull) throw new Error(`#${number} is not an open branch of this repository`);
    await testOne(pull);
  };
  return { tick, only, say };
}

async function main() {
  if (process.argv.includes("--help")) return console.log(HELP);
  const flags = parseFlags(process.argv.slice(2));
  const tester = makeTester(flags);
  if (flags.only) return tester.only(flags.only);
  for (;;) {
    let worked = false;
    try {
      worked = await tester.tick();
    } catch (error) {
      tester.say(`put off: ${error.message.split("\n")[0]}`);
    }
    if (!worked) await new Promise((resolve) => setTimeout(resolve, TICK_MS));
  }
}

if (isMain(import.meta.url)) await main();
