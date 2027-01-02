import { spawnSync, type SpawnSyncOptions, type SpawnSyncReturns } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT } from "./cli.ts";

export const DEFAULT_GIT_MAX_BUFFER = 64 * 1024 * 1024;
export const BATCH_GIT_MAX_BUFFER = 256 * 1024 * 1024;

export type GitSpawnResult = Pick<
  SpawnSyncReturns<string | Buffer>,
  "status" | "stdout" | "stderr" | "error"
>;

export type GitSpawnFn = (
  command: string,
  args: readonly string[],
  options: SpawnSyncOptions,
) => GitSpawnResult;

export interface GitRunOptions {
  readonly cwd?: string;
  readonly spawn?: GitSpawnFn;
  readonly maxBuffer?: number;
  readonly timeout?: number;
  readonly input?: string;
}

export interface GitExecOptions extends GitRunOptions {
  readonly trim?: boolean;
}

export interface GitMetadata {
  readonly git_sha: string;
  readonly git_dirty: boolean;
}

export interface CommitEntry {
  readonly text: string;
  readonly files: readonly string[];
}

export interface RangeCommitsOptions {
  readonly cwd?: string;
  readonly steps?: readonly number[];
  readonly fetch?: (args: readonly string[], options?: GitRunOptions) => unknown;
  readonly merges?: boolean;
}

function decodeStream(value: string | Buffer | null | undefined): string {
  if (Buffer.isBuffer(value)) return value.toString("utf8");
  return String(value ?? "");
}

function throwIfGitFailed(label: string, ran: GitSpawnResult): void {
  if (!ran.error && ran.status === 0) return;
  const stderr = decodeStream(ran.stderr);
  const stdout = decodeStream(ran.stdout);
  const detail = ran.error?.message || (stderr || stdout).trim();
  throw new Error(`${label} failed: ${detail}`.trim());
}

export function gitRun(args: readonly string[], options: GitRunOptions = {}): GitSpawnResult {
  const spawnFn: GitSpawnFn = options.spawn ?? spawnSync;
  return spawnFn("git", args, {
    cwd: options.cwd ?? REPO_ROOT,
    encoding: "utf8",
    maxBuffer: options.maxBuffer ?? DEFAULT_GIT_MAX_BUFFER,
    ...(options.timeout ? { timeout: options.timeout } : {}),
    ...(options.input === undefined ? {} : { input: options.input }),
  });
}

export function gitExec(args: readonly string[], options: GitExecOptions = {}): string {
  const { trim = true, ...runOptions } = options;
  const ran = gitRun(args, runOptions);
  throwIfGitFailed(`git ${args[0] ?? ""}`.trim(), ran);
  const stdout = decodeStream(ran.stdout);
  return trim ? stdout.trim() : stdout;
}

export function gitOptional(args: readonly string[], options: GitExecOptions = {}): string | null {
  const { trim = true, ...runOptions } = options;
  const ran = gitRun(args, runOptions);
  if (ran.error || ran.status !== 0) return null;
  const stdout = decodeStream(ran.stdout);
  return trim ? stdout.trim() : stdout.replace(/\r?\n$/, "");
}

export function gitLines(args: readonly string[], options: GitRunOptions = {}): string[] {
  return gitExec(args, { ...options, trim: false })
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean);
}

export function parseGitCatFileBatch(
  buf: Buffer,
  specs: readonly string[],
): Map<string, string | null> {
  const out = new Map<string, string | null>();
  let at = 0;
  for (const spec of specs) {
    const end = buf.indexOf(10, at);
    if (end === -1) throw new Error(`git cat-file --batch truncated header for ${spec}`);
    const header = buf.subarray(at, end).toString("utf8");
    at = end + 1;
    if (header.endsWith(" missing") || header.endsWith(" ambiguous")) {
      out.set(spec, null);
      continue;
    }
    const parts = header.split(" ");
    const sizeBytes = Number(parts[2]);
    if (parts.length < 3 || !Number.isInteger(sizeBytes) || sizeBytes < 0) {
      throw new Error(`git cat-file --batch unexpected header for ${spec}: ${header}`);
    }
    const bodyEnd = at + sizeBytes;
    if (bodyEnd > buf.length) throw new Error(`git cat-file --batch truncated body for ${spec}`);
    out.set(spec, buf.subarray(at, bodyEnd).toString("utf8"));
    at = bodyEnd + 1;
  }
  return out;
}

export function gitCatFileBatch(
  specs: readonly string[],
  options: GitRunOptions = {},
): Map<string, string | null> {
  const unique = [...new Set(specs)];
  if (unique.length === 0) return new Map();
  const spawnFn: GitSpawnFn = options.spawn ?? spawnSync;
  const ran = spawnFn("git", ["cat-file", "--batch"], {
    cwd: options.cwd ?? REPO_ROOT,
    maxBuffer: options.maxBuffer ?? BATCH_GIT_MAX_BUFFER,
    input: `${unique.join("\n")}\n`,
    ...(options.timeout ? { timeout: options.timeout } : {}),
  });
  throwIfGitFailed("git cat-file", ran);
  const buf = Buffer.isBuffer(ran.stdout)
    ? ran.stdout
    : Buffer.from(decodeStream(ran.stdout), "utf8");
  return parseGitCatFileBatch(buf, unique);
}

export function gitMetadata(cwd: string = REPO_ROOT): GitMetadata {
  return {
    git_sha: gitExec(["rev-parse", "HEAD"], { cwd }),
    git_dirty: Boolean(gitExec(["status", "--porcelain"], { cwd })),
  };
}

function isRangeShallowCut(base: string, cwd: string): boolean {
  if (gitExec(["rev-parse", "--is-shallow-repository"], { cwd }) !== "true") return false;
  const ends = gitExec(["rev-parse", "--git-path", "shallow"], { cwd });
  const cut = new Set(readFileSync(path.resolve(cwd, ends), "utf8").split("\n").filter(Boolean));
  return gitExec(["rev-list", `${base}..HEAD`], { cwd })
    .split("\n")
    .some((sha) => cut.has(sha));
}

function deepenShallowRange(
  base: string,
  cwd: string,
  opts: {
    readonly steps: readonly number[];
    readonly fetch: (args: readonly string[], options?: GitRunOptions) => unknown;
  },
): void {
  const head = gitExec(["rev-parse", "HEAD"], { cwd });
  for (const depth of [...opts.steps.map((step) => `--deepen=${step}`), "--unshallow"]) {
    if (!isRangeShallowCut(base, cwd)) break;
    opts.fetch(["fetch", "--no-tags", "--filter=blob:none", depth, "origin", head], { cwd });
  }
  if (isRangeShallowCut(base, cwd)) {
    throw new Error(`the commits since ${base} are not all here, so their messages are unread`);
  }
}

// quirk: `git log --remerge-diff` forgets what it made for a merge and then asks GitHub for it. merge-tree keeps it.
function mergeHandFiles(sha: string, cwd: string): string {
  const join = [
    "merge-tree",
    "--write-tree",
    "--allow-unrelated-histories",
    `${sha}^1`,
    `${sha}^2`,
  ];
  // quirk: 1 is git could not settle all of it, and left its marks in the files.
  const settled = (run: GitSpawnResult): boolean => run.status === 0 || run.status === 1;
  let ran = gitRun(join, { cwd });
  // quirk: with two common ancestors git joins those first and may ask GitHub for what it has just written; by then it lies there.
  if (!settled(ran)) ran = gitRun(join, { cwd });
  if (!settled(ran))
    throw new Error(`the merge ${sha} is unread: ${decodeStream(ran.stderr).trim()}`);
  const [made = ""] = decodeStream(ran.stdout).split("\n");
  return gitExec(
    ["-c", "core.quotePath=false", "diff-tree", "-r", "--no-renames", "--name-only", made, sha],
    { cwd },
  );
}

function parseCommitLogBlocks(chunks: readonly string[]): Map<string, CommitEntry> {
  const said = new Map<string, CommitEntry>();
  for (const part of chunks.join("\n").split("\x01").slice(1)) {
    const [sha = "", text = "", files = ""] = part.split("\0");
    said.set(sha, { text: text.trim(), files: files.split("\n").filter(Boolean) });
  }
  return said;
}

// quirk: GitHub checks a pull request out with its last commit only, and git log then hides the others without a word.
// quirk: with merges, a merge names only the files somebody changed by hand while joining, not what git joined itself.
export function rangeCommits(base: string, options: RangeCommitsOptions = {}): CommitEntry[] {
  const cwd = options.cwd ?? REPO_ROOT;
  const steps = options.steps ?? [50, 500];
  const fetch = options.fetch ?? gitRun;
  const merges = options.merges ?? false;
  deepenShallowRange(base, cwd, { steps, fetch });
  const list = (...which: string[]): string[] =>
    gitExec(["rev-list", ...which, `${base}..HEAD`], { cwd })
      .split("\n")
      .filter(Boolean);
  const nonMerges = gitExec(
    [
      "-c",
      "core.quotePath=false",
      "log",
      "--no-merges",
      "--no-renames",
      "--name-only",
      "--format=%x01%H%x00%B%x00",
      `${base}..HEAD`,
    ],
    { cwd },
  );
  const joins = merges
    ? list("--merges").map(
        (sha) =>
          `\x01${sha}\0${gitExec(["log", "-1", "--format=%B", sha], { cwd })}\0${mergeHandFiles(sha, cwd)}`,
      )
    : [];
  const said = parseCommitLogBlocks([nonMerges, ...joins]);
  return list(...(merges ? [] : ["--no-merges"])).map((sha) => {
    const entry = said.get(sha);
    if (!entry) throw new Error(`the message of ${sha} is unread`);
    return entry;
  });
}
