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
const TRUNK_REF = "refs/heads/t3/trunk";
const MERGE_REF = "refs/tester/merge";
const PACKAGES = ["package.json", "package-lock.json"];
// quirk: the others (import, boot, engine, quarantine dates, a test's time) also turn red from this computer's own state.
const RED_STAGES = new Set(["tests", "plants read", "plants caught"]);
const TICK_MS = 60_000;
const RUN_LIMIT_MS = 45 * 60_000;
const WHOLE_LIMIT_MS = 4 * 3_600_000;
const TRIES = 2;
const LEAST_FREE_GB = 25;
const FRESH_MS = 24 * 3_600_000;
const PUT_OFF_MS = 10 * 60_000;
const LOGS_KEPT = 60;
const SHA = /^[0-9a-f]{40}$/;
const HELP = `Usage: node scripts/branch-tester.mjs --repo <owner/name> --dir <folder> --godot <file> [flags]

Tests the open pull requests of a repository on this computer, one after another, and posts each result as a commit
status. It takes only branches of the repository itself, never a fork's. Asking GitHub, fetching and posting happen
outside the sandbox and never touch a file that branch code can write. All else runs inside it, without a network and
without this account's files.

  --queue <file>       the program that hands out game places here, called as: <file> --slots N --name X -- command
  --slots <n>          games at once (default 8)
  --test-godot <file>  the engine for headless tests
  --only <number>      test this pull request once and stop
  --sandbox <file>     use this instead of sandbox-exec (for the test)
  --from <address>     fetch from here instead of GitHub (for the test)
  --no-post            write the result to results.tsv and post nothing

In <folder>: a file named "off" pauses it; mirror.git holds the commits, packages the npm packages of the trunk, and work
is all that branch code can write. work may be deleted while nothing runs.`;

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
  if (red.some((row) => !RED_STAGES.has(row.name))) return null;
  // quirk: sketch-fast blames a script error on the branch without a look at the trunk, which can have the same one.
  if (red.some((row) => /GDScript error/.test(row.note ?? ""))) return null;
  if (red.length) {
    const said = red.map((row) => `${row.name}${row.pr_red ? `: ${row.pr_red}` : ""}`).join("; ");
    return { state: "failure", description: plain(`Red after ${minutes} min. ${said}`) };
  }
  if (receipt.ok !== true || receipt.stages.some((row) => row.ok !== true)) return null;
  if (count === 0) return null;
  const known = Array.isArray(receipt.base_red) ? receipt.base_red.length : 0;
  const note = known ? `, ${known} of them red on the trunk here too` : "";
  return {
    state: "success",
    description: `No new red: ${count} game tests in ${minutes} min${note}`,
  };
}

// quirk: the text comes from a file that branch code can write, and it is published.
const plain = (text) => text.replace(/[^\w ./:;,()-]/g, " ").slice(0, 139);

const quoted = (file) => JSON.stringify(file);

export function sandboxProfile({ dir, home, readable }) {
  const work = path.join(dir, "work");
  const subpaths = (files) => files.map((file) => `(subpath ${quoted(file)})`).join(" ");
  const parents = new Set();
  for (const file of [work, ...readable])
    for (let at = path.dirname(file); at.startsWith(home); at = path.dirname(at)) parents.add(at);
  const programs = ["/usr/bin/open", "/usr/bin/osascript", "/bin/launchctl", "/usr/bin/security"];
  const services = [
    "com.apple.SecurityServer",
    "com.apple.securityd.xpc",
    "com.apple.coreservices.appleevents",
    "com.apple.coreservices.launchservicesd",
    "com.apple.pasteboard.1",
    "com.apple.dnssd.service",
    "com.apple.audio.audiohald",
    "com.apple.tccd",
    "com.apple.lsd.open",
    "com.apple.cfprefsd.agent",
    "com.apple.cfprefsd.daemon",
  ];
  return `(version 1)
(allow default)
(deny network* job-creation lsopen appleevent-send user-preference-read user-preference-write)
(deny signal)
(allow signal (target same-sandbox))
(deny process-exec ${programs.map((file) => `(literal ${quoted(file)})`).join(" ")})
(deny mach-lookup ${services.map((name) => `(global-name ${quoted(name)})`).join(" ")})
(deny file-read* ${subpaths([home, "/Volumes"])})
(deny file-read* ${subpaths(["/private/tmp", "/private/var/folders"])})
(allow file-read-metadata ${subpaths(["/private/tmp", "/private/var/folders"])})
(allow file-read-metadata ${[...parents].map((file) => `(literal ${quoted(file)})`).join(" ")})
(allow file-read-metadata ${subpaths([path.join(dir, "logs")])})
(allow file-read* ${subpaths([work, path.join(dir, "mirror.git"), path.join(dir, "packages"), ...readable])})
(deny file-write*)
(allow file-write* (subpath "/dev") ${subpaths([work])})
(deny file-write* (literal ${quoted(work)}))
(deny file-link ${subpaths([home])})
(allow file-link ${subpaths([work])})
`;
}

// quirk: without the override the engine asks the keychain for certificates at every start, and prints an error when refused.
// quirk: a hook writes it, so that the checkout of the merge base gets it too.
// quirk: an import unpacks a model's pictures beside it. Those of a model that is gone have to go, or they turn the next branch red.
// quirk: all of this runs inside the sandbox: the clone is branch code's to change, so nothing outside may trust it.
const INSIDE = `set -euo pipefail
dir=$1; node=$2; slots=$3; run=$4
rm -rf "$TMPDIR"; mkdir -p "$TMPDIR" "$HOME"
: > "$TMPDIR/started-$run"
cd "$dir/work"
git --git-dir=repo/.git rev-parse >/dev/null 2>&1 || { rm -rf repo; git clone -q --shared --no-checkout "$dir/mirror.git" repo; }
cd repo
rm -f .git/*.lock
mkdir -p .git/hooks .git/info
cat > .git/hooks/post-checkout <<'HOOK'
#!/bin/sh
git ls-files --error-unmatch ${SKETCH}/override.cfg >/dev/null 2>&1 && exit 0
printf '[network]\\ntls/certificate_bundle_override="/etc/ssl/cert.pem"\\n' > ${SKETCH}/override.cfg || true
HOOK
chmod +x .git/hooks/post-checkout
echo '/${SKETCH}/override.cfg' > .git/info/exclude
git fetch -q --no-tags origin +${MERGE_REF}:${MERGE_REF}
git checkout -q --force --detach ${MERGE_REF}
keep=(-e '*.import')
pictures=$("$node" scripts/import-store.mjs pictures ${SKETCH})
while IFS= read -r file; do
  [ -z "$file" ] || keep+=(-e "/${SKETCH}/$file")
done <<< "$pictures"
git clean -fdq "\${keep[@]}"
rm -rf artifacts/local
git worktree prune
git ls-files -z --others --ignored --exclude-standard -- '${SKETCH}/*.import' |
  while IFS= read -r -d '' file; do
    case $file in */.godot/*) continue ;; esac
    [ -e "\${file%.import}" ] || rm -f "$file"
  done
rm -rf node_modules; ln -s "$dir/packages/node_modules" node_modules
"$node" scripts/import-stamp.mjs import
exec "$node" scripts/sketch-fast.mjs --base HEAD^1 --budget ${260 * 4} --width "$slots" --ci-godot-only
`;

export function testCommand({
  dir,
  sandbox,
  profile,
  node,
  godot,
  testGodot,
  slots,
  run,
  pathText,
}) {
  const env = withGodotBin(godot, {
    HOME: path.join(dir, "work", "home"),
    TMPDIR: path.join(dir, "work", "tmp"),
    SCRAPKEEP_LOCK_DIR: path.join(dir, "work", "tmp"),
    SCRAPKEEP_QUIET_DIR: path.join(dir, "work", "tmp"),
    PATH: pathText,
    LANG: "en_US.UTF-8",
    CI: "1",
    SMOKE_SLOTS: String(slots),
    ...(testGodot ? { SCRAPKEEP_TEST_GODOT: testGodot } : {}),
  });
  return [
    sandbox,
    "-f",
    profile,
    "/usr/bin/env",
    "-i",
    ...Object.entries(env).map(([key, value]) => `${key}=${value}`),
    "/bin/bash",
    "-c",
    INSIDE,
    "branch-tester",
    dir,
    node,
    String(slots),
    run,
  ];
}

function parseFlags(argv) {
  const flags = { slots: 8, post: true, sandbox: "/usr/bin/sandbox-exec" };
  const names = {
    "--repo": "repo",
    "--dir": "dir",
    "--godot": "godot",
    "--test-godot": "testGodot",
    "--queue": "queue",
    "--slots": "slots",
    "--only": "only",
    "--from": "from",
    "--sandbox": "sandbox",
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
  const mirror = path.join(dir, "mirror.git");
  const packages = path.join(dir, "packages");
  const work = path.join(dir, "work");
  const stateFile = path.join(dir, "state.json");
  const logs = path.join(dir, "logs");
  const outer = path.join(dir, "outer-home");
  for (const folder of [logs, outer, packages, work]) mkdirSync(folder, { recursive: true });
  const profile = path.join(dir, "sandbox.sb");
  const say = (line) => console.log(`${new Date().toISOString()} ${line}`);

  const gh = (args) =>
    JSON.parse(
      execFileSync("gh", ["api", ...args], {
        encoding: "utf8",
        maxBuffer: 1 << 28,
        timeout: 120_000,
      }),
    );
  const openPulls = () => {
    const found = [];
    for (let page = 1; ; page++) {
      const rows = gh([`repos/${flags.repo}/pulls?state=open&per_page=100&page=${page}`]);
      found.push(...rows);
      if (rows.length < 100) return found;
    }
  };

  const git = (...args) =>
    execFileSync("git", ["-c", "credential.helper=", "--git-dir", mirror, ...args], {
      cwd: dir,
      encoding: "utf8",
      maxBuffer: 1 << 28,
      timeout: 3_600_000,
      stdio: ["ignore", "pipe", "inherit"],
      env: {
        PATH: process.env.PATH,
        HOME: outer,
        GIT_CONFIG_GLOBAL: "/dev/null",
        GIT_TERMINAL_PROMPT: "0",
      },
    });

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
  const fetchMerge = (pull) => {
    if (!existsSync(mirror)) git("init", "-q", "--bare", mirror);
    git(
      ...["fetch", "-q", "--no-tags", flags.from ?? `https://github.com/${flags.repo}`],
      ...[`+${TRUNK_REF}:${TRUNK_REF}`, `+refs/pull/${pull.number}/merge:${MERGE_REF}`],
    );
    const line = git("rev-list", "--parents", "-n", "1", MERGE_REF).trim();
    const [merge, trunk, branch] = line.split(" ");
    if (branch !== pull.head.sha)
      throw new Error(`GitHub has no merge of ${pull.head.sha} with the trunk yet`);
    git("merge-base", "--is-ancestor", trunk, TRUNK_REF);
    return { merge, trunk };
  };

  // quirk: npm needs a network and runs outside the sandbox, so it only ever sees the package files of the trunk.
  const installPackages = ({ merge, trunk }) => {
    if (git("diff", "--name-only", trunk, merge, "--", ...PACKAGES).trim())
      throw new Error("it changes the npm packages; GitHub's machines test that");
    const files = PACKAGES.map((name) => [name, git("show", `${trunk}:${name}`)]);
    const want = createHash("sha256").update(JSON.stringify(files)).digest("hex");
    const mark = path.join(dir, "packages.sha256");
    if (existsSync(mark) && readFileSync(mark, "utf8") === want) return;
    rmSync(mark, { force: true });
    for (const [name, text] of files) writeFileSync(path.join(packages, name), text);
    execFileSync("npm", ["ci", "--ignore-scripts", "--no-audit", "--no-fund"], {
      cwd: packages,
      timeout: 600_000,
      stdio: ["ignore", "ignore", "inherit"],
      env: { PATH: process.env.PATH, HOME: outer },
    });
    writeFileSync(mark, want);
  };

  // quirk: branch code can put a link or a pipe there, so a sandboxed cat reads it, with a time limit.
  const readReceipt = () => {
    try {
      const text = execFileSync(
        flags.sandbox,
        ["-f", profile, "/bin/sh", "-c", "cat repo/artifacts/local/receipts/fast-*.json"],
        { cwd: work, encoding: "utf8", timeout: 10_000, maxBuffer: 1 << 26, env: {} },
      );
      return JSON.parse(text);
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
      const run = String(Date.now());
      const readable = [
        flags.godot.replace(/\.app\/.*$/, ".app"),
        ...(flags.testGodot ? [flags.testGodot] : []),
      ].map((file) => realpathSync(file));
      writeFileSync(profile, sandboxProfile({ dir, home: realpathSync(os.homedir()), readable }));
      const command = testCommand({
        dir,
        sandbox: flags.sandbox,
        profile,
        node: process.execPath,
        godot: flags.godot,
        testGodot: flags.testGodot,
        slots: flags.slots,
        run,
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
        cwd: work,
        detached: true,
        stdio: ["ignore", out, out],
      });
      closeSync(out);
      // quirk: the time counts from the start of the run, not from its place in the queue.
      let startedAt = null;
      const spawnedAt = Date.now();
      const started = path.join(work, "tmp", `started-${run}`);
      const look = setInterval(() => {
        if (!startedAt && existsSync(started)) startedAt = Date.now();
        const ran = startedAt ? Date.now() - startedAt : 0;
        if (ran > RUN_LIMIT_MS || Date.now() - spawnedAt > WHOLE_LIMIT_MS) stop("time limit");
        else if (!stillWanted(pull)) stop("a newer push");
      }, TICK_MS);
      child.on("error", (error) => {
        why ??= error.message;
      });
      child.on("close", () => {
        end("SIGKILL");
        process.off("SIGTERM", leave);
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
    const commits = fetchMerge(pull);
    installPackages(commits);
    count(sha);
    const began = Date.now();
    const logFile = path.join(logs, `${new Date().toISOString().replace(/[:.]/g, "-")}-${sha}.log`);
    say(`#${pull.number}: ${sha} starts`);
    const why = await play(pull, logFile);
    const receipt = why ? null : readReceipt();
    const verdict = verdictOf(receipt, { sha: commits.merge });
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
    if (verdict || receipt?.ok === true) count(sha, TRIES);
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
