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
export const WHOLE_CONTEXT = "Every game test";
export const BASE = "t3/trunk";
const SKETCH = "sketches/core-loop";
const TRUNK_REF = "refs/heads/t3/trunk";
const MERGE_REF = "refs/tester/merge";
const RUN_REFS = "refs/tester/runs";
const PACKAGES = ["package.json", "package-lock.json"];
// quirk: the others (import, boot, engine, quarantine dates, a test's time) also turn red from this computer's own state.
const RED_STAGES = new Set(["tests", "plants read", "plants caught"]);
// quirk: after one of these no game test can be trusted; the other stages say nothing about the game tests.
const SPOILING_STAGES = new Set(["import", "boot", "godot", "engine"]);
const TICK_MS = 60_000;
const RUN_LIMIT_MS = 45 * 60_000;
const PART_LIMIT_MS = 90 * 60_000;
const WHOLE_LIMIT_MS = 4 * 3_600_000;
const SHARDS = 30;
const BOT_SHARDS = 6;
const TRIES = 2;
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
  --free <GB>          start nothing while the disk has less room than this (default 25)
  --no-post            write the result to results.tsv and post nothing
  --whole              run every game test of the finished pull requests in short parts, then of the trunk; a red counts
                       when it comes twice and the trunk under the branch passes. Needs a <folder> of its own
  --parts <k,../n>     with --whole: play only every n-th part, from the k-th on, so that several computers share one
                       commit; 0,1/3 on the one and 2/3 on the other play all. Each posts for its own parts,
                       and the status for every game test stays open until all shares are in.
                       Without --whole let only one computer test a repository: all post to the same status
  --trunk              with --whole: leave the pull requests alone and play only the trunk, each day as it stood at
                       18:00 UTC the day before, so that computers with a share each play the same commit. Posts
                       nothing
  --ac-only            start nothing while this computer runs on its battery

In <folder>: a file named "off" pauses it; mirror.git holds the commits, packages the npm packages of the trunk, and work
is all that branch code can write. work may be deleted while nothing runs.`;

const newestFirst = (a, b) => (a.updated_at < b.updated_at ? 1 : -1);

export function pickPull(
  pulls,
  { repo, done = {}, putOff = {}, now = Date.now(), freshMs = FRESH_MS, drafts = true },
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
          (drafts || !pull.draft) &&
          (done[pull.head.sha] ?? 0) < TRIES &&
          (putOff[pull.head.sha] ?? 0) <= now &&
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
  if (red.some((row) => SPOILING_STAGES.has(row.name))) return null;
  // quirk: sketch-fast blames a script error on the branch without a look at the trunk, which can have the same one.
  if (red.some((row) => /GDScript error/.test(row.note ?? ""))) return null;
  const told = red.filter((row) => RED_STAGES.has(row.name));
  if (red.length && !told.length) return null;
  if (told.length) {
    const said = told.map((row) => `${row.name}${row.pr_red ? `: ${row.pr_red}` : ""}`).join("; ");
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

export const PARTS = [
  ...Array.from({ length: SHARDS }, (_, i) => `shard ${i + 1}/${SHARDS}`),
  ...Array.from({ length: BOT_SHARDS }, (_, i) => `bots ${i + 1}/${BOT_SHARDS}`),
];

export function myParts(text = "0/1") {
  const [, picks, of] = /^(\d+(?:,\d+)*)\/([1-9]\d*)$/.exec(text) ?? [];
  const wanted = (picks ?? "").split(",").map(Number);
  if (!picks || wanted.some((k) => k >= Number(of)))
    throw new Error("--parts is k,../n with every k below n");
  const mine = PARTS.filter((_, i) => wanted.includes(i % Number(of)));
  if (!mine.length) throw new Error("--parts leaves no part to play");
  return mine;
}

// quirk: a batch is joined next, so its answer is worth the most.
// quirk: what has begun is finished, or hourly pushes would leave every run without an answer.
export const isBatch = (title) => /^Batch\b/i.test(title ?? "");

// quirk: a run begun by a program that dealt its tests or its repeats out another way is begun anew. Finished now, it
// quirk: would leave some out or blame the branch for a look at the trunk that gave no result.
export const keptRuns = (runs) =>
  Object.fromEntries(
    Object.entries(runs).filter(([, run]) => run.done || (run.share && run.repeats === REPEATS)),
  );

export function pickRun(pulls, { runs = {}, ...options }) {
  const now = options.now ?? Date.now();
  const begun = Object.entries(runs)
    .filter(([sha, run]) => !run.done && (options.putOff?.[sha] ?? 0) <= now)
    .map(([sha, run]) => ({ number: run.number, title: run.title, head: { sha } }));
  const done = Object.fromEntries(
    Object.entries(runs).flatMap(([sha, run]) => (run.done ? [[sha, TRIES]] : [])),
  );
  const fresh = (rows) => pickPull(rows, { ...options, done, drafts: false });
  return (
    begun.find((pull) => isBatch(pull.title)) ??
    fresh(pulls.filter((pull) => isBatch(pull.title))) ??
    begun[0] ??
    fresh(pulls)
  );
}

const TEST_ROW = / res:\/\/tests\/(\w+)\.gd$/;

// quirk: a stopped test has shown nothing, so it is neither red nor green and is named on its own.
export function partResult(receipt, { sha }) {
  if (receipt?.head !== sha || !Array.isArray(receipt.results)) return null;
  const found = { green: [], red: [], stopped: [] };
  for (const row of receipt.results) {
    const name = TEST_ROW.exec(row?.label ?? "")?.[1];
    if (!name || row.quarantined) continue;
    found[row.stopped ? "stopped" : row.ok === true ? "green" : "red"].push(name);
  }
  return found;
}

// quirk: reds are repeated one at a time. Many of them take hours, and a part that runs into its limit tells of none of them.
// quirk: they are dealt out in turns, because the slow ones stand together.
export const REPEATS = 12;
function repeats(kind, names) {
  const of = Math.ceil(names.length / REPEATS);
  return Array.from({ length: of }, (_, k) => ({
    part: of === 1 ? kind : `${kind} ${k + 1}/${of}`,
    names: names.filter((_name, i) => i % of === k),
  }));
}

function repeated(run, kind) {
  const rows = Object.keys(run.parts).filter((part) => part.split(" ")[0] === kind);
  const all = (key) => rows.flatMap((part) => run.parts[part][key]);
  return { green: all("green"), red: all("red"), stopped: all("stopped") };
}

export function nextPart(run) {
  const mine = myParts(run.share);
  const part = mine.find((name) => !run.parts[name]);
  if (part) return { part, at: "merge" };
  const first = mine.map((name) => run.parts[name]);
  const open = first.flatMap((row) => [...row.red, ...row.stopped]);
  const again = repeats("again", open).find((row) => !run.parts[row.part]);
  if (again) return { ...again, at: "merge" };
  if (run.onTrunk) return null;
  const { red, stopped } = repeated(run, "again");
  const base = repeats("base", [...red, ...stopped]).find((row) => !run.parts[row.part]);
  return base ? { ...base, at: "base" } : null;
}

// quirk: computers that share a run look at different minutes. The newest trunk would give each a commit of its own.
// quirk: a commit keeps the time it was made and is often pushed hours later, so the day ends well before it is asked for.
const PUSH_DELAY_MS = 6 * 3_600_000;
export const trunkOfDay = (git, now = Date.now()) => {
  const midnight = Date.parse(new Date(now).toISOString().slice(0, 10));
  const end = new Date(midnight - PUSH_DELAY_MS).toISOString();
  return git("rev-list", "-1", "--first-parent", `--before=${end}`, TRUNK_REF).trim();
};

// quirk: without the look at the trunk nobody knows whose red it is, so its tests count as stopped.
export const lostPart = ({ at, names = [] }) => ({
  green: [],
  red: [],
  stopped: at === "base" ? names : [],
  lost: true,
});

export const wholeContext = (share = "0/1") =>
  myParts(share).length === PARTS.length
    ? WHOLE_CONTEXT
    : `Game tests, share ${share.replace("/", " of ")}`;

// quirk: a green share says nothing about the others, so the status for every test speaks for all shares, never for one.
// quirk: `rows` is the newest status of every kind on the commit.
export function sharesVerdict(rows, share) {
  const of = share.split("/")[1];
  const shares = rows.flatMap(({ context, state }) => {
    const [, picks, n] = /^Game tests, share ([\d,]+) of (\d+)$/.exec(context) ?? [];
    return n === of ? [{ picks: picks.split(",").map(Number), state }] : [];
  });
  const numbers = Array.from({ length: Number(of) }, (_, k) => k);
  const states = numbers.map((k) => shares.filter((row) => row.picks.includes(k)));
  const has = (state) => numbers.filter((k) => states[k].some((row) => row.state === state));
  const red = has("failure");
  const open = numbers.filter((k) => !states[k].length || has("pending").includes(k));
  const silent = has("error");
  const named = (list) => `${list.join(",")} of ${of}`;
  const waits = open.length ? `Still open: share ${named(open)}` : "";
  if (red.length) {
    const said = [`Red in share ${named(red)}, see there`, waits].filter(Boolean).join(". ");
    return { state: "failure", description: plain(said) };
  }
  if (open.length) return { state: "pending", description: plain(waits) };
  if (silent.length)
    return { state: "error", description: plain(`No answer yet from share ${named(silent)}`) };
  return { state: "success", description: `No new red in all ${of} shares` };
}

export function wholeVerdict(run) {
  const [again, base] = [repeated(run, "again"), repeated(run, "base")];
  const lost = Object.values(run.parts).filter((row) => row.lost).length;
  const mine = myParts(run.share);
  const count = mine.flatMap((name) => {
    const row = run.parts[name];
    return [...row.green, ...row.red, ...row.stopped];
  }).length;
  const onTrunk = new Set(base.red);
  const unsure = new Set(base.stopped);
  const first = mine.map((name) => run.parts[name]);
  const once = new Set(first.flatMap((row) => row.red));
  const green = new Set(again.green);
  const open = first.flatMap((row) => [...row.red, ...row.stopped]);
  const left = open.filter((name) => !green.has(name) && !onTrunk.has(name));
  const isRed = (name) => once.has(name) && again.red.includes(name) && !unsure.has(name);
  const red = left.filter(isRed);
  const silent = left.filter((name) => !isRed(name));
  const named = (names) =>
    names.slice(0, 2).join(", ") + (names.length > 2 ? ` and ${names.length - 2} more` : "");
  if (red.length) {
    const word = run.onTrunk ? "red" : "new red";
    return {
      state: "failure",
      description: plain(`${red.length} of ${count} ${word}: ${named(red)}`),
    };
  }
  if (lost || silent.length || !count) {
    const said = [
      ...(silent.length ? [`${silent.length} without a clear result: ${named(silent)}`] : []),
      ...(lost ? [`${lost} parts gave no result`] : []),
    ].join("; ");
    return { state: "error", description: plain(`No answer yet. ${said}`) };
  }
  const known = onTrunk.size ? `, ${onTrunk.size} not green on the trunk here too` : "";
  return { state: "success", description: `No new red in ${count} game tests${known}` };
}

// quirk: the text comes from a file that branch code can write, and it is published.
const plain = (text) => text.replace(/[^\w ./:;,()-]/g, " ").slice(0, 139);

// quirk: a node in the account's home is shut in the sandbox with the rest. Only a folder of its own may be opened for it.
export function nodeFolder(file, home) {
  if (!file.startsWith(home + path.sep)) return [];
  const folder = path.dirname(path.dirname(file));
  if (!/^node[-.v\d]/.test(path.basename(folder)))
    throw new Error(
      `${file} does not lie in a folder of node's own, so the sandbox cannot open it`,
    );
  return [folder];
}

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
const SETUP = `set -euo pipefail
dir=$1; node=$2; slots=$3; run=$4; at=$5; part=$6; names=$7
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
git checkout -q --force --detach "$at"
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
`;

const FAST = `exec "$node" scripts/sketch-fast.mjs --base HEAD^1 --budget ${260 * 4} --width "$slots" --ci-godot-only
`;

// quirk: the name alone says which part a test is in. Two computers may begin on two merges of one commit, and a plan made
// quirk: from all tests and their times would deal them out differently there, so that some are in nobody's share.
export const PICK = `
const fs = require("fs"), crypto = require("crypto");
const [dir, part] = process.argv.slice(1);
const [, kind, k, n] = /^(shard|bots) (\\d+)\\/(\\d+)$/.exec(part);
const isBot = (file) => fs.readFileSync(dir + "/" + file, "utf8").split("\\n", 5)
  .some((line) => /^#\\s*smoke:\\s*bots\\b/.test(line));
const names = fs.readdirSync(dir).filter((file) => file.endsWith(".gd")).sort()
  .filter((file) => crypto.createHash("sha1").update(file).digest().readUInt32BE(0) % n === k - 1)
  .filter((file) => isBot(file) === (kind === "bots"));
console.log(names.map((file) => file.slice(0, -3)).join(","));
`;

// quirk: a test the trunk does not have yet is left out there; with none left the empty receipt says so.
// quirk: only a first look may crowd the solo tests. A test that is red from the load alone must not pass for a known red.
const PART = `[ -n "$names" ] || names=$("$node" -e '${PICK}' ${SKETCH}/tests "$part")
tests=()
for name in \${names//,/ }; do
  [ ! -e "${SKETCH}/tests/$name.gd" ] || tests+=(--test "$name")
done
if [ \${#tests[@]} = 0 ]; then
  mkdir -p artifacts/local/receipts
  printf '{"head":"%s","results":[]}' "$(git rev-parse HEAD)" > "artifacts/local/receipts/whole-$run-none.json"
  exit 0
fi
solo=1
case "$part" in shard*) [ "$slots" -lt 4 ] || solo=$((slots / 2));; esac
export SMOKE_LONG_LIMITS=1 SMOKE_JOBS="$slots" SMOKE_SOLO_JOBS="$solo"
exec "$node" scripts/sketch-smoke.mjs --sketch core-loop --receipt "whole-$run" "\${tests[@]}"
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
  at = MERGE_REF,
  part = "",
  names = [],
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
    SETUP + (part ? PART : FAST),
    "branch-tester",
    dir,
    node,
    String(slots),
    run,
    at,
    part,
    names.join(","),
  ];
}

function parseFlags(argv) {
  const flags = { slots: 8, free: 25, post: true, sandbox: "/usr/bin/sandbox-exec" };
  const names = {
    "--repo": "repo",
    "--dir": "dir",
    "--godot": "godot",
    "--test-godot": "testGodot",
    "--queue": "queue",
    "--slots": "slots",
    "--free": "free",
    "--only": "only",
    "--from": "from",
    "--sandbox": "sandbox",
    "--parts": "parts",
  };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--no-post") flags.post = false;
    else if (argv[i] === "--whole") flags.whole = true;
    else if (argv[i] === "--trunk") flags.trunk = true;
    else if (argv[i] === "--ac-only") flags.acOnly = true;
    else if (names[argv[i]] && argv[i + 1]) flags[names[argv[i]]] = argv[++i];
    else throw new Error(`unknown flag: ${argv[i]}`);
  }
  flags.slots = Number(flags.slots);
  flags.free = Number(flags.free);
  if (!(flags.free >= 0)) throw new Error("--free needs a number of GB");
  if (flags.only) flags.only = Number(flags.only);
  if (flags.parts && !flags.whole) throw new Error("--parts needs --whole");
  if (flags.trunk && (!flags.whole || flags.only))
    throw new Error("--trunk needs --whole and goes without --only");
  myParts(flags.parts);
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
  const readReceipt = (kind = "fast") => {
    try {
      const text = execFileSync(
        flags.sandbox,
        ["-f", profile, "/bin/sh", "-c", `cat repo/artifacts/local/receipts/${kind}-*.json`],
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

  const play = (pull, logFile, job = {}) =>
    new Promise((resolve) => {
      const run = job.run ?? String(Date.now());
      const readable = [
        flags.godot.replace(/\.app\/.*$/, ".app"),
        ...(flags.testGodot ? [flags.testGodot] : []),
        ...nodeFolder(realpathSync(process.execPath), realpathSync(os.homedir())),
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
        ...job,
      });
      const line = flags.queue
        ? [
            flags.queue,
            "--slots",
            String(flags.slots),
            "--name",
            pull.number ? `pr-${pull.number}` : "trunk",
            "--",
          ]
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
        if (
          ran > (job.part ? PART_LIMIT_MS : RUN_LIMIT_MS) ||
          Date.now() - spawnedAt > WHOLE_LIMIT_MS
        )
          stop("time limit");
        else if (!job.part && !stillWanted(pull)) stop("a newer push");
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

  const post = (sha, { state, description }, context = CONTEXT) =>
    gh([
      "-X",
      "POST",
      `repos/${flags.repo}/statuses/${sha}`,
      ...["-f", `state=${state}`, "-f", `context=${context}`, "-f", `description=${description}`],
    ]);

  // quirk: the own share first, then the sum of what GitHub holds, and again until it holds still. Of two computers that
  // quirk: end together, the one that posts its sum last has then seen both.
  const postWhole = (sha, verdict, share) => {
    const context = wholeContext(share);
    post(sha, verdict, context);
    if (context === WHOLE_CONTEXT) return;
    for (let said = null, tries = 0; tries < 5; tries++) {
      const { statuses } = gh([`repos/${flags.repo}/commits/${sha}/status?per_page=100`]);
      const sum = sharesVerdict(statuses, share);
      if (sum.description === said) return;
      post(sha, sum, WHOLE_CONTEXT);
      said = sum.description;
    }
  };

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

  const wholeFile = path.join(dir, "whole.json");
  const readRuns = () => {
    try {
      return keptRuns(JSON.parse(readFileSync(wholeFile, "utf8")));
    } catch {
      return {};
    }
  };
  const keepRun = (sha, run) => {
    const runs = { ...readRuns(), [sha]: run };
    const kept = Object.entries(runs).slice(-200);
    writeFileSync(`${wholeFile}.new`, JSON.stringify(Object.fromEntries(kept)));
    renameSync(`${wholeFile}.new`, wholeFile);
  };
  const trunkTip = () => {
    git("init", "-q", "--bare", mirror);
    const from = flags.from ?? `https://github.com/${flags.repo}`;
    git("fetch", "-q", "--no-tags", from, `+${TRUNK_REF}:${TRUNK_REF}`);
    return (flags.trunk && trunkOfDay(git)) || git("rev-parse", TRUNK_REF).trim();
  };

  // quirk: GitHub makes a new merge whenever the trunk moves. A run keeps the merge it began with, or it would never end.
  const beginRun = (pull) => {
    const { sha } = pull.head;
    const commits = pull.number ? fetchMerge(pull) : { merge: sha, trunk: sha };
    git("update-ref", `${RUN_REFS}/${sha}`, commits.merge);
    const { number, title } = pull;
    const share = flags.parts ?? "0/1";
    const about = { number, title, share, repeats: REPEATS, onTrunk: !number };
    return { ...commits, ...about, parts: {}, tries: {} };
  };

  // quirk: one part a call, so that other jobs in the queue never wait long and a newer batch is seen soon.
  const wholePart = async (pull) => {
    const { sha } = pull.head;
    const known = readRuns()[sha];
    const run = known ?? beginRun(pull);
    git("update-ref", MERGE_REF, run.merge);
    installPackages(run);
    // quirk: only once nothing stands in the way of a start, or a commit that is never played would stay open for ever.
    if (!known && pull.number && flags.post)
      postWhole(sha, { state: "pending", description: "Begun, no result yet" }, run.share);
    const next = nextPart(run);
    if (next) {
      const { part, names } = next;
      const head = next.at === "base" ? run.trunk : run.merge;
      let found = null;
      // quirk: the try counts before the start, or a part that takes the computer down would come back for ever.
      run.tries[part] = (run.tries[part] ?? 0) + 1;
      keepRun(sha, run);
      if (run.tries[part] <= TRIES) {
        const id = String(Date.now());
        const stamp = new Date().toISOString().replace(/[:.]/g, "-");
        const logFile = path.join(logs, `${stamp}-${sha}-${part.replace(/\W/g, "-")}.log`);
        say(`${pull.number ? `#${pull.number}` : "trunk"}: ${sha} ${part} starts`);
        const why = await play(pull, logFile, { run: id, part, names, at: head });
        found = why ? null : partResult(readReceipt(`whole-${id}`), { sha: head });
        const said = found && `${found.green.length} green, red: ${found.red.join(" ") || "none"}`;
        say(`  ${said ?? why ?? "no result"}`);
      }
      if (found) run.parts[part] = found;
      else if (run.tries[part] >= TRIES) run.parts[part] = lostPart(next);
      keepRun(sha, run);
      const old = readdirSync(logs)
        .sort()
        .slice(0, -LOGS_KEPT * 4);
      for (const file of old) rmSync(path.join(logs, file));
    }
    if (nextPart(run)) return;
    const verdict = wholeVerdict(run);
    if (pull.number && flags.post) postWhole(sha, verdict, run.share);
    const row = [new Date().toISOString(), pull.number ?? "trunk", sha, verdict.state];
    appendFileSync(path.join(dir, "results.tsv"), `${[...row, verdict.description].join("\t")}\n`);
    say(`${row.slice(1).join(" ")}: ${verdict.description}`);
    keepRun(sha, { ...run, done: true });
    git("update-ref", "-d", `${RUN_REFS}/${sha}`);
  };

  const pickWhole = () => {
    const all = Object.entries(readRuns());
    const runs = Object.fromEntries(all.filter(([, run]) => !flags.trunk || !run.number));
    const pull = pickRun(flags.trunk ? [] : openPulls(), { runs, repo: flags.repo, putOff });
    if (pull) return pull;
    const sha = trunkTip();
    return runs[sha]?.done ? null : { head: { sha } };
  };

  const putOff = {};
  const onBattery = () =>
    flags.acOnly &&
    !/'AC Power'/.test(execFileSync("/usr/bin/pmset", ["-g", "batt"], { encoding: "utf8" }));
  const tick = async () => {
    if (existsSync(path.join(dir, "off")) || onBattery()) return false;
    const disk = statfsSync(dir);
    if ((disk.bavail * disk.bsize) / 2 ** 30 < flags.free) return false;
    const pull = flags.whole
      ? pickWhole()
      : pickPull(openPulls(), {
          repo: flags.repo,
          done: readState().done,
          putOff,
        });
    if (!pull) return false;
    // quirk: a branch that conflicts with the trunk has no merge to test, and must not hold up the others.
    putOff[pull.head.sha] = Date.now() + PUT_OFF_MS;
    await (flags.whole ? wholePart(pull) : testOne(pull));
    delete putOff[pull.head.sha];
    return true;
  };
  const only = async (number) => {
    const pulls = openPulls().filter((pull) => pull.number === number);
    const pull = pickPull(pulls, { repo: flags.repo, freshMs: Infinity });
    if (!pull) throw new Error(`#${number} is not an open branch of this repository`);
    if (!flags.whole) return testOne(pull);
    while (!readRuns()[pull.head.sha]?.done) await wholePart(pull);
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
