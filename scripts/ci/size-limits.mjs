#!/usr/bin/env node
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { REPO_ROOT, isMain, parseCliArgs } from "../lib/cli.mjs";
import { gitExec, gitLines, gitOptional, rangeCommits } from "../lib/git.mjs";
import { blobs } from "../asked-names.mjs";

const LINES = 80;
const PATHS = 15;
// quirk: work committed before this check was there goes in as it is, or every open pull request would stop.
const SINCE = "2027-01-03T00:00:00Z";

const HELP = `node scripts/ci/size-limits.mjs --base <ref> [--head <ref>]

Red when a commit range writes a function over ${LINES} lines of code or ${PATHS} decision paths, in the game or a script.
A function that was already over a limit at <ref> may stay or shrink, also in another file, but not grow.
A new name makes it a new function. Comments and empty lines are free, and tests are not measured. Python is not measured.
The cure is a second function with a name of its own, or a table in place of the branches.`;

const MEASURED = /^(?:sketches\/core-loop\/(?:src|tools)\/.*\.gd|(?:scripts|tools)\/.*\.m?js)$/;
const TESTS = /(?:^|\/)tests?\/|\.test\.m?js$|(?:^|\/)fixtures\//;
export const isMeasured = (file) => MEASURED.test(file) && !TESTS.test(file);

const GD_FUNC = /^(\t*)(?:static )?func (\w+)/;
const GD_BRANCH = /\b(?:if|elif|for|while|and|or)\b|&&|\|\|/g;
const GD_STRING = /"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/g;
const indentOf = (line) => /^\t*/.exec(line)[0].length;
const opened = (line) => (line.match(/[([{]/g)?.length ?? 0) - (line.match(/[)\]}]/g)?.length ?? 0);

// quirk: text over several lines goes whole. Its lines have an indent of their own, which would end the function early.
const withoutText = (text) =>
  text
    .replace(/"""[\s\S]*?"""/g, '""')
    .split("\n")
    .map((line) => line.replace(GD_STRING, '""').replace(/#.*$/, "").trimEnd());

function gdPaths(body) {
  const matches = [];
  let paths = 1;
  for (const line of body) {
    const indent = indentOf(line);
    while (matches.length && indent <= matches.at(-1)) matches.pop();
    const isArm = matches.length > 0 && indent === matches.at(-1) + 1 && line.includes(":");
    if (isArm && !/^\t*_\s*:/.test(line)) paths += 1;
    paths += line.match(GD_BRANCH)?.length ?? 0;
    if (/^\t*match\b.*:$/.test(line)) matches.push(indent);
  }
  return paths;
}

// quirk: a line inside open brackets belongs to the function, whatever its indent: a signature may end with `) -> void:`.
function endOf(lines, at, depth) {
  let open = opened(lines[at]);
  let end = at + 1;
  while (end < lines.length && (open > 0 || indentOf(lines[end]) > depth)) {
    open += opened(lines[end]);
    end += 1;
  }
  return end;
}

export function measureGd(text) {
  const lines = withoutText(text).filter((line) => line.trim());
  const sizes = [];
  for (let at = 0; at < lines.length; at += 1) {
    const [, tabs, name] = GD_FUNC.exec(lines[at]) ?? [];
    if (!name) continue;
    const body = lines.slice(at, endOf(lines, at, tabs.length));
    sizes.push({ name, lines: body.length, paths: gdPaths(body) });
  }
  return sizes;
}

// quirk: the limit is 0 here, so that oxlint says the size of every function; a small one is needed to judge a join.
const JS_RULES = {
  categories: { correctness: "off" },
  rules: {
    "eslint/complexity": ["error", { max: 0 }],
    "eslint/max-lines-per-function": [
      "error",
      { max: 0, skipComments: true, skipBlankLines: true },
    ],
  },
};
const JS_SAID = /^(?:.*`(.+)`)?.*?(?:too many lines \((\d+)\)|complexity of (\d+))/;
const JS_NAMED = /(?:const|let|var)\s+(\w+)\s*=|^\s*(\w+)\s*[:=(]/;

// quirk: oxlint names no arrow function, so the line it starts on gives the name.
function jsSize({ message, filename, labels }, linesOf, root) {
  const [, named, lines, paths] = JS_SAID.exec(message);
  const file = path.relative(root, filename).split(path.sep).join("/");
  const start = linesOf.get(file)[labels[0].span.line - 1];
  const [, declared, key] = JS_NAMED.exec(start) ?? [];
  const name = named ?? declared ?? key ?? "(no name)";
  return lines ? { file, name, lines: Number(lines) } : { file, name, paths: Number(paths) };
}

function measureJs(texts) {
  if (!texts.size) return [];
  const root = mkdtempSync(path.join(os.tmpdir(), "size-limits-"));
  try {
    for (const [file, text] of texts) {
      mkdirSync(path.dirname(path.join(root, file)), { recursive: true });
      writeFileSync(path.join(root, file), text);
    }
    const config = path.join(root, "size-limits.json");
    writeFileSync(config, JSON.stringify(JS_RULES));
    const oxlint = path.join(REPO_ROOT, "node_modules/oxlint/bin/oxlint");
    const args = [oxlint, "-c", config, "-f", "json", "--no-ignore", root];
    const ran = spawnSync(process.execPath, args, {
      encoding: "utf8",
      maxBuffer: 256 * 1024 * 1024,
    });
    if (ran.error || !ran.stdout.startsWith("{"))
      throw new Error(`oxlint did not run: ${ran.error?.message ?? ran.stdout + ran.stderr}`);
    const said = JSON.parse(ran.stdout).diagnostics;
    const unread = said.find(({ message }) => !JS_SAID.test(message));
    if (unread) throw new Error(`oxlint could not read ${unread.filename}: ${unread.message}`);
    const linesOf = new Map([...texts].map(([file, text]) => [file, text.split("\n")]));
    return said.map((row) => jsSize(row, linesOf, root));
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

export function measure(texts) {
  const js = new Map([...texts].filter(([file]) => !file.endsWith(".gd")));
  const gd = [...texts].filter(([file]) => file.endsWith(".gd"));
  return [
    ...gd.flatMap(([file, text]) => measureGd(text).map((size) => ({ file, ...size }))),
    ...measureJs(js),
  ];
}

function grownBy(key, limit, before, now) {
  const over = (sizes) =>
    Map.groupBy(
      sizes.filter((size) => size[key] > limit).toSorted((a, b) => b[key] - a[key]),
      ({ name }) => name,
    );
  const old = over(before);
  return [...over(now)].flatMap(([name, sizes]) => {
    // quirk: the largest is held against the largest of that name, so a function that moves to another file is not new.
    const were = (old.get(name) ?? []).map((size) => size[key]);
    return sizes
      .map((size, at) => ({
        file: size.file,
        name,
        key,
        now: size[key],
        was: were[at] ?? null,
        limit,
      }))
      .filter((row) => row.now > (row.was ?? limit));
  });
}

export const grown = (before, now) => [
  ...grownBy("lines", LINES, before, now),
  ...grownBy("paths", PATHS, before, now),
];

// quirk: the place where two sides parted can lie before the few commits that GitHub checks out, so the rest is fetched.
function forkOf(join, sides, cwd) {
  const fork = () => gitOptional(["merge-base", "--octopus", ...sides], { cwd });
  if (fork() || gitExec(["rev-parse", "--is-shallow-repository"], { cwd }) !== "true")
    return fork();
  gitExec(["fetch", "--no-tags", "--filter=blob:none", "--unshallow", "origin", join], { cwd });
  return fork();
}

// quirk: of a join, git names only the files that differ from every side: where both sides or the join itself wrote.
function newSteps(files, range, { since, cwd }) {
  const shown = ["log", "-c", "--no-renames", "--raw", "--no-abbrev", "--format=%ct %H %P"];
  const steps = [];
  let commit = [];
  for (const line of gitLines([...shown, range, "--", ...files], { cwd })) {
    if (/^\d/.test(line)) commit = line.split(" ");
    else if (Number(commit[0]) * 1000 >= Date.parse(since)) {
      const [row, file] = line.split("\t");
      const ids = row.split(" ").filter((word) => /^[0-9a-f]{40,}$/.test(word));
      const [, join, ...sides] = commit;
      const fork = sides.length > 1 ? forkOf(join, sides, cwd) : null;
      steps.push({ file, was: ids.slice(0, -1), now: ids.at(-1), fork: fork && `${fork}:${file}` });
    }
  }
  return steps;
}

// quirk: a join sums what its sides added and nobody wrote that, so only what is larger than the sum is its own work.
function allowed({ was, fork }, size) {
  const sides = was.map(size);
  const old = fork ? size(fork) : 0;
  if (!old) return Math.max(0, ...sides);
  return sides.reduce((sum, side) => sum + Math.max(0, side - old), old);
}

// quirk: each new commit answers for its own growth over the limit. So a join of sides that are each fine passes.
function grewInNewCommit(found, range, options) {
  const files = [...new Set(found.map(({ file }) => file))];
  const steps = newSteps(files, range, options);
  const nameOf = new Map(
    steps.flatMap(({ file, was, now, fork }) => [...was, now, fork].map((id) => [id, file])),
  );
  const ids = [...nameOf.keys()].filter((id) => id && !/^0+$/.test(id));
  const texts = [...blobs(options.cwd, ids)];
  const sizes = Map.groupBy(
    measure(new Map(texts.map(([id, text]) => [`${id}/${nameOf.get(id)}`, text]))),
    ({ file, name }) => `${file} ${name}`,
  );
  return found.filter((row) => {
    const size = (id) =>
      Math.max(
        0,
        ...(sizes.get(`${id}/${row.file} ${row.name}`) ?? []).map((one) => one[row.key] ?? 0),
      );
    return steps.some(
      (step) => step.file === row.file && size(step.now) > Math.max(allowed(step, size), row.limit),
    );
  });
}

export function check(base, { cwd = REPO_ROOT, head = "HEAD", since = SINCE } = {}) {
  const from = gitOptional(["merge-base", base, head], { cwd }) ?? base;
  const files = gitLines(["diff", "--no-renames", "--name-only", from, head], { cwd }).filter(
    isMeasured,
  );
  const at = (ref) => {
    const texts = blobs(
      cwd,
      files.map((file) => `${ref}:${file}`),
    );
    return measure(new Map([...texts].map(([spec, text]) => [spec.slice(ref.length + 1), text])));
  };
  const found = grown(at(from), at(head));
  if (!found.length) return found;
  if (head === "HEAD") rangeCommits(from, { cwd });
  return grewInNewCommit(found, `${from}..${head}`, { since, cwd });
}

const UNIT = { lines: "lines of code", paths: "decision paths" };
const say = ({ file, name, key, now, was, limit }) =>
  `  ${file} ${name}: ${now} ${UNIT[key]}, ${was ? `was ${was}` : `the limit is ${limit}`}`;

function main(argv) {
  const { values } = parseCliArgs(argv, { flags: ["help"], values: ["base", "head"] });
  if (values.help || !values.base) return console.log(HELP);
  const found = check(values.base, { head: values.head || "HEAD" });
  if (!found.length) return console.log("size limits: no function is new over a limit or grew");
  console.log(
    [
      "size limits: these functions are too large, or were and grew:",
      ...found.map(say),
      "Take a part out as a function with a name of its own, or put the branches in a table.",
    ].join("\n"),
  );
  process.exitCode = 1;
}

if (isMain(import.meta.url)) main(process.argv.slice(2));
