import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  buildNodeTestArgs,
  discoverTestFiles,
  estimateFileMs,
  EXCLUDED_TESTS,
  FFMPEG_TESTS,
  partitionDurationShards,
  selectShardFiles,
  shuffleFiles,
} from "./node-tests.mjs";
import { selectStage1NodeTests } from "../sketch-fast.mjs";
import { git } from "../lib/git.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(here, "..", "..");

test("selectShardFiles partitions files cleanly across shards with and without shuffle", () => {
  const input = [
    "a.test.js",
    "b.test.js",
    "c.test.js",
    "d.test.js",
    "e.test.js",
    "f.test.js",
    "g.test.js",
    "h.test.js",
  ];
  const s1 = selectShardFiles(input, { shard: "1/2", shuffle: true, seed: 42 });
  const s2 = selectShardFiles(input, { shard: "2/2", shuffle: true, seed: 42 });
  assert.equal(s1.length + s2.length, input.length);
  assert.equal(new Set([...s1, ...s2]).size, input.length);
  assert.deepEqual([...s1, ...s2].sort(), input);

  const s1Again = selectShardFiles(input, { shard: "1/2", shuffle: true, seed: 42 });
  assert.deepEqual(s1, s1Again);

  const s1Alt = selectShardFiles(input, { shard: "1/2", shuffle: true, seed: 99 });
  assert.notDeepEqual(s1, s1Alt);
  assert.deepEqual([...s1Alt].sort(), [...s1].sort());

  const args = buildNodeTestArgs(input.slice(0, 6), { shard: "1/2" });
  assert.deepEqual(args, ["--test", "a.test.js", "c.test.js", "e.test.js"]);
});

test("selectShardFiles balances known-heavy tests via LPT and preserves disjoint full union", () => {
  const allFiles = discoverTestFiles(repoRoot);
  const s1 = selectShardFiles(allFiles, { shard: "1/2", shuffle: true, seed: 12345 });
  const s2 = selectShardFiles(allFiles, { shard: "2/2", shuffle: true, seed: 12345 });

  assert.equal(s1.length + s2.length, allFiles.length);
  const set1 = new Set(s1);
  for (const f of s2) assert.ok(!set1.has(f), `duplicate file across shards: ${f}`);
  assert.deepEqual([...s1, ...s2].sort(), [...allFiles].sort());

  const shards = partitionDurationShards(allFiles, 2);
  const ratio =
    Math.max(shards[0].totalMs, shards[1].totalMs) / Math.min(shards[0].totalMs, shards[1].totalMs);
  assert.ok(
    ratio <= 1.05,
    `expected balanced shard estimate ratio <= 1.05, got ${ratio.toFixed(3)}`,
  );

  const fourShards = partitionDurationShards(allFiles, 4);
  const fourTotals = fourShards.map((s) => s.totalMs);
  const fourRatio = Math.max(...fourTotals) / Math.min(...fourTotals);
  assert.ok(
    fourRatio <= 1.05,
    `expected balanced 4-shard estimate ratio <= 1.05, got ${fourRatio.toFixed(3)}`,
  );
  for (const ff of FFMPEG_TESTS) {
    assert.ok(shards[0].files.includes(ff), `${ff} must pin to shard 1/2`);
    assert.ok(fourShards[0].files.includes(ff), `${ff} must pin to shard 1/4`);
    for (let i = 1; i < 4; i++) {
      assert.ok(!fourShards[i].files.includes(ff), `${ff} must stay off shard ${i + 1}/4`);
    }
  }

  const heavy = [
    "scripts/sketch-smoke.test.mjs",
    "scripts/alpha-rc.test.mjs",
    "scripts/ci/selection-mutation.test.mjs",
    "scripts/sketch-lint.test.mjs",
    "a.test.mjs",
    "b.test.mjs",
  ];
  assert.ok(estimateFileMs("scripts/sketch-smoke.test.mjs") > estimateFileMs("a.test.mjs"));
  const h1 = selectShardFiles(heavy, { shard: "1/2" });
  const h2 = selectShardFiles(heavy, { shard: "2/2" });
  assert.equal(h1.length + h2.length, heavy.length);
  assert.deepEqual([...h1, ...h2].sort(), [...heavy].sort());
  assert.notEqual(
    h1.includes("scripts/sketch-smoke.test.mjs"),
    h1.includes("scripts/alpha-rc.test.mjs"),
    "top two heavy files should split across shards",
  );
});

test("buildNodeTestArgs rejects malformed shards and unseeded shuffled shards", () => {
  assert.throws(() => buildNodeTestArgs(["a.test.js"], { shard: "bad" }), /INDEX\/TOTAL/);
  assert.throws(() => buildNodeTestArgs(["a.test.js"], { shard: "3/2" }), /out of range/);
  assert.throws(() => buildNodeTestArgs(["a.test.js"], { shard: "0/2" }), /out of range/);
  assert.throws(
    () => buildNodeTestArgs(["a.test.js"], { shard: "1/2", shuffle: true, seed: null }),
    /requires an explicit --seed/,
  );
});

test("shuffleFiles is deterministic per seed and preserves exact file set", () => {
  const input = ["a.js", "b.js", "c.js", "d.js", "e.js", "f.js"];
  const s1 = shuffleFiles(input, 42);
  const s2 = shuffleFiles(input, 42);
  const s3 = shuffleFiles(input, 99);
  assert.deepEqual(s1, s2);
  assert.notDeepEqual(s1, s3);
  assert.deepEqual([...s1].sort(), input);
});

function fixtureRepo(tracked, untracked = []) {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-node-tests-"));
  git(["init", "-q"], { cwd: tmp });
  for (const rel of [...tracked, ...untracked]) {
    const full = path.join(tmp, rel);
    mkdirSync(path.dirname(full), { recursive: true });
    writeFileSync(full, "\n", "utf8");
  }
  if (tracked.length > 0) git(["add", "--", ...tracked], { cwd: tmp });
  return tmp;
}

test("discoverTestFiles lists the three scopes from git, skips nested tests/ and excluded entries, and names each untracked file it runs", () => {
  const tmp = fixtureRepo(
    [
      ".gitignore",
      "tests/alpha.test.js",
      "tests/helper.js",
      "tests/legacy/leads.test.js",
      "scripts/top.test.mjs",
      "scripts/nested/deep.test.mjs",
      "scripts/nested/skip-me.test.mjs",
      "scripts/nested/not-a-test.mjs",
      "project-guide/handoff/sitting-kit/serve.test.mjs",
      "project-guide/handoff/sitting-kit/sub/ignored.test.mjs",
    ],
    ["scripts/new.test.mjs", "scripts/scratch/ignored.test.mjs"],
  );
  try {
    writeFileSync(path.join(tmp, ".gitignore"), "scripts/scratch/\n", "utf8");
    rmSync(path.join(tmp, "scripts/top.test.mjs"));
    const lines = [];
    const files = discoverTestFiles(tmp, {
      excluded: { "scripts/nested/skip-me.test.mjs": "fixture exclusion reason" },
      log: (line) => lines.push(line),
    });
    assert.deepEqual(files, [
      "project-guide/handoff/sitting-kit/serve.test.mjs",
      "scripts/nested/deep.test.mjs",
      "scripts/new.test.mjs",
      "scripts/top.test.mjs",
      "tests/alpha.test.js",
    ]);
    assert.deepEqual(lines, ["node-tests: running untracked scripts/new.test.mjs"]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("discoverTestFiles fails when git cannot list the files or lists none", () => {
  const plain = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-node-tests-"));
  const empty = fixtureRepo([], ["scripts/untracked.test.mjs"]);
  try {
    assert.throws(
      () => discoverTestFiles(plain, { log: assert.fail }),
      /git ls-files .* failed: .*not a git repository/i,
    );
    assert.throws(() => discoverTestFiles(empty, { log: assert.fail }), /lists no tracked files/);
  } finally {
    rmSync(plain, { recursive: true, force: true });
    rmSync(empty, { recursive: true, force: true });
  }
});

test("the runner refuses --test-name-pattern and names the form that works", () => {
  for (const arg of [["--test-name-pattern=cold launch"], ["--test-name-pattern", "x"]]) {
    const ran = spawnSync(
      process.execPath,
      [path.join(here, "node-tests.mjs"), ...arg, "--dry-run"],
      {
        encoding: "utf8",
      },
    );
    assert.equal(ran.status, 2);
    assert.match(ran.stderr, /node --test --test-name-pattern=<pattern> <file>/);
  }
});

test("every tracked *.test.mjs and tests/*.test.js is either discovered or listed in EXCLUDED_TESTS with a reason", () => {
  const trackedScriptTests = git(["ls-files", "--", "*.test.mjs", "tests/*.test.js"], {
    cwd: repoRoot,
  })
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((file) => file.endsWith(".test.mjs") || /^tests\/[^/]+\.test\.js$/.test(file))
    .sort();
  assert.ok(trackedScriptTests.length > 0);

  const discovered = discoverTestFiles(repoRoot);
  const discoveredSet = new Set(discovered);
  const excludedEntries = Object.entries(EXCLUDED_TESTS);
  const excludedSet = new Set(Object.keys(EXCLUDED_TESTS));
  const trackedSet = new Set(trackedScriptTests);

  assert.deepEqual(Object.keys(EXCLUDED_TESTS).sort(), [
    "scripts/budget-audit.test.mjs",
    "scripts/far-faults.test.mjs",
  ]);

  for (const [file, reason] of excludedEntries) {
    assert.equal(typeof reason, "string", `${file} exclusion reason must be a string`);
    assert.ok(reason.trim().length > 0, `${file} exclusion reason must be non-empty`);
    assert.ok(trackedSet.has(file), `${file} in EXCLUDED_TESTS is not a tracked test`);
    assert.ok(!discoveredSet.has(file), `${file} in EXCLUDED_TESTS must not also be discovered`);
  }

  const unaccounted = trackedScriptTests.filter(
    (file) => !discoveredSet.has(file) && !excludedSet.has(file),
  );
  assert.deepEqual(unaccounted, []);

  assert.ok(discoveredSet.has("tests/game.test.js"));
  assert.ok(discoveredSet.has("scripts/ci/node-tests.test.mjs"));
  assert.ok(discoveredSet.has("scripts/godot-home.test.mjs"));
  assert.ok(discoveredSet.has("project-guide/handoff/sitting-kit/serve.test.mjs"));
  assert.ok(!discoveredSet.has("tests/legacy/leads.test.js"));

  const pkg = JSON.parse(readFileSync(path.join(repoRoot, "package.json"), "utf8"));
  assert.equal(pkg.scripts?.test, "node scripts/ci/node-tests.mjs");
});

test("budget-audit stays out of node-tests and is what sketch-fast --ci-godot-only runs for a registry change", () => {
  const discovered = discoverTestFiles(repoRoot);
  assert.ok(!discovered.includes("scripts/budget-audit.test.mjs"));
  assert.deepEqual(
    selectStage1NodeTests({
      changedNode: [],
      changedGodot: ["assets/registry.json"],
      allNodeTests: discovered,
      readText: () => "",
      ciGodotOnly: true,
      coveredByCi: discovered,
      isPrimaryShard: true,
    }),
    ["scripts/budget-audit.test.mjs"],
  );
});

test("far-faults stays out of node-tests and sketch-fast --ci-godot-only runs it, with the budget audit, for a park prop change", () => {
  const discovered = discoverTestFiles(repoRoot);
  assert.ok(!discovered.includes("scripts/far-faults.test.mjs"));
  assert.deepEqual(
    selectStage1NodeTests({
      changedNode: [],
      changedGodot: ["assets/models/park/props/dam/barrel.glb"],
      allNodeTests: discovered,
      readText: () => "",
      ciGodotOnly: true,
      coveredByCi: discovered,
      isPrimaryShard: true,
    }),
    ["scripts/budget-audit.test.mjs", "scripts/far-faults.test.mjs"],
  );
});
