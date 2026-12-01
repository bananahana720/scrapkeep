#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain } from "../lib/cli.mjs";
import { walkFiles } from "../lib/fs-walk.mjs";
import { gitLines } from "../lib/git.mjs";

const root = REPO_ROOT;
const FORMAT_ROOT_DIRS = [
  "src",
  "server",
  "scripts",
  "tests",
  "tools",
  "project-guide/handoff/sitting-kit",
  ".agents/hooks",
  ".agents/skills",
];
const JS_EXTENSIONS = new Set([".js", ".mjs", ".cjs"]);
const SKIP_DIRS = new Set([".git", "node_modules", "dist", "artifacts", "fixtures"]);
const JS_FILE =
  /^(?:src|server|scripts|tests|tools|project-guide\/handoff\/sitting-kit|\.agents\/hooks|\.agents\/skills)\/(?!fixtures\/).*\.(?:js|mjs|cjs)$|^vite\.config\.js$/;

export function allFormatTargets(cwd = root) {
  const found = [];
  if (existsSync(path.join(cwd, "vite.config.js"))) found.push("vite.config.js");
  for (const relDir of FORMAT_ROOT_DIRS) {
    const absDir = path.join(cwd, relDir);
    if (!existsSync(absDir)) continue;
    for (const entry of walkFiles(absDir, {
      baseDir: cwd,
      extensions: JS_EXTENSIONS,
      skipDir: (_rel, name) => SKIP_DIRS.has(name),
    })) {
      found.push(entry.rel);
    }
  }
  return [...new Set(found)].sort();
}

export function filterFormatTargets(files, exists = (file) => existsSync(path.join(root, file))) {
  return [
    ...new Set(files.map((f) => f.trim()).filter((f) => JS_FILE.test(f) && exists(f))),
  ].sort();
}

export function changedFilesSince(baseRef, { cwd = root, spawn = spawnSync } = {}) {
  try {
    return gitLines(
      ["diff", "--no-renames", "--name-only", "--diff-filter=ACM", `${baseRef}...HEAD`],
      {
        cwd,
        spawn,
      },
    );
  } catch (error) {
    throw new Error(`git diff against ${baseRef} failed: ${error.message}`);
  }
}

export function parseFormatArgs(argv) {
  const opts = { base: null, all: false, write: false, files: [] };
  let rest = false;
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (rest) {
      opts.files.push(arg);
    } else if (arg === "--") {
      rest = true;
    } else if (arg === "--all") {
      opts.all = true;
    } else if (arg === "--base") {
      if (i + 1 >= argv.length || !argv[i + 1] || argv[i + 1].startsWith("-")) {
        throw new Error("--base requires a ref");
      }
      opts.base = argv[++i];
    } else if (arg === "--write") {
      opts.write = true;
    } else if (arg.startsWith("-")) {
      throw new Error(`unknown argument: ${arg}`);
    } else {
      opts.files.push(arg);
    }
  }
  if (!opts.all && !opts.base && opts.files.length === 0) {
    throw new Error("pass --all, --base <ref>, or explicit file paths");
  }
  return opts;
}

if (isMain(import.meta.url)) {
  try {
    const opts = parseFormatArgs(process.argv.slice(2));
    const candidates = opts.all
      ? allFormatTargets(root)
      : opts.files.length > 0
        ? opts.files
        : changedFilesSince(opts.base);
    const targets = filterFormatTargets(candidates);
    if (targets.length === 0) {
      console.log("format-changed: 0 JS/MJS files to check");
      process.exitCode = 0;
    } else {
      const bin = path.join(
        root,
        "node_modules",
        ".bin",
        process.platform === "win32" ? "oxfmt.cmd" : "oxfmt",
      );
      const args = [
        "-c",
        path.join(root, "scripts", "ci", "oxfmt.json"),
        ...(opts.write ? [] : ["--check"]),
        ...targets,
      ];
      const ran = spawnSync(bin, args, { cwd: root, stdio: "inherit" });
      if (ran.error) throw ran.error;
      process.exitCode = ran.status ?? 1;
    }
  } catch (error) {
    console.error(`format-changed: ${error.message}`);
    process.exitCode = 2;
  }
}
