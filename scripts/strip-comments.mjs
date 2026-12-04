#!/usr/bin/env node

import { lstatSync, readFileSync, realpathSync, writeFileSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";
import { KINDS, judgedKind, readComments } from "./lib/comment-lines.mjs";
import { walkSync } from "./lib/walk.mjs";
import { diffTokenStreams, lexByExtension } from "./token-diff.mjs";

const USAGE =
  "usage: node scripts/strip-comments.mjs [--dry-run | --candidates] <file or folder>...";

const OUTSIDE_WORDS = [
  /(?<![\w-])(?:godot|engine|renderer|forward\+|driver|vulkan|opengl|gles\d?|mesa|direct3d|d3d\d+|x11|wayland|macos|darwin|linux|windows|headless|thread-safe|gpu|platform|exported build|export template|codesign|ffmpeg|mangohud|jxa|chromium)(?![\w-])/i,
  /(?<![\w-])(?:OS|Metal|Arch)(?![\w-])/,
];

export function namesOutside(text) {
  return OUTSIDE_WORDS.some((words) => words.test(text));
}

function kindOf(file) {
  const kind = path.extname(file).toLowerCase();
  return KINDS.includes(kind) ? kind : null;
}

export function collectFiles(roots, cwd = process.cwd()) {
  if (roots.length === 0) throw new Error(`no paths given; ${USAGE}`);
  const base = realpathSync(cwd);
  const judged = (file) => judgedKind(path.relative(base, file));
  const seen = new Set();
  return roots.map((root) => {
    const given = path.resolve(cwd, root);
    const stat = lstatSync(given, { throwIfNoEntry: false });
    if (!stat) throw new Error(`${root} does not exist`);
    if (stat.isSymbolicLink()) throw new Error(`${root} is a symbolic link; give the real path`);
    const full = realpathSync(given);
    if (stat.isFile() && !kindOf(full))
      throw new Error(`${root} is not a ${KINDS.join(", ")} file`);
    if (stat.isFile() && !judged(full))
      throw new Error(`${root} is under addons/, which the codemod leaves alone`);
    const found = stat.isDirectory()
      ? walkSync(full, {
          filesOnly: true,
          sort: true,
          prune: (entry) => entry.name === "addons",
          filter: (entry) => judged(entry.full),
        }).map((entry) => entry.full)
      : [full];
    if (found.length === 0)
      throw new Error(`${root} holds no ${KINDS.join(", ")} file outside addons/`);
    const files = found.filter((file) => !seen.has(file));
    for (const file of files) seen.add(file);
    return { root, files };
  });
}

function blank(line) {
  return /^[ \t]*$/.test(line);
}

function indent(line) {
  return /^[ \t]*/.exec(line)[0].length;
}

export function stripComments(text, comments) {
  const doomed = comments.filter((comment) => comment.class === "other");
  if (doomed.length === 0) return text;
  const endsWithNewline = text.endsWith("\n");
  const lines = (endsWithNewline ? text.slice(0, -1) : text).split("\n");
  const starts = [0];
  for (const line of lines) starts.push(starts.at(-1) + line.length + 1);
  const gone = new Set();
  for (const comment of [...doomed].sort((a, b) => b.start - a.start)) {
    const first = comment.line - 1;
    const last = comment.endLine - 1;
    for (let at = first + 1; at <= last; at++) gone.add(at);
    if (comment.place === "whole-line") {
      gone.add(first);
      continue;
    }
    const head = lines[first].slice(0, comment.start - starts[first]);
    const tail = lines[last].slice(comment.end - starts[last]);
    lines[first] =
      comment.place === "trailing"
        ? head.replace(/[ \t]+$/, "")
        : head + tail.replace(/^[ \t]+/, "");
  }
  const kept = [];
  let at = 0;
  while (at < lines.length) {
    if (!gone.has(at) && !blank(lines[at])) {
      kept.push(lines[at++]);
      continue;
    }
    const gap = [];
    while (at < lines.length && (gone.has(at) || blank(lines[at]))) gap.push(at++);
    const blanks = gap.filter((row) => !gone.has(row));
    if (blanks.length === gap.length) {
      kept.push(...blanks.map((row) => lines[row]));
      continue;
    }
    const runs = [0];
    for (const row of gap) {
      if (gone.has(row)) runs.push(0);
      else runs[runs.length - 1]++;
    }
    const before = kept.at(-1);
    const after = lines[at];
    const opensBlock =
      before === undefined || after === undefined || indent(after) > indent(before);
    const keep = opensBlock ? 0 : Math.min(2, Math.max(...runs));
    kept.push(...blanks.slice(0, keep).map((row) => lines[row]));
  }
  const body = kept.join("\n");
  return endsWithNewline && kept.length > 0 ? `${body}\n` : body;
}

export function stripFile(file, { write = true } = {}) {
  const kind = kindOf(file);
  const text = readFileSync(file, "utf8");
  const judged = readComments(text, kind);
  if (judged.refused) return { file, refused: judged.refused, comments: [], removed: 0 };
  const removed = judged.comments.filter((comment) => comment.class === "other").length;
  const stripped = stripComments(text, judged.comments);
  if (diffTokenStreams(lexByExtension(file, text), lexByExtension(file, stripped)).changed)
    return { file, refused: "stripping would change its code tokens", comments: [], removed: 0 };
  if (write && stripped !== text) writeFileSync(file, stripped);
  return { file, refused: null, comments: judged.comments, removed };
}

export function parseArgs(argv) {
  const modes = argv.filter((arg) => arg.startsWith("-"));
  const unknown = modes.find((arg) => arg !== "--dry-run" && arg !== "--candidates");
  if (unknown) throw new Error(`unknown argument ${unknown}; ${USAGE}`);
  if (modes.length > 1) throw new Error(`give one mode at most; ${USAGE}`);
  return { mode: modes[0]?.slice(2) ?? "strip", roots: argv.filter((arg) => !arg.startsWith("-")) };
}

export function run(argv, { cwd = process.cwd(), log = console.log } = {}) {
  const { mode, roots } = parseArgs(argv);
  const base = realpathSync(cwd);
  const show = (file) => path.relative(base, file) || file;
  let refused = 0;
  for (const { root, files } of collectFiles(roots, cwd)) {
    let comments = 0;
    let touched = 0;
    for (const file of files) {
      const result = stripFile(file, { write: mode === "strip" });
      if (result.refused) {
        refused++;
        log(`refused ${show(file)}: ${result.refused}`);
        continue;
      }
      if (mode === "candidates") {
        const named = result.comments.filter((c) => c.class === "other" && namesOutside(c.text));
        for (const comment of named) log(`${show(file)}:${comment.line}: ${comment.text.trim()}`);
        comments += named.length;
        touched += named.length > 0 ? 1 : 0;
      } else if (result.removed > 0) {
        log(`${show(file)} ${result.removed}`);
        comments += result.removed;
        touched++;
      }
    }
    const verb = { strip: "deleted", "dry-run": "would delete", candidates: "candidates" }[mode];
    log(`total ${root}: ${verb} ${comments} in ${touched} of ${files.length} files`);
  }
  if (refused > 0) log(`${refused} files refused and left untouched`);
  return refused > 0 ? 1 : 0;
}

if (isMain(import.meta.url)) {
  try {
    process.exitCode = run(process.argv.slice(2));
  } catch (error) {
    console.error(`strip-comments: ${error.message}`);
    process.exitCode = 2;
  }
}
