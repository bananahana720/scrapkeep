#!/usr/bin/env node
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { REPO_ROOT, isMain, parseCliArgs } from "../lib/cli.mjs";
import { gitExec, gitLines, gitOptional, gitRun, rangeCommits } from "../lib/git.mjs";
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
        files: sizes.map(({ file }) => file),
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

// quirk: what git makes of a join by itself is nobody's work. Where it cannot, or there are more than two sides, the
// quirk: larger side counts. So two fair sides that meet in the same lines are stopped, and the cure is a second function.
function joinedByGit(join, sides, cwd) {
  const args = ["merge-tree", "--write-tree", "--no-messages", "--name-only", "-z", ...sides];
  const ask = () => gitRun(args, { cwd });
  let ran = ask();
  // quirk: the place where two sides parted can lie before the few commits that GitHub checks out.
  const isCut = () => gitExec(["rev-parse", "--is-shallow-repository"], { cwd }) === "true";
  if (sides.length === 2 && ran.status > 1 && isCut()) {
    gitExec(["fetch", "--no-tags", "--filter=blob:none", "--unshallow", "origin", join], { cwd });
    ran = ask();
  }
  if (sides.length > 2 || ran.status > 1) return () => null;
  const [tree, ...conflicts] = String(ran.stdout).split("\0");
  return (file) => (conflicts.includes(file) ? null : `${tree}:${file}`);
}

// quirk: GitHub checks out two commits only, so the history is fetched, but just for a change that has something to answer for.
function newSteps(files, range, { since, cwd }) {
  const shown = ["log", "-m", "--full-history", "--no-renames", "--raw", "--no-abbrev"];
  const steps = new Map();
  let commit = [];
  let byGit = null;
  for (const line of gitLines([...shown, "--format=%ct %H %P", range, "--", ...files], { cwd })) {
    if (/^\d/.test(line)) {
      if (line.split(" ")[1] !== commit[1]) byGit = null;
      commit = line.split(" ");
    } else if (Number(commit[0]) * 1000 >= Date.parse(since)) {
      const [, id, ...parents] = commit;
      const file = line.split("\t")[1];
      if (parents.length > 1) byGit ??= joinedByGit(id, parents, cwd);
      const joined = byGit?.(file);
      const was = joined ? [joined] : parents.map((parent) => `${parent}:${file}`);
      steps.set(`${id}:${file}`, { file, was, now: `${id}:${file}` });
    }
  }
  return [...steps.values()];
}

// quirk: each new commit answers for its own growth over the limit. So a join of sides that are each fine passes.
// quirk: a function is looked for in every file that holds its name, because a copy and its origin look alike.
function grewInNewCommit(found, range, options) {
  const files = [...new Set(found.flatMap((row) => row.files))];
  const steps = newSteps(files, range, options);
  const specs = [...new Set(steps.flatMap(({ was, now }) => [...was, now]))];
  const texts = [...blobs(options.cwd, specs)];
  const sizes = Map.groupBy(
    measure(new Map(texts.map(([spec, text]) => [spec.replace(":", "/"), text]))),
    ({ file, name }) => `${file.replace("/", ":")} ${name}`,
  );
  return found.filter((row) => {
    const size = (spec) =>
      Math.max(0, ...(sizes.get(`${spec} ${row.name}`) ?? []).map((one) => one[row.key] ?? 0));
    return steps.some(
      ({ file, was, now }) =>
        row.files.includes(file) && size(now) > Math.max(row.limit, ...was.map(size)),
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
