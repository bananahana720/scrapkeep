#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";
import { REPO_ROOT, git, nulSeparated } from "./lib/git.mjs";

export const REGISTRY_DIR = "assets/registry.d";
const FOLDED = "assets/registry.json";
const FOLD = path.join(REPO_ROOT, "sketches/core-loop/tools/fold_registry.py");
export const LOADER = ["loader"];
export const GENERATORS = [["recipe"], ["provenance", "recipe"], ["provenance", "helper"]];

const WORD = /[^\s(),;]+/g;
const NAME = /^[A-Za-z_]\w*$/;
const LINE = /^\d+(?:-\d+)?$/;
const DECLARATION = {
  ".gd": (name) =>
    new RegExp(
      `^(?:\\s*(?:static\\s+|@[a-z0-9_]+(?:\\([^)]*\\))?\\s+)*func\\s+${name}\\s*\\(|(?:@[a-z0-9_]+(?:\\([^)]*\\))?\\s+)*const\\s+${name}\\b)`,
      "m",
    ),
  ".py": (name) => new RegExp(`^\\s*(?:async\\s+)?def\\s+${name}\\s*\\(`, "m"),
};

function split(token) {
  const bare = token.replace(/^res:\/\//, "");
  const colon = bare.indexOf(":");
  return colon < 0
    ? { token, file: bare, name: null }
    : { token, file: bare.slice(0, colon), name: bare.slice(colon + 1) };
}

const laterPath = (token) => {
  if (/[%*<>{}]/.test(token) || /^(?!res:)[A-Za-z]+:\/\//.test(token)) return false;
  const { file } = split(token);
  return file.includes("/") && /\/[^/]*\.[A-Za-z][A-Za-z0-9]*$/.test(file);
};

export function codeRefs(text) {
  if (typeof text !== "string") return [];
  return [...text.trim().matchAll(WORD)].flatMap(([word], index) => {
    if (index === 0)
      return word.includes("/") || /\.[A-Za-z0-9]+(?::[^/]*)?$/.test(word) ? [split(word)] : [];
    const token = word.replace(/[.:]+$/, "");
    return laterPath(token) ? [split(token)] : [];
  });
}

export function registryRows(project) {
  const dir = path.join(project, REGISTRY_DIR);
  const names = readdirSync(dir)
    .filter((name) => name.endsWith(".json"))
    .sort();
  if (names.length === 0) throw new Error(`${REGISTRY_DIR} holds no .json file`);
  const rows = [];
  for (const name of names) {
    const doc = JSON.parse(readFileSync(path.join(dir, name), "utf8"));
    if (!Array.isArray(doc?.assets))
      throw new Error(`${REGISTRY_DIR}/${name}: expected an object with an assets array`);
    for (const row of doc.assets) {
      if (row === null || typeof row !== "object" || Array.isArray(row))
        throw new Error(`${REGISTRY_DIR}/${name}: an asset row is not an object`);
      rows.push({ fragment: name, row });
    }
  }
  if (rows.length === 0) throw new Error(`${REGISTRY_DIR} holds no asset row`);
  return rows;
}

const identity = (row) => row.id ?? row.path;

function foldedRows(project) {
  const doc = JSON.parse(readFileSync(path.join(project, FOLDED), "utf8"));
  if (!Array.isArray(doc?.assets))
    throw new Error(`${FOLDED}: expected an object with an assets array`);
  if (doc.assets.length === 0) throw new Error(`${FOLDED} holds no asset row`);
  for (const row of doc.assets)
    if (row === null || typeof row !== "object" || typeof identity(row) !== "string")
      throw new Error(`${FOLDED}: an asset row is not an object with an id or a path`);
  return doc.assets;
}

function foldAgain(project) {
  const run = spawnSync("python3", [FOLD, "--root", project, "--check"], { encoding: "utf8" });
  if (run.error) throw new Error(`tools/fold_registry.py could not run: ${run.error.message}`);
  if (run.status === 0) {
    if (!/^fold_registry: PASS /m.test(run.stdout))
      throw new Error("tools/fold_registry.py --check exited 0 without its PASS line");
    return null;
  }
  if (run.status === null)
    throw new Error(`tools/fold_registry.py --check was stopped by ${run.signal}`);
  return (
    run.stderr.trim() || `tools/fold_registry.py --check exited ${run.status} and said nothing`
  );
}

export function trackedFiles(project) {
  const files = new Set(
    nulSeparated(git(["ls-files", "-z", "--", "."], { cwd: project, trim: false })),
  );
  if (files.size === 0) throw new Error(`git tracks no file under ${project}`);
  return files;
}

function readTracked(project, rel) {
  try {
    return readFileSync(path.join(project, rel), "utf8");
  } catch (err) {
    if (err.code !== "ENOENT") throw err;
    return git(["show", `:./${rel}`], { cwd: project, trim: false });
  }
}

function problem(project, ref, tracked, read) {
  if (ref.name !== null && LINE.test(ref.name))
    return `names line ${ref.name}, which goes stale; name the function or constant instead`;
  const rel = path.relative(project, path.resolve(project, ref.file)).split(path.sep).join("/");
  if (rel === "" || rel.startsWith("..") || path.isAbsolute(rel)) return "lies outside the project";
  if (!tracked.has(rel))
    return [...tracked].some((file) => file.startsWith(`${rel}/`))
      ? "names a folder, not a file"
      : "names a file that git does not track";
  if (ref.name === null) return null;
  if (!NAME.test(ref.name)) return `names ":${ref.name}", which is not a function or constant name`;
  const declaration = DECLARATION[path.extname(ref.file)];
  if (!declaration) return `names a function in a ${path.extname(ref.file) || "plain"} file`;
  return declaration(ref.name).test(read(rel))
    ? null
    : `names ${ref.name}, which the file does not define`;
}

const field = (row, keys) => keys.reduce((value, key) => value?.[key], row);

export function brokenRefs(project) {
  const tracked = trackedFiles(project);
  const sources = new Map();
  const read = (rel) => {
    if (!sources.has(rel)) sources.set(rel, readTracked(project, rel));
    return sources.get(rel);
  };
  const counts = { rows: 0, loaders: 0, generators: 0 };
  const findings = [];
  const rows = registryRows(project);
  const fragmentIds = new Set(rows.map(({ row }) => identity(row)));
  for (const row of foldedRows(project))
    if (!fragmentIds.has(identity(row)))
      findings.push(`${FOLDED} ${identity(row)}: has no fragment in ${REGISTRY_DIR}`);
  const stale = foldAgain(project);
  if (stale) findings.push(`${FOLDED}: ${stale}`);
  for (const { fragment, row } of rows) {
    counts.rows++;
    for (const asset of codeRefs(row.path)) {
      const lost = problem(project, asset, tracked, read);
      if (lost) findings.push(`${fragment} ${identity(row)}: path ${row.path} ${lost}`);
    }
    for (const keys of [LOADER, ...GENERATORS]) {
      const refs = codeRefs(field(row, keys));
      if (refs.length > 0) counts[keys === LOADER ? "loaders" : "generators"]++;
      for (const ref of refs) {
        const why = problem(project, ref, tracked, read);
        if (why)
          findings.push(`${fragment} ${identity(row)}: ${keys.join(".")} ${ref.token} ${why}`);
      }
    }
  }
  if (counts.loaders === 0) throw new Error(`no row in ${REGISTRY_DIR} names a loader by path`);
  if (counts.generators === 0)
    throw new Error(`no row in ${REGISTRY_DIR} names a generator by path`);
  return { counts, findings };
}

export function main(argv, { log = console.log, error = console.error } = {}) {
  let project = path.join(REPO_ROOT, "sketches/core-loop");
  if (argv.length === 2 && argv[0] === "--project") project = path.resolve(argv[1]);
  else if (argv.length > 0) {
    error("usage: node scripts/registry-refs.mjs [--project <core-loop folder>]");
    return 2;
  }
  try {
    const { counts, findings } = brokenRefs(project);
    for (const line of findings) log(line);
    log(
      `registry refs: ${findings.length === 0 ? "PASS" : `FAIL (${findings.length})`}, ${counts.rows} rows, ${counts.loaders} path loaders, ${counts.generators} path generators`,
    );
    return findings.length === 0 ? 0 : 1;
  } catch (err) {
    error(`registry refs: the registry could not be read, so nothing is checked: ${err.message}`);
    return 2;
  }
}

if (isMain(import.meta.url)) process.exitCode = main(process.argv.slice(2));
