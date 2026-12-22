#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";
import { gitLines, gitOptional } from "./lib/git.mjs";
import { DEFAULT_SKETCH } from "./import-stamp.mjs";

const TESTS = "tests/";
const ADDONS = "addons/";

// quirk: strings and comments are blanked in one pass, so a "#" inside a string stays a string.
export const bare = (text) =>
  text.replace(/"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|#.*$/gm, '""');

const enumValues = (text) =>
  [...text.matchAll(/\benum\s*\w*\s*\{([^}]*)\}/g)].flatMap((match) =>
    match[1]
      .split(",")
      .map((part) => part.trim().split(/[\s=]/)[0])
      .filter(Boolean),
  );

export const declared = (text) => [
  ...[
    ...text.matchAll(
      /(?:^|[;:])[ \t]*(?:@\w+(?:\([^)\n]*\))?\s+)*(?:static\s+)?(?:const|var)\s+(\w+)/gm,
    ),
  ].map((match) => match[1]),
  ...enumValues(text),
];

export function unknownConstants(texts) {
  const code = new Map([...texts].map(([rel, text]) => [rel, bare(text)]));
  const game = new Set(
    [...code].filter(([rel]) => !rel.startsWith(TESTS)).flatMap(([, text]) => declared(text)),
  );
  const ask = /(\.)?\b([a-z_]\w*)(\[[^\]]*\])?\.([A-Z][A-Z0-9_]{2,})\b(?!\s*\()/g;
  const errors = [];
  for (const [rel, text] of code) {
    if (rel.startsWith(ADDONS)) continue;
    const own = new Set(declared(text));
    text.split("\n").forEach((line, index) => {
      for (const [, member, who, indexed, name] of line.matchAll(ask)) {
        // quirk: a key of a Dictionary reads like a constant: primitive.attributes.POSITION.
        if (member && (indexed || !game.has(who))) continue;
        if (game.has(name) || own.has(name)) continue;
        errors.push({
          file: rel,
          line: index + 1,
          message: `asks for ${who}.${name}, and no script of the game declares ${name}`,
        });
      }
    });
  }
  return errors;
}

const MEMBER = /^\s*(?:@\w+(?:\([^)\n]*\))?\s+)*(?:static\s+)?(?:const|var|func|signal)\s+(\w+)/gm;
const members = (text) => {
  const code = bare(text);
  return new Set([...[...code.matchAll(MEMBER)].map((match) => match[1]), ...enumValues(code)]);
};
const takeable = (text) =>
  new Set(
    [...bare(text).matchAll(/^\s*(?:static\s+)?(?:const|func)\s+(\w+)/gm)].map((match) => match[1]),
  );

const className = (text) => /^(?:@\w+\s+)*class_name\s+(\w+)/m.exec(text)?.[1] ?? null;

export function blobs(root, specs) {
  if (!specs.length) return new Map();
  const ran = spawnSync("git", ["cat-file", "--batch"], {
    cwd: root,
    input: `${specs.join("\n")}\n`,
    maxBuffer: 512 * 1024 * 1024,
  });
  if (ran.error || ran.status !== 0) throw new Error("git cat-file failed");
  const texts = new Map();
  let at = 0;
  for (const spec of specs) {
    const end = ran.stdout.indexOf(10, at);
    const header = ran.stdout.toString("utf8", at, end);
    at = end + 1;
    if (header.endsWith(" missing")) continue;
    const size = Number(header.split(" ")[2]);
    texts.set(spec, ran.stdout.toString("utf8", at, at + size));
    at += size + 1;
  }
  return texts;
}

function filesNaming(root, sketch, names) {
  const patterns = names.flatMap((name) => ["-e", name]);
  const found = gitOptional(["grep", "-l", "-w", "-F", ...patterns, "--", `${sketch}/*.gd`], {
    cwd: root,
  });
  // quirk: the search reads the working tree, which is fast; files not yet staged are added by hand.
  const unstaged = gitLines(["diff", "--name-only", "--", `${sketch}/*.gd`], { cwd: root });
  return [...new Set([...(found ?? "").split("\n").filter(Boolean), ...unstaged])];
}

export function stillAsked(root, { sketch = DEFAULT_SKETCH, old = "HEAD" } = {}) {
  const changed = gitLines(
    [
      ...["diff", "--cached", "--no-renames", "--name-only", "--diff-filter=MD", old],
      ...["--", `${sketch}/*.gd`],
    ],
    { cwd: root },
  );
  const both = blobs(
    root,
    changed.flatMap((file) => [`${old}:${file}`, `:${file}`]),
  );
  const taken = changed.flatMap((file) => {
    const before = both.get(`${old}:${file}`) ?? "";
    const after = both.get(`:${file}`) ?? "";
    const kept = members(after);
    return [...takeable(before)]
      .filter((name) => !kept.has(name))
      .map((name) => ({ name, file, after, klass: className(before) }));
  });
  if (!taken.length) return [];

  const named = filesNaming(root, sketch, [...new Set(taken.map(({ name }) => name))]);
  const staged = blobs(
    root,
    named.map((file) => `:${file}`),
  );
  const texts = new Map(named.map((file) => [file, staged.get(`:${file}`) ?? ""]));
  const declaring = new Map([...texts].map(([file, text]) => [file, members(text)]));
  const classes = new Map();
  const classFile = (klass) => {
    if (!classes.has(klass)) {
      const pattern = `^class_name[[:space:]]+${klass}([^A-Za-z0-9_]|$)`;
      const hit = gitOptional(["grep", "-l", "-E", pattern, "--", `${sketch}/*.gd`], { cwd: root });
      classes.set(klass, hit?.split("\n")[0]);
    }
    return classes.get(klass);
  };
  const resolve = (ref, from) =>
    ref.startsWith("res://")
      ? `${sketch}/${ref.slice(6)}`
      : path.posix.join(path.posix.dirname(from), ref);
  const parents = new Map();
  const textOf = (file) => {
    if (!parents.has(file)) parents.set(file, blobs(root, [`:${file}`]).get(`:${file}`) ?? "");
    return parents.get(file);
  };
  const inherited = (file, text, name, seen = new Set()) => {
    const found = /^(?:class_name\s+\w+\s+)?extends\s+(?:["']([^"']+)["']|(\w+))/m.exec(text);
    const parent = found?.[1] ? resolve(found[1], file) : found?.[2] && classFile(found[2]);
    if (!parent || seen.has(parent)) return false;
    const above = textOf(parent);
    return members(above).has(name) || inherited(parent, above, name, seen.add(parent));
  };
  const aliases = (file, target) =>
    [...texts.get(file).matchAll(/const\s+(\w+)\s*:?=\s*preload\(\s*["']([^"']+\.gd)["']/g)]
      .filter(([, , ref]) => resolve(ref, file) === target)
      .map((match) => match[1]);

  const found = [];
  for (const { name, file, after, klass } of taken) {
    if (inherited(file, after, name)) continue;
    const elsewhere = [...declaring].some(
      ([other, set]) => !other.startsWith(`${sketch}/${TESTS}`) && set.has(name),
    );
    const moved = Boolean(klass) && (classFile(klass) ?? file) !== file;
    const ask = new RegExp(`\\.${name}\\b|\\b(?:call|call_deferred)\\(\\s*&?["']${name}["']`);
    // quirk: a test's names reach only a script that loads that test, so the same word anywhere else is a different thing.
    const fromTest = file.startsWith(`${sketch}/${TESTS}`);
    const loadedBy = fromTest ? path.posix.basename(file) : name;
    for (const [asker, text] of texts) {
      // quirk: the plain searches come first; a removal of many names asks this hundreds of thousands of times.
      if (!text.includes(loadedBy) || !text.includes(name)) continue;
      if (asker === file || declaring.get(asker).has(name) || !ask.test(text)) continue;
      const receivers = [...aliases(asker, file), ...(klass && !moved ? [klass] : [])];
      text.split("\n").forEach((line, index) => {
        if (!ask.test(line)) return;
        const code = bare(line);
        const loose =
          !fromTest && !elsewhere && (ask.test(code) || /\bcall(?:_deferred)?\(/.test(code));
        // quirk: a name the game still declares somewhere is only surely lost when asked of this script.
        const direct = receivers.some((who) => new RegExp(`\\b${who}\\.${name}\\b`).test(code));
        if (direct || loose) found.push({ name, from: file, file: asker, line: index + 1 });
      });
    }
  }
  return found;
}

export function renderAsked(found) {
  const byName = Map.groupBy(found, ({ name, from }) => `${name} out of ${from}`);
  return [
    "A script or test stops running if this is committed:",
    ...[...byName].flatMap(([taken, hits]) => [
      `  this takes ${taken}, and these still ask for it:`,
      ...hits.map(({ file, line }) => `    ${file}:${line}`),
    ]),
    "Change them in the same commit, or keep the name.",
  ].join("\n");
}

if (isMain(import.meta.url)) {
  const root = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() });
  const merging = gitOptional(["rev-parse", "-q", "--verify", "MERGE_HEAD"], { cwd: root });
  const found = stillAsked(path.resolve(root));
  if (found.length) {
    console.error(renderAsked(found));
    // quirk: a merge brings in other people's breaks, so it is told and not stopped.
    if (!merging) process.exit(1);
  }
}
