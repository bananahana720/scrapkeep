import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT } from "./cli.mjs";

export const DEFAULT_GIT_MAX_BUFFER = 64 * 1024 * 1024;

export function gitRun(
  args,
  { cwd = REPO_ROOT, spawn = spawnSync, maxBuffer = DEFAULT_GIT_MAX_BUFFER, timeout, input } = {},
) {
  return spawn("git", args, {
    cwd,
    encoding: "utf8",
    maxBuffer,
    ...(timeout ? { timeout } : {}),
    ...(input === undefined ? {} : { input }),
  });
}

export function gitExec(args, { trim = true, ...options } = {}) {
  const ran = gitRun(args, options);
  if (ran.error || ran.status !== 0) {
    const detail = ran.error?.message || (ran.stderr || ran.stdout || "").trim();
    throw new Error(`git ${args[0] ?? ""} failed: ${detail}`.trim());
  }
  const stdout = String(ran.stdout ?? "");
  return trim ? stdout.trim() : stdout;
}

export function gitOptional(args, { trim = true, ...options } = {}) {
  const ran = gitRun(args, options);
  if (ran.error || ran.status !== 0) return null;
  const stdout = String(ran.stdout ?? "");
  return trim ? stdout.trim() : stdout.replace(/\r?\n$/, "");
}

export function gitLines(args, options = {}) {
  return gitExec(args, { ...options, trim: false })
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean);
}

export const BATCH_GIT_MAX_BUFFER = 256 * 1024 * 1024;

export function parseGitCatFileBatch(buf, specs) {
  const out = new Map();
  let at = 0;
  for (const spec of specs) {
    const end = buf.indexOf(10, at);
    if (end === -1) {
      throw new Error(`git cat-file --batch truncated header for ${spec}`);
    }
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
    const bodyStart = at;
    const bodyEnd = bodyStart + sizeBytes;
    if (bodyEnd > buf.length) {
      throw new Error(`git cat-file --batch truncated body for ${spec}`);
    }
    out.set(spec, buf.subarray(bodyStart, bodyEnd).toString("utf8"));
    at = bodyEnd + 1;
  }
  return out;
}

export function gitCatFileBatch(
  specs,
  { cwd = REPO_ROOT, spawn = spawnSync, maxBuffer = BATCH_GIT_MAX_BUFFER, timeout } = {},
) {
  const unique = [...new Set(specs)];
  if (unique.length === 0) return new Map();
  const ran = spawn("git", ["cat-file", "--batch"], {
    cwd,
    maxBuffer,
    input: `${unique.join("\n")}\n`,
    ...(timeout ? { timeout } : {}),
  });
  if (ran.error || ran.status !== 0) {
    const stderr = Buffer.isBuffer(ran.stderr)
      ? ran.stderr.toString("utf8")
      : String(ran.stderr ?? "");
    const stdout = Buffer.isBuffer(ran.stdout)
      ? ran.stdout.toString("utf8")
      : String(ran.stdout ?? "");
    const detail = ran.error?.message || (stderr || stdout).trim();
    throw new Error(`git cat-file failed: ${detail}`.trim());
  }
  const buf = Buffer.isBuffer(ran.stdout) ? ran.stdout : Buffer.from(ran.stdout ?? "", "utf8");
  return parseGitCatFileBatch(buf, unique);
}

export function gitMetadata(cwd = REPO_ROOT) {
  return {
    git_sha: gitExec(["rev-parse", "HEAD"], { cwd }),
    git_dirty: Boolean(gitExec(["status", "--porcelain"], { cwd })),
  };
}

// quirk: GitHub checks a pull request out with its last commit only, and git log then hides the others without a word.
// quirk: with merges, a merge names only the files somebody changed by hand while joining, not what git joined itself.
export function rangeCommits(
  base,
  { cwd = REPO_ROOT, steps = [50, 500], fetch = gitRun, merges = false } = {},
) {
  const isCut = () => {
    if (gitExec(["rev-parse", "--is-shallow-repository"], { cwd }) !== "true") return false;
    const ends = gitExec(["rev-parse", "--git-path", "shallow"], { cwd });
    const cut = new Set(readFileSync(path.resolve(cwd, ends), "utf8").split("\n").filter(Boolean));
    return gitExec(["rev-list", `${base}..HEAD`], { cwd })
      .split("\n")
      .some((sha) => cut.has(sha));
  };
  const head = gitExec(["rev-parse", "HEAD"], { cwd });
  for (const depth of [...steps.map((step) => `--deepen=${step}`), "--unshallow"]) {
    if (!isCut()) break;
    fetch(["fetch", "--no-tags", "--filter=blob:none", depth, "origin", head], { cwd });
  }
  if (isCut())
    throw new Error(`the commits since ${base} are not all here, so their messages are unread`);
  const read = () =>
    gitExec(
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
  const list = (...which) =>
    gitExec(["rev-list", ...which, `${base}..HEAD`], { cwd })
      .split("\n")
      .filter(Boolean);
  // quirk: `git log --remerge-diff` forgets what it made for a merge and then asks GitHub for it. merge-tree keeps it.
  const byHand = (sha) => {
    const join = [
      "merge-tree",
      "--write-tree",
      "--allow-unrelated-histories",
      `${sha}^1`,
      `${sha}^2`,
    ];
    // quirk: 1 is git could not settle all of it, and left its marks in the files.
    const isRead = (ran) => ran.status === 0 || ran.status === 1;
    let ran = gitRun(join, { cwd });
    // quirk: with two merge bases git makes a base of its own, and in a clone without old files it asks GitHub for that
    // too. The base it made stays, so the second try finds it.
    if (!isRead(ran)) ran = gitRun(join, { cwd });
    if (!isRead(ran))
      throw new Error(`the merge ${sha} is unread: ${(ran.stderr || "").trim()}`);
    const [made] = ran.stdout.split("\n");
    return gitExec(
      ["-c", "core.quotePath=false", "diff-tree", "-r", "--no-renames", "--name-only", made, sha],
      { cwd },
    );
  };
  const joins = merges
    ? list("--merges").map(
        (sha) =>
          `\x01${sha}\0${gitExec(["log", "-1", "--format=%B", sha], { cwd })}\0${byHand(sha)}`,
      )
    : [];
  const said = new Map(
    [read(), ...joins]
      .join("\n")
      .split("\x01")
      .slice(1)
      .map((part) => part.split("\0"))
      .map(([sha, text, files]) => [
        sha,
        { text: text.trim(), files: files.split("\n").filter(Boolean) },
      ]),
  );
  return list(...(merges ? [] : ["--no-merges"])).map((sha) => {
    if (!said.has(sha)) throw new Error(`the message of ${sha} is unread`);
    return said.get(sha);
  });
}
