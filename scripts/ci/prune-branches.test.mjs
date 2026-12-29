import assert from "node:assert/strict";
import test from "node:test";
import {
  buildDeletePushArgs,
  cacheFamilyKey,
  formatSummaryMarkdown,
  isProtectedBranch,
  planBranchPrune,
  planCachePrune,
} from "./prune-branches.mjs";

const NOW = Date.parse("2026-12-28T16:00:00Z");
const OLD_48H = "2026-12-26T12:00:00Z";
const FRESH_2H = "2026-12-28T14:00:00Z";
const OLD_10D = "2026-12-18T12:00:00Z";
const RECENT_3D = "2026-12-25T12:00:00Z";

test("never prunes protected branches, export prefixes, or open PR heads and bases", () => {
  const refs = [
    { name: "main", sha: "111111111111", committedAt: OLD_10D },
    { name: "cand/first-player-alpha", sha: "222222222222", committedAt: OLD_10D },
    { name: "cand/old-rc", sha: "333333333333", committedAt: OLD_10D },
    { name: "t3/trunk", sha: "444444444444", committedAt: OLD_10D },
    { name: "account-export-2026-11-14", sha: "555555555555", committedAt: OLD_10D },
    { name: "wip/pc-export-2026-11-14", sha: "666666666666", committedAt: OLD_10D },
    { name: "feat/open-pr-head", sha: "777777777777", committedAt: OLD_10D },
    { name: "w2/open-pr-base", sha: "888888888888", committedAt: OLD_10D },
  ];

  const plan = planBranchPrune({
    refs,
    mergedByTrunk: {
      main: refs.map((r) => r.name),
      "t3/trunk": refs.map((r) => r.name),
    },
    openPrHeads: ["feat/open-pr-head"],
    openPrBases: ["w2/open-pr-base"],
    nowMs: NOW,
  });

  assert.deepEqual(plan.deleteList, []);
  assert.equal(plan.keepList.length, refs.length);
  assert.equal(isProtectedBranch("cand/anything"), true);
  assert.equal(isProtectedBranch("feat/normal"), false);
});

test("prunes branches merged into main or t3/trunk only after grace window", () => {
  const refs = [
    { name: "feat/merged-main-old", sha: "aaaa11111111", committedAt: OLD_48H },
    { name: "feat/merged-main-fresh", sha: "aaaa22222222", committedAt: FRESH_2H },
    { name: "t3/merged-trunk-old", sha: "bbbb11111111", committedAt: OLD_48H },
    { name: "t3/merged-trunk-fresh", sha: "bbbb22222222", committedAt: FRESH_2H },
    { name: "claude/unmerged-feature", sha: "cccc11111111", committedAt: OLD_10D },
  ];

  const plan = planBranchPrune({
    refs,
    mergedByTrunk: {
      main: ["feat/merged-main-old", "feat/merged-main-fresh"],
      "t3/trunk": ["t3/merged-trunk-old", "t3/merged-trunk-fresh"],
    },
    nowMs: NOW,
  });

  assert.deepEqual(
    plan.deleteList.map((d) => [d.name, d.reason]),
    [
      ["feat/merged-main-old", "merged-main"],
      ["t3/merged-trunk-old", "merged-trunk:t3/trunk"],
    ],
  );
  assert.deepEqual(
    plan.skippedRecent.map((d) => d.name),
    ["feat/merged-main-fresh", "t3/merged-trunk-fresh"],
  );
  assert.deepEqual(
    plan.keepList.map((d) => d.name),
    ["claude/unmerged-feature"],
  );
});

test("prunes stale scratch branches past threshold while keeping recent scratch and open PR scratch", () => {
  const refs = [
    { name: "scratch/cloud-old", sha: "dddd11111111", committedAt: OLD_10D },
    { name: "scratch/cloud-recent", sha: "dddd22222222", committedAt: RECENT_3D },
    { name: "scratch/cloud-open-pr", sha: "dddd33333333", committedAt: OLD_10D },
  ];

  const plan = planBranchPrune({
    refs,
    openPrHeads: ["scratch/cloud-open-pr"],
    nowMs: NOW,
  });

  assert.deepEqual(
    plan.deleteList.map((d) => [d.name, d.reason]),
    [["scratch/cloud-old", "stale-scratch"]],
  );
  assert.deepEqual(
    plan.skippedRecent.map((d) => d.name),
    ["scratch/cloud-recent"],
  );
  assert.deepEqual(
    plan.keepList.map((d) => d.name),
    ["scratch/cloud-open-pr"],
  );
});

test("builds CAS force-with-lease push args targeting explicit refs/heads/", () => {
  const args = buildDeletePushArgs(
    [
      { name: "t3/foo", sha: "abc123" },
      { name: "scratch/bar", sha: "def456" },
    ],
    "origin",
  );

  assert.deepEqual(args, [
    "push",
    "origin",
    "--force-with-lease=refs/heads/t3/foo:abc123",
    "--force-with-lease=refs/heads/scratch/bar:def456",
    ":refs/heads/t3/foo",
    ":refs/heads/scratch/bar",
  ]);
});

test("cache pruning removes deleted-branch caches and older duplicates while keeping newest per family", () => {
  const sha = "8d106cbe6144c2dc7e881d61d2429c1a8a76e6b22ef48bd5e48dcf934953f71e";
  const h1 = "5fc8e6a06c2e61f7022b76485dae510730dacb0ad2eeb018bdd8682eb5d07a65";
  const h2 = "c2744a2623d89eaad71462274ed3164d265d8848083d1eac9faed69e0a278316";
  const h3 = "c54d32857d6b46e02f8797953f3b5f7de490adf15c6eb1fd3dd7a60bd5533a8a";

  assert.equal(
    cacheFamilyKey({ key: `Linux-X64-godot-import-v3-4.7.2-stable-${sha}-${h1}` }),
    `Linux-X64-godot-import-v3-4.7.2-stable-${sha}`,
  );
  assert.equal(
    cacheFamilyKey({ key: "Linux-git-files-v2-t3/trunk-2026-53" }),
    "Linux-git-files-v2-t3/trunk",
  );

  const caches = [
    {
      id: 1,
      ref: "refs/heads/t3/trunk",
      key: `Linux-X64-godot-import-v3-4.7.2-stable-${sha}-${h1}`,
      size_in_bytes: 950_000_000,
      last_accessed_at: "2026-12-28T15:00:00Z",
    },
    {
      id: 2,
      ref: "refs/heads/t3/trunk",
      key: `Linux-X64-godot-import-v3-4.7.2-stable-${sha}-${h2}`,
      size_in_bytes: 950_000_000,
      last_accessed_at: "2026-12-27T15:00:00Z",
    },
    {
      id: 3,
      ref: "refs/heads/t3/trunk",
      key: `Linux-X64-godot-import-v3-4.7.2-stable-${sha}-${h3}`,
      size_in_bytes: 950_000_000,
      last_accessed_at: "2026-12-26T15:00:00Z",
    },
    {
      id: 4,
      ref: "refs/heads/t3/gone-branch",
      key: "Linux-git-files-cloud-v1-2026-52",
      size_in_bytes: 830_000_000,
      last_accessed_at: "2026-12-28T15:00:00Z",
    },
    {
      id: 5,
      ref: "refs/heads/main",
      key: "Linux-X64-ubuntu26.04-apt-ffmpeg-v3",
      size_in_bytes: 71_000_000,
      last_accessed_at: "2026-12-20T00:00:00Z",
    },
  ];

  const plan = planCachePrune({
    caches,
    liveBranches: ["main", "t3/trunk"],
    keepPerFamily: 2,
    minAgeHours: 6,
    nowMs: NOW,
  });

  assert.deepEqual(
    plan.deleteList.map((c) => [c.id, c.reason]),
    [
      [3, "superseded"],
      [4, "deleted-branch"],
    ],
  );
  assert.deepEqual(
    plan.keepList.map((c) => c.id).sort((a, b) => a - b),
    [1, 2, 5],
  );
});

test("markdown summary includes recovery SHA table and dry-run/apply mode", () => {
  const md = formatSummaryMarkdown({
    apply: false,
    branchPlan: {
      deleteList: [{ name: "t3/old", sha: "abcdef1234567890", reason: "merged-trunk:t3/trunk" }],
      keepList: [{ name: "main" }],
      skippedRecent: [],
    },
    cachePlan: {
      deleteList: [{ id: 1, size_in_bytes: 1073741824 }],
      keepList: [{ id: 2, size_in_bytes: 1073741824 }],
    },
  });

  assert.match(md, /Repo Hygiene \(dry-run\)/);
  assert.match(md, /`t3\/old`/);
  assert.match(md, /`abcdef123456`/);
  assert.match(md, /1\.00 GiB/);
});
