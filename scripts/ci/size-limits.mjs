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

const HELP = `node scripts/ci/size-limits.mjs --base <ref> [--head <ref>] [--may-fetch]

Red when a commit range writes a function over ${LINES} lines of code or ${PATHS} decision paths, in the game or a script.
A function that was already over a limit at <ref> may stay or shrink, also in another file, but not grow.
It only reads. --may-fetch, for a GitHub machine, loads the older commits that a shallow clone lacks.
A new name makes it a new function. Comments and empty lines are free, and tests are not measured. Python is not measured.
The cure is a second function with a name of its own, or a table in place of the branches.`;

const LACKING = `this clone is shallow: it lacks the older commits that tell who made a function too large.
Nothing was loaded. To judge it here, get them yourself: git fetch --no-tags --filter=blob:none --unshallow origin`;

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

// quirk: a function is held against itself in the same file. Only one that is new there and gone from another file has moved.
function grownBy(key, limit, before, now) {
  const byPlace = (sizes) =>
    Map.groupBy(
      sizes.filter((size) => size[key]).toSorted((a, b) => b[key] - a[key]),
      ({ file, name }) => `${file} ${name}`,
    );
  const old = byPlace(before);
  const left = byPlace(now);
  const moved = [...old].filter(([place]) => !left.has(place)).flatMap(([, sizes]) => sizes);
  return [...left].flatMap(([place, sizes]) =>
    sizes.flatMap(({ file, name, [key]: size }, at) => {
      if (size <= limit) return [];
      const source = old.has(place) ? -1 : moved.findIndex((one) => one.name === name);
      const from = source < 0 ? old.get(place)?.[at] : moved.splice(source, 1)[0];
      const was = from?.[key] > limit ? from[key] : null;
      return size > (was ?? limit) ? [{ file, name, key, now: size, was, limit }] : [];
    }),
  );
}

export const grown = (before, now) => [
  ...grownBy("lines", LINES, before, now),
  ...grownBy("paths", PATHS, before, now),
];

// quirk: what git makes of a join by itself is nobody's work. Where it cannot, or there are more than two sides, the
// quirk: larger side counts. So two fair sides that meet in the same lines are stopped, and the cure is a second function.
function joinedByGit(join, sides, { mayFetch, cwd }) {
  // quirk: the place where two sides parted can lie before the few commits of a shallow clone. Git then takes an older
  // quirk: place without a word, so the whole history comes first.
  const isShallow = () => gitExec(["rev-parse", "--is-shallow-repository"], { cwd }) === "true";
  if (mayFetch && isShallow())
    gitExec(["fetch", "--no-tags", "--filter=blob:none", "--unshallow", "origin", join], { cwd });
  if (isShallow()) throw new Error(LACKING);
  const args = ["merge-tree", "--write-tree", "--no-messages", "--name-only", "-z", ...sides];
  const ran = sides.length === 2 ? gitRun(args, { cwd }) : null;
  if (!ran || ran.status > 1) return () => null;
  const [tree, ...conflicts] = String(ran.stdout).split("\0");
  return (file) => (conflicts.includes(file) ? null : tree);
}

// quirk: GitHub checks out two commits only, so the history is fetched, but just for a change that has something to answer for.
function newSteps(files, range, { since, cwd }) {
  const shown = ["log", "-m", "--full-history", "--no-renames", "--raw", "--no-abbrev"];
  const steps = new Map();
  let commit = [];
  for (const line of gitLines([...shown, "--format=%ct %H %P", range, "--", ...files], { cwd })) {
    if (/^\d/.test(line)) commit = line.split(" ");
    else if (Number(commit[0]) * 1000 >= Date.parse(since)) {
      const [, id, ...parents] = commit;
      const file = line.split("\t")[1];
      steps.set(`${id}:${file}`, { file, id, parents });
    }
  }
  return [...steps.values()];
}

const placeOf = (ref, { file, name }) => `${ref}:${file} ${name}`;
function sizesOf(specs, cwd) {
  const texts = [...blobs(cwd, [...new Set(specs)])];
  return Map.groupBy(
    measure(new Map(texts.map(([spec, text]) => [spec.replace(":", "/"), text]))),
    ({ file, name }) => `${file.replace("/", ":")} ${name}`,
  );
}
const largest = (sizes, ref, row) =>
  Math.max(0, ...(sizes.get(placeOf(ref, row)) ?? []).map((size) => size[row.key] ?? 0));

// quirk: each new commit answers for its own growth over the limit. So a join of sides that are each fine passes.
function grewInNewCommit(found, range, { since, mayFetch, cwd }) {
  const steps = newSteps([...new Set(found.map(({ file }) => file))], range, { since, cwd });
  const sizes = sizesOf(
    steps.flatMap(({ file, id, parents }) => [id, ...parents].map((ref) => `${ref}:${file}`)),
    cwd,
  );
  const grew = found.flatMap((row) =>
    steps
      .filter(({ file }) => file === row.file)
      .map(({ id, parents }) => ({
        row,
        id,
        parents,
        size: largest(sizes, id, row),
        sides: parents.map((ref) => largest(sizes, ref, row)),
      }))
      .filter(({ size, sides }) => size > Math.max(row.limit, Math.min(...sides))),
  );
  // quirk: git's own join takes time, so it is made only where a join is larger than one of its sides, and read at once.
  const joins = new Map(
    grew.filter(({ parents }) => parents.length > 1).map(({ id, parents }) => [id, parents]),
  );
  const byGit = new Map(
    [...joins].map(([id, parents]) => [id, joinedByGit(id, parents, { mayFetch, cwd })]),
  );
  const treeOf = ({ id, row }) => byGit.get(id)?.(row.file) ?? null;
  const specs = grew.flatMap((step) => (treeOf(step) ? [`${treeOf(step)}:${step.row.file}`] : []));
  const joined = sizesOf(specs, cwd);
  const wrote = grew.filter((step) => {
    const tree = treeOf(step);
    return step.size > (tree ? largest(joined, tree, step.row) : Math.max(...step.sides));
  });
  return found.filter((row) => wrote.some((step) => step.row === row));
}

// quirk: the commits of the range are needed whole, or the ones that are missing would pass without a word.
function needCommits(from, { mayFetch, cwd }) {
  try {
    rangeCommits(from, mayFetch ? { cwd } : { cwd, fetch: () => {} });
  } catch (cause) {
    throw new Error(LACKING, { cause });
  }
}

export function check(
  base,
  { cwd = REPO_ROOT, head = "HEAD", since = SINCE, mayFetch = false } = {},
) {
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
  if (head === "HEAD") needCommits(from, { mayFetch, cwd });
  return grewInNewCommit(found, `${from}..${head}`, { since, mayFetch, cwd });
}

const UNIT = { lines: "lines of code", paths: "decision paths" };
const say = ({ file, name, key, now, was, limit }) =>
  `  ${file} ${name}: ${now} ${UNIT[key]}, ${was ? `was ${was}` : `the limit is ${limit}`}`;

function main(argv) {
  const { values } = parseCliArgs(argv, { flags: ["help", "may-fetch"], values: ["base", "head"] });
  if (values.help || !values.base) return console.log(HELP);
  const found = check(values.base, { head: values.head || "HEAD", mayFetch: values["may-fetch"] });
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

if (isMain(import.meta.url)) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.log(`size limits: ${error.message}`);
    process.exitCode = 1;
  }
}
