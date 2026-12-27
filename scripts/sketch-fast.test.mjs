import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import {
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  statSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { shuffleFiles } from "./ci/node-tests.mjs";
import { packDurationShards } from "./ci/shard-plan.mjs";
import {
  BOOT_CHECK_MS,
  SHARD_PACK_WIDTH,
  batchedChecksShow,
  createSourceCache,
  mergeTimings,
  nodeTestsForPaths,
  defaultWidth,
  mergedBranch,
  carriedPrs,
  failingChecks,
  hygieneFindings,
  bridgeFindings,
  canaries,
  classify,
  cacheableBaseRun,
  settleBaseEntry,
  trustedBaseEntry,
  LEDGER_FLAKE_RUNS,
  classifyFailure,
  keepRedResult,
  ledgerFlakes,
  settleLedgerFlake,
  indexFromFiles,
  lanePool,
  nodeTestsFor,
  selectStage1NodeTests,
  normalizeTestPattern,
  parseArgs,
  batchable,
  resolveNamedTests,
  runBootTask,
  packLaneShards,
  readGitSpecs,
  shardCostMs,
  shardLanePlan,
  shouldCheckRemovedChecks,
  shouldRunBoot,
  sourceOf,
  splitBatch,
  takeBatch,
  takeBatchPacked,
  placeholderGrowthAsync,
  placeholderIncrease,
  plan,
  referrers,
  selectTests,
  timingsFromReceipt,
  DEFAULT_ESTIMATE_MS,
  usableBaseRun,
  LOG_HEAD_LINES,
  LOG_TAIL_LINES,
  cappedLog,
  failedRunLog,
  failedRunLogName,
  receiptBaseName,
  signalReason,
  checkLabels,
  removedChecks,
  checksRemoved,
  parsePlantDirectives,
  judgePlantRun,
  parseSkipsAndXfails,
  uiAuditGate,
  knownFailingOverdueGate,
} from "./sketch-fast.mjs";
import {
  IMPORT_TRIES,
  importTry,
  importWithRetry,
  quarantineRecord,
  scriptErrorCount,
  countChecks,
} from "./sketch-smoke.mjs";

const files = (entries) => indexFromFiles(new Map(Object.entries(entries)));

test("classify splits sketch, node and docs paths and folds .uid onto its script", () => {
  const out = classify([
    "sketches/core-loop/src/a.gd",
    "sketches/core-loop/src/a.gd.uid",
    "scripts/x.mjs",
    "tests/y.test.js",
    "docs/z.md",
    "package-lock.json",
  ]);
  assert.deepEqual(out.godot, ["src/a.gd"]);
  assert.deepEqual(out.node, ["scripts/x.mjs", "tests/y.test.js"]);
  assert.deepEqual(out.docs, ["docs/z.md"]);
  assert.deepEqual(out.other, ["package-lock.json"]);
});

test("referrers match a whole res:// path, not a longer one", () => {
  const index = files({
    "src/a.gd": "",
    "src/b.gd": 'const A := preload("res://src/a.gd")',
    "src/c.gd": 'const S := preload("res://src/a.gdshader")',
    "tests/a_test.gd": 'load("res://src/a.gd.bak")',
  });
  assert.deepEqual(referrers(index, "src/a.gd"), ["src/b.gd"]);
});

test("selection takes changed tests, direct and stem-named tests, and one step through non-hub files", () => {
  const index = files({
    "src/core/leaf.gd": "",
    "src/core/mid.gd": 'preload("res://src/core/leaf.gd")',
    "tests/changed_test.gd": "",
    "tests/direct_test.gd": 'preload("res://src/core/leaf.gd")',
    "tests/leaf_shape_test.gd": "",
    "tests/through_test.gd": 'preload("res://src/core/mid.gd")',
    "tests/unrelated_test.gd": "",
    "tests/support/t.gd": "",
  });
  const { picked, hubs, unmapped } = selectTests(index, [
    "tests/changed_test.gd",
    "src/core/leaf.gd",
    "assets/x.bin",
  ]);
  assert.equal(picked.get("tests/changed_test.gd").tier, 0);
  assert.equal(picked.get("tests/direct_test.gd").tier, 1);
  assert.equal(picked.get("tests/leaf_shape_test.gd").tier, 1);
  assert.equal(picked.get("tests/through_test.gd").tier, 2);
  assert.equal(picked.has("tests/unrelated_test.gd"), false);
  assert.deepEqual(hubs, []);
  assert.deepEqual(unmapped, ["assets/x.bin"]);
});

test("a hub's own tests are selected but nothing is reached through a hub", () => {
  const entries = { "src/leaf.gd": "", "src/hub.gd": 'preload("res://src/leaf.gd")' };
  for (let i = 0; i < 4; i++) entries[`tests/h${i}_test.gd`] = 'preload("res://src/hub.gd")';
  const index = files(entries);
  const throughHub = selectTests(index, ["src/leaf.gd"], { hub: 3 });
  assert.equal(throughHub.picked.size, 0);
  const hubChanged = selectTests(index, ["src/hub.gd"], { hub: 3 });
  assert.equal(hubChanged.picked.size, 4);
  assert.deepEqual(hubChanged.hubs, ["src/hub.gd"]);
});

test("unit_suite always runs, park data pulls every park test, and movement changes name shard proofs", () => {
  const index = files({
    "src/movement/ball.gd": "",
    "src/world/unreferenced.gd": "",
    "assets/park/park_dam/bake.json": "",
    "tests/unit_suite_test.gd": "",
    "tests/app_shell_test.gd": "",
    "tests/identity_value_lint_test.gd": "",
    "tests/asset_registry_test.gd": "",
    "tests/dress_mds_assets_test.gd": "",
    "tests/dress_mdm_assets_test.gd": "",
    "tests/park_park_dam_test.gd": "",
    "tests/park_park_pit_test.gd": "",
    "tests/park_bake_fresh_test.gd": "",
    "tests/park_props_test.gd": "",
    "tests/posture_bands_reactor_test.gd": "",
    "tests/alpha_posture_bands_test.gd": "",
  });
  const { picked, shards, unmapped } = selectTests(index, [
    "assets/park/park_dam/bake.json",
    "src/movement/ball.gd",
    "src/world/unreferenced.gd",
  ]);
  assert.equal(picked.get("tests/unit_suite_test.gd").tier, 0);
  assert.equal(picked.get("tests/app_shell_test.gd").tier, 0);
  assert.equal(picked.get("tests/identity_value_lint_test.gd").tier, 0);
  assert.equal(picked.get("tests/asset_registry_test.gd").tier, 0);
  assert.ok(
    selectTests(index, ["assets/models/dig_stone/moab_arch.glb"]).picked.has(
      "tests/dress_mds_assets_test.gd",
    ),
  );
  assert.ok(picked.has("tests/park_park_pit_test.gd"));
  assert.ok(picked.has("tests/park_bake_fresh_test.gd"));
  assert.ok(picked.has("tests/park_props_test.gd"));
  for (const rel of [
    "src/presentation/park_props.gd",
    "assets/models/park/props/bench.glb",
    "src/world/park/props/park_dam.json",
  ]) {
    assert.ok(selectTests(index, [rel]).picked.has("tests/park_props_test.gd"), rel);
  }
  assert.deepEqual([...shards.keys()].sort(), [
    "tests/alpha_posture_bands_test.gd",
    "tests/posture_bands_reactor_test.gd",
  ]);
  assert.equal(picked.has("tests/posture_bands_reactor_test.gd"), false);
  assert.deepEqual(unmapped, ["src/world/unreferenced.gd"]);
  assert.equal(selectTests(index, []).picked.size, 0);
});

test("canaries are the cheapest timed tests that load the whole game", () => {
  const index = files({
    "src/game.gd": "",
    "tests/a_test.gd": 'preload("res://src/game.gd")',
    "tests/b_test.gd": 'preload("res://src/game.gd")',
    "tests/c_test.gd": 'preload("res://src/game.gd")',
    "tests/d_test.gd": "",
  });
  const timings = {
    "tests/a_test.gd": 9000,
    "tests/b_test.gd": 1000,
    "tests/c_test.gd": 3000,
    "tests/d_test.gd": 10,
  };
  assert.deepEqual(canaries(index, timings, 2), ["tests/b_test.gd", "tests/c_test.gd"]);
});

test("plan selects cheapest-first within the budget, keeps changed tests, schedules parallel longest-first (LPT) and lists bots", () => {
  const picked = new Map([
    ["tests/changed_test.gd", { tier: 0, why: "changed" }],
    ["tests/slow_direct_test.gd", { tier: 1, why: "names" }],
    ["tests/fast_direct_test.gd", { tier: 1, why: "names" }],
    ["tests/second_test.gd", { tier: 2, why: "through" }],
    ["tests/solo_test.gd", { tier: 1, why: "names" }],
    ["tests/bot_x_test.gd", { tier: 1, why: "names" }],
  ]);
  const timings = {
    "tests/changed_test.gd": 500_000,
    "tests/slow_direct_test.gd": 40_000,
    "tests/fast_direct_test.gd": 2_000,
    "tests/second_test.gd": 10_000,
    "tests/solo_test.gd": 20_000,
  };
  const out = plan({
    picked,
    timings,
    budgetMs: 293_000,
    width: 2,
    solo: (name) => name.includes("solo"),
    bots: (name) => name.includes("bot_"),
  });
  assert.deepEqual(
    out.parallel.map((row) => row.test),
    ["tests/changed_test.gd", "tests/slow_direct_test.gd", "tests/fast_direct_test.gd"],
  );
  assert.deepEqual(
    out.solo.map((row) => row.test),
    ["tests/solo_test.gd"],
  );
  assert.deepEqual(
    out.deferred.map((row) => row.test),
    ["tests/second_test.gd"],
  );
  assert.deepEqual(out.bots, ["tests/bot_x_test.gd"]);
});

test("a ledger flake that is red twice gets more head runs: one green is flaky, red every time is still the PR's", () => {
  const rows = [
    { test: "audio_bake_cancel_test", kind: "flake" },
    { test: "warden_counter_pulse_test", kind: "red" },
  ];
  assert.deepEqual([...ledgerFlakes(rows)], ["audio_bake_cancel_test"]);
  const prRed = classifyFailure({ rerunOk: false, baseOk: true });
  const red = { ok: false, killed: false };
  const green = { ok: true, killed: false };
  assert.deepEqual(settleLedgerFlake(prRed, [red, green]), {
    kind: "flaky",
    newChecks: [],
    ledger: true,
  });
  assert.deepEqual(
    settleLedgerFlake(
      prRed,
      Array.from({ length: LEDGER_FLAKE_RUNS }, () => ({ ...red })),
    ),
    {
      kind: "pr-red",
      newChecks: [],
      ledgerRuns: LEDGER_FLAKE_RUNS,
    },
  );
  assert.equal(settleLedgerFlake(prRed, [red, { ok: false, killed: true }]).kind, "stopped");
  const grew = classifyFailure({
    rerunOk: false,
    baseOk: false,
    headChecks: ["a", "b"],
    baseChecks: ["a"],
  });
  assert.deepEqual(settleLedgerFlake(grew, [red, red, red]).newChecks, ["b"]);
});

test("a failure is flaky when the rerun passes, base-red when the base fails the same checks, else the PR's", () => {
  assert.equal(classifyFailure({ rerunOk: true, baseOk: null }).kind, "flaky");
  assert.equal(classifyFailure({ rerunOk: false, baseOk: false }).kind, "base-red");
  assert.equal(classifyFailure({ rerunOk: false, baseOk: true }).kind, "pr-red");
  assert.equal(classifyFailure({ rerunOk: false, baseOk: null }).kind, "pr-red");
  const grew = classifyFailure({
    rerunOk: false,
    baseOk: false,
    headChecks: ["a", "b"],
    baseChecks: ["a"],
  });
  assert.deepEqual(grew, { kind: "pr-red", newChecks: ["b"] });
  assert.equal(
    classifyFailure({ rerunOk: false, baseOk: false, headChecks: ["a"], baseChecks: ["a", "c"] })
      .kind,
    "base-red",
  );
});

test("failing checks are named by their bracket label, so measured values do not differ", () => {
  const output =
    "[Spillway skipper breaks it in 50 to 90 s] median 48.5 s -> FAIL\n[ok] x -> PASS\nplain line 3 -> FAIL (got 2)\n";
  assert.deepEqual(failingChecks(output), [
    "Spillway skipper breaks it in 50 to 90 s",
    "plain line 3",
  ]);
});

test("hygiene fails added symlinks, root files and new top-level folders only", () => {
  const z = "0".repeat(40);
  const raw = [
    `:000000 120000 ${z} ${z} A\tnode_modules`,
    `:000000 120000 ${z} ${z} A\t.claude/skills/scrapkeep-verify-game`,
    `:000000 120000 ${z} ${z} A\t.claude/skills/nested/link`,
    `:000000 100644 ${z} ${z} A\tNOTES.md`,
    `:000000 100644 ${z} ${z} A\t.mcp.json`,
    `:000000 100644 ${z} ${z} A\tGEMINI.md`,
    `:000000 100644 ${z} ${z} A\tstray/x.txt`,
    `:000000 100644 ${z} ${z} A\tscripts/ok.mjs`,
    `:100644 100644 ${z} ${z} M\tREADME.md`,
  ];
  assert.deepEqual(hygieneFindings(raw, new Set(["scripts", "sketches"])), [
    "symlink added: node_modules",
    "symlink added: .claude/skills/nested/link",
    "root file added: NOTES.md",
    "new top-level folder: stray/x.txt",
  ]);
});

test("hygiene fails a project.godot that carries the MCP bridge autoload", () => {
  assert.deepEqual(bridgeFindings('[autoload]\nGameEvents="*res://src/core/game_events.gd"\n'), []);
  assert.equal(
    bridgeFindings('[autoload]\nMcpBridge="*res://.mcp/godot-runtime/bridge/mcp_bridge.gd"\n')
      .length,
    1,
  );
});

test("merged branch names come from GitHub and git merge subjects", () => {
  assert.equal(
    mergedBranch("Merge pull request #76 from bananahana720/claude/project-thread-xzaxq4"),
    "claude/project-thread-xzaxq4",
  );
  assert.equal(
    mergedBranch("Merge remote-tracking branch 'origin/claude/sinkhole-bake-rkry23' into claude/z"),
    "claude/sinkhole-bake-rkry23",
  );
  assert.equal(mergedBranch("Merge branch 'stage/alpha-w16'"), "stage/alpha-w16");
  assert.equal(mergedBranch("Merge BOT-LINE adb779a8: every pilot"), null);
});

test("carried PRs: an exact head is current, a named PR that moved on is stale unless already contained", () => {
  const heads = new Map([
    ["79", "c".repeat(40)],
    ["61", "a".repeat(40)],
  ]);
  const merges = [
    { merge: "m1", carried: "a".repeat(40), subject: "Merge branch x" },
    { merge: "m2", carried: "b".repeat(40), subject: "Merge pull request #79 from someone/bake" },
    { merge: "m3", carried: "d".repeat(40), subject: "Merge local work" },
  ];
  const rows = carriedPrs(merges, { prHeads: heads }, () => false);
  assert.deepEqual(
    rows.map((row) => [row.prs, row.stale]),
    [
      [["61"], false],
      [["79"], true],
      [[], false],
    ],
  );
  assert.equal(carriedPrs(merges, { prHeads: heads }, () => true)[1].stale, false);
  const byBranch = carriedPrs(
    [
      {
        merge: "m4",
        carried: "e".repeat(40),
        subject: "Merge remote-tracking branch 'origin/claude/bake-x' into claude/y",
      },
    ],
    {
      prHeads: new Map([["80", "f".repeat(40)]]),
      branchHeads: new Map([["claude/bake-x", "f".repeat(40)]]),
    },
    () => false,
  );
  assert.deepEqual(
    [byBranch[0].prs, byBranch[0].branch, byBranch[0].stale],
    [["80"], "claude/bake-x", true],
  );
});

test("node tests: changed tests plus tests importing a changed module by file name", () => {
  const texts = {
    "scripts/a.test.mjs": 'import { x } from "./a.mjs";',
    "tests/b.test.js": "import { y } from '../scripts/b.mjs';",
    "tests/c.test.js": 'import { z } from "../scripts/ab.mjs";',
  };
  const all = Object.keys(texts);
  assert.deepEqual(
    nodeTestsFor(["scripts/a.mjs"], all, (file) => texts[file]),
    ["scripts/a.test.mjs"],
  );
  assert.deepEqual(
    nodeTestsFor(["tests/c.test.js", "scripts/b.mjs"], all, (file) => texts[file]),
    ["tests/b.test.js", "tests/c.test.js"],
  );
});

test("placeholder increase is per kind and place, so a fix elsewhere cannot hide a new one", () => {
  const base = [
    { kind: "park", where: "park_dam", count: 3 },
    { kind: "icon", where: "x", count: 2 },
  ];
  assert.deepEqual(placeholderIncrease(base, [{ kind: "park", where: "park_dam", count: 3 }]), []);
  assert.deepEqual(
    placeholderIncrease(base, [
      { kind: "park", where: "park_dam", count: 1 },
      { kind: "attack", where: "E40", count: 1 },
    ]),
    ["attack E40: 0 -> 1"],
  );
});

test("placeholderGrowthAsync skips base lookup when head has zero placeholders and checks base otherwise", async () => {
  let baseCalls = 0;
  const readBase = async () => {
    baseCalls++;
    return [{ kind: "park", where: "park_dam", count: 2 }];
  };
  assert.deepEqual(await placeholderGrowthAsync(async () => [], readBase), []);
  assert.equal(baseCalls, 0);
  assert.deepEqual(
    await placeholderGrowthAsync(
      async () => [{ kind: "park", where: "park_dam", count: 0 }],
      readBase,
    ),
    [],
  );
  assert.equal(baseCalls, 0);
  assert.deepEqual(
    await placeholderGrowthAsync(
      async () => [{ kind: "park", where: "park_dam", count: 2 }],
      readBase,
    ),
    [],
  );
  assert.equal(baseCalls, 1);
  assert.deepEqual(
    await placeholderGrowthAsync(
      async () => [
        { kind: "park", where: "park_dam", count: 2 },
        { kind: "attack", where: "E40", count: 1 },
      ],
      readBase,
    ),
    ["attack E40: 0 -> 1"],
  );
  assert.equal(baseCalls, 2);
});

test("timings fold only passing test rows from a smoke receipt", () => {
  const receipt = {
    results: [
      { label: "sketches/core-loop import", ok: true, ms: 20000 },
      { label: "sketches/core-loop res://tests/a_test.gd", ok: true, ms: 1234.4 },
      { label: "sketches/core-loop res://tests/b_test.gd", ok: false, ms: 180000 },
    ],
  };
  assert.deepEqual(timingsFromReceipt(receipt), { "tests/a_test.gd": 1234 });
});

test("timings fold reads fast-lane rows and gate shard rows as well as smoke labels", () => {
  const receipt = {
    results: [
      { test: "tests/c_test.gd", ok: true, ms: 700 },
      { test: "d_test", ok: true, seconds: 63.7 },
      { test: "e_test", ok: false, seconds: 360 },
      { test: "tests/stopped_test.gd", ok: true, ms: 0 },
    ],
  };
  assert.deepEqual(timingsFromReceipt(receipt), {
    "tests/c_test.gd": 700,
    "tests/d_test.gd": 63700,
  });
});

test("a bot-named test with no timings row goes to the bot shards; a test with a row stays in the lane", () => {
  const picked = new Map([
    ["tests/bot_planted_unknown_test.gd", { tier: 1, why: "names" }],
    ["tests/planted_sweep_unknown_test.gd", { tier: 1, why: "names" }],
    ["tests/bot_known_test.gd", { tier: 1, why: "names" }],
    ["tests/known_fast_test.gd", { tier: 1, why: "names" }],
  ]);
  const out = plan({
    picked,
    timings: { "tests/known_fast_test.gd": 2_000, "tests/bot_known_test.gd": 5_000 },
    budgetMs: 600_000,
    width: 2,
  });
  assert.deepEqual(out.bots, [
    "tests/bot_planted_unknown_test.gd",
    "tests/planted_sweep_unknown_test.gd",
  ]);
  assert.deepEqual(
    out.parallel.map((row) => row.test),
    ["tests/bot_known_test.gd", "tests/known_fast_test.gd"],
  );
});

test("a test with no timings row is priced at 180 s", () => {
  assert.equal(DEFAULT_ESTIMATE_MS, 180_000);
  const picked = new Map([["tests/air_planted_unknown_test.gd", { tier: 1, why: "names" }]]);
  const out = plan({ picked, timings: {}, budgetMs: 600_000, width: 2 });
  assert.equal(out.parallel[0].ms, 180_000);
  assert.equal(out.estimateMs, 90_000);
});

test("parseArgs defaults to origin/main and a 15 minute budget", () => {
  assert.deepEqual(parseArgs([]), {
    base: "origin/main",
    budgetS: 900,
    dryRun: false,
    receipt: "fast",
    width: null,
    baseCheck: true,
    batch: true,
    shuffle: false,
    seed: null,
    ciGodotOnly: false,
    shard: null,
    pre: [],
    tests: [],
  });
  assert.deepEqual(parseArgs(["--shuffle", "--seed", "42"]).shuffle, true);
  assert.deepEqual(parseArgs(["--shuffle", "--seed", "42"]).seed, 42);
  assert.deepEqual(parseArgs(["--pre", "#91", "--pre", "67"]).pre, ["91", "67"]);
  assert.throws(() => parseArgs(["--pre", "abc"]));
  assert.equal(parseArgs(["--base", "stage/alpha-w17", "--budget", "600"]).budgetS, 600);
  assert.throws(() => parseArgs(["--budget", "0"]));
  assert.equal(parseArgs(["--ci-godot-only"]).ciGodotOnly, true);
  assert.deepEqual(parseArgs(["--shard", "1/2"]).shard, { index: 1, total: 2 });
  assert.deepEqual(parseArgs(["--shard", "2/2", "--ci-godot-only", "--width", "4"]), {
    base: "origin/main",
    budgetS: 900,
    dryRun: false,
    receipt: "fast",
    width: 4,
    baseCheck: true,
    batch: true,
    shuffle: false,
    seed: null,
    ciGodotOnly: true,
    shard: { index: 2, total: 2 },
    pre: [],
    tests: [],
  });
  assert.throws(() => parseArgs(["--shard"]), /--shard requires/);
  assert.throws(() => parseArgs(["--shard", "abc"]), /INDEX\/TOTAL/);
  assert.throws(() => parseArgs(["--shard", "0/2"]), /out of range/);
  assert.throws(() => parseArgs(["--shard", "3/2"]), /out of range/);
  assert.throws(() => parseArgs(["--width", "0"]), /positive integer/);
  assert.deepEqual(parseArgs(["--test", "a_test", "--test", "b_*"]), {
    base: "origin/main",
    budgetS: 900,
    dryRun: false,
    receipt: "fast",
    width: null,
    baseCheck: false,
    batch: true,
    shuffle: false,
    seed: null,
    ciGodotOnly: false,
    shard: null,
    pre: [],
    tests: ["a_test", "b_*"],
  });
  assert.equal(parseArgs(["--test", "a_test", "--base-check"]).baseCheck, true);
  assert.equal(parseArgs(["--base-check", "--test", "a_test"]).baseCheck, true);
  assert.throws(() => parseArgs(["--test"]), /--test requires/);
});

test("import: an engine crash or a script error is tried again, up to three tries, and only the last try decides", async () => {
  assert.equal(IMPORT_TRIES, 3);
  const runner = (rows) => {
    const calls = [];
    const left = [...rows];
    return {
      calls,
      run: (job) => (calls.push(job.label), { label: job.label, ok: false, ...left.shift() }),
    };
  };
  const said = [];
  const crashed = runner([{ exit: null, signal: "SIGSEGV" }, { exit: 134 }, { exit: 0 }]);
  const third = await importWithRetry("core-loop", ["--headless"], crashed.run, (line) =>
    said.push(line),
  );
  assert.equal(third.ok, true);
  assert.deepEqual(crashed.calls, [
    "core-loop import",
    "core-loop import (try 2)",
    "core-loop import (try 3)",
  ]);
  assert.deepEqual(
    third.tries.map((row) => row.outcome),
    ["engine crash", "engine crash", "ok"],
  );
  assert.equal(
    third.results.length,
    1,
    "a crash that a retry cleared is not a failed row of the run",
  );
  assert.equal(third.results[0].exit, 0);
  assert.deepEqual(said, [
    "core-loop import try 1 of 3: engine crash (exit=SIGSEGV); trying again",
    "core-loop import try 2 of 3: engine crash (exit=134); trying again",
  ]);
  const dead = await importWithRetry(
    "core-loop",
    ["--headless"],
    () => ({ exit: 139, ok: false }),
    () => {},
  );
  assert.equal(dead.ok, false);
  assert.equal(dead.results.length, 3);
  const healed = runner([
    { exit: 0, scriptErrors: 12 },
    { exit: 0, scriptErrors: 0 },
  ]);
  assert.equal((await importWithRetry("core-loop", ["--headless"], healed.run, () => {})).ok, true);
  assert.equal(healed.calls.length, 2);
  const broken = await importWithRetry(
    "core-loop",
    ["--headless"],
    () => ({ exit: 0, scriptErrors: 1, ok: false }),
    () => {},
  );
  assert.equal(broken.ok, false);
  assert.deepEqual(
    broken.tries.map((row) => row.outcome),
    ["script errors", "script errors", "script errors"],
  );
  assert.equal(importTry({ exit: null, signal: "SIGTERM" }), "failed");
  assert.equal(importTry({ exit: 1 }), "failed");
  const clean = await importWithRetry(
    "core-loop",
    ["--headless"],
    () => ({ exit: 0, ok: false }),
    () => {},
  );
  assert.equal(
    clean.results.length,
    1,
    "other error lines on a clean exit do not ask for another import",
  );
  assert.equal(
    scriptErrorCount(
      "ok\nSCRIPT ERROR: Parse Error\n   at: x\nnote: SCRIPT ERROR mid-line\nSCRIPT ERROR: again\n",
    ),
    2,
  );
});

test("the lane pool never runs more tasks than its width, and queued tasks still run", async () => {
  const inLane = lanePool(2);
  let live = 0;
  let peak = 0;
  const task = (ms) =>
    inLane(async () => {
      live++;
      peak = Math.max(peak, live);
      await new Promise((resolve) => setTimeout(resolve, ms));
      live--;
      return ms;
    });
  const results = await Promise.all([task(20), task(5), task(5), task(1), task(1)]);
  assert.deepEqual(results, [20, 5, 5, 1, 1]);
  assert.equal(peak, 2);
});

test("a throwing task frees its lane", async () => {
  const inLane = lanePool(1);
  await assert.rejects(
    inLane(async () => {
      throw new Error("boom");
    }),
  );
  assert.equal(await inLane(async () => "next"), "next");
});

test("only a clean base verdict is cached, never a timeout or a kill", () => {
  assert.equal(cacheableBaseRun({ exit: 0, killed: false, timedOut: false }), true);
  assert.equal(cacheableBaseRun({ exit: 1, killed: false, timedOut: false }), true);
  assert.equal(cacheableBaseRun({ exit: null, killed: false, timedOut: true }), false);
  assert.equal(cacheableBaseRun({ exit: null, killed: true, timedOut: false }), false);
  assert.equal(cacheableBaseRun({ exit: null, killed: false, timedOut: false }), false);
});

test("a base timeout counts only against a head that also timed out; a lane stop never counts", () => {
  const red = { ok: false, exit: 1, killed: false, timedOut: false };
  const slow = { ok: false, exit: null, killed: false, timedOut: true };
  const stopped = { ok: false, exit: null, killed: true, timedOut: false };
  assert.equal(usableBaseRun(red, red), red);
  assert.equal(usableBaseRun(red, slow), null);
  assert.equal(usableBaseRun(slow, slow), slow);
  assert.equal(usableBaseRun(red, stopped), null);
  assert.equal(usableBaseRun(red, null), null);
  const outsideKill = { ok: false, exit: null, killed: false, timedOut: false };
  assert.equal(usableBaseRun(red, outsideKill), null);
  assert.equal(usableBaseRun(slow, outsideKill), outsideKill);
});

test("a base that dies by the same non-SIGKILL signal as the head keeps its verdict", () => {
  const crash = (signal, checks = [], passes = 172) => ({
    ok: false,
    exit: null,
    signal,
    killed: false,
    timedOut: false,
    checks,
    passes,
  });
  const head = crash("SIGABRT");
  const base = crash("SIGABRT");
  assert.equal(usableBaseRun(head, base), base);
  assert.equal(
    classifyFailure({
      rerunOk: false,
      baseOk: false,
      headChecks: head.checks,
      baseChecks: base.checks,
    }).kind,
    "base-red",
  );
  assert.equal(cacheableBaseRun(base), false);
  const pass = { ok: true, exit: 0, signal: null, killed: false, timedOut: false, checks: [] };
  const kept = usableBaseRun(head, pass);
  assert.equal(kept, pass);
  assert.equal(
    classifyFailure({ rerunOk: false, baseOk: kept.ok, headChecks: head.checks, baseChecks: [] })
      .kind,
    "pr-red",
  );
  assert.equal(usableBaseRun(crash("SIGKILL"), crash("SIGKILL")), null);
  assert.equal(usableBaseRun(head, crash("SIGKILL")), null);
  assert.equal(usableBaseRun(head, crash("SIGSEGV")), null);
  const headChecks = crash("SIGABRT", ["a", "b"]);
  const baseChecks = crash("SIGABRT", ["a"]);
  assert.equal(usableBaseRun(headChecks, baseChecks), null);
  const early = crash("SIGABRT", [], 60);
  const dropped = usableBaseRun(early, base);
  assert.equal(dropped, null);
  assert.equal(
    classifyFailure({ rerunOk: false, baseOk: dropped ? dropped.ok : null }).kind,
    "pr-red",
  );
});

test("a single base red is not trusted from the cache; a second agreeing run confirms it", () => {
  const first = settleBaseEntry(undefined, { ok: false, checks: ["a", "b"] });
  assert.equal(trustedBaseEntry(first), false);
  assert.equal(trustedBaseEntry(settleBaseEntry(first, { ok: false, checks: ["a", "b"] })), true);
  assert.equal(trustedBaseEntry(settleBaseEntry(first, { ok: false, checks: ["a"] })), false);
  assert.equal(
    trustedBaseEntry(
      settleBaseEntry(settleBaseEntry(undefined, { ok: false, checks: [] }), {
        ok: false,
        checks: [],
      }),
    ),
    false,
  );
  assert.equal(trustedBaseEntry({ ok: true, checks: [] }), true);
});

test("a cached base red expires when a fresh base run passes", () => {
  const flaky = settleBaseEntry(undefined, { ok: false, checks: ["a"] });
  const after = settleBaseEntry(flaky, { ok: true, checks: [] });
  assert.deepEqual(after, { ok: true, checks: [] });
  const confirmed = settleBaseEntry(flaky, { ok: false, checks: ["a"] });
  assert.equal(
    trustedBaseEntry(settleBaseEntry(confirmed, { ok: true, checks: [] })) &&
      settleBaseEntry(confirmed, { ok: true, checks: [] }).ok,
    true,
  );
});

test("planted head red: a cached base red never hides a head-only red", () => {
  const cached = settleBaseEntry(undefined, { ok: false, checks: ["a"] });
  assert.equal(trustedBaseEntry(cached), false, "single-run red is rerun, not reused");
  const confirmed = settleBaseEntry(cached, { ok: false, checks: ["a"] });
  const grew = classifyFailure({
    rerunOk: false,
    baseOk: false,
    headChecks: ["a", "x"],
    baseChecks: confirmed.checks,
    baseCached: true,
  });
  assert.equal(grew.kind, "pr-red");
  assert.deepEqual(grew.newChecks, ["x"]);
  assert.equal(
    classifyFailure({
      rerunOk: false,
      baseOk: false,
      headChecks: [],
      baseChecks: confirmed.checks,
      baseCached: true,
    }).kind,
    "pr-red",
  );
  assert.equal(
    classifyFailure({
      rerunOk: false,
      baseOk: false,
      headChecks: [],
      baseChecks: [],
      baseCached: false,
    }).kind,
    "base-red",
  );
});

test("a fast-lane quarantine receipt entry carries owner, reason, deadline and the run's result", () => {
  const entry = {
    test: "a_test",
    owner: "Systems",
    reason: "why",
    added: "2026-10-22",
    deadline: "2026-10-29",
  };
  assert.deepEqual(
    quarantineRecord(entry, { ok: false, exit: null, signal: "SIGABRT", failing: 0 }),
    {
      test: "a_test",
      owner: "Systems",
      reason: "why",
      deadline: "2026-10-29",
      result: "red",
      exit: null,
      signal: "SIGABRT",
      failing_checks: 0,
    },
  );
});

test("a changed test also picks the tests that extend it", () => {
  const index = files({
    "tests/kest_kit_test.gd": "extends SceneTree\n",
    "tests/kest_set_piece_test.gd": 'extends "res://tests/kest_kit_test.gd"\n',
    "tests/other_test.gd": "extends SceneTree\n",
  });
  const { picked } = selectTests(index, ["tests/kest_kit_test.gd"]);
  assert.equal(picked.get("tests/kest_kit_test.gd").why, "changed");
  assert.equal(
    picked.get("tests/kest_set_piece_test.gd").why,
    "reaches the changed test tests/kest_kit_test.gd",
  );
  assert.equal(picked.has("tests/other_test.gd"), false);
});

test("a changed test picks a test two steps away, and a loop of references ends", () => {
  const index = files({
    "tests/dress_material_test.gd":
      'extends SceneTree\nconst LOOP := preload("res://tests/dress_wog_fallback_test.gd")\n',
    "tests/dress_wog_test.gd": 'extends "res://tests/dress_material_test.gd"\n',
    "tests/dress_wog_fallback_test.gd": 'extends "res://tests/dress_wog_test.gd"\n',
    "tests/other_test.gd": "extends SceneTree\n",
  });
  const { picked } = selectTests(index, ["tests/dress_material_test.gd"]);
  assert.deepEqual([...picked.keys()].filter((name) => name.includes("dress")).sort(), [
    "tests/dress_material_test.gd",
    "tests/dress_wog_fallback_test.gd",
    "tests/dress_wog_test.gd",
  ]);
  assert.equal(picked.get("tests/dress_material_test.gd").why, "changed");
  assert.equal(picked.has("tests/other_test.gd"), false);
});

test("a red run's log keeps a short output whole and names how the run ended", () => {
  const output =
    "Godot Engine v4.7.2\nFAIL: the rescue cue plays\nhandle_crash: Program crashed with signal 6\n";
  const text = failedRunLog({
    test: "tests/audio_rescue_test.gd",
    where: "head",
    attempt: 1,
    head: "abc123",
    exit: null,
    signal: "SIGABRT",
    timedOut: false,
    ms: 4210,
    reason: "exit null",
    output,
  });
  assert.match(
    text,
    /^test: tests\/audio_rescue_test\.gd\nran on: the head \(abc123\), run 1 there\nexit: none, signal SIGABRT\nseconds: 4\.2\nreason: exit null\n--- stdout and stderr ---\n/,
  );
  assert.ok(text.endsWith("--- stdout and stderr ---\n" + output));
  const base = failedRunLog({
    test: "tests/a_test.gd",
    where: "base",
    attempt: 2,
    head: "def456",
    exit: 1,
    signal: null,
    timedOut: true,
    ms: 0,
    reason: "timed out",
    output: "",
  });
  assert.match(
    base,
    /ran on: the merge base \(def456\), run 2 there\nexit: 1, stopped at its time limit\n/,
  );
});

test("a long log keeps its first and last lines and says how many it cut", () => {
  const lines = Array.from(
    { length: LOG_HEAD_LINES + LOG_TAIL_LINES + 50 },
    (_, index) => `line ${index + 1}`,
  );
  const kept = cappedLog(lines.join("\n") + "\n").split("\n");
  assert.equal(kept.length, LOG_HEAD_LINES + LOG_TAIL_LINES + 1);
  assert.equal(kept[0], "line 1");
  assert.equal(kept[LOG_HEAD_LINES - 1], `line ${LOG_HEAD_LINES}`);
  assert.equal(
    kept[LOG_HEAD_LINES],
    `[sketch:fast cut 50 lines here; ${lines.length} lines printed]`,
  );
  assert.equal(kept[LOG_HEAD_LINES + 1], `line ${LOG_HEAD_LINES + 51}`);
  assert.equal(kept.at(-1), `line ${lines.length}`);
  assert.ok(LOG_TAIL_LINES >= 200, "the last 200 lines of a red run are always kept");
  const exact = Array.from(
    { length: LOG_HEAD_LINES + LOG_TAIL_LINES },
    (_, index) => `line ${index + 1}`,
  ).join("\n");
  assert.equal(cappedLog(exact), exact);
  assert.equal(cappedLog(""), "");
  assert.equal(cappedLog("a\nb\nc\nd", 1, 0), "a\n[sketch:fast cut 3 lines here; 4 lines printed]");
});

test("each red run of a test gets its own log file beside the receipt", () => {
  assert.equal(
    failedRunLogName("tests/audio_rescue_test.gd", "head", 1),
    "audio_rescue_test.head-1.log",
  );
  assert.equal(
    failedRunLogName("tests/audio_rescue_test.gd", "head", 2),
    "audio_rescue_test.head-2.log",
  );
  assert.equal(
    failedRunLogName("tests/audio_rescue_test.gd", "base", 1),
    "audio_rescue_test.base-1.log",
  );
  assert.equal(
    failedRunLogName("tests/trees/child_test.gd", "head", 1),
    "trees__child_test.head-1.log",
  );
  assert.equal(
    receiptBaseName("fast", "0123456789abcdef0123", "2026-11-10T03:20:11.123Z"),
    "fast-0123456789ab-2026-11-10T03-20-11-123Z",
  );
});

test("a crash signal is named as a crash, and only a plain kill points at the memory limit", () => {
  assert.match(signalReason("SIGABRT"), /^ended on SIGABRT before its time limit \(a crash/);
  assert.match(signalReason("SIGSEGV"), /^ended on SIGSEGV /);
  assert.match(signalReason("SIGKILL"), /memory limit/);
  assert.match(signalReason(null), /memory limit/);
});

test("the default width is one lane per idle core locally and full cpu count in CI, between 2 and 16", () => {
  assert.equal(defaultWidth(4, 0.1, {}), 4);
  assert.equal(defaultWidth(4, 1.6, {}), 2);
  assert.equal(defaultWidth(4, 0, {}), 4);
  assert.equal(defaultWidth(18, 2, {}), 16);
  assert.equal(defaultWidth(32, 30, {}), 2);
  assert.equal(defaultWidth(32, 4, {}), 16);
  assert.equal(defaultWidth(2, 0, {}), 2);
  assert.equal(defaultWidth(4, 3.8, { CI: "true" }), 4);
  assert.equal(defaultWidth(4, 3.8, { GITHUB_ACTIONS: "true" }), 4);
  assert.equal(defaultWidth(8, 6.0, { CI: "true" }), 8);
  assert.equal(defaultWidth(32, 30, { CI: "true" }), 16);
  assert.equal(defaultWidth(1, 0, { GITHUB_ACTIONS: "true" }), 2);
});

test("plan orders parallel tier 0 and tier > 0 longest-first (LPT) with deterministic tie-break while keeping cheapest-first budget selection", () => {
  const picked = new Map([
    ["tests/t0_short_test.gd", { tier: 0, why: "always" }],
    ["tests/t0_long_test.gd", { tier: 0, why: "changed" }],
    ["tests/t0_tie_b_test.gd", { tier: 0, why: "always" }],
    ["tests/t0_tie_a_test.gd", { tier: 0, why: "always" }],
    ["tests/t1_short_test.gd", { tier: 1, why: "names" }],
    ["tests/t1_long_test.gd", { tier: 1, why: "names" }],
    ["tests/t1_over_budget_test.gd", { tier: 1, why: "names" }],
  ]);
  const timings = {
    "tests/t0_short_test.gd": 1_000,
    "tests/t0_long_test.gd": 20_000,
    "tests/t0_tie_b_test.gd": 5_000,
    "tests/t0_tie_a_test.gd": 5_000,
    "tests/t1_short_test.gd": 3_000,
    "tests/t1_long_test.gd": 15_000,
    "tests/t1_over_budget_test.gd": 50_000,
  };
  const out = plan({ picked, timings, budgetMs: 50_000, width: 1 });
  assert.deepEqual(
    out.parallel.map((r) => r.test),
    [
      "tests/t0_long_test.gd",
      "tests/t0_tie_a_test.gd",
      "tests/t0_tie_b_test.gd",
      "tests/t0_short_test.gd",
      "tests/t1_long_test.gd",
      "tests/t1_short_test.gd",
    ],
  );
  assert.deepEqual(
    out.deferred.map((r) => r.test),
    ["tests/t1_over_budget_test.gd"],
  );
});

test("runBootTask overlaps with parallel tests in lanePool and stops queued work cleanly on boot failure", async () => {
  const inLane = lanePool(2);
  let live = 0;
  let peak = 0;
  let stopped = false;
  const stages = [];
  const stage = (name, ok, detail) => {
    stages.push({ name, ok, detail });
    return ok;
  };
  const bootPass = runBootTask({
    inLane,
    shouldStop: () => stopped,
    run: async () => {
      live++;
      peak = Math.max(peak, live);
      await new Promise((r) => setTimeout(r, 25));
      live--;
      return { ok: true, killed: false, reason: null };
    },
    onStop: () => {
      stopped = true;
    },
    stage,
  });
  const parallelTest = inLane(async () => {
    live++;
    peak = Math.max(peak, live);
    await new Promise((r) => setTimeout(r, 25));
    live--;
    return "ran";
  });
  const [bootRes, testRes] = await Promise.all([bootPass, parallelTest]);
  assert.equal(bootRes.ok, true);
  assert.equal(testRes, "ran");
  assert.equal(peak, 2, "boot and parallel test must overlap in the lane pool");
  assert.deepEqual(stages, [{ name: "boot", ok: true, detail: { note: "300 frames" } }]);

  const failPool = lanePool(2);
  let failStopped = false;
  let stopCalls = 0;
  let queuedRan = false;
  const failStages = [];
  const failLogs = [];
  const failBoot = runBootTask({
    inLane: failPool,
    shouldStop: () => failStopped,
    run: async () => {
      await new Promise((r) => setTimeout(r, 10));
      return {
        ok: false,
        killed: false,
        reason: "the test exited with code 1",
        output: "SCRIPT ERROR: missing import\n",
      };
    },
    onStop: () => {
      failStopped = true;
      stopCalls++;
    },
    stage: (name, ok, detail) => {
      failStages.push({ name, ok, detail });
      return ok;
    },
    log: (line) => failLogs.push(line),
  });
  const inFlight = failPool(async () => {
    await new Promise((r) => setTimeout(r, 30));
    return "in-flight";
  });
  const queued = failPool(async () => {
    if (failStopped) return "skipped";
    queuedRan = true;
    return "ran";
  });
  const [fb, , q] = await Promise.all([failBoot, inFlight, queued]);
  assert.equal(fb.ok, false);
  assert.equal(stopCalls, 1);
  assert.equal(q, "skipped");
  assert.equal(queuedRan, false);
  assert.deepEqual(failStages, [
    { name: "boot", ok: false, detail: { note: "the test exited with code 1" } },
  ]);
  assert.deepEqual(failLogs, ["SCRIPT ERROR: missing import"]);

  const killStages = [];
  const killedBoot = await runBootTask({
    inLane: lanePool(2),
    shouldStop: () => false,
    run: async () => ({ ok: false, killed: true, reason: "killed" }),
    onStop: () => assert.fail("killed boot should not trigger onStop"),
    stage: (name, ok, detail) => {
      killStages.push({ name, ok, detail });
      return ok;
    },
  });
  assert.deepEqual(killedBoot, { ok: true, killed: true });
  assert.deepEqual(killStages, []);
});

test("a plain SceneTree test batches; a timed, solo or extended one does not", () => {
  assert.equal(batchable("extends SceneTree\n\nfunc _initialize():\n\tquit(0)\n"), true);
  assert.equal(batchable('extends "res://tests/rivet_kit_test.gd"\n'), false);
  assert.equal(batchable("extends SceneTree\nvar t := Time.get_ticks_msec()\n"), false);
  assert.equal(batchable("extends SceneTree\n# the warm cache\n"), false);
  assert.equal(batchable("extends SceneTree\nfunc f():\n\tOS.execute('x', [])\n"), false);
});

test("takeBatch takes consecutive batchable rows within the test and time caps", () => {
  const rows = (list) => list.map(([name, ms, ok = true]) => ({ test: name, ms, ok }));
  const can = (row) => row.ok;
  const q1 = rows([
    ["a", 10_000],
    ["b", 10_000],
    ["c", 10_000, false],
    ["d", 1],
  ]);
  assert.deepEqual(
    takeBatch(q1, can).map((row) => row.test),
    ["a", "b"],
  );
  assert.deepEqual(
    q1.map((row) => row.test),
    ["c", "d"],
  );
  assert.deepEqual(takeBatch(q1, can), []);
  const q2 = rows([
    ["a", 100_000],
    ["b", 30_000],
    ["c", 1],
  ]);
  assert.deepEqual(
    takeBatch(q2, can).map((row) => row.test),
    ["a"],
  );
  const q3 = rows(Array.from({ length: 10 }, (_, i) => [`t${i}`, 1]));
  assert.equal(takeBatch(q3, can).length, 8);
});

test("splitBatch gives each test its own output and names a cut-off test", () => {
  const out = [
    "Godot",
    "BATCH START tests/a.gd",
    "x -> PASS",
    "a: PASS",
    "BATCH END tests/a.gd exit=0 ms=5",
    "BATCH START tests/b.gd",
    "y -> FAIL",
    "crash",
  ].join("\n");
  const split = splitBatch(out, ["tests/a.gd", "tests/b.gd", "tests/c.gd"]);
  assert.deepEqual(split.done, [
    { test: "tests/a.gd", exit: 0, ms: 5, output: "x -> PASS\na: PASS" },
  ]);
  assert.equal(split.cut, "tests/b.gd");
  assert.deepEqual(split.rest, ["tests/c.gd"]);
});

test("nodeTestsForPaths: a music checker or sound designer, its test, its files or the pack table it reads runs the music check tests", () => {
  assert.deepEqual(
    nodeTestsForPaths(["tools/ace/key_check.py", "design-v3/score/check_mix_test.py"]),
    ["scripts/music-checks.test.mjs"],
  );
  assert.deepEqual(nodeTestsForPaths(["tools/ace/package_core_packs.py"]), [
    "scripts/music-checks.test.mjs",
  ]);
  for (const tool of ["package_phase_tracks.py", "recut_real_bars.py", "cut_layers_test.py"])
    assert.deepEqual(
      nodeTestsForPaths([`tools/ace/${tool}`]),
      ["scripts/music-checks.test.mjs"],
      tool,
    );
  assert.deepEqual(
    nodeTestsForPaths([
      "tools/ace/spillway_stingers.py",
      "assets/audio/stingers/2_1/sting_cold_open.wav",
    ]),
    ["scripts/music-checks.test.mjs"],
  );
  assert.deepEqual(nodeTestsForPaths(["tools/ace/package_music.py"]), []);
  for (const file of [
    "tools/ace/package_phase_tracks.py",
    "tools/ace/maker_mark.py",
    "tools/ace/package_mark_test.py",
  ])
    assert.deepEqual(nodeTestsForPaths([file]), ["scripts/music-checks.test.mjs"], file);
});

test("nodeTestsForPaths: a park prop recipe or file faces the far-mesh fault check, other sketch paths do not", () => {
  assert.deepEqual(nodeTestsForPaths(["assets/models/park/props/dam/cable_drum_a_lod2.glb"]), [
    "scripts/budget-audit.test.mjs",
    "scripts/far-faults.test.mjs",
  ]);
  assert.deepEqual(nodeTestsForPaths(["tools/blender/park/props/kit.py", "src/game.gd"]), [
    "scripts/far-faults.test.mjs",
  ]);
  assert.deepEqual(nodeTestsForPaths(["tools/model_audit.py"]), ["scripts/far-faults.test.mjs"]);
  assert.deepEqual(nodeTestsForPaths(["src/core/palette.gd"]), ["scripts/palette-gd.test.mjs"]);
  assert.deepEqual(
    nodeTestsForPaths(["tools/icons/generate_icons.py", "tools/blender/common.py"]),
    ["scripts/palette-gd.test.mjs"],
  );
  assert.deepEqual(
    nodeTestsForPaths(["src/world/park/park_dam.json", "assets/models/world_one/ambush_altar.glb"]),
    ["scripts/budget-audit.test.mjs"],
  );
  assert.deepEqual(nodeTestsForPaths(["src/world/park/park_dam.json", "src/game.gd"]), []);
});

test("removedChecks names the labels a changed test no longer checks", () => {
  const base = [
    '\t_check("the route climbs the kicker", climbs, str(points))',
    '\tT.eq("ends at gate level", end_y, gate_y)',
    '\t# _check("old", false, "")',
  ].join("\n");
  const head = [
    '\t_check("the route gains the grade rise", rise >= 2.0, str(rise))',
    '\tT.eq("ends at gate level", end_y, gate_y)',
    '\t_check(LABELS[0], ok, "")',
  ].join("\n");
  assert.deepEqual([...checkLabels(base)].sort(), [
    "ends at gate level",
    "the route climbs the kicker",
  ]);
  assert.deepEqual(removedChecks(base, head), ["the route climbs the kicker"]);
  assert.deepEqual(removedChecks(base, base), []);
});

test("checkLabels reads the _report form most tests use", () => {
  assert.deepEqual(
    [
      ...checkLabels('\t_report("layers stack in order", ok, detail)\n\tt.eq("count", a, b)\n'),
    ].sort(),
    ["count", "layers stack in order"],
  );
});

test("checkLabels reads a check helper with a longer name", () => {
  assert.deepEqual(
    [...checkLabels('\t_check_near("lip height", a, b, 0.1)\n\tt.eq_vec("aim", a, b)\n')].sort(),
    ["aim", "lip height"],
  );
});

test("checksRemoved compares a renamed test with its old path and a deleted one with nothing", () => {
  const snapshots = {
    "base:sketches/core-loop/tests/a_test.gd": 't.eq("one", 1, 1)\nt.eq("two", 2, 2)\n',
    "head:sketches/core-loop/tests/b_test.gd": 't.eq("one", 1, 1)\n',
    "base:sketches/core-loop/tests/gone_test.gd": 't.eq("three", 3, 3)\n',
    "head:sketches/core-loop/tests/new_test.gd": 't.eq("four", 4, 4)\n',
  };
  const show = (ref, file) => snapshots[`${ref}:${file}`] ?? null;
  const lines = [
    "R090\tsketches/core-loop/tests/a_test.gd\tsketches/core-loop/tests/b_test.gd",
    "D\tsketches/core-loop/tests/gone_test.gd",
    "A\tsketches/core-loop/tests/new_test.gd",
    "M\tscripts/x.mjs",
    "",
  ];
  assert.deepEqual(checksRemoved(lines, show, "base", "head"), [
    { test: "b_test.gd", labels: ["two"] },
    { test: "gone_test.gd", labels: ["three"] },
  ]);
});

test("takeBatchPacked preserves full warm batches under --shuffle without starving solo rows", () => {
  const rows = [
    ...Array.from({ length: 16 }, (_, i) => ({ test: `b${i}`, ms: 2000, ok: true })),
    ...Array.from({ length: 8 }, (_, i) => ({ test: `n${i}`, ms: 2000, ok: false })),
  ];
  const shuffled = shuffleFiles(rows, 42);
  const expectedBatchOrder = shuffled.filter((r) => r.ok).map((r) => r.test);
  const queue = [...shuffled];
  const batches = [];
  const solos = [];
  while (queue.length > 0) {
    const batch = takeBatchPacked(queue, (r) => r.ok);
    if (batch.length > 1) batches.push(batch.map((r) => r.test));
    else solos.push((batch[0] ?? queue.shift()).test);
  }
  assert.equal(batches.length, 2, "16 shuffled batchable tests pack into 2 full 8-test batches");
  assert.deepEqual(batches.flat(), expectedBatchOrder, "relative shuffled order is preserved");
  assert.equal(solos.length, 8, "all 8 non-batchable tests still run alone");
});

test("a fresh merge-base import exposes a head failure hidden in the old verdict cache", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "fast-clean-base-"));
  try {
    const sketch = path.join(dir, "sketches/core-loop");
    const testRel = "tests/isolated_test.gd";
    mkdirSync(path.join(sketch, "tests"), { recursive: true });
    writeFileSync(path.join(sketch, testRel), "extends SceneTree\n");
    const git = (...args) => execFileSync("git", args, { cwd: dir, encoding: "utf8" }).trim();
    git("init", "-q");
    git("add", "sketches");
    git(
      "-c",
      "user.name=test",
      "-c",
      "user.email=test@example.invalid",
      "commit",
      "-qm",
      "base",
      "--no-gpg-sign",
    );
    const tree = git("rev-parse", "HEAD^{tree}");
    symlinkSync(new URL(".", import.meta.url), path.join(dir, "scripts"), "dir");

    const fake = path.join(dir, "godot.mjs");
    writeFileSync(
      fake,
      `#!${process.execPath}
import { existsSync, mkdirSync, writeFileSync } from "node:fs";
const cache = process.argv[process.argv.indexOf("--path") + 1] + "/.godot";
if (process.argv.includes("--import")) {
  mkdirSync(cache, { recursive: true });
  writeFileSync(cache + "/imported", "");
  process.exit(0);
}
const bad = existsSync(cache + "/head-only") || !existsSync(cache + "/imported");
console.log("[isolated] -> " + (bad ? "FAIL" : "PASS"));
console.log("isolated_test: " + (bad ? "FAIL" : "PASS") + " (1 checks)");
process.exit(bad ? 1 : 0);
`,
      { mode: 0o755 },
    );
    mkdirSync(path.join(sketch, ".godot"));
    writeFileSync(path.join(sketch, ".godot/head-only"), "");
    const { size, mtimeMs } = statSync(fake);
    const binary = `${fake} ${size} ${mtimeMs}`;
    const tests = { [testRel]: { ok: false, confirmed: true, checks: ["isolated"] } };
    const cache = path.join(dir, ".git/sketch-fast");
    mkdirSync(cache);
    writeFileSync(
      path.join(cache, `base-runs-${tree.slice(0, 12)}.json`),
      JSON.stringify({ binary, tree, tests }),
    );

    for (const expected of [/running .* on the merge base/, /cached \(green\)/]) {
      const run = spawnSync(
        process.execPath,
        [
          "--preserve-symlinks",
          "--preserve-symlinks-main",
          "scripts/sketch-fast.mjs",
          "--base",
          "HEAD",
          "--test",
          testRel,
          "--base-check",
        ],
        {
          cwd: dir,
          encoding: "utf8",
          timeout: 20_000,
          env: {
            ...process.env,
            GODOT_BIN: fake,
            SCRAPKEEP_LOCK_DIR: dir,
            SCRAPKEEP_QUIET_DIR: dir,
            TMPDIR: dir,
          },
        },
      );
      assert.equal(run.status, 1, run.stdout + run.stderr);
      assert.match(run.stdout, expected);
      assert.match(run.stdout, /isolated_test.gd: pr-red/);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("resolveNamedTests strips prefixes/suffixes, matches globs, and plan allowBots keeps bot/solo tests direct", () => {
  assert.equal(
    normalizeTestPattern("res://sketches/core-loop/tests/bot_isle_stage5_test.gd"),
    "bot_isle_stage5_test",
  );
  assert.equal(
    normalizeTestPattern("sketches/core-loop/tests/unit_suite_test.gd"),
    "unit_suite_test",
  );
  assert.equal(normalizeTestPattern("tests/park_*_test.gd"), "park_*_test");

  const allTests = [
    "tests/bot_isle_stage5_test.gd",
    "tests/park_park_dam_test.gd",
    "tests/unit_suite_test.gd",
  ];
  assert.deepEqual(
    resolveNamedTests(allTests, [
      "res://tests/unit_suite_test.gd",
      "sketches/core-loop/tests/bot_*",
    ]),
    ["tests/bot_isle_stage5_test.gd", "tests/unit_suite_test.gd"],
  );
  assert.deepEqual(resolveNamedTests(allTests, ["nonexistent_*"]), []);

  const picked = new Map([
    ["tests/bot_isle_stage5_test.gd", { tier: 0, why: "named (--test)" }],
    ["tests/unit_suite_test.gd", { tier: 0, why: "named (--test)" }],
  ]);
  const out = plan({
    picked,
    timings: {},
    budgetMs: Infinity,
    width: 4,
    solo: (name) => name.includes("bot_"),
    bots: () => false,
    allowBots: true,
  });
  assert.deepEqual(out.bots, []);
  assert.deepEqual(out.deferred, []);
  assert.deepEqual(
    out.parallel.map((r) => r.test),
    ["tests/unit_suite_test.gd"],
  );
  assert.deepEqual(
    out.solo.map((r) => r.test),
    ["tests/bot_isle_stage5_test.gd"],
  );
});

test("PATH_RULES park matches run at tier 0 and are never deferred under tight tier-1 budget", () => {
  const index = files({
    "assets/park/park_dam/bake.json": "",
    "tests/unit_suite_test.gd": "",
    "tests/park_props_test.gd": "",
    "tests/park_park_dam_test.gd": "",
    "tests/unrelated_slow_test.gd": "",
  });
  const { picked } = selectTests(index, ["assets/park/park_dam/bake.json"]);
  assert.equal(picked.get("tests/park_props_test.gd")?.tier, 0);
  assert.equal(picked.get("tests/park_park_dam_test.gd")?.tier, 0);
  picked.set("tests/unrelated_slow_test.gd", { tier: 1, why: "names" });
  const out = plan({
    picked,
    timings: {
      "tests/unit_suite_test.gd": 5000,
      "tests/park_props_test.gd": 15000,
      "tests/park_park_dam_test.gd": 5000,
      "tests/unrelated_slow_test.gd": 100000,
    },
    budgetMs: 25000,
    width: 1,
    solo: () => false,
    bots: () => false,
  });
  assert.deepEqual(
    out.deferred.map((r) => r.test),
    ["tests/unrelated_slow_test.gd"],
  );
  assert.ok(out.parallel.some((r) => r.test === "tests/park_props_test.gd"));
  assert.ok(out.parallel.some((r) => r.test === "tests/park_park_dam_test.gd"));
});

test("shardLanePlan partitions parallel and solo tests disjointly, balances estimated duration, and preserves LPT tier order", () => {
  const picked = new Map([
    ["tests/p_tier0_big_test.gd", { tier: 0, why: "changed" }],
    ["tests/p_tier0_small_test.gd", { tier: 0, why: "always" }],
    ["tests/p_59s_test.gd", { tier: 1, why: "names" }],
    ["tests/p_40s_test.gd", { tier: 1, why: "names" }],
    ["tests/p_25s_test.gd", { tier: 1, why: "names" }],
    ["tests/p_20s_a_test.gd", { tier: 1, why: "names" }],
    ["tests/p_20s_b_test.gd", { tier: 1, why: "names" }],
    ["tests/p_10s_test.gd", { tier: 2, why: "through" }],
    ["tests/p_5s_test.gd", { tier: 2, why: "through" }],
    ["tests/solo_90s_test.gd", { tier: 1, why: "names" }],
    ["tests/solo_60s_test.gd", { tier: 1, why: "names" }],
    ["tests/solo_40s_test.gd", { tier: 1, why: "names" }],
    ["tests/solo_20s_test.gd", { tier: 1, why: "names" }],
  ]);
  const timings = {
    "tests/p_tier0_big_test.gd": 30_000,
    "tests/p_tier0_small_test.gd": 3_000,
    "tests/p_59s_test.gd": 59_000,
    "tests/p_40s_test.gd": 40_000,
    "tests/p_25s_test.gd": 25_000,
    "tests/p_20s_a_test.gd": 20_000,
    "tests/p_20s_b_test.gd": 20_000,
    "tests/p_10s_test.gd": 10_000,
    "tests/p_5s_test.gd": 5_000,
    "tests/solo_90s_test.gd": 90_000,
    "tests/solo_60s_test.gd": 60_000,
    "tests/solo_40s_test.gd": 40_000,
    "tests/solo_20s_test.gd": 20_000,
  };
  const base = plan({
    picked,
    timings,
    budgetMs: 600_000,
    width: 4,
    solo: (t) => t.includes("solo_"),
  });

  const single = shardLanePlan(base, { index: 1, total: 1 }, 4);
  assert.deepEqual(
    single.parallel.map((r) => r.test),
    base.parallel.map((r) => r.test),
  );
  assert.deepEqual(
    single.solo.map((r) => r.test),
    base.solo.map((r) => r.test),
  );

  for (const total of [2, 3, 4]) {
    const shards = Array.from({ length: total }, (_, i) =>
      shardLanePlan(base, { index: i + 1, total }, 4),
    );
    const seenParallel = new Set();
    const seenSolo = new Set();
    for (const s of shards) {
      for (const row of s.parallel) {
        assert.equal(seenParallel.has(row.test), false, `duplicate parallel ${row.test}`);
        seenParallel.add(row.test);
      }
      for (const row of s.solo) {
        assert.equal(seenSolo.has(row.test), false, `duplicate solo ${row.test}`);
        seenSolo.add(row.test);
      }
      let seenNonZero = false;
      for (const row of s.parallel) {
        if (row.tier === 0) assert.equal(seenNonZero, false);
        else seenNonZero = true;
      }
    }
    assert.deepEqual(
      [...seenParallel].sort(),
      base.parallel.map((r) => r.test).sort(),
      `union of ${total} parallel shards must equal original`,
    );
    assert.deepEqual(
      [...seenSolo].sort(),
      base.solo.map((r) => r.test).sort(),
      `union of ${total} solo shards must equal original`,
    );
  }

  const s1 = shardLanePlan(base, { index: 1, total: 2 }, 4);
  const s2 = shardLanePlan(base, { index: 2, total: 2 }, 4);
  const [c1, c2] = [s1, s2].map((s, i) => shardCostMs({ ...s, index: i + 1 }, (r) => r.ms));
  assert.ok(Math.abs(c1 - c2) <= 10_000, `shard costs ${c1} vs ${c2}`);
  assert.deepEqual(
    shardLanePlan(base, { index: 1, total: 2 }, 4).parallel.map((r) => r.test),
    s1.parallel.map((r) => r.test),
  );
});

const shardAll = (base, total, ciTimings, widthOf = () => 4) =>
  Array.from({ length: total }, (_, i) =>
    shardLanePlan(base, { index: i + 1, total }, widthOf(i + 1), ciTimings),
  );

function realisticLane() {
  const picked = new Map();
  const timings = {};
  const ciTimings = {};
  for (let i = 0; i < 90; i++) {
    const solo = i % 8 === 3;
    const name = `tests/${solo ? "solo" : "p"}_${String(i).padStart(2, "0")}_test.gd`;
    picked.set(name, { tier: i % 3 === 0 ? 0 : 1 + (i % 2), why: "names" });
    if (i % 4 !== 0) timings[name] = 200 + ((i * 7919) % 61) * 1_000;
    if (i % 5 !== 0) ciTimings[name] = 100 + ((i * 6151) % 97) * 1_000;
  }
  const lane = (rowTimings) =>
    plan({
      picked,
      timings: rowTimings,
      budgetMs: 900_000,
      width: 4,
      solo: (t) => t.includes("solo_"),
    });
  return { base: lane(timings), ciTimings, lane };
}

function partitionFaults(base, shards) {
  const faults = [];
  for (const lane of ["parallel", "solo"]) {
    const runs = new Map(base[lane].map((row) => [row.test, 0]));
    for (const shard of shards)
      for (const { test: name } of shard[lane]) runs.set(name, (runs.get(name) ?? NaN) + 1);
    for (const [name, count] of runs) if (count !== 1) faults.push(`${lane} ${name}: ${count}`);
  }
  return faults;
}

test("the shards together run every kept test exactly once, for 1 to 8 shards, with and without CI timings", () => {
  const { base, ciTimings } = realisticLane();
  assert.ok(base.parallel.length > 40 && base.solo.length > 5 && base.deferred.length > 0);
  for (const timings of [{}, ciTimings]) {
    for (let total = 1; total <= 8; total++) {
      const shards = shardAll(base, total, timings);
      assert.deepEqual(partitionFaults(base, shards), [], `${total} shards`);
      assert.deepEqual(
        partitionFaults(
          base,
          shardAll(base, total, timings, (index) => 2 ** index),
        ),
        [],
        `${total} shards on machines of different widths`,
      );
      const reversed = {
        ...base,
        parallel: [...base.parallel].reverse(),
        solo: [...base.solo].reverse(),
      };
      const names = (shard) => [...shard.parallel, ...shard.solo].map((row) => row.test).sort();
      assert.deepEqual(shardAll(reversed, total, timings).map(names), shards.map(names));
    }
  }

  const shards = shardAll(base, 4, ciTimings);
  const lost = shards.map((shard, i) =>
    i === 2 ? { ...shard, solo: shard.solo.slice(1) } : shard,
  );
  assert.deepEqual(partitionFaults(base, lost), [`solo ${shards[2].solo[0].test}: 0`]);
  const twice = [...shards.slice(1), shards[1]];
  assert.ok(partitionFaults(base, twice).some((fault) => fault.endsWith(": 2")));
  const disagreeing = [...shards.slice(0, 3), shardAll(base, 4, {})[3]];
  assert.notDeepEqual(partitionFaults(base, disagreeing), []);
});

test("CI timings steer only the shard a test goes to, never its row, the deferred list or the bots", () => {
  const { base, ciTimings, lane } = realisticLane();
  const before = structuredClone(base);
  const shards = shardAll(base, 4, ciTimings);
  assert.deepEqual(base, before);
  const rows = new Map([...base.parallel, ...base.solo].map((row) => [row.test, row]));
  for (const shard of shards) {
    assert.deepEqual(shard.deferred, base.deferred);
    assert.deepEqual(shard.bots, base.bots);
    for (const row of [...shard.parallel, ...shard.solo]) assert.deepEqual(row, rows.get(row.test));
  }
  const firstShard = (all) => all[0].parallel.map((row) => row.test);
  assert.notDeepEqual(firstShard(shards), firstShard(shardAll(base, 4, {})));
  assert.notDeepEqual(lane(ciTimings).deferred, base.deferred);

  const broken = Object.fromEntries(Object.keys(ciTimings).map((name) => [name, "slow"]));
  assert.deepEqual(shardAll(base, 4, broken), shardAll(base, 4, {}));
});

test("shards count solo time, lane time and the boot check together, so a lopsided list comes out even", () => {
  const picked = new Map();
  const timings = {};
  const add = (name, seconds) => {
    picked.set(`tests/${name}_test.gd`, { tier: 0, why: "changed" });
    timings[`tests/${name}_test.gd`] = seconds * 1_000;
  };
  add("solo_long", 120);
  add("solo_short", 20);
  add("p_long", 110);
  for (let i = 0; i < 12; i++) add(`p_${i}`, 40 - i);
  const base = plan({
    picked,
    timings,
    budgetMs: 1,
    width: 4,
    solo: (t) => t.includes("solo_"),
  });
  const cost = (shards) =>
    Math.max(...shards.map((shard, i) => shardCostMs({ ...shard, index: i + 1 }, (r) => r.ms)));
  const apart = ["parallel", "solo"].map((lane) =>
    packDurationShards(
      base[lane].map((row) => ({ name: row.test, ms: row.ms })),
      4,
    ),
  );
  const packedApart = Array.from({ length: 4 }, (_, i) => ({
    parallel: base.parallel.filter((row) => apart[0][i].tests.includes(row.test)),
    solo: base.solo.filter((row) => apart[1][i].tests.includes(row.test)),
  }));
  assert.equal(cost(packedApart), 230_000);
  assert.equal(cost(shardAll(base, 4, {})), 120_000);

  const row = (name, ms) => ({ test: name, ms });
  const ms = (r) => r.ms;
  assert.equal(
    shardCostMs({ index: 2, parallel: [row("a", 8_000), row("b", 8_000)], solo: [] }, ms),
    8_000,
  );
  assert.equal(
    shardCostMs({ index: 2, parallel: [], solo: [row("a", 8_000), row("b", 8_000)] }, ms),
    16_000,
  );
  assert.equal(shardCostMs({ index: 1, parallel: [], solo: [] }, ms), BOOT_CHECK_MS);
  assert.equal(shardCostMs({ index: 2, parallel: [], solo: [] }, ms), 0);
});

test("a CI timings file changes neither the kept nor the deferred list of a real dry run", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "fast-ci-timings-"));
  try {
    const real = path.dirname(fileURLToPath(import.meta.url));
    const scripts = path.join(dir, "scripts");
    mkdirSync(path.join(scripts, "ci"), { recursive: true });
    for (const [from, to, own] of [
      [real, scripts, ["ci", "sketch-fast.mjs", "sketch-fast.timings.json"]],
      [path.join(real, "ci"), path.join(scripts, "ci"), ["godot-ci-timings.json"]],
    ])
      for (const name of readdirSync(from))
        if (!own.includes(name)) symlinkSync(path.join(from, name), path.join(to, name));
    const source = readFileSync(path.join(real, "sketch-fast.mjs"), "utf8");
    const laneFile = path.join(scripts, "sketch-fast.mjs");
    writeFileSync(laneFile, source);

    const sketch = path.join(dir, "sketches/core-loop");
    mkdirSync(path.join(sketch, "tests"), { recursive: true });
    mkdirSync(path.join(sketch, "src"));
    const names = Array.from(
      { length: 16 },
      (_, i) => `tests/lane_${String(i).padStart(2, "0")}_test.gd`,
    );
    names.forEach((name, i) =>
      writeFileSync(
        path.join(sketch, name),
        `${i % 4 === 0 ? "# smoke: solo\n" : ""}extends SceneTree\nconst M := preload("res://src/thing.gd")\n`,
      ),
    );
    const tests = Object.fromEntries(names.map((name, i) => [name, (i + 1) * 4_000]));
    writeFileSync(path.join(scripts, "sketch-fast.timings.json"), JSON.stringify({ tests }));
    const git = (...args) =>
      execFileSync(
        "git",
        ["-c", "user.name=test", "-c", "user.email=test@example.invalid", ...args],
        { cwd: dir, encoding: "utf8" },
      ).trim();
    git("init", "-q");
    for (const body of ["extends RefCounted\n", "extends RefCounted\nvar x := 1\n"]) {
      writeFileSync(path.join(sketch, "src/thing.gd"), body);
      git("add", "sketches");
      git("commit", "-qm", "step", "--no-gpg-sign");
    }

    const dryRun = (shard = null) => {
      const run = spawnSync(
        process.execPath,
        [
          "--preserve-symlinks",
          "--preserve-symlinks-main",
          "scripts/sketch-fast.mjs",
          ...["--base", "HEAD~1", "--dry-run", "--ci-godot-only", "--no-base-check"],
          ...["--width", "4", "--budget", "60"],
          ...(shard ? ["--shard", shard] : []),
        ],
        { cwd: dir, encoding: "utf8", timeout: 20_000 },
      );
      assert.equal(run.status, 0, run.stdout + run.stderr);
      return {
        kept: [...run.stdout.matchAll(/^ {2}[\d.]+s t\d (\S+)/gm)].map((m) => m[1]).sort(),
        deferred: [...run.stdout.matchAll(/^ {2}deferred t\d (\S+)/gm)].map((m) => m[1]).sort(),
      };
    };
    const shardRuns = () => [1, 2, 3].map((index) => dryRun(`${index}/3`));
    const whole = dryRun();
    const without = shardRuns();
    assert.ok(whole.kept.length > 5 && whole.deferred.length > 2, JSON.stringify(whole));

    const ciFile = path.join(scripts, "ci", "godot-ci-timings.json");
    const ciTests = Object.fromEntries(names.map((name, i) => [name, (16 - i) * 9_000]));
    writeFileSync(ciFile, JSON.stringify({ source: "planted", tests: ciTests }));
    assert.deepEqual(dryRun(), whole);
    const withCi = shardRuns();
    for (const runs of [without, withCi]) {
      assert.deepEqual(runs.flatMap((run) => run.kept).sort(), whole.kept);
      for (const run of runs) assert.deepEqual(run.deferred, whole.deferred);
    }
    assert.notDeepEqual(withCi, without, "the CI timings file must reach the shard packing");

    const leaked = source.replace(
      "const timings = mergeTimings(readTimings(), ciTimings);",
      "const timings = readTimings(CI_TIMINGS_FILE);",
    );
    assert.notEqual(leaked, source);
    writeFileSync(laneFile, leaked);
    assert.notDeepEqual(dryRun(), whole);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("shouldRunBoot runs on unsharded and shard 1 only, never on shard > 1 or --test mode", () => {
  assert.equal(shouldRunBoot(parseArgs([])), true);
  assert.equal(shouldRunBoot(parseArgs(["--ci-godot-only"])), true);
  assert.equal(shouldRunBoot(parseArgs(["--shard", "1/2"])), true);
  assert.equal(shouldRunBoot(parseArgs(["--shard", "1/4", "--ci-godot-only"])), true);
  assert.equal(shouldRunBoot(parseArgs(["--shard", "2/2"])), false);
  assert.equal(shouldRunBoot(parseArgs(["--shard", "3/4"])), false);
  assert.equal(shouldRunBoot(parseArgs(["--test", "unit_suite_test"])), false);
  assert.equal(shouldRunBoot(parseArgs(["--test", "unit_suite_test", "--shard", "1/2"])), false);
});

test("selectStage1NodeTests keeps unbundled NODE_PATH_RULES and script tests under --ci-godot-only on shard 1", () => {
  const allNodeTests = [
    "scripts/sketch-lint.test.mjs",
    "scripts/audio-gate.test.mjs",
    "scripts/palette-gd.test.mjs",
    "scripts/far-faults.test.mjs",
  ];
  const texts = {
    "scripts/sketch-lint.test.mjs": 'import "./sketch-lint.mjs";',
    "scripts/audio-gate.test.mjs": 'import "./audio-gate.mjs";',
    "scripts/palette-gd.test.mjs": "",
    "scripts/far-faults.test.mjs": "",
  };
  const coveredByCi = ["scripts/sketch-lint.test.mjs"];
  const args = {
    changedNode: ["scripts/sketch-lint.mjs", "scripts/audio-gate.mjs"],
    changedGodot: ["src/core/palette.gd", "assets/models/park/props/dam/barrel.glb"],
    allNodeTests,
    readText: (f) => texts[f] ?? "",
    coveredByCi,
  };
  assert.deepEqual(selectStage1NodeTests({ ...args, ciGodotOnly: false }), [
    "scripts/audio-gate.test.mjs",
    "scripts/budget-audit.test.mjs",
    "scripts/far-faults.test.mjs",
    "scripts/palette-gd.test.mjs",
    "scripts/sketch-lint.test.mjs",
  ]);
  assert.deepEqual(selectStage1NodeTests({ ...args, ciGodotOnly: true, isPrimaryShard: true }), [
    "scripts/audio-gate.test.mjs",
    "scripts/budget-audit.test.mjs",
    "scripts/far-faults.test.mjs",
    "scripts/palette-gd.test.mjs",
  ]);
  assert.deepEqual(
    selectStage1NodeTests({ ...args, ciGodotOnly: true, isPrimaryShard: false }),
    [],
  );
});

test("parsePlantDirectives parses # PLANT lines with optional check labels and ignores regular comments", () => {
  const src = [
    "extends SceneTree",
    "# PLANT --plant-deployed -> [W1-126 one disc seats at the committed centre]",
    "# PLANT --plant-bare",
    "# --planted is internal only",
    "const T := preload('res://tests/support/t.gd')",
  ].join("\n");
  assert.deepEqual(parsePlantDirectives(src), [
    { flag: "--plant-deployed", check: "W1-126 one disc seats at the committed centre" },
    { flag: "--plant-bare", check: null },
  ]);
});

test("judgePlantRun catches clean exit=1 failures on the expected check and reports uncaught plants", () => {
  assert.deepEqual(
    judgePlantRun(
      { ok: false, exit: 1, timedOut: false, checks: ["target check"], output: "" },
      "target check",
    ),
    { caught: true, reason: null },
  );
  const passed = judgePlantRun(
    { ok: true, exit: 0, timedOut: false, checks: [], output: "" },
    "target check",
  );
  assert.equal(passed.caught, false);
  assert.match(passed.reason, /uncaught plant/);

  const wrongCheck = judgePlantRun(
    { ok: false, exit: 1, timedOut: false, checks: ["other check"], output: "" },
    "target check",
  );
  assert.equal(wrongCheck.caught, false);
  assert.match(wrongCheck.reason, /expected failing check \[target check\]/);

  const errored = judgePlantRun(
    {
      ok: false,
      exit: 1,
      timedOut: false,
      checks: ["target check"],
      output: "SCRIPT ERROR: bad",
    },
    "target check",
  );
  assert.equal(errored.caught, false);
  assert.match(errored.reason, /script error/);

  const timedOut = judgePlantRun(
    { ok: false, exit: null, timedOut: true, checks: [], output: "" },
    "target check",
  );
  assert.equal(timedOut.caught, false);
  assert.match(timedOut.reason, /timed out/);
});

test("parseSkipsAndXfails separates SKIP, XFAIL, and XPASS without polluting countChecks or failingChecks", () => {
  const output = [
    "[normal] ok -> PASS",
    "SKIP missing asset (no ogg)",
    "XFAIL [open tag overlap] 2 overlaps",
    "XPASS [fixed tag fit] 0 overlaps",
    "hud_phase_read_test: PASS (1 checks, 1 skipped, 1 xfail, 1 xpass)",
  ].join("\n");
  assert.deepEqual(parseSkipsAndXfails(output), {
    skips: ["SKIP missing asset (no ogg)"],
    xfails: ["open tag overlap"],
    xpasses: ["fixed tag fit"],
  });
  assert.deepEqual(countChecks(output), { passes: 1, fails: 0 });
  assert.deepEqual(failingChecks(output), []);
});

test("PATH_RULES route colour, save-store, and test-batch edits to guard tests and ALWAYS includes presentation_random_lint_test", () => {
  const index = files({
    "src/ui/hud.gd": "",
    "src/core/palette.gd": "",
    "src/core/colour_meanings.gd": "",
    "src/core/event_kinds.gd": "",
    "src/core/safe_store.gd": "",
    "src/core/run_store.gd": "",
    "src/core/profile.gd": "",
    "src/core/ui_profile.gd": "",
    "src/ui/ui_profile.gd": "",
    "src/ui/settings_store.gd": "",
    "src/core/run_state.gd": "",
    "src/combat/enemy.gd": "",
    "src/movement/contact.gd": "",
    "tools/test_batch_driver.gd": "",
    "tests/colour_cvd_test.gd": "",
    "tests/profile_store_test.gd": "",
    "tests/historical_save_properties_test.gd": "",
    "tests/test_batch_reset_test.gd": "",
    "tests/presentation_random_lint_test.gd": "",
    "tests/boss_momentum_test.gd": "",
    "tests/hit_stop_ticks_test.gd": "",
    "tests/contact_order_test.gd": "",
  });

  for (const rel of [
    "src/ui/hud.gd",
    "src/core/palette.gd",
    "src/core/colour_meanings.gd",
    "src/core/event_kinds.gd",
  ]) {
    const { picked } = selectTests(index, [rel]);
    assert.equal(
      picked.get("tests/colour_cvd_test.gd")?.tier,
      0,
      `${rel} triggers colour_cvd_test`,
    );
    assert.equal(
      picked.get("tests/presentation_random_lint_test.gd")?.tier,
      0,
      `${rel} triggers ALWAYS presentation_random_lint_test`,
    );
  }

  for (const rel of [
    "src/core/safe_store.gd",
    "src/core/run_store.gd",
    "src/core/profile.gd",
    "src/core/ui_profile.gd",
    "src/ui/ui_profile.gd",
    "src/ui/settings_store.gd",
    "src/core/run_state.gd",
  ]) {
    const { picked } = selectTests(index, [rel]);
    assert.equal(
      picked.get("tests/profile_store_test.gd")?.tier,
      0,
      `${rel} triggers profile_store_test`,
    );
    assert.equal(
      picked.get("tests/historical_save_properties_test.gd")?.tier,
      0,
      `${rel} triggers historical_save_properties_test`,
    );
  }

  const batchPicked = selectTests(index, ["tools/test_batch_driver.gd"]).picked;
  assert.equal(batchPicked.get("tests/test_batch_reset_test.gd")?.tier, 0);

  const unrelated = selectTests(index, ["src/combat/enemy.gd"]).picked;
  assert.equal(unrelated.has("tests/colour_cvd_test.gd"), false);
  assert.equal(unrelated.has("tests/profile_store_test.gd"), false);
  assert.equal(unrelated.has("tests/historical_save_properties_test.gd"), false);
  assert.equal(unrelated.has("tests/test_batch_reset_test.gd"), false);
  assert.equal(unrelated.get("tests/presentation_random_lint_test.gd")?.tier, 0);

  for (const rel of ["src/movement/contact.gd", "src/combat/enemy.gd"]) {
    const { picked } = selectTests(index, [rel]);
    assert.equal(
      picked.get("tests/boss_momentum_test.gd")?.tier,
      0,
      `${rel} triggers boss_momentum_test`,
    );
    assert.equal(
      picked.get("tests/hit_stop_ticks_test.gd")?.tier,
      0,
      `${rel} triggers hit_stop_ticks_test`,
    );
    assert.equal(
      picked.get("tests/contact_order_test.gd")?.tier,
      0,
      `${rel} triggers contact_order_test`,
    );
  }
  const uiPicked = selectTests(index, ["src/ui/hud.gd"]).picked;
  assert.equal(uiPicked.has("tests/boss_momentum_test.gd"), false);
  assert.equal(uiPicked.has("tests/hit_stop_ticks_test.gd"), false);
  assert.equal(uiPicked.has("tests/contact_order_test.gd"), false);
});

test("uiAuditGate passes on valid repo and fails loud when a finding class repeats without a guard", () => {
  const live = uiAuditGate(path.resolve(path.dirname(new URL(import.meta.url).pathname), ".."));
  assert.equal(live.ok, true, live.errors.join("\n"));
  assert.equal(live.skipped, false);
  assert.ok(live.principles >= 10);

  const dir = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-ui-audit-"));
  try {
    assert.equal(uiAuditGate(dir).skipped, true);
    mkdirSync(path.join(dir, "sketches/core-loop/design-v3/ui-audit"), { recursive: true });
    mkdirSync(path.join(dir, "sketches/core-loop/tests"), { recursive: true });
    mkdirSync(path.join(dir, "project-guide/handoff"), { recursive: true });
    writeFileSync(path.join(dir, "package.json"), JSON.stringify({ scripts: {} }));
    writeFileSync(path.join(dir, "sketches/core-loop/tests/a_test.gd"), "extends SceneTree\n");
    writeFileSync(
      path.join(dir, "sketches/core-loop/design-v3/ui-audit/principles.json"),
      JSON.stringify({
        principles: [
          {
            id: "P4",
            name: "Readable",
            rule: "15px floor",
            source: "XAG 101",
            standing: "established",
            checks: [{ kind: "test", ref: "a_test.gd" }],
            gap: "",
          },
        ],
      }),
    );
    const header = "id\tprinciple\tclass\twhere\tfinding\tevidence\tstate\tguard\tadded";
    writeFileSync(
      path.join(dir, "project-guide/handoff/UI-FINDINGS.tsv"),
      [
        header,
        "UF-01\tP4\tsmall-text\thud\tToo small\tnotes:1\topen\t\t2026-12-15",
        "UF-02\tP4\tsmall-text\tshop\tToo small again\tnotes:2\topen\t\t2026-12-15",
      ].join("\n") + "\n",
    );
    const failed = uiAuditGate(dir);
    assert.equal(failed.ok, false);
    assert.equal(failed.skipped, false);
    assert.match(failed.errors[0], /lesson owed: "small-text"/);

    writeFileSync(
      path.join(dir, "project-guide/handoff/UI-FINDINGS.tsv"),
      [
        header,
        "UF-01\tP4\tsmall-text\thud\tToo small\tnotes:1\tfixed\ta_test.gd\t2026-12-15",
        "UF-02\tP4\tsmall-text\tshop\tToo small again\tnotes:2\tfixed\ta_test.gd\t2026-12-15",
      ].join("\n") + "\n",
    );
    const guarded = uiAuditGate(dir);
    assert.equal(guarded.ok, true, guarded.errors.join("\n"));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("knownFailingOverdueGate fails loud when KNOWN-FAILING.tsv rows pass their review date", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-kf-overdue-"));
  try {
    assert.equal(knownFailingOverdueGate(dir, { today: "2026-12-15" }).skipped, true);
    mkdirSync(path.join(dir, "project-guide/handoff"), { recursive: true });
    writeFileSync(
      path.join(dir, "project-guide/handoff/KNOWN-FAILING.tsv"),
      [
        "test\tkind\tcause\towner\tadded\treview\tcheck",
        "alpha_test\tflake\tload\tcoord\t2026-11-09\t2026-12-15\t-",
        "beta_test\tred\tbug\tcoord\t2026-11-09\t2026-12-14\tcheck a",
      ].join("\n") + "\n",
    );
    const onDec14 = knownFailingOverdueGate(dir, { today: "2026-12-14" });
    assert.equal(onDec14.ok, true);
    assert.equal(onDec14.overdue.length, 0);

    const onDec15 = knownFailingOverdueGate(dir, { today: "2026-12-15" });
    assert.equal(onDec15.ok, false);
    assert.deepEqual(
      onDec15.overdue.map((r) => r.test),
      ["beta_test"],
    );

    const onDec16 = knownFailingOverdueGate(dir, { today: "2026-12-16" });
    assert.equal(onDec16.ok, false);
    assert.deepEqual(
      onDec16.overdue.map((r) => r.test),
      ["alpha_test", "beta_test"],
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("CLI sketch:fast runs ui-audit and known-failing review dates and fails loud on overdue rows or repeated unguarded UI findings", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "fast-gates-cli-"));
  try {
    mkdirSync(path.join(dir, "sketches/core-loop/design-v3/ui-audit"), { recursive: true });
    mkdirSync(path.join(dir, "sketches/core-loop/tests"), { recursive: true });
    mkdirSync(path.join(dir, "project-guide/handoff"), { recursive: true });
    writeFileSync(path.join(dir, "package.json"), JSON.stringify({ scripts: {} }));
    writeFileSync(path.join(dir, "sketches/core-loop/tests/a_test.gd"), "extends SceneTree\n");
    writeFileSync(
      path.join(dir, "sketches/core-loop/design-v3/ui-audit/principles.json"),
      JSON.stringify({
        principles: [
          {
            id: "P4",
            name: "Readable",
            rule: "15px",
            source: "XAG",
            standing: "established",
            checks: [{ kind: "test", ref: "a_test.gd" }],
            gap: "",
          },
        ],
      }),
    );
    const uiHeader = "id\tprinciple\tclass\twhere\tfinding\tevidence\tstate\tguard\tadded";
    writeFileSync(
      path.join(dir, "project-guide/handoff/UI-FINDINGS.tsv"),
      `${uiHeader}\nUF-01\tP4\tsmall-text\thud\tSmall\tnotes:1\tfixed\ta_test.gd\t2026-11-13\n`,
    );
    writeFileSync(
      path.join(dir, "project-guide/handoff/KNOWN-FAILING.tsv"),
      "test\tkind\tcause\towner\tadded\treview\tcheck\na_test\tflake\tload\tcoord\t2020-01-01\t2020-01-15\t-\n",
    );
    const git = (...args) => execFileSync("git", args, { cwd: dir, encoding: "utf8" }).trim();
    git("init", "-q");
    git("add", ".");
    git(
      "-c",
      "user.name=test",
      "-c",
      "user.email=test@example.invalid",
      "commit",
      "-qm",
      "init",
      "--no-gpg-sign",
    );
    symlinkSync(new URL(".", import.meta.url), path.join(dir, "scripts"), "dir");

    const runCli = () =>
      spawnSync(
        process.execPath,
        [
          "--preserve-symlinks",
          "--preserve-symlinks-main",
          "scripts/sketch-fast.mjs",
          "--base",
          "HEAD",
        ],
        { cwd: dir, encoding: "utf8", timeout: 20_000 },
      );

    const overdueRun = runCli();
    assert.equal(overdueRun.status, 1, overdueRun.stdout + overdueRun.stderr);
    assert.match(overdueRun.stdout, /PASS ui-audit/);
    assert.match(
      overdueRun.stdout,
      /FAIL known-failing review dates \(1 overdue: a_test \(2020-01-15\)\)/,
    );

    writeFileSync(
      path.join(dir, "project-guide/handoff/KNOWN-FAILING.tsv"),
      "test\tkind\tcause\towner\tadded\treview\tcheck\n",
    );
    writeFileSync(
      path.join(dir, "project-guide/handoff/UI-FINDINGS.tsv"),
      [
        uiHeader,
        "UF-01\tP4\tsmall-text\thud\tSmall 1\tnotes:1\topen\t\t2026-12-15",
        "UF-02\tP4\tsmall-text\tshop\tSmall 2\tnotes:2\topen\t\t2026-12-15",
      ].join("\n") + "\n",
    );
    const uiFailRun = runCli();
    assert.equal(uiFailRun.status, 1, uiFailRun.stdout + uiFailRun.stderr);
    assert.match(uiFailRun.stdout, /FAIL ui-audit .*lesson owed: "small-text"/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("PATH_RULES run the radio take grid test when a take's manifest changes", () => {
  const index = files({
    "assets/music_ace/take_propeller_chop/manifest.json": "",
    "assets/music_ace/brindle/manifest.json": "",
    "tests/radio_take_grid_test.gd": "",
  });
  const { picked } = selectTests(index, ["assets/music_ace/take_propeller_chop/manifest.json"]);
  assert.equal(picked.get("tests/radio_take_grid_test.gd")?.tier, 0);
  const other = selectTests(index, ["assets/music_ace/brindle/manifest.json"]).picked;
  assert.equal(other.has("tests/radio_take_grid_test.gd"), false);
});

test("PATH_RULES run the pack mark and pack track tests when any pack's manifest changes", () => {
  const tests = ["tests/ace_pack_mark_test.gd", "tests/ace_tracks_test.gd"];
  const index = files({
    "assets/music_ace/anthem_brindle/manifest.json": "",
    "assets/music_ace/take_propeller_chop/manifest.json": "",
    "assets/music_ace/STEMS.sha256": "",
    ...Object.fromEntries(tests.map((file) => [file, ""])),
  });
  for (const changed of [
    "assets/music_ace/anthem_brindle/manifest.json",
    "assets/music_ace/take_propeller_chop/manifest.json",
  ])
    for (const file of tests) assert.equal(selectTests(index, [changed]).picked.get(file)?.tier, 0);
  const other = selectTests(index, ["assets/music_ace/STEMS.sha256"]).picked;
  for (const file of tests) assert.equal(other.has(file), false);
});

test('referrers inverted map handles edge-case punctuation (|, \\", :, .uid), self-refs, and non-word-path fallback', () => {
  const index = files({
    "src/combat/drill_crew.gd": "# self ref res://src/combat/drill_crew.gd\n",
    "src/core/profile.gd": "",
    "src/world/park/park_dam.json": "",
    "src/with space+plus.gd": "",
    "tests/pipe_test.gd": '"res://src/combat/drill_crew.gd|bore_fact = {}"\n',
    "tests/escaped_quote_test.gd":
      '_hits(re, "const P := preload(\\"res://src/core/profile.gd\\")\\n")\n',
    "tests/colon_test.gd": "# locks on res://src/world/park/park_dam.json:\n",
    "tests/uid_only_test.gd": '"res://src/core/profile.gd.uid"\n',
    "tests/dup_test.gd":
      'preload("res://src/core/profile.gd")\nload("res://src/core/profile.gd")\n',
    "tests/fallback_test.gd": 'preload("res://src/with space+plus.gd")\n',
  });
  assert.deepEqual(referrers(index, "src/combat/drill_crew.gd"), ["tests/pipe_test.gd"]);
  assert.deepEqual(referrers(index, "src/core/profile.gd"), [
    "tests/escaped_quote_test.gd",
    "tests/dup_test.gd",
  ]);
  assert.deepEqual(referrers(index, "src/core/profile.gd.uid"), ["tests/uid_only_test.gd"]);
  assert.deepEqual(referrers(index, "src/world/park/park_dam.json"), ["tests/colon_test.gd"]);
  assert.deepEqual(referrers(index, "src/with space+plus.gd"), ["tests/fallback_test.gd"]);
});

test("createSourceCache and sourceOf isolate cached reads across sketchDirs and honor seeded files", () => {
  const reads = [];
  const disk = new Map([
    [path.resolve("/tmp/head/tests/a_test.gd"), "# head disk\n"],
    [path.resolve("/tmp/base/tests/a_test.gd"), "# base disk\n"],
  ]);
  const cache = createSourceCache({
    readFile: (full) => {
      const resolved = path.resolve(full);
      reads.push(resolved);
      return disk.get(resolved);
    },
  });
  cache.seed("/tmp/head", new Map([["tests/a_test.gd", "# head seeded\n"]]));
  assert.equal(sourceOf("/tmp/head", "tests/a_test.gd", cache), "# head seeded\n");
  assert.equal(sourceOf("/tmp/head/.", "tests/a_test.gd", cache), "# head seeded\n");
  assert.equal(reads.length, 0, "seeded primary sketchDir never hits disk");
  assert.equal(sourceOf("/tmp/base", "tests/a_test.gd", cache), "# base disk\n");
  assert.equal(sourceOf("/tmp/base", "tests/a_test.gd", cache), "# base disk\n");
  assert.deepEqual(reads, [path.resolve("/tmp/base/tests/a_test.gd")]);
  assert.equal(
    sourceOf("/tmp/head", "tests/a_test.gd", cache),
    "# head seeded\n",
    "base read must not overwrite head cache entry",
  );
  cache.clear();
  assert.equal(cache.size, 0);
  assert.equal(sourceOf("/tmp/head", "tests/a_test.gd", cache), "# head disk\n");
  assert.equal(reads.length, 2);
});

test("mergeTimings falls back to CI timings for tests missing local rows without overriding local rows", () => {
  const local = { "tests/local_test.gd": 4_000, "tests/both_test.gd": 3_000 };
  const ci = {
    "tests/both_test.gd": 19_000,
    "tests/ci_only_test.gd": 7_500,
    "tests/bad_ci_test.gd": "slow",
    "tests/zero_ci_test.gd": 0,
  };
  const merged = mergeTimings(local, ci);
  assert.deepEqual(merged, {
    "tests/local_test.gd": 4_000,
    "tests/both_test.gd": 3_000,
    "tests/ci_only_test.gd": 7_500,
  });
  const picked = new Map([
    ["tests/both_test.gd", { tier: 1, why: "names" }],
    ["tests/ci_only_test.gd", { tier: 1, why: "names" }],
    ["tests/unknown_test.gd", { tier: 1, why: "names" }],
  ]);
  const out = plan({ picked, timings: merged, budgetMs: 600_000, width: 2 });
  const byTest = Object.fromEntries(out.parallel.map((r) => [r.test, r.ms]));
  assert.equal(byTest["tests/both_test.gd"], 3_000);
  assert.equal(byTest["tests/ci_only_test.gd"], 7_500);
  assert.equal(byTest["tests/unknown_test.gd"], DEFAULT_ESTIMATE_MS);
});

test("packLaneShards respects custom width and defaults to SHARD_PACK_WIDTH", () => {
  const msOf = (row) => row.ms;
  const lanePlan = {
    parallel: Array.from({ length: 8 }, (_, i) => ({
      test: `tests/p${i}_test.gd`,
      tier: 1,
      why: "names",
      ms: 20_000,
    })),
    solo: [{ test: "tests/solo_big_test.gd", tier: 1, why: "names", ms: 60_000 }],
  };
  assert.deepEqual(
    packLaneShards(lanePlan, 2, msOf),
    packLaneShards(lanePlan, 2, msOf, SHARD_PACK_WIDTH),
  );
  const narrow = packLaneShards(lanePlan, 2, msOf, 1);
  const wide = packLaneShards(lanePlan, 2, msOf, 8);
  assert.notDeepEqual(
    narrow.map((s) => s.parallel.length),
    wide.map((s) => s.parallel.length),
    "width=1 packs parallel time heavily against solo, while width=8 amortizes parallel across 8 lanes",
  );
  const maxCost = (shards, width) => Math.max(...shards.map((s) => shardCostMs(s, msOf, width)));
  assert.ok(
    maxCost(wide, 8) <= maxCost(narrow, 8),
    `wide-packed cost ${maxCost(wide, 8)} should not exceed narrow-packed cost ${maxCost(narrow, 8)} at width 8`,
  );
  assert.ok(
    maxCost(narrow, 1) <= maxCost(wide, 1),
    `narrow-packed cost ${maxCost(narrow, 1)} should not exceed wide-packed cost ${maxCost(wide, 1)} at width 1`,
  );

  const customShards = [1, 2].map((index) =>
    shardLanePlan(lanePlan, { index, total: 2 }, 8, {}, 8),
  );
  assert.deepEqual(partitionFaults(lanePlan, customShards), []);
});

test("shouldCheckRemovedChecks gates only CI non-primary shards and batchedChecksShow reads blobs in one batch", () => {
  assert.equal(shouldCheckRemovedChecks(parseArgs([])), true);
  assert.equal(shouldCheckRemovedChecks(parseArgs(["--shard", "2/4"])), true);
  assert.equal(shouldCheckRemovedChecks(parseArgs(["--ci-godot-only"])), true);
  assert.equal(shouldCheckRemovedChecks(parseArgs(["--ci-godot-only", "--shard", "1/4"])), true);
  assert.equal(shouldCheckRemovedChecks(parseArgs(["--ci-godot-only", "--shard", "2/4"])), false);
  assert.equal(shouldCheckRemovedChecks(parseArgs(["--ci-godot-only", "--shard", "4/4"])), false);

  const utf8Body = 't.eq("em—dash ✓ check", 1, 1)\nt.eq("kept", 1, 1)\n';
  const headBody = 't.eq("kept", 1, 1)\n';
  const deletedBody = 't.eq("deleted check", 1, 1)\n';
  let calls = 0;
  const fakeSpawn = (_cmd, _args, { input }) => {
    calls++;
    const specs = input.trim().split("\n");
    const content = {
      "base:sketches/core-loop/tests/a_test.gd": utf8Body,
      "HEAD:sketches/core-loop/tests/b_test.gd": headBody,
      "base:sketches/core-loop/tests/gone_test.gd": deletedBody,
    };
    const chunks = [];
    for (const spec of specs) {
      if (Object.hasOwn(content, spec)) {
        const buf = Buffer.from(content[spec], "utf8");
        chunks.push(Buffer.from(`${"0".repeat(40)} blob ${buf.length}\n`, "utf8"));
        chunks.push(buf);
        chunks.push(Buffer.from("\n", "utf8"));
      } else {
        chunks.push(Buffer.from(`${spec} missing\n`, "utf8"));
      }
    }
    return { status: 0, stdout: Buffer.concat(chunks), stderr: Buffer.alloc(0) };
  };
  const lines = [
    "R090\tsketches/core-loop/tests/a_test.gd\tsketches/core-loop/tests/b_test.gd",
    "D\tsketches/core-loop/tests/gone_test.gd",
    "M\tsketches/core-loop/tests/missing_test.gd",
    "A\tsketches/core-loop/tests/new_test.gd",
    "M\tscripts/sketch-fast.mjs",
  ];
  const show = batchedChecksShow(lines, "base", "HEAD", (specs) =>
    readGitSpecs(specs, { spawn: fakeSpawn }),
  );
  assert.equal(calls, 1, "all test blobs are fetched in one git cat-file --batch call");
  assert.deepEqual(checksRemoved(lines, show, "base", "HEAD"), [
    { test: "b_test.gd", labels: ["em—dash ✓ check"] },
    { test: "gone_test.gd", labels: ["deleted check"] },
  ]);

  let emptyCalls = 0;
  batchedChecksShow(
    ["M\tscripts/sketch-fast.mjs", "A\tsketches/core-loop/tests/new_test.gd"],
    "base",
    "HEAD",
    (specs) =>
      readGitSpecs(specs, {
        spawn: () => {
          emptyCalls++;
          return { status: 0, stdout: Buffer.alloc(0), stderr: Buffer.alloc(0) };
        },
      }),
  );
  assert.equal(emptyCalls, 0, "no git cat-file spawn when no existing test file changed");
});

test("keepRedResult preserves .output on passing solo/unbatched runs so XPASS and changed_notes work", () => {
  const seen = [];
  const passRun = {
    test: "tests/solo_xpass_test.gd",
    ok: true,
    killed: false,
    exit: 0,
    output: "XPASS [fixed_bug] unexpectedly green\nSKIP [slow_case] deferred\n",
  };
  const kept = keepRedResult(passRun, (run, output) => seen.push({ run, output }));
  assert.equal(seen.length, 0);
  assert.equal(kept.output, passRun.output);
  assert.ok(kept.output.includes("XPASS ["));

  const redRun = {
    test: "tests/red_test.gd",
    ok: false,
    killed: false,
    exit: 1,
    output: "FAIL [broken]\n",
  };
  const stripped = keepRedResult(redRun, (run, output) => seen.push({ run, output }));
  assert.equal(seen.length, 1);
  assert.equal(seen[0].output, "FAIL [broken]\n");
  assert.equal("output" in stripped, false);
});

test("sketch-fast cleans up detached base worktree on unmatched --test", () => {
  const script = fileURLToPath(new URL("./sketch-fast.mjs", import.meta.url));
  const repoRoot = path.resolve(path.dirname(script), "..");
  const listBaseWorktrees = () =>
    execFileSync("git", ["worktree", "list", "--porcelain"], {
      cwd: repoRoot,
      encoding: "utf8",
    })
      .split("\n")
      .filter((l) => l.startsWith("worktree ") && l.includes("sketch-fast-base-"));
  const before = listBaseWorktrees();
  const res = spawnSync(
    process.execPath,
    [script, "--base", "HEAD", "--test", "nonexistent_test_pattern_xyz"],
    { cwd: repoRoot, encoding: "utf8" },
  );
  assert.equal(res.status, 2, res.stderr + res.stdout);
  assert.deepEqual(listBaseWorktrees(), before);
});
