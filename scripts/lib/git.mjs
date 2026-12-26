import { spawnSync } from "node:child_process";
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

export function gitMetadata(cwd = REPO_ROOT) {
  return {
    git_sha: gitExec(["rev-parse", "HEAD"], { cwd }),
    git_dirty: Boolean(gitExec(["status", "--porcelain"], { cwd })),
  };
}
