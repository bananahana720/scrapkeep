#!/usr/bin/env node
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { gitLines, gitOptional } from "./lib/git.mjs";

const SKETCH = "sketches/core-loop";
export const ASSETS = `${SKETCH}/assets`;
const REGISTRY = `${ASSETS}/registry.json`;
// quirk: the kinds tests/asset_registry_test.gd reads; the two have to agree.
export const LISTED_KINDS = /\.(?:glb|png|jpe?g|webp|hdr)$/i;

export const NO_ROW = `has no row in the asset list: add one to a file in ${ASSETS}/registry.d (copy a neighbour's), run python3 ${SKETCH}/tools/fold_registry.py and commit both`;

export function unlisted(files, registry) {
  const listed = new Set(JSON.parse(registry).assets.map((row) => row.path));
  return files.filter(
    (file) => LISTED_KINDS.test(file) && !listed.has(`res://${file.slice(SKETCH.length + 1)}`),
  );
}

const paths = (args, cwd) => gitLines(["-c", "core.quotePath=false", ...args], { cwd });

export function trackedAssets(root) {
  const marked = paths(["ls-files", "-t", "--cached", "--deleted", "--", ASSETS], root);
  const gone = new Set(marked.filter((line) => line.startsWith("R ")).map((line) => line.slice(2)));
  return marked
    .filter((line) => !line.startsWith("R "))
    .map((line) => line.slice(2))
    .filter((file) => !gone.has(file));
}

// quirk: files that git holds but a partial checkout leaves out: they exist, though they cannot be read here.
export function notCheckedOut(root) {
  return new Set(
    paths(["ls-files", "-t", "--", ASSETS], root)
      .filter((line) => line.startsWith("S "))
      .map((line) => line.slice(2)),
  );
}

export function stagedUnlisted(root) {
  const added = paths(
    ["diff", "--cached", "--no-renames", "--diff-filter=A", "--name-only", "--", ASSETS],
    root,
  );
  if (!added.length) return [];
  // quirk: in a merge, what the other side already holds is not new here.
  const theirs = new Set(
    gitOptional(["rev-parse", "-q", "--verify", "MERGE_HEAD"], { cwd: root })
      ? paths(["ls-tree", "-r", "--name-only", "MERGE_HEAD", "--", ASSETS], root)
      : [],
  );
  const registry = gitOptional(["show", `:${REGISTRY}`], { cwd: root });
  if (registry === null) return [];
  return unlisted(
    added.filter((file) => !theirs.has(file)),
    registry,
  );
}

if (isMain(import.meta.url)) {
  const root = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() }) ?? REPO_ROOT;
  const found = stagedUnlisted(root);
  for (const file of found) console.error(`asset rows: ${file} ${NO_ROW}`);
  process.exitCode = found.length ? 1 : 0;
}
