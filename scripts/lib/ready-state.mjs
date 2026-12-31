import { createHash } from "node:crypto";
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  statSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { writeJsonAtomic } from "./cli.mjs";
import { gitExec, gitOptional } from "./git.mjs";

// quirk: What the ready check (scripts/ready.mjs) passed, and for exactly which files. The check writes a receipt, and
// quirk: the stop hook and the push hook read it.
const SKETCH = "sketches/core-loop";
export const CHECKER = [
  "scripts/ready.mjs",
  "scripts/ready-warnings.json",
  "scripts/lib/ready-state.mjs",
  "scripts/load-check.mjs",
];
const TRUNK = "origin/t3/trunk";
const KEEP_MS = 14 * 24 * 3600 * 1000;
const NOT_THE_GAME =
  /\.(?:md|py|tla|cfg\.bak)$|^sketches\/core-loop\/(?:design-v3|formal|licenses)\//;
const AUTHORED = /^(?:commit|merge|cherry-pick|rebase|am|revert|pull|reset)\b/;

export const isGameFile = (file) => file.startsWith(`${SKETCH}/`) && !NOT_THE_GAME.test(file);

export function keyOf(rows) {
  const hash = createHash("sha256");
  for (const { mode, oid, file } of rows.toSorted((a, b) => (a.file < b.file ? -1 : 1)))
    if (isGameFile(file) || CHECKER.includes(file)) hash.update(`${mode} ${oid} ${file}\0`);
  return hash.digest("hex").slice(0, 40);
}

const rowsOf = (listing, fields) =>
  listing
    .split("\0")
    .filter(Boolean)
    .map((line) => {
      const [meta, file] = line.split("\t");
      const parts = meta.split(" ");
      return { mode: parts[0], oid: parts[fields], file };
    });

export function rowsAt(root, commit) {
  const listing = gitExec(["ls-tree", "-r", "-z", commit, "--", SKETCH, ...CHECKER], {
    cwd: root,
    trim: false,
  });
  return rowsOf(listing, 2);
}

export const keyAt = (root, commit) => keyOf(rowsAt(root, commit));

// quirk: the files as they lie there, committed or not. Git hashes them into an index and an object folder of
// quirk: its own, so nothing here touches the real index or leaves a private file in the shared store.
export function rowsNow(root) {
  const work = mkdtempSync(path.join(os.tmpdir(), "ready-state-"));
  try {
    const at = (name) =>
      path.resolve(root, gitExec(["rev-parse", "--git-path", name], { cwd: root }));
    copyFileSync(at("index"), path.join(work, "index"));
    mkdirSync(path.join(work, "objects"));
    const env = {
      ...process.env,
      GIT_INDEX_FILE: path.join(work, "index"),
      GIT_OBJECT_DIRECTORY: path.join(work, "objects"),
      GIT_ALTERNATE_OBJECT_DIRECTORIES: at("objects"),
    };
    const run = (args) => {
      const ran = spawnSync("git", args, { cwd: root, env, encoding: "utf8", maxBuffer: 2 ** 28 });
      if (ran.status !== 0) throw new Error(`git ${args[0]} failed: ${ran.stderr || ran.error}`);
      return ran.stdout;
    };
    const held = CHECKER.filter((file) => existsSync(path.join(root, file)));
    run(["add", "-A", "--", SKETCH, ...held]);
    return rowsOf(run(["ls-files", "-s", "-z", "--", SKETCH, ...held]), 1);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
}

export const keyNow = (root) => keyOf(rowsNow(root));

export const receiptFolder = (env = process.env, home = os.userInfo().homedir) =>
  env.SCRAPKEEP_READY_RECEIPTS || path.join(home, ".cache", "scrapkeep-engine", "ready");

export function readReceipt(key, folder = receiptFolder()) {
  try {
    return JSON.parse(readFileSync(path.join(folder, `${key}.json`), "utf8"));
  } catch {
    return null;
  }
}

export function writeReceipt(key, receipt, folder = receiptFolder()) {
  mkdirSync(folder, { recursive: true });
  for (const name of readdirSync(folder)) {
    const file = path.join(folder, name);
    if (name.endsWith(".json") && Date.now() - statSync(file).mtimeMs > KEEP_MS)
      rmSync(file, { force: true });
  }
  writeJsonAtomic(path.join(folder, `${key}.json`), { ...receipt, at: new Date().toISOString() });
}

const changedFiles = (root, args) =>
  gitExec([...args, "-z", "--", SKETCH], { cwd: root, trim: false })
    .split("\0")
    .filter(isGameFile);

// quirk: a branch that has no commit yet (git checkout --orphan): everything in the index is new.
const NO_FILES = "4b825dc642cb6eb9a060e54bf8d69288fbee4904";
const unborn = (root) =>
  gitOptional(["symbolic-ref", "-q", "HEAD"], { cwd: root }) !== null &&
  gitOptional(["rev-parse", "--verify", "-q", "HEAD"], { cwd: root }) === null;

function uncommittedSince(root, since) {
  const files = [
    ...changedFiles(root, [
      "diff",
      "--no-renames",
      "--name-only",
      unborn(root) ? NO_FILES : "HEAD",
    ]),
    ...changedFiles(root, ["ls-files", "--others", "--exclude-standard"]),
  ];
  return files.some((file) => {
    const at = path.join(root, file);
    if (!existsSync(at)) return true;
    // quirk: a file that was moved or copied here keeps its old time of writing, but not its time of change.
    const { mtimeMs, ctimeMs } = statSync(at);
    return Math.max(mtimeMs, ctimeMs) >= since;
  });
}

function committedSince(root, since) {
  if (unborn(root)) return false;
  const log = gitExec(["reflog", "show", "--date=unix", "--format=%H%x09%gd%x09%gs", "HEAD"], {
    cwd: root,
  });
  const rows = log
    .split("\n")
    .filter(Boolean)
    .map((line) => {
      const [sha, when, what] = line.split("\t");
      return { sha, at: Number(/\{(\d+)\}/.exec(when)?.[1]) * 1000, what };
    });
  return rows.some(({ sha, at, what }, i) => {
    if (at < Math.floor(since / 1000) * 1000 || !AUTHORED.test(what)) return false;
    const before = rows[i + 1]?.sha ?? `${sha}^`;
    // quirk: a commit whose parent is not in this clone counts as changed; the comparison with the trunk then decides.
    if (!gitOptional(["rev-parse", "--verify", "-q", `${before}^{commit}`], { cwd: root }))
      return true;
    return changedFiles(root, ["diff", "--no-renames", "--name-only", before, sha]).length > 0;
  });
}

export const trunkBase = (root, trunk = TRUNK) =>
  gitOptional(["merge-base", "HEAD", trunk], { cwd: root });

// quirk: Whether game files were changed in this checkout since that time and differ from the trunk it stands on.
export function changedSince(root, since) {
  if (!existsSync(path.join(root, SKETCH))) return false;
  if (!uncommittedSince(root, since) && !committedSince(root, since)) return false;
  const base = trunkBase(root);
  if (!base) return true;
  const game = (rows) => keyOf(rows.filter(({ file }) => isGameFile(file)));
  return game(rowsNow(root)) !== game(rowsAt(root, base));
}
