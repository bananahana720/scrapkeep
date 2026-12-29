import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, unlinkSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  GRAPH_PAIR_THRESHOLD,
  buildCommitGraph,
  lostAssets,
  uniqueMergeBase,
} from "./merge-lost-assets.mjs";

const PARK = "sketches/core-loop/assets/models/park";

function makeRepoHelper(root) {
  let ts = 1767225600;
  const git = (args, dateOverride) => {
    const date = dateOverride ?? `${ts} +0000`;
    return execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], {
      cwd: root,
      encoding: "utf8",
      stdio: "pipe",
      env: { ...process.env, GIT_COMMITTER_DATE: date, GIT_AUTHOR_DATE: date },
    }).trim();
  };
  const rev = (ref) => git(["rev-parse", ref]);
  const commit = (branch, files, { date, remove = [] } = {}) => {
    ts += 3600;
    git(["switch", "-q", branch], date);
    for (const [name, body] of Object.entries(files))
      writeFileSync(path.join(root, PARK, name), body);
    for (const name of remove) unlinkSync(path.join(root, PARK, name));
    git(["add", "-A"], date);
    git(["commit", "-qm", `${branch}-${ts}`], date);
    return rev("HEAD");
  };
  const nextDate = () => {
    ts += 3600;
    return `${ts} +0000`;
  };
  return { git, rev, commit, nextDate };
}

test("a merge names the models both sides changed and the changes it does not have", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "lost-assets-"));
  let day = 1;
  const git = (...args) => {
    const date = `2026-01-0${day} 00:00:00 +0000`;
    execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], {
      cwd: root,
      stdio: "pipe",
      env: { ...process.env, GIT_COMMITTER_DATE: date, GIT_AUTHOR_DATE: date },
    });
  };
  const commit = (branch, files) => {
    day += 1;
    git("switch", "-q", branch);
    for (const [name, body] of Object.entries(files))
      writeFileSync(path.join(root, PARK, name), body);
    git("add", "-A");
    git("commit", "-qm", branch);
  };
  try {
    mkdirSync(path.join(root, PARK), { recursive: true });
    git("init", "-q", "-b", "main");
    for (const name of ["tower.glb", "rope.png", "quiet.glb", "notes.txt"])
      writeFileSync(path.join(root, PARK, name), "base\0");
    git("add", "-A");
    git("commit", "-qm", "base");
    git("branch", "side");
    commit("side", { "tower.glb": "older\0", "notes.txt": "a" });
    commit("main", { "tower.glb": "newer\0", "rope.png": "mine\0", "notes.txt": "b" });
    day += 1;
    git("merge", "-q", "--no-ff", "--no-commit", "-X", "ours", "side");
    git("checkout", "side", "--", `${PARK}/tower.glb`);
    git("checkout", "side", "--", `${PARK}/quiet.glb`);
    git("commit", "-qm", "merge");
    const said = lostAssets(["HEAD^!"], { cwd: root });
    assert.equal(said.length, 1, said.join("\n"));
    assert.match(
      said[0],
      /assets\/models\/park\/tower\.glb changed on both sides, kept \w{10}, the OLDER change, not \w{10}$/,
    );

    git("switch", "-qc", "second", "main~1");
    commit("second", { "quiet.glb": "quieter\0" });
    git("switch", "-q", "main");
    git("merge", "-q", "--no-ff", "--no-commit", "second");
    git("checkout", "HEAD", "--", `${PARK}/quiet.glb`);
    git("commit", "-qm", "merge without the change");
    const dropped = lostAssets(["HEAD^!"], { cwd: root });
    assert.equal(dropped.length, 1, dropped.join("\n"));
    assert.match(dropped[0], /quiet\.glb DROPPED: \w{10} changed it and the merge does not$/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("multi-merge repo above GRAPH_PAIR_THRESHOLD matches git merge-base across range exclusions", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "lost-assets-graph-"));
  try {
    mkdirSync(path.join(root, PARK), { recursive: true });
    const { git, rev, commit, nextDate } = makeRepoHelper(root);
    git(["init", "-q", "-b", "main"]);
    for (const name of ["tower.glb", "rope.png", "quiet.glb", "remove.glb"])
      writeFileSync(path.join(root, PARK, name), "base\0");
    git(["add", "-A"]);
    git(["commit", "-qm", "base"]);

    git(["branch", "early"]);
    const rangeStart = commit("main", { "rope.png": "start\0" });

    const mergePairs = [];
    for (let i = 0; i < GRAPH_PAIR_THRESHOLD; i++) {
      const br = `clean-${i}`;
      git(["switch", "-qc", br, "main"]);
      const sideSha = commit(br, { "rope.png": `clean-${i}\0` });
      const mainSha = commit("main", { "quiet.glb": `main-${i}\0` });
      const d = nextDate();
      git(["merge", "-q", "--no-ff", br], d);
      mergePairs.push([mainSha, sideSha]);
    }

    const earlySha = commit("early", { "quiet.glb": "early-change\0" });
    git(["switch", "-q", "main"]);
    const mainBeforeEarly = rev("HEAD");
    git(["merge", "-q", "--no-ff", "--no-commit", "-X", "ours", "early"], nextDate());
    git(["commit", "-qm", "merge-early"], nextDate());
    mergePairs.push([mainBeforeEarly, earlySha]);

    git(["switch", "-qc", "conflict-br", "main"]);
    const olderSide = commit("conflict-br", { "tower.glb": "older\0" });
    const newerMain = commit("main", { "tower.glb": "newer\0" });
    git(["merge", "-q", "--no-ff", "--no-commit", "-X", "ours", "conflict-br"], nextDate());
    git(["checkout", "conflict-br", "--", `${PARK}/tower.glb`], nextDate());
    git(["commit", "-qm", "merge-conflict"], nextDate());
    mergePairs.push([newerMain, olderSide]);

    git(["switch", "-qc", "rm-br", "main"]);
    const rmSide = commit("rm-br", {}, { remove: ["remove.glb"] });
    const mainBeforeRm = commit("main", { "rope.png": "keep-rm\0" });
    git(["merge", "-q", "--no-ff", "--no-commit", "rm-br"], nextDate());
    git(["checkout", "HEAD", "--", `${PARK}/remove.glb`], nextDate());
    git(["commit", "-qm", "merge-drop-remove"], nextDate());
    mergePairs.push([mainBeforeRm, rmSide]);

    assert.ok(mergePairs.length > GRAPH_PAIR_THRESHOLD);
    const tips = [...new Set(mergePairs.flat())];
    const graphLines = execFileSync("git", ["rev-list", "--parents", "--stdin"], {
      cwd: root,
      input: `${tips.join("\n")}\n`,
      encoding: "utf8",
    })
      .split("\n")
      .filter(Boolean);
    const graph = buildCommitGraph(graphLines);
    for (const [first, second] of mergePairs) {
      const expected = git(["merge-base", first, second]);
      assert.equal(uniqueMergeBase(graph, first, second), expected);
    }

    const found = lostAssets([`${rangeStart}..HEAD`], { cwd: root });
    assert.equal(found.length, 3, found.join("\n"));
    assert.match(found[0], /remove\.glb DROPPED: \w{10} removed it and the merge does not$/);
    assert.match(
      found[1],
      /tower\.glb changed on both sides, kept \w{10}, the OLDER change, not \w{10}$/,
    );
    assert.match(
      found[2],
      /quiet\.glb changed on both sides, kept \w{10}, the OLDER change, not \w{10}$/,
    );
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("criss-cross merge with 2+ minimal LCAs falls back to git merge-base with exact parity", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "lost-assets-crisscross-"));
  try {
    mkdirSync(path.join(root, PARK), { recursive: true });
    const { git, rev, commit, nextDate } = makeRepoHelper(root);
    git(["init", "-q", "-b", "main"]);
    for (const name of ["ambig.glb", "drop.glb", "rope.png"])
      writeFileSync(path.join(root, PARK, name), "root\0");
    git(["add", "-A"]);
    git(["commit", "-qm", "root"]);

    git(["branch", "branch-y"]);
    const xSha = commit("main", { "ambig.glb": "x-ver\0" });
    const ySha = commit("branch-y", { "rope.png": "y-ver\0" });

    git(["switch", "-q", "main"]);
    git(["merge", "-q", "--no-ff", ySha], nextDate());
    const aSha = rev("HEAD");

    git(["switch", "-q", "branch-y"]);
    git(["merge", "-q", "--no-ff", "--no-commit", xSha], nextDate());
    writeFileSync(path.join(root, PARK, "ambig.glb"), "b-ver\0");
    writeFileSync(path.join(root, PARK, "drop.glb"), "b-drop\0");
    git(["add", "-A"], nextDate());
    git(["commit", "-qm", "b-cross"], nextDate());
    const bSha = rev("HEAD");

    const gitAll = git(["merge-base", "--all", aSha, bSha]).split("\n").filter(Boolean);
    assert.equal(gitAll.length, 2, `expected 2 LCAs, got ${gitAll.join(",")}`);

    git(["switch", "-q", "main"]);
    git(["merge", "-q", "--no-ff", "--no-commit", "-X", "ours", bSha], nextDate());
    git(["checkout", "HEAD", "--", `${PARK}/ambig.glb`, `${PARK}/drop.glb`], nextDate());
    git(["commit", "-qm", "merge-crisscross"], nextDate());
    const ccMerge = rev("HEAD");

    for (let i = 0; i < GRAPH_PAIR_THRESHOLD; i++) {
      const br = `pad-${i}`;
      git(["switch", "-qc", br, "main"]);
      commit(br, { "rope.png": `pad-${i}\0` });
      commit("main", { "rope.png": `main-pad-${i}\0` });
      git(["merge", "-q", "--no-ff", "-X", "ours", br], nextDate());
    }

    const graphLines = execFileSync("git", ["rev-list", "--parents", "--stdin"], {
      cwd: root,
      input: `${aSha}\n${bSha}\n`,
      encoding: "utf8",
    })
      .split("\n")
      .filter(Boolean);
    const graph = buildCommitGraph(graphLines);
    assert.equal(uniqueMergeBase(graph, aSha, bSha), null);

    const directCc = lostAssets([`${ccMerge}^!`], { cwd: root });
    const fullRun = lostAssets(["HEAD"], { cwd: root });
    const ccPrefix = `merge ${ccMerge.slice(0, 10)}:`;
    const fromFull = fullRun.filter((line) => line.startsWith(ccPrefix));
    assert.deepEqual(fromFull, directCc);
    assert.ok(fromFull.some((line) => /drop\.glb DROPPED:/.test(line)));
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("clock-skewed commits where parent timestamp exceeds child timestamp find the exact unique LCA", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "lost-assets-clockskew-"));
  try {
    mkdirSync(path.join(root, PARK), { recursive: true });
    const { git, rev, commit } = makeRepoHelper(root);
    git(["init", "-q", "-b", "main"]);
    for (const name of ["tower.glb", "rope.png"])
      writeFileSync(path.join(root, PARK, name), "root\0");
    git(["add", "-A"], "2035-01-01 00:00:00 +0000");
    git(["commit", "-qm", "root-future"], "2035-01-01 00:00:00 +0000");

    git(["branch", "skew-side"]);
    commit("main", { "rope.png": "v1\0" }, { date: "2018-01-01 00:00:00 +0000" });
    const cSha = commit("main", { "tower.glb": "c-base\0" }, { date: "2019-01-01 00:00:00 +0000" });

    commit("skew-side", { "rope.png": "side-future\0" }, { date: "2034-01-01 00:00:00 +0000" });
    git(
      ["merge", "-q", "--no-ff", "--no-commit", "-X", "theirs", cSha],
      "2020-01-01 00:00:00 +0000",
    );
    writeFileSync(path.join(root, PARK, "tower.glb"), "side-new\0");
    git(["add", "-A"], "2020-01-01 00:00:00 +0000");
    git(["commit", "-qm", "side-after-c"], "2020-01-01 00:00:00 +0000");
    const bSha = rev("HEAD");

    const aSha = commit(
      "main",
      { "rope.png": "main-keep\0" },
      { date: "2021-01-01 00:00:00 +0000" },
    );

    const graphLines = execFileSync("git", ["rev-list", "--parents", "--stdin"], {
      cwd: root,
      input: `${aSha}\n${bSha}\n`,
      encoding: "utf8",
    })
      .split("\n")
      .filter(Boolean);
    const graph = buildCommitGraph(graphLines);
    assert.equal(uniqueMergeBase(graph, aSha, bSha), cSha);
    assert.equal(git(["merge-base", aSha, bSha]), cSha);

    git(["switch", "-q", "main"]);
    git(["merge", "-q", "--no-ff", "--no-commit", "-X", "ours", bSha], "2022-01-01 00:00:00 +0000");
    git(["checkout", "HEAD", "--", `${PARK}/tower.glb`], "2022-01-01 00:00:00 +0000");
    git(["commit", "-qm", "merge-skew"], "2022-01-01 00:00:00 +0000");
    const skewMerge = rev("HEAD");

    for (let i = 0; i < GRAPH_PAIR_THRESHOLD; i++) {
      const br = `extra-${i}`;
      const d = `2023-01-${String(i + 1).padStart(2, "0")} 00:00:00 +0000`;
      git(["switch", "-qc", br, "main"], d);
      commit(br, { "rope.png": `extra-${i}\0` }, { date: d });
      git(["switch", "-q", "main"], d);
      git(["merge", "-q", "--no-ff", br], d);
    }

    const directSkew = lostAssets([`${skewMerge}^!`], { cwd: root });
    const found = lostAssets(["HEAD"], { cwd: root });
    const skewPrefix = `merge ${skewMerge.slice(0, 10)}:`;
    const fromFull = found.filter((line) => line.startsWith(skewPrefix));
    assert.deepEqual(fromFull, directSkew);
    assert.equal(fromFull.length, 1, fromFull.join("\n"));
    assert.match(
      fromFull[0],
      new RegExp(`^merge ${skewMerge.slice(0, 10)}: assets/models/park/tower\\.glb DROPPED:`),
    );
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("shallow or missing-parent graphs fall back cleanly and deep linear chains avoid recursion", () => {
  const missingUnderLca = buildCommitGraph(["a c", "b c", "c missing_parent"]);
  assert.equal(uniqueMergeBase(missingUnderLca, "a", "b"), null);

  const missingOnSideBranch = buildCommitGraph([
    "a c",
    "b c d",
    "d missing_parent",
    "c root",
    "root",
  ]);
  assert.equal(uniqueMergeBase(missingOnSideBranch, "a", "b"), null);

  assert.equal(uniqueMergeBase(missingUnderLca, "unknown", "a"), null);
  assert.equal(buildCommitGraph(["a b", "b a"]), null);
  assert.equal(uniqueMergeBase(null, "a", "b"), null);

  const depth = 25000;
  const chainLines = [];
  for (let i = 0; i < depth; i++) {
    chainLines.push(i === 0 ? "c0" : `c${i} c${i - 1}`);
  }
  chainLines.push("side_tip c12000");
  const deepGraph = buildCommitGraph(chainLines);
  assert.equal(uniqueMergeBase(deepGraph, `c${depth - 1}`, "side_tip"), "c12000");

  const tmp = mkdtempSync(path.join(os.tmpdir(), "lost-assets-shallow-"));
  try {
    const src = path.join(tmp, "src");
    const shallow = path.join(tmp, "shallow");
    mkdirSync(path.join(src, PARK), { recursive: true });
    const { git, commit, nextDate } = makeRepoHelper(src);
    git(["init", "-q", "-b", "main"]);
    writeFileSync(path.join(src, PARK, "tower.glb"), "base\0");
    git(["add", "-A"]);
    git(["commit", "-qm", "base"]);
    git(["branch", "side"]);
    commit("side", { "tower.glb": "side\0" });
    commit("main", { "tower.glb": "main\0" });
    git(["merge", "-q", "--no-ff", "--no-commit", "-X", "ours", "side"], nextDate());
    git(["commit", "-qm", "merge"], nextDate());

    execFileSync("git", ["clone", "-q", "--depth=2", `file://${src}`, shallow], { stdio: "pipe" });
    const shallowOut = lostAssets(["HEAD"], { cwd: shallow });
    assert.ok(Array.isArray(shallowOut));
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("duplicate base:file specs map deduplicated cat-file results back to every row", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "lost-assets-dedup-"));
  try {
    mkdirSync(path.join(root, PARK), { recursive: true });
    const { git, rev, commit, nextDate } = makeRepoHelper(root);
    git(["init", "-q", "-b", "main"]);
    writeFileSync(path.join(root, PARK, "tower.glb"), "base\0");
    git(["add", "-A"]);
    git(["commit", "-qm", "base"]);
    const baseSha = rev("HEAD");

    git(["branch", "s1", baseSha]);
    git(["branch", "s2", baseSha]);

    commit("s1", { "tower.glb": "s1-old\0", "added.glb": "s1-added\0" });
    commit("main", { "tower.glb": "main-new\0", "added.glb": "main-added\0" });
    git(["merge", "-q", "--no-ff", "--no-commit", "-X", "ours", "s1"], nextDate());
    git(["checkout", "s1", "--", `${PARK}/tower.glb`, `${PARK}/added.glb`], nextDate());
    git(["commit", "-qm", "m1"], nextDate());
    const m1 = rev("HEAD");

    commit("s2", { "tower.glb": "s2-new\0", "added.glb": "s2-added\0" });
    git(["switch", "-q", "main"]);
    git(["merge", "-q", "--no-ff", "--no-commit", "-X", "ours", "s2"], nextDate());
    git(["commit", "-qm", "m2"], nextDate());
    const m2 = rev("HEAD");

    assert.equal(git(["merge-base", `${m1}^1`, `${m1}^2`]), baseSha);
    assert.equal(git(["merge-base", `${m2}^1`, `${m2}^2`]), baseSha);

    const combined = lostAssets([`${baseSha}..HEAD`], { cwd: root });
    const separate = [
      ...lostAssets([`${m2}^!`], { cwd: root }),
      ...lostAssets([`${m1}^!`], { cwd: root }),
    ];
    assert.deepEqual(combined, separate);
    assert.equal(combined.length, 4, combined.join("\n"));
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
