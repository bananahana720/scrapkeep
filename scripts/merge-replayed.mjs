#!/usr/bin/env node
import { createHash } from "node:crypto";
import { existsSync, readdirSync } from "node:fs";
import path from "node:path";
import { isMain } from "./lib/cli.mjs";
import { gitOptional, gitRun } from "./lib/git.mjs";

// quirk: the folder Git keeps a solution in is a hash of both sides of every conflict in the file.
export function conflictId(text) {
  const hash = createHash("sha1");
  let side = null;
  let one = "";
  let two = "";
  let found = false;
  for (const line of text.split(/(?<=\n)/)) {
    if (/^<{7}(\s|$)/.test(line)) {
      side = "one";
      one = two = "";
    } else if (side && /^\|{7}(\s|$)/.test(line)) side = "base";
    else if (side && /^={7}(\s|$)/.test(line)) side = "two";
    else if (side === "two" && /^>{7}(\s|$)/.test(line)) {
      if (Buffer.compare(Buffer.from(one), Buffer.from(two)) > 0) [one, two] = [two, one];
      hash.update(`${one}\0${two}\0`);
      found = true;
      side = null;
    } else if (side === "one") one += line;
    else if (side === "two") two += line;
  }
  return found ? hash.digest("hex") : null;
}

export function replayedFiles(root) {
  if (!gitOptional(["rev-parse", "-q", "--verify", "MERGE_HEAD"], { cwd: root })) return [];
  const merged = gitRun(
    ["merge-tree", "--write-tree", "--name-only", "--no-messages", "HEAD", "MERGE_HEAD"],
    { cwd: root },
  );
  if (merged.status !== 1) return [];
  const [tree, ...files] = String(merged.stdout).trim().split("\n");
  const common = path.resolve(
    root,
    gitOptional(["rev-parse", "--git-common-dir"], { cwd: root }) ?? ".git",
  );
  return files.filter((file) => {
    const blob = gitRun(["cat-file", "-p", `${tree}:${file}`], { cwd: root, maxBuffer: 1 << 28 });
    const id = blob.status === 0 ? conflictId(String(blob.stdout)) : null;
    const memory = id && path.join(common, "rr-cache", id);
    return (
      Boolean(memory) &&
      existsSync(memory) &&
      readdirSync(memory).some((name) => name.startsWith("postimage"))
    );
  });
}

export function replayNotice(files) {
  if (!files.length) return "";
  return [
    `merge: Git solved ${files.length === 1 ? "this file" : "these files"} from memory of an old conflict, not from what the two sides say now.`,
    "Read each before you trust the merge (an old solution has left a script that does not compile):",
    ...files.map((file) => `  ${file}`),
  ].join("\n");
}

if (isMain(import.meta.url)) {
  const root = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() });
  const notice = root ? replayNotice(replayedFiles(root)) : "";
  if (notice) console.log(notice);
}
