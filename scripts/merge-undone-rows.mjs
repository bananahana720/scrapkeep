#!/usr/bin/env node
import { isMain } from "./lib/cli.mjs";
import { gitLines, gitOptional } from "./lib/git.mjs";

export const PARK_FILES = "sketches/core-loop/src/world/park/park_*.json";

// quirk: a row is an object with an "id", under the name of the list it stands in.
export function parkRows(text) {
  const rows = new Map();
  const walk = (node, under) => {
    if (Array.isArray(node)) return node.forEach((value) => walk(value, under));
    if (!node || typeof node !== "object") return;
    if (typeof node.id === "string") rows.set(`${under} ${node.id}`.trim(), JSON.stringify(node));
    for (const [key, value] of Object.entries(node)) walk(value, key);
  };
  try {
    walk(JSON.parse(text), "");
  } catch (error) {
    if (!(error instanceof SyntaxError)) throw error;
    return null;
  }
  return rows;
}

export function undoneRows(root, { ours = "HEAD", theirs = "MERGE_HEAD", merged = "" } = {}) {
  const base = gitOptional(["merge-base", ours, theirs], { cwd: root });
  if (!base) return [];
  const rowsAt = (ref, file) =>
    parkRows(gitOptional(["show", `${ref}:${file}`], { cwd: root }) ?? "{}");
  const sides = [
    { mine: theirs, other: ours, lost: "what the merged-in side did" },
    { mine: ours, other: theirs, lost: "what this branch did" },
  ];
  return sides.flatMap(({ mine, other, lost }) =>
    gitLines(["diff", "--name-only", "--no-renames", base, mine, "--", PARK_FILES], {
      cwd: root,
    }).flatMap((file) => {
      const [before, after, rival, result] = [base, mine, other, merged].map((ref) =>
        rowsAt(ref, file),
      );
      if (!before || !after || !rival || !result?.size) return [];
      return [...new Set([...before.keys(), ...after.keys()])]
        .filter((key) => {
          const [was, now, kept] = [before.get(key), after.get(key), result.get(key)];
          return now !== was && kept !== now && (kept === was || kept === rival.get(key));
        })
        .map((row) => ({ file, row, lost }));
    }),
  );
}

export function renderUndone(found) {
  if (!found.length) return "";
  const rows = found.length === 1 ? "a park row" : `${found.length} park rows`;
  return [
    `merge: ${rows} that one side changed came out as if it had not. Say why, or take the change back:`,
    ...found.map(({ file, row, lost }) => `  ${file}  ${row}: ${lost} is gone`),
  ].join("\n");
}

if (isMain(import.meta.url)) {
  const root = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() });
  const merging = root && gitOptional(["rev-parse", "-q", "--verify", "MERGE_HEAD"], { cwd: root });
  const notice = merging ? renderUndone(undoneRows(root)) : "";
  if (notice) console.log(notice);
}
