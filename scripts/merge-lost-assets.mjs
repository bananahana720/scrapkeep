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
const PARENT1 = 1;
const PARENT2 = 2;
const COMMON = PARENT1 | PARENT2;
const STALE = 4;
const QUEUED = 8;
// quirk: below 6 unique merge-base pairs, direct git merge-base beats loading the full commit graph.
export const GRAPH_PAIR_THRESHOLD = 6;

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

export function buildCommitGraph(lines) {
  const shaToId = new Map();
  const idToSha = [];
  const parsed = [];
  let totalParents = 0;
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    const parts = trimmed.split(" ");
    const sha = parts[0];
    if (!sha || shaToId.has(sha)) continue;
    shaToId.set(sha, idToSha.length);
    idToSha.push(sha);
    parsed.push(parts);
    totalParents += parts.length - 1;
  }

  const n = idToSha.length;
  const parentOffsets = new Int32Array(n + 1);
  const parentIds = new Int32Array(totalParents);
  const remainingParents = new Int32Array(n);
  const childCount = new Int32Array(n);
  let pCursor = 0;
  let totalKnownEdges = 0;

  for (let i = 0; i < n; i++) {
    parentOffsets[i] = pCursor;
    const parts = parsed[i];
    for (let j = 1; j < parts.length; j++) {
      const pid = shaToId.get(parts[j]);
      if (pid === undefined) {
        parentIds[pCursor++] = -1;
      } else {
        parentIds[pCursor++] = pid;
        remainingParents[i] += 1;
        childCount[pid] += 1;
        totalKnownEdges += 1;
      }
    }
  }
  parentOffsets[n] = pCursor;

  const childOffsets = new Int32Array(n + 1);
  for (let i = 0; i < n; i++) childOffsets[i + 1] = childOffsets[i] + childCount[i];
  const childWrite = childOffsets.slice(0, n);
  const childIds = new Int32Array(totalKnownEdges);
  for (let i = 0; i < n; i++) {
    for (let k = parentOffsets[i]; k < parentOffsets[i + 1]; k++) {
      const pid = parentIds[k];
      if (pid >= 0) childIds[childWrite[pid]++] = i;
    }
  }

  // quirk: topological generation strictly decreases along every parent edge, unaffected by commit clock skew.
  const gen = new Int32Array(n);
  const queue = new Int32Array(n);
  let head = 0;
  let tail = 0;
  for (let i = 0; i < n; i++) {
    if (remainingParents[i] === 0) {
      gen[i] = 1;
      queue[tail++] = i;
    }
  }
  while (head < tail) {
    const p = queue[head++];
    const nextGen = gen[p] + 1;
    for (let k = childOffsets[p]; k < childOffsets[p + 1]; k++) {
      const c = childIds[k];
      if (nextGen > gen[c]) gen[c] = nextGen;
      remainingParents[c] -= 1;
      if (remainingParents[c] === 0) queue[tail++] = c;
    }
  }
  if (tail !== n) return null;

  return {
    shaToId,
    idToSha,
    parentOffsets,
    parentIds,
    gen,
    marks: new Uint8Array(n),
    heapId: new Int32Array(n),
    heapGen: new Int32Array(n),
    visited: [],
  };
}

function heapPush(heapId, heapGen, size, id, g) {
  let idx = size;
  while (idx > 0) {
    const parent = (idx - 1) >> 1;
    if (heapGen[parent] >= g) break;
    heapId[idx] = heapId[parent];
    heapGen[idx] = heapGen[parent];
    idx = parent;
  }
  heapId[idx] = id;
  heapGen[idx] = g;
  return size + 1;
}

function heapPop(heapId, heapGen, size) {
  const top = heapId[0];
  const nextSize = size - 1;
  const lastId = heapId[nextSize];
  const lastG = heapGen[nextSize];
  if (nextSize > 0) {
    let idx = 0;
    const half = nextSize >> 1;
    while (idx < half) {
      let child = (idx << 1) + 1;
      const right = child + 1;
      if (right < nextSize && heapGen[right] > heapGen[child]) child = right;
      if (heapGen[child] <= lastG) break;
      heapId[idx] = heapId[child];
      heapGen[idx] = heapGen[child];
      idx = child;
    }
    heapId[idx] = lastId;
    heapGen[idx] = lastG;
  }
  return top;
}

export function uniqueMergeBase(graph, first, second) {
  if (!graph) return null;
  const { shaToId, idToSha, parentOffsets, parentIds, gen, marks, heapId, heapGen, visited } =
    graph;
  const aId = shaToId.get(first);
  const bId = shaToId.get(second);
  if (aId === undefined || bId === undefined) return null;
  if (aId === bId) return first;

  let heapSize = 0;
  visited.length = 0;
  marks[aId] = PARENT1 | QUEUED;
  visited.push(aId);
  heapSize = heapPush(heapId, heapGen, heapSize, aId, gen[aId]);
  marks[bId] = PARENT2 | QUEUED;
  visited.push(bId);
  heapSize = heapPush(heapId, heapGen, heapSize, bId, gen[bId]);

  let nonStale = 2;
  let lca = -1;

  while (nonStale > 0 && heapSize > 0) {
    const id = heapPop(heapId, heapGen, heapSize);
    heapSize -= 1;
    const flags = marks[id];
    if ((flags & STALE) === 0) nonStale -= 1;

    let propagate = flags & (COMMON | STALE);
    if (propagate === COMMON) {
      // quirk: fall back to git merge-base on criss-cross merges so tie-breaking matches git exactly.
      if (lca !== -1) {
        lca = -2;
        break;
      }
      lca = id;
      propagate = COMMON | STALE;
    }

    const start = parentOffsets[id];
    const end = parentOffsets[id + 1];
    for (let k = start; k < end; k++) {
      const p = parentIds[k];
      // quirk: unknown parent (shallow clone or incomplete graph) falls back to git merge-base.
      if (p < 0) {
        lca = -2;
        break;
      }
      const prev = marks[p];
      if ((prev & QUEUED) === 0) {
        marks[p] = propagate | QUEUED;
        visited.push(p);
        heapSize = heapPush(heapId, heapGen, heapSize, p, gen[p]);
        if ((propagate & STALE) === 0) nonStale += 1;
      } else {
        const next = prev | propagate;
        if (next !== prev) {
          marks[p] = next;
          if ((prev & STALE) === 0 && (next & STALE) !== 0) nonStale -= 1;
        }
      }
    }
    if (lca === -2) break;
  }

  for (let i = 0; i < visited.length; i++) marks[visited[i]] = 0;
  return lca >= 0 ? idToSha[lca] : null;
}

function loadCommitGraph(tips, cwd) {
  // quirk: pass only positive parent tips via --stdin so revision exclusions cannot cut off merge-bases.
  const ran = spawnSync("git", ["-c", "core.quotePath=false", "rev-list", "--parents", "--stdin"], {
    cwd,
    input: `${tips.join("\n")}\n`,
    encoding: "utf8",
    maxBuffer: DEFAULT_GIT_MAX_BUFFER,
  });
  if (ran.error || ran.status !== 0) return null;
  return buildCommitGraph(ran.stdout.split("\n").filter(Boolean));
}

function resolveMergeBases(pairs, cwd) {
  const bases = new Map();
  const uniquePairs = [];
  for (const [first, second] of pairs) {
    const key = `${first} ${second}`;
    if (!bases.has(key)) {
      bases.set(key, null);
      uniquePairs.push([key, first, second]);
    }
  }

  let graph = null;
  if (uniquePairs.length >= GRAPH_PAIR_THRESHOLD) {
    const tips = [...new Set(uniquePairs.flatMap(([, first, second]) => [first, second]))];
    graph = loadCommitGraph(tips, cwd);
  }

  for (const [key, first, second] of uniquePairs) {
    const base =
      uniqueMergeBase(graph, first, second) ?? gitOptional(["merge-base", first, second], { cwd });
    bases.set(key, base);
  }
  return bases;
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
  const active = [];
  for (const [merge, first, second] of merges) {
    const a = mine.get(merge) ?? new Map();
    const b = theirs.get(merge) ?? new Map();
    const files = [...new Set([...a.keys(), ...b.keys()])].sort();
    if (files.length) active.push({ merge, first, second, a, b, files });
  }
  if (!active.length) return [];
  const bases = resolveMergeBases(
    active.map(({ first, second }) => [first, second]),
    cwd,
  );
  return active.flatMap(({ merge, first, second, a, b, files }) => {
    const base = bases.get(`${first} ${second}`);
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
  if (!files.length) return [];
  const uniqueSpecs = [];
  const specToIdx = new Map();
  const rowSpecIdx = new Int32Array(files.length);
  for (let i = 0; i < files.length; i++) {
    const spec = `${files[i].base}:${files[i].file}`;
    let idx = specToIdx.get(spec);
    if (idx === undefined) {
      idx = uniqueSpecs.length;
      specToIdx.set(spec, idx);
      uniqueSpecs.push(spec);
    }
    rowSpecIdx[i] = idx;
  }
  const before = ask(["cat-file", "--batch-check=%(objectname)"], uniqueSpecs, cwd).map((line) =>
    line.endsWith(" missing") ? NONE : line,
  );
  return files.flatMap((row, at) => judge({ ...row, was: before[rowSpecIdx[at]] }, cwd));
}

if (isMain(import.meta.url)) {
  const revisions = process.argv.slice(2);
  if (!revisions.length || revisions.includes("--help")) console.log(HELP);
  else {
    const root = gitOptional(["rev-parse", "--show-toplevel"], { cwd: process.cwd() }) ?? REPO_ROOT;
    for (const line of lostAssets(revisions, { cwd: root })) console.log(line);
  }
}
