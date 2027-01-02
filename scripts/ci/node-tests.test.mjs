import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  ENGINE_TESTS,
  EXCLUDED_TESTS,
  FFMPEG_TESTS,
  buildNodeTestArgs,
  discoverCiTestFiles,
  discoverRepoTestFiles,
  estimateFileMs,
  partitionDurationShards,
  resolveCiTestFiles,
  resolveTestFiles,
  selectShardFiles,
  shuffleFiles,
} from "./node-tests.mjs";
import { selectStage1NodeTests } from "../sketch-fast.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");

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
  const pkg = JSON.parse(readFileSync(new URL("../../package.json", import.meta.url), "utf8"));
  const allFiles = resolveTestFiles(pkg.scripts.test);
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

test("resolveTestFiles expands package.json globs into sorted concrete paths", () => {
  const files = resolveTestFiles("node --test scripts/ci/*.test.mjs scripts/check-docs.mjs");
  assert.ok(files.includes("scripts/ci/affected.test.mjs"));
  assert.ok(files.includes("scripts/ci/check-budget.test.mjs"));
  assert.ok(files.includes("scripts/check-docs.mjs"));
});

test("N1 zero orphaned tests: package.json test script covers every non-legacy repo test file", () => {
  const pkg = JSON.parse(readFileSync(path.join(root, "package.json"), "utf8"));
  const configured = [...resolveTestFiles(pkg.scripts.test, root)].sort();
  const discovered = discoverRepoTestFiles(root);
  const missing = discovered.filter((file) => !configured.includes(file));
  const stale = configured.filter((file) => !discovered.includes(file));
  assert.deepEqual(
    missing,
    [],
    `Orphaned test files missing from package.json#scripts.test: ${missing.join(", ")}`,
  );
  assert.deepEqual(
    stale,
    [],
    `Unexpected entries in package.json#scripts.test: ${stale.join(", ")}`,
  );
  assert.ok(configured.length >= 79, `Expected >= 79 test suites, got ${configured.length}`);

  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-orphan-guard-"));
  try {
    mkdirSync(path.join(tmp, "scripts/sub"), { recursive: true });
    mkdirSync(path.join(tmp, "tests/legacy"), { recursive: true });
    mkdirSync(path.join(tmp, "tests/fixtures"), { recursive: true });
    writeFileSync(path.join(tmp, "scripts/a.test.mjs"), "");
    writeFileSync(path.join(tmp, "scripts/sub/orphan.test.mjs"), "");
    writeFileSync(path.join(tmp, "tests/legacy/ignored.test.js"), "");
    writeFileSync(path.join(tmp, "tests/fixtures/ignored.test.js"), "");
    assert.deepEqual(discoverRepoTestFiles(tmp), [
      "scripts/a.test.mjs",
      "scripts/sub/orphan.test.mjs",
    ]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("buildNodeTestArgs returns null for empty shards, fails closed on empty inventory, and rejects empty shard strings", () => {
  const pair = ["a.test.mjs", "b.test.mjs"];
  assert.deepEqual(buildNodeTestArgs(pair, { shard: "1/4" }), ["--test", "a.test.mjs"]);
  assert.equal(buildNodeTestArgs(pair, { shard: "3/4" }), null);
  assert.equal(buildNodeTestArgs(pair, { shard: "3/4", shuffle: true, seed: 42 }), null);
  assert.throws(
    () => buildNodeTestArgs(pair, { shard: "3/4", shuffle: true, seed: null }),
    /requires an explicit --seed/,
  );
  assert.throws(() => buildNodeTestArgs(pair, { shard: "" }), /INDEX\/TOTAL/);
  assert.throws(() => selectShardFiles(pair, { shard: "" }), /INDEX\/TOTAL/);
  assert.throws(() => buildNodeTestArgs([]), /no test files/i);
  assert.throws(() => buildNodeTestArgs([], { shard: "1/2" }), /no test files/i);
  assert.throws(() => buildNodeTestArgs([], { shard: "bad" }), /INDEX\/TOTAL/);
});

test("CLI skips empty shards without running bare node --test and fails closed on empty inventory", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-node-tests-cli-"));
  try {
    for (const rel of [
      "scripts/ci/node-tests.mjs",
      "scripts/ensure-node-modules.mjs",
      "scripts/stems-sync.mjs",
      "scripts/lib/git.mjs",
      "scripts/lib/git.ts",
      "scripts/lib/cli.mjs",
      "scripts/lib/cli.ts",
      "scripts/lib/fs-walk.mjs",
      "scripts/lib/fs-walk.ts",
      "scripts/lib/shard.ts",
    ]) {
      const dst = path.join(tmp, rel);
      mkdirSync(path.dirname(dst), { recursive: true });
      copyFileSync(path.join(root, rel), dst);
    }
    const cli = path.join(tmp, "scripts/ci/node-tests.mjs");
    const env = Object.fromEntries(
      Object.entries(process.env).filter(([key]) => key !== "NODE_TEST_CONTEXT"),
    );
    const run = (args) =>
      spawnSync(process.execPath, [cli, ...args], { cwd: tmp, env, encoding: "utf8" });

    mkdirSync(path.join(tmp, "node_modules"), { recursive: true });
    mkdirSync(path.join(tmp, "tests"), { recursive: true });
    writeFileSync(
      path.join(tmp, "package.json"),
      JSON.stringify({ type: "module", scripts: { test: "node --test tests/*.test.mjs" } }),
    );
    writeFileSync(
      path.join(tmp, "tests/ok.test.mjs"),
      'import { writeFileSync } from "node:fs";\nimport test from "node:test";\ntest("ok", () => writeFileSync("ran.txt", "ok"));\n',
    );
    mkdirSync(path.join(tmp, "tests/fixtures"), { recursive: true });
    writeFileSync(
      path.join(tmp, "tests/fixtures/decoy.test.mjs"),
      'import assert from "node:assert/strict";\nimport test from "node:test";\ntest("decoy", () => assert.fail("bare node --test ran"));\n',
    );

    const ranPath = path.join(tmp, "ran.txt");
    const active = run(["--shard", "1/2"]);
    assert.equal(active.status, 0, active.stderr);
    assert.equal(existsSync(ranPath), true);
    rmSync(ranPath);

    const empty = run(["--shard", "2/2"]);
    assert.equal(empty.status, 0, empty.stderr);
    assert.equal(existsSync(ranPath), false);
    assert.match(empty.stdout, /selected 0\/1 files; skipping/);

    const emptyDry = run(["--shard", "2/2", "--shuffle", "--seed", "7", "--dry-run"]);
    assert.equal(emptyDry.status, 0, emptyDry.stderr);
    assert.deepEqual(JSON.parse(emptyDry.stdout.trim().split("\n").at(-1)), {
      totalFiles: 1,
      selectedFiles: 0,
      shard: "2/2",
      shuffle: true,
      seed: 7,
      firstFiles: [],
      skipped: true,
    });

    const activeDry = run(["--shard", "1/2", "--dry-run"]);
    assert.equal(activeDry.status, 0, activeDry.stderr);
    assert.deepEqual(JSON.parse(activeDry.stdout.trim().split("\n").at(-1)), {
      totalFiles: 1,
      selectedFiles: 1,
      shard: "1/2",
      shuffle: false,
      seed: null,
      firstFiles: ["tests/ok.test.mjs"],
      skipped: false,
    });

    const emptyShardFlag = run(["--shard", ""]);
    assert.equal(emptyShardFlag.status, 2);
    assert.match(emptyShardFlag.stderr, /INDEX\/TOTAL/);

    rmSync(path.join(tmp, "tests/ok.test.mjs"));
    for (const args of [[], ["--shard", "1/2"], ["--shard", "1/2", "--dry-run"]]) {
      const noFiles = run(args);
      assert.equal(noFiles.status, 2, `expected exit 2 for ${args.join(" ")}`);
      assert.match(noFiles.stderr, /no test files/i);
    }
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("sparse-checkout full-asset tests stay out of CI node-tests and run via sketch-fast --ci-godot-only", () => {
  const pkg = JSON.parse(readFileSync(path.join(root, "package.json"), "utf8"));
  const all = resolveTestFiles(pkg.scripts.test, root);
  const ci = resolveCiTestFiles(pkg.scripts.test, root);
  for (const [file, reason] of Object.entries(EXCLUDED_TESTS)) {
    assert.ok(reason.trim().length > 0);
    assert.ok(all.includes(file), `${file} must remain in package.json test script`);
    assert.ok(!ci.includes(file), `${file} must be excluded from sparse CI node-tests`);
  }
  assert.deepEqual(
    selectStage1NodeTests({
      changedNode: [],
      changedGodot: ["assets/registry.json"],
      allNodeTests: all,
      readText: () => "",
      ciGodotOnly: true,
      coveredByCi: ci,
      isPrimaryShard: true,
    }),
    ["scripts/budget-audit.test.mjs"],
  );
  assert.deepEqual(
    selectStage1NodeTests({
      changedNode: [],
      changedGodot: ["assets/models/park/props/dam/barrel.glb"],
      allNodeTests: all,
      readText: () => "",
      ciGodotOnly: true,
      coveredByCi: ci,
      isPrimaryShard: true,
    }),
    ["scripts/budget-audit.test.mjs", "scripts/far-faults.test.mjs"],
  );
});

test("the node tests that need Godot run once in the full Godot job and nowhere without a project", () => {
  const pkg = JSON.parse(readFileSync(path.join(root, "package.json"), "utf8"));
  assert.ok(ENGINE_TESTS.length > 0);
  for (const file of ENGINE_TESTS) {
    assert.ok(resolveTestFiles(pkg.scripts.test, root).includes(file), file);
    assert.ok(!resolveCiTestFiles(pkg.scripts.test, root).includes(file), file);
  }
  const jobs = readFileSync(path.join(root, ".github/workflows/ci.yml"), "utf8").split(
    /^ {2}(?=\S)/m,
  );
  const running = jobs.filter((text) => text.includes("scripts/ci/node-tests.mjs --engine"));
  assert.deepEqual(
    running.map((text) => text.split(":")[0]),
    ["godot-full"],
  );
  assert.match(running[0], /== "1" \]\]; then node scripts\/ci\/node-tests\.mjs --engine/);
  const { stdout } = spawnSync(
    process.execPath,
    ["scripts/ci/node-tests.mjs", "--engine", "--dry-run"],
    { cwd: root, encoding: "utf8" },
  );
  assert.deepEqual(JSON.parse(stdout).firstFiles, [...ENGINE_TESTS]);
});

test("discoverCiTestFiles covers all repo tests minus exclusions without package.json glob coupling", () => {
  const ci = discoverCiTestFiles(root);
  const repo = discoverRepoTestFiles(root);
  assert.deepEqual([...ci, ...Object.keys(EXCLUDED_TESTS)].sort(), repo);
  for (const ff of FFMPEG_TESTS) {
    assert.ok(ci.includes(ff), `${ff} must be in discoverCiTestFiles(root)`);
  }

  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-autodiscover-"));
  try {
    for (const rel of [
      "scripts/ci/node-tests.mjs",
      "scripts/ensure-node-modules.mjs",
      "scripts/stems-sync.mjs",
      "scripts/lib/git.mjs",
      "scripts/lib/git.ts",
      "scripts/lib/cli.mjs",
      "scripts/lib/cli.ts",
      "scripts/lib/fs-walk.mjs",
      "scripts/lib/fs-walk.ts",
      "scripts/lib/shard.ts",
    ]) {
      const dst = path.join(tmp, rel);
      mkdirSync(path.dirname(dst), { recursive: true });
      copyFileSync(path.join(root, rel), dst);
    }
    mkdirSync(path.join(tmp, "scripts/new-area"), { recursive: true });
    mkdirSync(path.join(tmp, ".agents/teamwork"), { recursive: true });
    writeFileSync(
      path.join(tmp, "package.json"),
      JSON.stringify({ type: "module", scripts: { test: "node --test tests/*.test.mjs" } }),
    );
    writeFileSync(path.join(tmp, "scripts/new-area/fresh.test.mjs"), "");
    writeFileSync(path.join(tmp, ".agents/teamwork/meta.test.mjs"), "");

    assert.deepEqual(discoverCiTestFiles(tmp), ["scripts/new-area/fresh.test.mjs"]);

    const env = Object.fromEntries(
      Object.entries(process.env).filter(([key]) => key !== "NODE_TEST_CONTEXT"),
    );
    const ran = spawnSync(
      process.execPath,
      [path.join(tmp, "scripts/ci/node-tests.mjs"), "--dry-run"],
      { cwd: tmp, env, encoding: "utf8" },
    );
    assert.equal(ran.status, 0, ran.stderr);
    const summary = JSON.parse(ran.stdout.trim());
    assert.equal(summary.totalFiles, 1);
    assert.deepEqual(summary.firstFiles, ["scripts/new-area/fresh.test.mjs"]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});
