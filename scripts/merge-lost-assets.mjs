#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { ASSETS, LISTED_KINDS } from "./asset-rows.mjs";
import { REPO_ROOT, isMain } from "./lib/cli.mjs";
import { DEFAULT_GIT_MAX_BUFFER, gitLines, gitOptional } from "./lib/git.mjs";

const HELP = `Usage: node scripts/merge-lost-assets.mjs <revisions, as for git rev-list>

Git cannot put two versions of a model or picture together, so a merge keeps one and says nothing.
For every merge in the revisions this names each model or picture under assets/ that both sides
changed, with the side that won, and each change the merge does not have. Silent when there is none.

  node scripts/merge-lost-assets.mjs ORIG_HEAD..HEAD      what the last merge or join did
  node scripts/merge-lost-assets.mjs c4cc4b3775^!         one merge`;

const SHORT = 10;
const NONE = "0".repeat(40);

// quirk: all merges go into one git call, because one call for each comparison costs seconds.
function ask(args, lines, cwd) {
  const ran = spawnSync("git", ["-c", "core.quotePath=false", ...args], {
    cwd,
    input: lines.map((line) => `${line}\n`).join(""),
    encoding: "utf8",
    maxBuffer: DEFAULT_GIT_MAX_BUFFER,
  });
  if (ran.status !== 0) throw new Error(`git ${args[0]} failed: ${ran.stderr || ran.error}`);
  return ran.stdout.split("\n").filter(Boolean);
}

// quirk: for each merge, the files that differ from its parent `side`: as that parent has them and as
// quirk: the merge does. A removed file is all zeros.
function against(merges, side, cwd) {
  const found = new Map();
  let files;
  const pairs = merges.map((hashes) => `${hashes[0]} ${hashes[side]}`);
  const args = ["diff-tree", "--stdin", "-r", "--no-renames", "--no-abbrev", "--", ASSETS];
  for (const line of ask(args, pairs, cwd)) {
    if (!line.startsWith(":")) found.set(line, (files = new Map()));
    else {
      const [meta, file] = line.split("\t");
      const [, , parent, merge] = meta.split(" ");
      if (LISTED_KINDS.test(file)) files.set(file, { parent, merge });
    }
  }
  return found;
}

// quirk: every file a merge did not take as both parents have it, with its three blobs.
function touched(merges, cwd) {
  const [mine, theirs] = [against(merges, 1, cwd), against(merges, 2, cwd)];
  return merges.flatMap(([merge, first, second]) => {
    const [a, b] = [mine.get(merge) ?? new Map(), theirs.get(merge) ?? new Map()];
    const files = [...new Set([...a.keys(), ...b.keys()])].sort();
    if (!files.length) return [];
    const base = gitOptional(["merge-base", first, second], { cwd });
    if (!base) return [];
    return files.map((file) => {
      const got = (a.get(file) ?? b.get(file)).merge;
      return {
        ...{ merge, first, second, base, file, got },
        a: a.get(file)?.parent ?? got,
        b: b.get(file)?.parent ?? got,
      };
    });
  });
}

const changedAt = (base, side, file, cwd) =>
  Number(gitOptional(["log", "-1", "--format=%ct", `${base}..${side}`, "--", file], { cwd }));

function judge({ merge, first, second, base, file, got, a, b, was }, cwd) {
  const short = (hash) => hash.slice(0, SHORT);
  const name = file.replace(/^.*?assets\//, "assets/");
  const say = (what) => [`merge ${short(merge)}: ${name} ${what}`];
  if (a !== was && b !== was && a !== b) {
    if (got !== a && got !== b) return say("changed on both sides, the merge has neither version");
    const [won, lost] = got === a ? [first, second] : [second, first];
    const older = changedAt(base, won, file, cwd) < changedAt(base, lost, file, cwd);
    const age = older ? ", the OLDER change" : "";
    return say(`changed on both sides, kept ${short(won)}${age}, not ${short(lost)}`);
  }
  const wanted = a !== was ? a : b;
  if (wanted === was || got === wanted) return [];
  const did = wanted === NONE ? "removed" : "changed";
  return say(`DROPPED: ${short(a !== was ? first : second)} ${did} it and the merge does not`);
}

export function lostAssets(revisions, { cwd = REPO_ROOT } = {}) {
  if (!revisions.length) return [];
  // quirk: a merge of more than two sides is not read.
  const merges = gitLines(["rev-list", "--merges", "--parents", ...revisions], { cwd })
    .map((line) => line.split(" "))
    .filter((hashes) => hashes.length === 3);
  if (!merges.length) return [];
  const files = touched(merges, cwd);
  const asked = files.map(({ base, file }) => `${base}:${file}`);
  const before = files.length ? ask(["cat-file", "--batch-check=%(objectname)"], asked, cwd) : [];
  return files.flatMap((row, at) =>
    judge({ ...row, was: before[at].endsWith(" missing") ? NONE : before[at] }, cwd),
  );
}

if (isMain(import.meta.url)) {
  const revisions = process.argv.slice(2);
  if (!revisions.length || revisions.includes("--help")) console.log(HELP);
  else {
    const root = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() }) ?? REPO_ROOT;
    for (const line of lostAssets(revisions, { cwd: root })) console.log(line);
  }
}
