import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  realpathSync,
  rmSync,
  statSync,
  symlinkSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { shuffleFiles } from "./ci/node-tests.mjs";
import { guardsOf, readTests } from "./ci/change-fit.mjs";
import { judgePlantRun } from "./plant-lines.mjs";
import {
  needsPlace,
  CAT_FILE_MAX_BUFFER,
  catFileBatch,
  checksRemovedFromGit,
  collectPlantWork,
  dedupePlantJobs,
  isAncestorWithFetch,
  nodeTestsForPaths,
  defaultWidth,
  mergedBranch,
  carriedPrs,
  failingChecks,
  toldReds,
  hygieneFindings,
  addFitting,
  guardFindings,
  readChanges,
  coveringPlants,
  plantNote,
  undeclaredPlants,
  outlastsPull,
  pullTimeoutMs,
  guardsOnly,
  slowNewTests,
  standingTests,
  slowTestsVerdict,
  bridgeFindings,
  uncommittedCode,
  unseenWork,
  canaries,
  classify,
  cacheableBaseRun,
  settleBaseEntry,
  trustedBaseEntry,
  LEDGER_FLAKE_RUNS,
  classifyFailure,
  confirmFailure,
  guardedButUnplayed,
  readOwed,
  shareFiles,
  keepRedResult,
  ledgerFlakes,
  seedBaseImport,
  settleLedgerFlake,
  indexFromFiles,
  idleWork,
  soloBeside,
  lanePool,
  nodeTestsFor,
  selectStage1NodeTests,
  normalizeTestPattern,
  noVerdictRun,
  parseArgs,
  batchable,
  budgetMsOf,
  resolveNamedTests,
  runBootTask,
  shardLanePlan,
  shardPlantJobs,
  shouldRunBoot,
  shouldSkipEmptyShard,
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
  testLine,
  checkLabels,
  removedChecks,
  checksRemoved,
  parseSkipsAndXfails,
  extractRunNotes,
  uiAuditGate,
  knownFailingOverdueGate,
  parksNamed,
  buildIndex,
} from "./sketch-fast.mjs";
import * as sketchFast from "./sketch-fast.mjs";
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

const PARKS_FILE =
  'const PARKS := [\n\t{"map": "park_dam"},\n\t{"map": "park_flume"},\n\t{"map": "park_pit", "packs": P},\n]\n';

test("a hand-in list takes every test that names a changed park, by name or stage, or a changed class", () => {
  const index = indexFromFiles(
    new Map([
      ["src/core/park_defs.gd", PARKS_FILE],
      ["src/combat/pit_jaw.gd", "class_name PitJaw\n"],
      ["src/combat/damage.gd", ""],
      ["tests/counterweight_rescue_test.gd", "const STAGE := 3\n"],
      ["tests/shaft_test.gd", "game.flow.enter_stage(3, at)\n"],
      ["tests/map_test.gd", 'load_park("park_pit")\n'],
      ["tests/jaw_test.gd", "var jaw: PitJaw\n"],
      ["tests/dam_test.gd", "const STAGE := 1\n"],
      ["tests/park_jobs_test.gd", ""],
      ["tests/stage_locks_test.gd", ""],
    ]),
  );
  const listed = (rel) =>
    [...selectTests(index, [rel], { handIn: true }).picked.keys()].filter((name) =>
      /rescue|shaft|map|jaw|dam|jobs|locks/.test(name),
    );
  assert.deepEqual(listed("src/combat/pit_jaw.gd").toSorted(), [
    "tests/counterweight_rescue_test.gd",
    "tests/jaw_test.gd",
    "tests/map_test.gd",
    "tests/shaft_test.gd",
  ]);
  assert.deepEqual(listed("src/world/park/park_pit.json").toSorted(), [
    "tests/counterweight_rescue_test.gd",
    "tests/map_test.gd",
    "tests/park_jobs_test.gd",
    "tests/shaft_test.gd",
    "tests/stage_locks_test.gd",
  ]);
  assert.deepEqual(listed("src/world/lock_rows.gd").toSorted(), [
    "tests/park_jobs_test.gd",
    "tests/stage_locks_test.gd",
  ]);
  assert.deepEqual(listed("src/combat/damage.gd"), []);
  const small = selectTests(index, ["src/combat/pit_jaw.gd"], { handIn: true, hub: 0 });
  assert.deepEqual(small.hubs, ["src/combat/pit_jaw.gd"]);
  assert.ok(!small.picked.has("tests/jaw_test.gd"));
  assert.ok(small.picked.has("tests/map_test.gd"));
  assert.ok(!selectTests(index, ["src/combat/pit_jaw.gd"]).picked.has("tests/map_test.gd"));
});

test("the real Pit's files name the test of its rescue", () => {
  const index = buildIndex(path.join(import.meta.dirname, "..", "sketches", "core-loop"));
  assert.equal(parksNamed(index)[2].map, "park_pit");
  for (const rel of ["src/combat/pit_jaw.gd", "src/world/park/park_pit.json"])
    assert.ok(
      selectTests(index, [rel], { handIn: true }).picked.has("tests/counterweight_rescue_test.gd"),
      rel,
    );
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
  assert.deepEqual([...shards.keys()], ["tests/alpha_posture_bands_test.gd"]);
  assert.equal(picked.has("tests/alpha_posture_bands_test.gd"), false);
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

test("a node Godot named by its counter is the same failing check in every run, and one more is new", () => {
  const fails = (...ids) =>
    failingChecks(ids.map((id) => `[park @Node3D@${id} is open] 1 m -> FAIL\n`).join(""));
  assert.deepEqual(fails(8317), fails(8255));
  assert.deepEqual(fails(8317, 9000), ["park @Node3D@ is open", "park @Node3D@ is open (2)"]);
});

test("a failing check keeps its name when what it measured runs over several lines", () => {
  const output =
    "[first] fine -> PASS\n[what the win brings is the same] \n quick { 1 }\n slow  { 2 } -> FAIL\n[open]\nWARNING: x\nplain 3 -> FAIL\n";
  assert.deepEqual(failingChecks(output), ["plain 3", "what the win brings is the same"]);
});

test("a red run tells each red check with what it measured, or why none is red, within limits", () => {
  const told = (output) => toldReds({ output, reason: "exit 1" });
  assert.deepEqual(told("[a] fine -> PASS\n[b] median 48.5 s -> FAIL\r\n"), [
    "[b] median 48.5 s -> FAIL",
  ]);
  assert.deepEqual(told("[same]\n quick { 1 }\n slow { 2 } -> FAIL\n"), [
    "[same] quick { 1 } slow { 2 } -> FAIL",
  ]);
  assert.deepEqual(told("[a] fine -> PASS\n"), ["no check is red: exit 1"]);
  const many = told(
    Array.from({ length: 20 }, (_, i) => `[c${i}] ${"x".repeat(999)} -> FAIL`).join("\n"),
  );
  assert.deepEqual([many.length, many.at(-1)], [13, "and 8 more"]);
  assert.ok(many[0].length <= 300 && many[0].endsWith("-> FAIL"), many[0]);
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

test("parseArgs defaults to origin/t3/trunk and a 15 minute budget", () => {
  assert.deepEqual(parseArgs([]), {
    base: "origin/t3/trunk",
    budgetS: 900,
    dryRun: false,
    list: false,
    receipt: "fast",
    width: null,
    baseCheck: true,
    batch: true,
    shuffle: false,
    seed: null,
    ciGodotOnly: false,
    joined: false,
    shard: null,
    pre: [],
    tests: [],
    owe: null,
    full: null,
  });
  assert.deepEqual(parseArgs(["--shuffle", "--seed", "42"]).shuffle, true);
  assert.deepEqual(parseArgs(["--shuffle", "--seed", "42"]).seed, 42);
  assert.deepEqual(parseArgs(["--pre", "#91", "--pre", "67"]).pre, ["91", "67"]);
  assert.throws(() => parseArgs(["--pre", "abc"]));
  assert.equal(parseArgs(["--base", "stage/alpha-w17", "--budget", "600"]).budgetS, 600);
  assert.throws(() => parseArgs(["--budget", "0"]));
  assert.equal(parseArgs(["--ci-godot-only"]).ciGodotOnly, true);
  assert.equal(parseArgs(["--joined"]).joined, true);
  assert.deepEqual(parseArgs(["--shard", "1/2"]).shard, { index: 1, total: 2 });
  assert.deepEqual(parseArgs(["--shard", "2/2", "--ci-godot-only", "--width", "4"]), {
    base: "origin/t3/trunk",
    budgetS: 900,
    dryRun: false,
    list: false,
    receipt: "fast",
    width: 4,
    baseCheck: true,
    batch: true,
    shuffle: false,
    seed: null,
    ciGodotOnly: true,
    joined: false,
    shard: { index: 2, total: 2 },
    pre: [],
    tests: [],
    owe: null,
    full: null,
  });
  assert.throws(() => parseArgs(["--shard"]), /--shard requires/);
  assert.throws(() => parseArgs(["--shard", "abc"]), /INDEX\/TOTAL/);
  assert.throws(() => parseArgs(["--shard", "0/2"]), /out of range/);
  assert.throws(() => parseArgs(["--shard", "3/2"]), /out of range/);
  assert.throws(() => parseArgs(["--width", "0"]), /positive integer/);
  assert.equal(parseArgs(["--guards-only", "--base", "x"]).guardsOnly, true);
  for (const playing of [
    ["--test", "a_test"],
    ["--shard", "1/2"],
    ["--full", "a.txt"],
  ])
    assert.throws(() => parseArgs([...playing, "--guards-only"]), /plays no game/);
  assert.deepEqual(parseArgs(["--test", "a_test", "--test", "b_*"]), {
    base: "origin/t3/trunk",
    budgetS: 900,
    dryRun: false,
    list: false,
    receipt: "fast",
    width: null,
    baseCheck: false,
    batch: true,
    shuffle: false,
    seed: null,
    ciGodotOnly: false,
    joined: false,
    shard: null,
    pre: [],
    tests: ["a_test", "b_*"],
    owe: null,
    full: null,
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

test("planted faults run in the lanes the tests leave free, and stop with them", async () => {
  const inLane = lanePool(2);
  const order = [];
  let letGo;
  const longTest = inLane(() => new Promise((resolve) => (letGo = resolve))).then(() =>
    order.push("long test"),
  );
  const plants = idleWork(["a", "b"], {
    inLane,
    shouldStop: () => false,
    run: async (job) => {
      order.push(job);
      return job;
    },
  });
  await plants.work();
  letGo();
  await longTest;
  assert.deepEqual(order, ["a", "b", "long test"]);
  assert.deepEqual(plants.results(), ["a", "b"]);

  let stop = false;
  const cut = idleWork(["a", "b"], {
    inLane,
    shouldStop: () => stop,
    run: async (job) => {
      stop = true;
      return job;
    },
  });
  await Promise.all([cut.work(), cut.work()]);
  assert.deepEqual(cut.results(), ["a"]);
});

test("a planted fault without a verdict plays once more, and one with a verdict does not", async () => {
  const runs = [];
  const plants = idleWork(["slow", "caught"], {
    inLane: lanePool(2),
    shouldStop: () => false,
    run: async (job) => {
      runs.push(job);
      const first = runs.filter((one) => one === job).length === 1;
      return { job, stopped: job === "slow" && first };
    },
  });
  await plants.work();
  await plants.again((row) => row.stopped === true);
  assert.deepEqual(runs, ["slow", "caught", "slow"]);
  assert.deepEqual(plants.results(), [
    { job: "slow", stopped: false },
    { job: "caught", stopped: false },
  ]);
});

test("solo tests play beside others, and only a pass counts there: every other one is left to play alone", async () => {
  const rows = ["passes", "red", "slow", "script error"].map((name, at) => ({
    test: name,
    ms: at,
  }));
  const results = {
    passes: { ok: true },
    red: { ok: false, reason: "1 check red" },
    slow: { ok: false, timedOut: true, reason: "timed out" },
    "script error": { ok: false, scriptErrors: 1, reason: "GDScript error" },
  };
  const order = [];
  const passed = [];
  const said = [];
  let live = 0;
  let peak = 0;
  const beside = soloBeside(rows, {
    inLane: lanePool(2),
    shouldStop: () => false,
    run: async (row) => {
      order.push(row.test);
      peak = Math.max(peak, ++live);
      await new Promise((resolve) => setImmediate(resolve));
      live--;
      return { test: row.test, ...results[row.test] };
    },
    passed: async (result) => passed.push(result.test),
    log: (line) => said.push(line),
  });
  await Promise.all([beside.work(), beside.work()]);
  assert.deepEqual(order, ["script error", "slow", "red", "passes"]);
  assert.equal(peak, 2);
  assert.deepEqual(passed, ["passes"]);
  assert.deepEqual(
    beside.left().map((row) => row.test),
    ["red", "slow", "script error"],
  );
  assert.equal(said.length, 3);

  const alone = soloBeside(rows.slice(0, 1), {
    inLane: lanePool(1),
    shouldStop: () => false,
    run: async (row) => ({ test: row.test, ok: true, ms: 130 }),
    doubt: (_, { ms }) => (ms > 100 ? "too long" : null),
    passed: async () => assert.fail("a doubted pass is no pass"),
    log: (line) => said.push(line),
  });
  await alone.work();
  assert.equal(alone.left().length, 1);
  assert.match(said.at(-1), /too long/);

  const stopped = soloBeside(rows, { inLane: lanePool(1), shouldStop: () => true });
  await stopped.work();
  assert.deepEqual(stopped.left(), rows, "a run that was stopped claims no pass");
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

test("a test the lane stopped reads as stopped, a timed out one as no verdict", () => {
  const cut = { test: "tests/a_test.gd", ok: false, exit: null, ms: 1200 };
  assert.match(
    testLine({ ...cut, killed: true, timedOut: false }),
    /^STOPPED .* 1\.2s: no verdict/,
  );
  assert.match(
    testLine({ ...cut, killed: false, timedOut: true }),
    /^NO VERDICT tests\/a_test\.gd, stopped after 1 s/,
  );
  assert.equal(
    testLine({ ...cut, killed: false, timedOut: false }, true),
    "FAIL tests/a_test.gd exit=null 1.2s (quarantined)",
  );
  assert.match(testLine({ ...cut, ok: true, exit: 0, killed: true }), /^PASS /);
});

test("the lane runs every planted fault of its tests, and one that turns nothing red ends it red", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "fast-plants-"));
  try {
    const rel = "tests/planted_test.gd";
    const full = path.join(dir, "sketches/core-loop", rel);
    mkdirSync(path.dirname(full), { recursive: true });
    const git = (...args) =>
      execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], { cwd: dir });
    git("init", "-q");
    symlinkSync(new URL(".", import.meta.url), path.join(dir, "scripts"), "dir");
    const fake = path.join(dir, "godot.mjs");
    writeFileSync(
      fake,
      `#!${process.execPath}
import { mkdirSync } from "node:fs";
if (process.argv.includes("--import")) {
  mkdirSync(process.argv[process.argv.indexOf("--path") + 1] + "/.godot", { recursive: true });
  process.exit(0);
}
const bad = process.argv.includes("--plant-a") || process.argv.includes("--plant-b");
console.log("[the wall holds] -> " + (bad ? "FAIL" : "PASS"));
console.log("planted_test: " + (bad ? "FAIL" : "PASS") + " (1 checks)");
process.exit(bad ? 1 : 0);
`,
      { mode: 0o755 },
    );
    const lane = (...flags) => {
      const lines = flags.map((flag) => `# PLANT ${flag} -> [the wall holds]\n`).join("");
      writeFileSync(full, `extends SceneTree\n${lines}`);
      git("add", "sketches");
      git("commit", "-qm", "test", "--no-gpg-sign");
      return spawnSync(
        process.execPath,
        ["--preserve-symlinks", "--preserve-symlinks-main", "scripts/sketch-fast.mjs"].concat([
          "--test",
          rel,
          "--width",
          "2",
        ]),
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
    };
    const good = lane("--plant-a", "--plant-b");
    assert.equal(good.status, 0, good.stdout + good.stderr);
    assert.match(good.stdout, /PASS plants caught \(2 plants caught\)/);
    const dead = lane("--plant-a", "--plant-nothing");
    assert.equal(dead.status, 1, dead.stdout + dead.stderr);
    assert.match(dead.stdout, /uncaught plant reported: tests\/planted_test\.gd --plant-nothing/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a planted run ends once every check it names is red, and only where that settles the verdict", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "fast-plants-early-"));
  try {
    const sketch = path.join(dir, "sketches/core-loop");
    mkdirSync(path.join(sketch, "tests/support"), { recursive: true });
    const shared = `const T := preload("res://tests/support/t.gd")\nfunc end():\n\tquit(_t.verdict())\n`;
    const sources = {
      settled: shared,
      half: shared,
      broken: shared,
      own_ending: shared.replace("_t.verdict()", "1 if failed else 0"),
      plants_errors: shared,
      starts_program: `${shared}const Child := preload("res://tests/support/child.gd")\n`,
    };
    for (const [name, source] of Object.entries(sources)) {
      const smoke = name === "plants_errors" ? "# smoke: script-errors=1\n" : "";
      const named = name === "half" ? "[the wall holds], [the roof holds]" : "[the wall holds]";
      writeFileSync(
        path.join(sketch, `tests/${name}_test.gd`),
        `${smoke}extends SceneTree\n# PLANT --plant-a -> ${named}\n${source}`,
      );
    }
    writeFileSync(
      path.join(sketch, "tests/support/child.gd"),
      "func start():\n\tOS.create_process(engine, [])\n",
    );
    const fake = path.join(dir, "godot.mjs");
    // quirk: a planted run that plays to its end leaves a file; one that was cut short leaves none.
    writeFileSync(
      fake,
      `#!${process.execPath}
import { mkdirSync, writeFileSync } from "node:fs";
import { setTimeout as sleep } from "node:timers/promises";
const args = process.argv;
if (args.includes("--import")) {
  mkdirSync(args[args.indexOf("--path") + 1] + "/.godot", { recursive: true });
  process.exit(0);
}
const name = /(\\w+)_test\\.gd/.exec(args[args.indexOf("--script") + 1])[1];
const bad = args.includes("--plant-a");
const scriptError = () => console.error("SCRIPT ERROR: planted");
console.log("[the wall holds] -> " + (bad ? "FAIL" : "PASS"));
if (bad) {
  if (name === "broken") {
    await sleep(100); // quirk: waits: the error has to come after the red, inside the lane's short wait
    scriptError();
  }
  await sleep(name === "settled" ? 10_000 : 1500); // quirk: waits: this is the rest of the game that the lane may cut
  writeFileSync(${JSON.stringify(dir)} + "/" + name + ".ended", "");
}
if (name === "plants_errors") scriptError();
console.log("[the roof holds] -> PASS");
console.log(name + "_test: " + (bad ? "FAIL" : "PASS") + " (2 checks)");
process.exit(bad ? 1 : 0);
`,
      { mode: 0o755 },
    );
    const git = (...args) =>
      execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], { cwd: dir });
    git("init", "-q");
    symlinkSync(new URL(".", import.meta.url), path.join(dir, "scripts"), "dir");
    git("add", "sketches");
    git("commit", "-qm", "test", "--no-gpg-sign");
    const lane = spawnSync(
      process.execPath,
      [
        "--preserve-symlinks",
        "--preserve-symlinks-main",
        "scripts/sketch-fast.mjs",
        ...Object.keys(sources).flatMap((name) => ["--test", `tests/${name}_test.gd`]),
        "--width",
        "6",
      ],
      {
        cwd: dir,
        encoding: "utf8",
        timeout: 30_000,
        env: {
          ...process.env,
          GODOT_BIN: fake,
          SCRAPKEEP_LOCK_DIR: dir,
          SCRAPKEEP_QUIET_DIR: dir,
          TMPDIR: dir,
        },
      },
    );
    const verdicts = Object.fromEntries(
      Object.keys(sources).map((name) => [
        name,
        [
          new RegExp(`(PASS|FAIL) plant tests/${name}_test\\.gd`).exec(lane.stdout)?.[1],
          existsSync(path.join(dir, `${name}.ended`)) ? "whole" : "cut",
        ].join(" "),
      ]),
    );
    assert.deepEqual(
      verdicts,
      {
        settled: "PASS cut",
        half: "FAIL whole",
        broken: "FAIL cut",
        own_ending: "PASS whole",
        plants_errors: "PASS whole",
        starts_program: "PASS whole",
      },
      lane.stdout + lane.stderr,
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("an ordinary red is compared with a fresh merge base and a script error ends the lane at once", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "fast-clean-base-"));
  try {
    const sketch = path.join(dir, "sketches/core-loop");
    const testRel = "tests/isolated_test.gd";
    const slowRel = "tests/slow_test.gd";
    mkdirSync(path.join(sketch, "tests"), { recursive: true });
    for (const rel of [testRel, slowRel])
      writeFileSync(path.join(sketch, rel), "extends SceneTree\n");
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
if (process.argv.includes("res://${slowRel}")) await new Promise((done) => setTimeout(done, 60000));
if (existsSync(cache + "/script-error")) {
  console.error("SCRIPT ERROR: Invalid access to property 'at'");
  await new Promise((done) => setTimeout(done, 60000));
}
const bad = existsSync(cache + "/head-only") || !existsSync(cache + "/imported");
console.log("[isolated] -> " + (bad ? "FAIL" : "PASS"));
console.log("isolated_test: " + (bad ? "FAIL" : "PASS") + " (1 checks)");
console.log("WARNING: 4 ObjectDB instances were leaked at exit.");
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

    const runLane = (...named) =>
      spawnSync(
        process.execPath,
        [
          "--preserve-symlinks",
          "--preserve-symlinks-main",
          "scripts/sketch-fast.mjs",
          "--base",
          "HEAD",
          ...[testRel, ...named].flatMap((rel) => ["--test", rel]),
          "--no-batch",
          "--width",
          "2",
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
    for (const expected of [/running .* on the merge base/, /cached \(green\)/]) {
      const run = runLane();
      assert.equal(run.status, 1, run.stdout + run.stderr);
      assert.match(run.stdout, expected);
      assert.match(run.stdout, /isolated_test.gd: pr-red/);
      assert.match(run.stdout, /^ {2}red in tests\/isolated_test\.gd head: \[isolated\] -> FAIL$/m);
      assert.match(run.stdout, /a warning, not red\): isolated_test$/m);
    }
    writeFileSync(path.join(sketch, ".godot/script-error"), "");
    const broken = runLane(slowRel);
    assert.equal(broken.status, 1, broken.stdout + broken.stderr);
    assert.match(broken.stdout, /isolated_test.gd is the PR's red: GDScript error/);
    assert.doesNotMatch(broken.stdout, /on the merge base/);
    assert.match(broken.stdout, /STOPPED tests\/slow_test.gd after .*no verdict/);
    assert.doesNotMatch(broken.stdout, /FAIL tests\/slow_test.gd/);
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
  const pSum = (s) => s.parallel.reduce((a, r) => a + r.ms, 0);
  const soloSum = (s) => s.solo.reduce((a, r) => a + r.ms, 0);
  assert.ok(Math.abs(pSum(s1) - pSum(s2)) <= 10_000, `parallel sums ${pSum(s1)} vs ${pSum(s2)}`);
  assert.ok(
    Math.abs(soloSum(s1) - soloSum(s2)) <= 15_000,
    `solo sums ${soloSum(s1)} vs ${soloSum(s2)}`,
  );
  assert.deepEqual(
    shardLanePlan(base, { index: 1, total: 2 }, 4).parallel.map((r) => r.test),
    s1.parallel.map((r) => r.test),
  );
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
  const parent = `${output}\nt_known_failure_test: PASS (7 checks)`;
  assert.deepEqual(
    parseSkipsAndXfails(parent).xpasses,
    [],
    "a child game's note is not the test's",
  );
  assert.deepEqual(countChecks(output), { passes: 1, fails: 0 });
  assert.deepEqual(failingChecks(output), []);

  const strippedSoloRun = {
    test: "tests/solo_xpass_test.gd",
    ok: true,
    notes: parseSkipsAndXfails(output),
  };
  assert.deepEqual(extractRunNotes(strippedSoloRun, new Set()), {
    skips: ["SKIP missing asset (no ogg)"],
    xfails: ["open tag overlap"],
    xpasses: ["fixed tag fit"],
  });
  assert.equal(
    extractRunNotes(
      { test: "tests/clean_test.gd", ok: true, notes: { skips: [], xfails: [], xpasses: [] } },
      new Set(),
    ),
    null,
  );
  assert.deepEqual(
    extractRunNotes(
      {
        test: "tests/changed_test.gd",
        ok: true,
        notes: { skips: ["SKIP x"], xfails: [], xpasses: [] },
      },
      new Set(["tests/changed_test.gd"]),
    ),
    { skips: ["SKIP x"], xfails: [], xpasses: [] },
  );
});

test("the ball's handling is measured whatever changed", () => {
  const measures = ["tests/handling_numbers_test.gd", "tests/handling_hits_test.gd"];
  const index = files({ "src/ui/hud.gd": "", [measures[0]]: "", [measures[1]]: "" });
  const { picked } = selectTests(index, ["src/ui/hud.gd"]);
  for (const measure of measures) assert.equal(picked.get(measure)?.tier, 0, measure);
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

    mkdirSync(path.join(dir, "sketches/core-loop/src/new"), { recursive: true });
    writeFileSync(path.join(dir, "sketches/core-loop/src/new/a.gd"), "extends Node\n");
    const unseenRun = runCli();
    assert.equal(unseenRun.status, 2, "a new folder that is not committed stops the run");
    assert.match(unseenRun.stderr, /src\/new\/a\.gd/);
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

test("a change to a park's layout, bake tool or baked files runs both cage tests", () => {
  const tests = ["tests/park_rescue_test.gd", "tests/counterweight_rescue_test.gd"];
  const changes = [
    "src/world/park/park_dam.json",
    "tools/blender/park/bowls.py",
    "assets/park/dam/tiles/a.glb",
  ];
  const index = files(Object.fromEntries([...changes, ...tests].map((file) => [file, ""])));
  for (const changed of changes)
    for (const file of tests) assert.equal(selectTests(index, [changed]).picked.get(file)?.tier, 0);
});

test("park data and map standard PATH_RULES ignore tests/ and offline blender recipes while matching park data and Godot bake tools", () => {
  const index = files({
    "src/world/park/park_dam.json": "",
    "assets/park/park_dam/bake.json": "",
    "tools/park_bake.gd": "",
    "tools/blender/park/skyislands.py": "",
    "tests/park_flume_piers_test.gd": "",
    "tests/park_landmark_sight_test.gd": "",
    "tests/park_park_dam_test.gd": "",
    "tests/park_rescue_test.gd": "",
    "tests/counterweight_rescue_test.gd": "",
  });
  for (const realData of [
    "src/world/park/park_dam.json",
    "assets/park/park_dam/bake.json",
    "tools/park_bake.gd",
  ]) {
    const picked = selectTests(index, [realData]).picked;
    assert.equal(picked.has("tests/park_park_dam_test.gd"), true, realData);
    assert.equal(picked.has("tests/park_landmark_sight_test.gd"), true, realData);
  }
  const testOnly = selectTests(index, ["tests/park_flume_piers_test.gd"]).picked;
  assert.equal(testOnly.has("tests/park_park_dam_test.gd"), false);
  assert.equal(testOnly.has("tests/park_landmark_sight_test.gd"), false);

  const blenderOnly = selectTests(index, ["tools/blender/park/skyislands.py"]).picked;
  assert.equal(blenderOnly.has("tests/park_rescue_test.gd"), true);
  assert.equal(blenderOnly.has("tests/counterweight_rescue_test.gd"), true);
  assert.equal(blenderOnly.has("tests/park_park_dam_test.gd"), false);
  assert.equal(blenderOnly.has("tests/park_landmark_sight_test.gd"), false);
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

test("a run stopped at its time limit has no verdict unless a script error came first", () => {
  assert.equal(noVerdictRun({ timedOut: true, scriptErrors: 0, ok: false }), true);
  assert.equal(noVerdictRun({ timedOut: true, scriptErrors: 2, ok: false }), false);
  assert.equal(noVerdictRun({ timedOut: false, scriptErrors: 0, ok: false }), false);
});

test("--help prints how to call it and starts nothing", () => {
  const script = path.join(import.meta.dirname, "sketch-fast.mjs");
  for (const args of [["--help"], ["--list", "-h"]]) {
    const ran = spawnSync(process.execPath, [script, ...args], {
      encoding: "utf8",
      timeout: 30_000,
    });
    assert.equal(ran.status, 0, ran.stderr);
    assert.match(ran.stdout, /^Usage: npm run sketch:fast/);
    assert.equal(ran.stderr, "");
  }
});

test("a changed model runs the test that compares it with its solid shape", () => {
  const index = files({
    "tests/park_anchors_test.gd": "",
    "tests/isle_tip_solid_test.gd": "",
    "tests/machine_shadow_test.gd": "",
  });
  const runs = (rel) => [...selectTests(index, [rel]).picked.keys()].sort();
  assert.ok(runs("assets/models/park/anchor_cairn_a.glb").includes("tests/park_anchors_test.gd"));
  assert.ok(runs("src/world/park/anchors/anchor_fit.json").includes("tests/park_anchors_test.gd"));
  for (const rel of ["landmark_sky_island", "landmark_sky_island_tip"])
    assert.ok(runs(`assets/models/park/${rel}.glb`).includes("tests/isle_tip_solid_test.gd"), rel);
  assert.deepEqual(runs("assets/models/park/landmark_spire.glb"), []);
  assert.ok(runs("assets/models/machines/chaser.glb").includes("tests/machine_shadow_test.gd"));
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

test("sketch-fast removes its base checkout however it exits", () => {
  const scripts = path.dirname(fileURLToPath(import.meta.url));
  const dir = realpathSync(mkdtempSync(path.join(os.tmpdir(), "sketch-fast-exit-")));
  const repo = path.join(dir, "repo");
  const temp = path.join(dir, "temp");
  const run = (...args) => execFileSync("git", args, { cwd: repo, encoding: "utf8" });
  try {
    mkdirSync(path.join(repo, "sketches/core-loop/tests"), { recursive: true });
    mkdirSync(temp);
    cpSync(scripts, path.join(repo, "scripts"), { recursive: true });
    writeFileSync(path.join(repo, "sketches/core-loop/tests/one_test.gd"), "extends SceneTree\n");
    run("init", "-q", "-b", "trunk");
    run("add", ".");
    run("-c", "user.name=t", "-c", "user.email=t@localhost", "commit", "-q", "-m", "all");
    run("update-ref", "refs/pull/7/head", "HEAD");
    run("remote", "add", "origin", repo);
    for (const [args, status] of [
      [["--dry-run", "--test", "nonexistent_test_pattern_xyz"], 2],
      [["--list"], 0],
    ]) {
      const trace = path.join(dir, `trace-${status}`);
      const res = spawnSync(
        process.execPath,
        [path.join(repo, "scripts/sketch-fast.mjs"), "--base", "HEAD", "--pre", "7", ...args],
        { cwd: repo, encoding: "utf8", env: { ...process.env, TMPDIR: temp, GIT_TRACE: trace } },
      );
      assert.equal(res.status, status, res.stderr + res.stdout);
      assert.match(
        readFileSync(trace, "utf8"),
        /worktree add --detach/,
        "a base checkout was made",
      );
      assert.equal(run("worktree", "list").trim().split("\n").length, 1, args.join(" "));
      assert.deepEqual(readdirSync(temp), [], args.join(" "));
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("referrers reverse index matches linear scan on hyphenated paths, boundaries, self-refs, and odd-path fallback", () => {
  const entries = {
    "design-v3/ui-audit/principles.json":
      '{"self":"res://design-v3/ui-audit/principles.json","ref":"res://src/foo.gd"}',
    "src/foo.gd": 'const SELF := "res://src/foo.gd"\n',
    "src/foo.gdshader": "",
    "src/uses_hyphen.gd":
      'const A := "res://design-v3/ui-audit/principles.json"\nconst B := "res://design-v3/ui-audit/principles.json"\n',
    "src/uses_foo_after_shader.gd":
      'const S := preload("res://src/foo.gdshader")\nconst F := preload("res://src/foo.gd")\n',
    "src/prefix_only.gd":
      'const U := "res://src/foo.gd.uid"\nconst T := "res://src/foo.gd2"\nconst S := "res://src/foo.gdshader"\n',
    "src/my file (1).gd": 'const SELF := "res://src/my file (1).gd"\n',
    "tests/odd_test.gd":
      'const O := load("res://src/my file (1).gd")\nconst U := load("res://src/my file (1).gd.uid")\n',
    "tests/odd_prefix_only_test.gd": 'const U := load("res://src/my file (1).gd.uid")\n',
    "tests/hyphen_test.gd": 'const P := "res://design-v3/ui-audit/principles.json"\n',
  };
  const index = files(entries);
  assert.deepEqual(Object.keys(index), ["files", "tests", "cache"]);

  assert.deepEqual(referrers(index, "design-v3/ui-audit/principles.json"), [
    "src/uses_hyphen.gd",
    "tests/hyphen_test.gd",
  ]);
  assert.deepEqual(referrers(index, "src/foo.gd"), [
    "design-v3/ui-audit/principles.json",
    "src/uses_foo_after_shader.gd",
  ]);
  assert.deepEqual(referrers(index, "src/foo.gdshader"), [
    "src/uses_foo_after_shader.gd",
    "src/prefix_only.gd",
  ]);
  assert.deepEqual(referrers(index, "src/my file (1).gd"), ["tests/odd_test.gd"]);
  assert.deepEqual(referrers(index, "src/does_not_exist.gd"), []);
  assert.deepEqual(Object.keys(index), ["files", "tests", "cache"]);
});

test("catFileBatch handles multi-byte UTF-8, missing specs, empty blobs, and skips git on empty spec list", () => {
  let calls = 0;
  const neverExec = () => {
    calls++;
    throw new Error("should not spawn git for empty spec list");
  };
  assert.equal(catFileBatch(process.cwd(), [], { execFile: neverExec }).size, 0);
  assert.equal(calls, 0);
  assert.equal(CAT_FILE_MAX_BUFFER, 256 * 1024 * 1024);

  const observed = [];
  const utf8Text = "— → 🚀\n";
  const utf8Payload = Buffer.from(utf8Text, "utf8");
  assert.ok(utf8Payload.length > utf8Text.length);
  const fakeBuf = Buffer.concat([
    Buffer.from(`${"a".repeat(40)} blob ${utf8Payload.length}\n`, "utf8"),
    utf8Payload,
    Buffer.from("\n", "utf8"),
    Buffer.from("HEAD:missing.gd missing\n", "utf8"),
  ]);
  const mocked = catFileBatch("/tmp", ["HEAD:utf8.gd", "HEAD:missing.gd", "HEAD:utf8.gd"], {
    execFile: (cmd, args, opts) => {
      observed.push({ cmd, args, opts });
      return fakeBuf;
    },
  });
  assert.equal(observed.length, 1);
  assert.equal(observed[0].opts.encoding, null);
  assert.equal(observed[0].opts.maxBuffer, CAT_FILE_MAX_BUFFER);
  assert.equal(mocked.get("HEAD:utf8.gd"), utf8Text);
  assert.equal(mocked.get("HEAD:missing.gd"), null);

  const dir = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-cat-batch-"));
  try {
    const git = (...args) => execFileSync("git", args, { cwd: dir, encoding: "utf8" }).trim();
    git("init", "-q");
    const testsDir = path.join(dir, "sketches/core-loop/tests");
    mkdirSync(testsDir, { recursive: true });
    const utf8Base =
      'extends SceneTree\nfunc _initialize():\n\t_check("dash — arrow → rocket 🚀", true, "")\n\t_check("kept check", true, "")\n';
    const noNewlineUtf8 = "# no trailing newline — → 🎯";
    writeFileSync(path.join(testsDir, "utf8_test.gd"), utf8Base, "utf8");
    writeFileSync(path.join(testsDir, "empty_test.gd"), "", "utf8");
    writeFileSync(path.join(testsDir, "no_nl_test.gd"), noNewlineUtf8, "utf8");
    git("add", ".");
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

    const blobs = catFileBatch(dir, [
      "HEAD:sketches/core-loop/tests/utf8_test.gd",
      "HEAD:sketches/core-loop/tests/does_not_exist_test.gd",
      "HEAD:sketches/core-loop/tests/empty_test.gd",
      "HEAD:sketches/core-loop/tests/no_nl_test.gd",
      "HEAD:sketches/core-loop/tests/utf8_test.gd",
    ]);
    assert.equal(blobs.get("HEAD:sketches/core-loop/tests/utf8_test.gd"), utf8Base);
    assert.equal(blobs.get("HEAD:sketches/core-loop/tests/does_not_exist_test.gd"), null);
    assert.equal(blobs.get("HEAD:sketches/core-loop/tests/empty_test.gd"), "");
    assert.equal(blobs.get("HEAD:sketches/core-loop/tests/no_nl_test.gd"), noNewlineUtf8);

    writeFileSync(
      path.join(testsDir, "utf8_test.gd"),
      'extends SceneTree\nfunc _initialize():\n\t_check("kept check", true, "")\n',
      "utf8",
    );
    git("add", ".");
    git(
      "-c",
      "user.name=test",
      "-c",
      "user.email=test@example.invalid",
      "commit",
      "-qm",
      "head",
      "--no-gpg-sign",
    );

    const diffLines = git("diff", "--name-status", "-M", "HEAD~1", "HEAD").split("\n");
    assert.deepEqual(checksRemovedFromGit(diffLines, "HEAD~1", "HEAD", dir), [
      { test: "utf8_test.gd", labels: ["dash — arrow → rocket 🚀"] },
    ]);

    let zeroBatchSpecs = null;
    assert.deepEqual(
      checksRemovedFromGit(
        ["A\tsketches/core-loop/tests/new_test.gd", "M\tscripts/sketch-fast.mjs"],
        "HEAD~1",
        "HEAD",
        dir,
        {
          batch: (_cwd, specs) => {
            zeroBatchSpecs = specs;
            return catFileBatch(dir, specs, { execFile: neverExec });
          },
        },
      ),
      [],
    );
    assert.deepEqual(zeroBatchSpecs, []);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("isAncestorWithFetch skips git fetch when locally an ancestor and falls back to fetch otherwise", () => {
  const sha = "a".repeat(40);
  const runCase = (statuses) => {
    const calls = [];
    const queue = [...statuses];
    const ok = isAncestorWithFetch(sha, {
      cwd: "/repo",
      run: (_cmd, args) => {
        calls.push(args.slice(2));
        return { status: queue.shift() };
      },
    });
    return { ok, calls };
  };

  const localHit = runCase([0]);
  assert.equal(localHit.ok, true);
  assert.deepEqual(localHit.calls, [["merge-base", "--is-ancestor", sha, "HEAD"]]);

  const missingThenFound = runCase([128, 0, 0]);
  assert.equal(missingThenFound.ok, true);
  assert.deepEqual(missingThenFound.calls, [
    ["merge-base", "--is-ancestor", sha, "HEAD"],
    ["fetch", "-q", "origin", sha],
    ["merge-base", "--is-ancestor", sha, "HEAD"],
  ]);

  const shallowNotAncestorThenFound = runCase([1, 0, 0]);
  assert.equal(shallowNotAncestorThenFound.ok, true);
  assert.deepEqual(shallowNotAncestorThenFound.calls, [
    ["merge-base", "--is-ancestor", sha, "HEAD"],
    ["fetch", "-q", "origin", sha],
    ["merge-base", "--is-ancestor", sha, "HEAD"],
  ]);

  const trulyNotAncestor = runCase([1, 0, 1]);
  assert.equal(trulyNotAncestor.ok, false);
  assert.equal(trulyNotAncestor.calls.length, 3);

  const dir = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-ancestor-"));
  try {
    const git = (...args) => execFileSync("git", args, { cwd: dir, encoding: "utf8" }).trim();
    git("init", "-q");
    writeFileSync(path.join(dir, "a.txt"), "one\n");
    git("add", ".");
    git(
      "-c",
      "user.name=test",
      "-c",
      "user.email=test@example.invalid",
      "commit",
      "-qm",
      "first",
      "--no-gpg-sign",
    );
    const first = git("rev-parse", "HEAD");
    writeFileSync(path.join(dir, "a.txt"), "two\n");
    git("add", ".");
    git(
      "-c",
      "user.name=test",
      "-c",
      "user.email=test@example.invalid",
      "commit",
      "-qm",
      "second",
      "--no-gpg-sign",
    );
    assert.equal(isAncestorWithFetch(first, { cwd: dir }), true);
    assert.equal(isAncestorWithFetch("b".repeat(40), { cwd: dir }), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("confirmFailure defers onBase until rerun fails and never excuses base-green, new checks, or script errors", async () => {
  const redHead = (checks = ["stage pins hold"], extra = {}) => ({
    test: "tests/park_park_dam_test.gd",
    ok: false,
    exit: 1,
    killed: false,
    timedOut: false,
    scriptErrors: 0,
    checks,
    ...extra,
  });

  let baseCalls = 0;
  const flakyVerdict = await confirmFailure({
    first: redHead(),
    baseCheck: true,
    rerunHead: async () => ({
      test: "tests/park_park_dam_test.gd",
      ok: true,
      exit: 0,
      killed: false,
      timedOut: false,
      scriptErrors: 0,
      checks: [],
    }),
    runOnBase: async () => {
      baseCalls++;
      return redHead();
    },
  });
  assert.equal(flakyVerdict.kind, "flaky");
  assert.equal(baseCalls, 0);

  const baseRedVerdict = await confirmFailure({
    first: redHead(["stage pins hold"]),
    baseCheck: true,
    rerunHead: async () => redHead(["stage pins hold"]),
    runOnBase: async () => {
      baseCalls++;
      return redHead(["stage pins hold"]);
    },
  });
  assert.equal(baseRedVerdict.kind, "base-red");
  assert.deepEqual(baseRedVerdict.newChecks, []);
  assert.equal(baseCalls, 1);

  baseCalls = 0;
  const baseGreenVerdict = await confirmFailure({
    first: redHead(["stage pins hold"]),
    baseCheck: true,
    rerunHead: async () => redHead(["stage pins hold"]),
    runOnBase: async () => {
      baseCalls++;
      return {
        test: "tests/park_park_dam_test.gd",
        ok: true,
        exit: 0,
        killed: false,
        timedOut: false,
        scriptErrors: 0,
        checks: [],
      };
    },
  });
  assert.equal(baseGreenVerdict.kind, "pr-red");
  assert.equal(baseCalls, 1);

  const newCheckVerdict = await confirmFailure({
    first: redHead(["stage pins hold", "new regression check"]),
    baseCheck: true,
    rerunHead: async () => redHead(["stage pins hold", "new regression check"]),
    runOnBase: async () => redHead(["stage pins hold"]),
  });
  assert.equal(newCheckVerdict.kind, "pr-red");
  assert.deepEqual(newCheckVerdict.newChecks, ["new regression check"]);

  baseCalls = 0;
  let ledgerRetries = 0;
  const firstScriptErr = await confirmFailure({
    first: redHead(["stage pins hold"], { scriptErrors: 1 }),
    baseCheck: true,
    isLedgerFlake: true,
    rerunHead: async () => {
      throw new Error("should not rerun after first.scriptErrors");
    },
    runOnBase: async () => {
      baseCalls++;
      return redHead(["stage pins hold"]);
    },
    rerunLedgerFlake: async () => {
      ledgerRetries++;
      return { ok: true, killed: false };
    },
  });
  assert.equal(firstScriptErr.kind, "pr-red");
  assert.equal(baseCalls, 0);
  assert.equal(ledgerRetries, 0);

  const rerunScriptErr = await confirmFailure({
    first: redHead(["stage pins hold"]),
    baseCheck: true,
    isLedgerFlake: true,
    rerunHead: async () => redHead(["stage pins hold"], { scriptErrors: 2 }),
    runOnBase: async () => {
      baseCalls++;
      return redHead(["stage pins hold"]);
    },
    rerunLedgerFlake: async () => {
      ledgerRetries++;
      return { ok: true, killed: false };
    },
  });
  assert.equal(rerunScriptErr.kind, "pr-red");
  assert.equal(baseCalls, 0);
  assert.equal(ledgerRetries, 0);

  const noBaseCheck = await confirmFailure({
    first: redHead(["stage pins hold"]),
    baseCheck: false,
    rerunHead: async () => redHead(["stage pins hold"]),
    runOnBase: async () => {
      baseCalls++;
      return redHead(["stage pins hold"]);
    },
  });
  assert.equal(noBaseCheck.kind, "pr-red");
  assert.equal(baseCalls, 0);
});

test("seedBaseImport restores unchanged sidecars and mtimes, strips import stamps, and leaves changed assets unseeded", () => {
  const dir = realpathSync(mkdtempSync(path.join(os.tmpdir(), "sketch-fast-seed-base-")));
  const repo = path.join(dir, "repo");
  const baseWorktree = path.join(dir, "base-wt");
  const sketchRel = "sketches/core-loop";
  const headSketch = path.join(repo, sketchRel);
  const baseSketch = path.join(baseWorktree, sketchRel);
  const git = (...args) => execFileSync("git", args, { cwd: repo, encoding: "utf8" }).trim();
  try {
    mkdirSync(path.join(headSketch, "assets"), { recursive: true });
    mkdirSync(path.join(headSketch, "addons"), { recursive: true });
    writeFileSync(
      path.join(repo, ".gitignore"),
      "sketches/core-loop/.godot/\n*.glb.import\n*.svg.import\n",
    );
    writeFileSync(path.join(headSketch, "assets/unchanged.glb"), "glb-v1");
    writeFileSync(path.join(headSketch, "assets/changed_committed.glb"), "committed-v1");
    writeFileSync(path.join(headSketch, "assets/changed_dirty.glb"), "dirty-v1");
    writeFileSync(path.join(headSketch, "assets/invalid_sidecar.png"), "png-v1");
    writeFileSync(path.join(headSketch, "assets/tracked_import.png"), "tracked-v1");
    writeFileSync(
      path.join(headSketch, "assets/tracked_import.png.import"),
      '[remap]\nimporter="texture"\n',
    );
    writeFileSync(path.join(headSketch, "assets/reimported_settings.png"), "settings-v1");
    writeFileSync(
      path.join(headSketch, "assets/reimported_settings.png.import"),
      '[remap]\nimporter="texture"\nmode=0\n',
    );
    writeFileSync(path.join(headSketch, "addons/icon.svg"), "<svg/>");

    git("init", "-q");
    git("add", ".");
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
    const mergeBase = git("rev-parse", "HEAD");

    writeFileSync(path.join(headSketch, "assets/changed_committed.glb"), "committed-v2");
    writeFileSync(
      path.join(headSketch, "assets/reimported_settings.png.import"),
      '[remap]\nimporter="texture"\nmode=1\n',
    );
    writeFileSync(path.join(headSketch, "assets/only_on_head.glb"), "head-only");
    git("add", ".");
    git(
      "-c",
      "user.name=test",
      "-c",
      "user.email=test@example.invalid",
      "commit",
      "-qm",
      "head",
      "--no-gpg-sign",
    );

    writeFileSync(path.join(headSketch, "assets/changed_dirty.glb"), "dirty-v2-uncommitted");

    const oldTime = new Date("2025-01-01T00:00:00.000Z");
    const freshTime = new Date("2026-06-01T00:00:00.000Z");
    const headGodot = path.join(headSketch, ".godot");
    mkdirSync(path.join(headGodot, "imported"), { recursive: true });
    mkdirSync(path.join(headGodot, "editor"), { recursive: true });
    writeFileSync(path.join(headGodot, "uid_cache.bin"), "uid-bytes");
    writeFileSync(path.join(headGodot, "imported/unchanged.md5"), "md5-bytes");
    writeFileSync(path.join(headGodot, "editor/filesystem_cache10"), "fs-cache-bytes");
    utimesSync(path.join(headGodot, "editor/filesystem_cache10"), oldTime, oldTime);
    writeFileSync(path.join(headGodot, "head-only"), "must-not-leak\n");
    writeFileSync(path.join(headGodot, "scrapkeep-import.json"), '{"tree":"head"}\n');
    writeFileSync(path.join(headGodot, "scrapkeep-import.stamp"), "stale-stamp\n");
    writeFileSync(
      path.join(headSketch, "assets/unchanged.glb.import"),
      '[remap]\nimporter="scene"\n',
    );
    writeFileSync(path.join(headSketch, "addons/icon.svg.import"), '[remap]\nimporter="texture"\n');
    writeFileSync(
      path.join(headGodot, "scrapkeep-sidecars.json"),
      JSON.stringify({
        version: 1,
        files: {
          "assets/unchanged.glb.import": '[remap]\nimporter="scene"\n',
          "assets/changed_committed.glb.import": '[remap]\nimporter="scene"\n',
          "assets/changed_dirty.glb.import": '[remap]\nimporter="scene"\n',
          "assets/invalid_sidecar.png.import": '[remap]\nimporter="texture"\nvalid=false\n',
          "assets/only_on_head.glb.import": '[remap]\nimporter="scene"\n',
          "addons/icon.svg.import": '[remap]\nimporter="texture"\n',
          "../escape.import": '[remap]\nimporter="scene"\n',
        },
      }),
    );

    for (const rel of [
      "assets/unchanged.glb",
      "assets/unchanged.glb.import",
      "assets/changed_committed.glb",
      "assets/changed_dirty.glb",
      "assets/tracked_import.png",
      "assets/tracked_import.png.import",
      "assets/reimported_settings.png",
      "assets/reimported_settings.png.import",
      "addons/icon.svg",
      "addons/icon.svg.import",
    ]) {
      utimesSync(path.join(headSketch, rel), oldTime, oldTime);
    }

    git("worktree", "add", "--detach", baseWorktree, mergeBase);
    for (const rel of [
      "assets/unchanged.glb",
      "assets/changed_committed.glb",
      "assets/changed_dirty.glb",
      "assets/tracked_import.png",
      "assets/tracked_import.png.import",
      "assets/reimported_settings.png",
      "assets/reimported_settings.png.import",
      "addons/icon.svg",
    ]) {
      utimesSync(path.join(baseSketch, rel), freshTime, freshTime);
    }

    const seeded = seedBaseImport(repo, headSketch, baseSketch, mergeBase);
    assert.equal(seeded.seeded, true);
    assert.equal(seeded.sidecarsRestored, 2);

    assert.equal(existsSync(path.join(baseSketch, ".godot/uid_cache.bin")), true);
    assert.equal(existsSync(path.join(baseSketch, ".godot/imported/unchanged.md5")), true);
    assert.equal(existsSync(path.join(baseSketch, ".godot/editor/filesystem_cache10")), true);
    assert.equal(existsSync(path.join(baseSketch, ".godot/head-only")), false);
    assert.equal(existsSync(path.join(baseSketch, ".godot/scrapkeep-import.json")), false);
    assert.equal(existsSync(path.join(baseSketch, ".godot/scrapkeep-import.stamp")), false);

    assert.equal(existsSync(path.join(baseSketch, "assets/unchanged.glb.import")), true);
    assert.equal(
      statSync(path.join(baseSketch, "assets/unchanged.glb")).mtimeMs,
      oldTime.getTime(),
    );
    assert.equal(
      statSync(path.join(baseSketch, "assets/unchanged.glb.import")).mtimeMs,
      oldTime.getTime(),
    );
    assert.equal(existsSync(path.join(baseSketch, "addons/icon.svg.import")), true);
    assert.equal(statSync(path.join(baseSketch, "addons/icon.svg")).mtimeMs, oldTime.getTime());
    assert.equal(
      statSync(path.join(baseSketch, "assets/tracked_import.png")).mtimeMs,
      oldTime.getTime(),
    );
    assert.equal(
      statSync(path.join(baseSketch, "assets/tracked_import.png.import")).mtimeMs,
      oldTime.getTime(),
    );

    assert.equal(existsSync(path.join(baseSketch, "assets/changed_committed.glb.import")), false);
    assert.equal(
      statSync(path.join(baseSketch, "assets/changed_committed.glb")).mtimeMs,
      freshTime.getTime(),
    );
    assert.equal(existsSync(path.join(baseSketch, "assets/changed_dirty.glb.import")), false);
    assert.equal(
      statSync(path.join(baseSketch, "assets/changed_dirty.glb")).mtimeMs,
      freshTime.getTime(),
    );
    assert.equal(
      statSync(path.join(baseSketch, "assets/reimported_settings.png")).mtimeMs,
      freshTime.getTime(),
    );
    assert.equal(
      statSync(path.join(baseSketch, "assets/reimported_settings.png.import")).mtimeMs,
      freshTime.getTime(),
    );
    assert.equal(existsSync(path.join(baseSketch, "assets/invalid_sidecar.png.import")), false);
    assert.equal(existsSync(path.join(baseSketch, "assets/only_on_head.glb.import")), false);
    assert.equal(existsSync(path.join(baseSketch, "../escape.import")), false);

    const repeat = seedBaseImport(repo, headSketch, baseSketch, mergeBase);
    assert.equal(repeat.seeded, false);
  } finally {
    spawnSync("git", ["-C", repo, "worktree", "remove", "--force", baseWorktree]);
    rmSync(dir, { recursive: true, force: true });
  }
});

test("seedBaseImport fails closed without copying .godot or editor/filesystem_cache* when mergeBase is missing or unresolvable", () => {
  const dir = realpathSync(mkdtempSync(path.join(os.tmpdir(), "sketch-fast-seed-fallback-")));
  const repo = path.join(dir, "repo");
  const baseNull = path.join(dir, "base-null");
  const baseBadSha = path.join(dir, "base-bad-sha");
  const sketchRel = "sketches/core-loop";
  const headSketch = path.join(repo, sketchRel);
  const git = (...args) => execFileSync("git", args, { cwd: repo, encoding: "utf8" }).trim();
  try {
    mkdirSync(path.join(headSketch, "assets"), { recursive: true });
    writeFileSync(path.join(headSketch, "assets/a.png"), "v1");
    git("init", "-q");
    git("add", ".");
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
    const headGodot = path.join(headSketch, ".godot");
    mkdirSync(path.join(headGodot, "imported"), { recursive: true });
    mkdirSync(path.join(headGodot, "editor"), { recursive: true });
    writeFileSync(path.join(headGodot, "imported/a.md5"), "md5");
    writeFileSync(path.join(headGodot, "editor/filesystem_cache10"), "fs-cache");

    const baseNullSketch = path.join(baseNull, sketchRel);
    mkdirSync(path.join(baseNullSketch, "assets"), { recursive: true });
    const nullLogs = [];
    const outNull = seedBaseImport(repo, headSketch, baseNullSketch, null, {
      log: (line) => nullLogs.push(line),
    });
    assert.deepEqual(outNull, {
      seeded: false,
      sidecarsRestored: 0,
      mtimesMatched: 0,
      changedAssets: 0,
    });
    assert.equal(existsSync(path.join(baseNullSketch, ".godot")), false);
    assert.equal(existsSync(path.join(baseNullSketch, ".godot/editor/filesystem_cache10")), false);
    assert.ok(nullLogs.some((line) => line.includes("could not diff changed assets")));

    const baseBadSketch = path.join(baseBadSha, sketchRel);
    mkdirSync(path.join(baseBadSketch, "assets"), { recursive: true });
    const outBad = seedBaseImport(repo, headSketch, baseBadSketch, "0".repeat(40));
    assert.deepEqual(outBad, {
      seeded: false,
      sidecarsRestored: 0,
      mtimesMatched: 0,
      changedAssets: 0,
    });
    assert.equal(existsSync(path.join(baseBadSketch, ".godot")), false);
    assert.equal(existsSync(path.join(baseBadSketch, ".godot/editor/filesystem_cache10")), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("seedBaseImport evicts changed imported caches and bumps changed BASE files past same-second, clock-skew, and cached filesystem_cache10 mtimes", () => {
  const dir = realpathSync(mkdtempSync(path.join(os.tmpdir(), "sketch-fast-seed-mtime-")));
  const repo = path.join(dir, "repo");
  const baseWorktree = path.join(dir, "base-wt");
  const sketchRel = "sketches/core-loop";
  const headSketch = path.join(repo, sketchRel);
  const baseSketch = path.join(baseWorktree, sketchRel);
  const git = (...args) => execFileSync("git", args, { cwd: repo, encoding: "utf8" }).trim();
  const importedKey = (rel) =>
    `${path.posix.basename(rel)}-${createHash("md5").update(`res://${rel}`).digest("hex")}`;
  try {
    mkdirSync(path.join(headSketch, "assets"), { recursive: true });
    writeFileSync(path.join(repo, ".gitignore"), "sketches/core-loop/.godot/\n");
    writeFileSync(path.join(headSketch, "assets/unchanged.png"), "unchanged-v1");
    writeFileSync(
      path.join(headSketch, "assets/unchanged.png.import"),
      '[remap]\nimporter="texture"\n',
    );
    writeFileSync(path.join(headSketch, "assets/tracked_same_sec.png"), "red-v1");
    writeFileSync(
      path.join(headSketch, "assets/tracked_same_sec.png.import"),
      "[params]\nmipmaps/generate=false\n",
    );
    writeFileSync(path.join(headSketch, "assets/skewed.png"), "skew-v1");
    writeFileSync(
      path.join(headSketch, "assets/skewed.png.import"),
      "[params]\nmipmaps/generate=false\n",
    );
    writeFileSync(path.join(headSketch, "assets/deleted_on_head.png"), "gone-v1");
    writeFileSync(path.join(headSketch, "assets/future_cached.png"), "future-v1");

    git("init", "-q");
    git("add", ".");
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
    const mergeBase = git("rev-parse", "HEAD");

    writeFileSync(path.join(headSketch, "assets/tracked_same_sec.png"), "blue-v2");
    writeFileSync(
      path.join(headSketch, "assets/tracked_same_sec.png.import"),
      "[params]\nmipmaps/generate=true\n",
    );
    writeFileSync(path.join(headSketch, "assets/skewed.png"), "skew-v2");
    writeFileSync(
      path.join(headSketch, "assets/skewed.png.import"),
      "[params]\nmipmaps/generate=true\n",
    );
    rmSync(path.join(headSketch, "assets/deleted_on_head.png"));
    rmSync(path.join(headSketch, "assets/future_cached.png"));
    git("add", "-A");
    git(
      "-c",
      "user.name=test",
      "-c",
      "user.email=test@example.invalid",
      "commit",
      "-qm",
      "head",
      "--no-gpg-sign",
    );

    const unchangedSec = 1_750_000_000;
    const sameSec = 1_760_000_100;
    const skewBaseSec = 1_760_000_050;
    const skewHeadSec = 1_760_000_120;
    const futureCacheSec = 1_760_000_500;
    const unchangedTime = new Date(unchangedSec * 1000);
    const sameTime = new Date(sameSec * 1000);
    const skewBaseTime = new Date(skewBaseSec * 1000);
    const skewHeadTime = new Date(skewHeadSec * 1000);

    const headGodot = path.join(headSketch, ".godot");
    mkdirSync(path.join(headGodot, "imported"), { recursive: true });
    mkdirSync(path.join(headGodot, "editor"), { recursive: true });
    const unchangedKey = importedKey("assets/unchanged.png");
    const trackedKey = importedKey("assets/tracked_same_sec.png");
    writeFileSync(path.join(headGodot, `imported/${unchangedKey}.ctex`), "unchanged-ctex");
    writeFileSync(path.join(headGodot, `imported/${unchangedKey}.md5`), "unchanged-md5");
    writeFileSync(path.join(headGodot, `imported/${trackedKey}.ctex`), "head-blue-ctex");
    writeFileSync(path.join(headGodot, `imported/${trackedKey}.md5`), "head-blue-md5");
    const fsCachePath = path.join(headGodot, "editor/filesystem_cache10");
    writeFileSync(
      fsCachePath,
      [
        "deadbeef",
        `::res://assets/::${sameSec}`,
        `tracked_same_sec.png::CompressedTexture2D::1::${sameSec}::${sameSec}::1::`,
        `future_cached.png::CompressedTexture2D::2::${futureCacheSec}::0::1::`,
      ].join("\n") + "\n",
    );
    utimesSync(fsCachePath, sameTime, sameTime);

    utimesSync(path.join(headSketch, "assets/unchanged.png"), unchangedTime, unchangedTime);
    utimesSync(path.join(headSketch, "assets/unchanged.png.import"), unchangedTime, unchangedTime);
    utimesSync(path.join(headSketch, "assets/tracked_same_sec.png"), sameTime, sameTime);
    utimesSync(path.join(headSketch, "assets/tracked_same_sec.png.import"), sameTime, sameTime);
    utimesSync(path.join(headSketch, "assets/skewed.png"), skewHeadTime, skewHeadTime);
    utimesSync(path.join(headSketch, "assets/skewed.png.import"), skewHeadTime, skewHeadTime);

    git("worktree", "add", "--detach", baseWorktree, mergeBase);
    utimesSync(path.join(baseSketch, "assets/unchanged.png"), sameTime, sameTime);
    utimesSync(path.join(baseSketch, "assets/unchanged.png.import"), sameTime, sameTime);
    utimesSync(path.join(baseSketch, "assets/tracked_same_sec.png"), sameTime, sameTime);
    utimesSync(path.join(baseSketch, "assets/tracked_same_sec.png.import"), sameTime, sameTime);
    utimesSync(path.join(baseSketch, "assets/skewed.png"), skewBaseTime, skewBaseTime);
    utimesSync(path.join(baseSketch, "assets/skewed.png.import"), skewBaseTime, skewBaseTime);
    utimesSync(path.join(baseSketch, "assets/deleted_on_head.png"), sameTime, sameTime);
    utimesSync(
      path.join(baseSketch, "assets/future_cached.png"),
      new Date((sameSec + 10) * 1000),
      new Date((sameSec + 10) * 1000),
    );

    const seeded = seedBaseImport(repo, headSketch, baseSketch, mergeBase);
    assert.equal(seeded.seeded, true);
    assert.equal(existsSync(path.join(baseSketch, ".godot/editor/filesystem_cache10")), true);
    assert.equal(existsSync(path.join(baseSketch, `.godot/imported/${unchangedKey}.ctex`)), true);
    assert.equal(existsSync(path.join(baseSketch, `.godot/imported/${unchangedKey}.md5`)), true);
    assert.equal(existsSync(path.join(baseSketch, `.godot/imported/${trackedKey}.ctex`)), false);
    assert.equal(existsSync(path.join(baseSketch, `.godot/imported/${trackedKey}.md5`)), false);

    assert.equal(
      Math.floor(statSync(path.join(baseSketch, "assets/tracked_same_sec.png")).mtimeMs / 1000) >
        sameSec,
      true,
    );
    assert.equal(
      Math.floor(
        statSync(path.join(baseSketch, "assets/tracked_same_sec.png.import")).mtimeMs / 1000,
      ) > sameSec,
      true,
    );
    assert.equal(
      Math.floor(statSync(path.join(baseSketch, "assets/skewed.png")).mtimeMs / 1000) >
        Math.max(skewHeadSec, sameSec),
      true,
    );
    assert.equal(
      Math.floor(statSync(path.join(baseSketch, "assets/skewed.png.import")).mtimeMs / 1000) >
        Math.max(skewHeadSec, sameSec),
      true,
    );
    assert.equal(
      Math.floor(statSync(path.join(baseSketch, "assets/deleted_on_head.png")).mtimeMs / 1000) >
        sameSec,
      true,
    );
    assert.equal(
      Math.floor(statSync(path.join(baseSketch, "assets/future_cached.png")).mtimeMs / 1000) >
        futureCacheSec,
      true,
    );

    assert.equal(
      statSync(path.join(baseSketch, "assets/unchanged.png")).mtimeMs,
      unchangedTime.getTime(),
    );
    assert.equal(
      statSync(path.join(baseSketch, "assets/unchanged.png.import")).mtimeMs,
      unchangedTime.getTime(),
    );
  } finally {
    spawnSync("git", ["-C", repo, "worktree", "remove", "--force", baseWorktree]);
    rmSync(dir, { recursive: true, force: true });
  }
});

test("dedupePlantJobs merges identical (test, args) without weakening, uses injective keys, and preserves immutability", () => {
  const raw = [
    { test: "tests/a_test.gd", args: ["--plant-x"], checks: ["check A"] },
    { test: "tests/a_test.gd", args: ["--plant-x"], checks: ["check B"] },
  ];
  const rawSnapshot = structuredClone(raw);
  const merged = dedupePlantJobs(raw);
  assert.equal(merged.length, 1);
  assert.deepEqual(merged[0].args, ["--plant-x"]);
  assert.equal(merged[0].flag, "--plant-x");
  assert.deepEqual(merged[0].checks, ["check A", "check B"]);
  assert.deepEqual(raw, rawSnapshot);

  merged[0].args.push("--mutated");
  merged[0].checks.push("mutated");
  assert.deepEqual(raw, rawSnapshot);

  const emptyThenNamed = dedupePlantJobs([
    { test: "tests/a_test.gd", args: ["--plant-mix"], checks: [] },
    { test: "tests/a_test.gd", args: ["--plant-mix"], checks: ["check A"] },
  ]);
  const namedThenEmpty = dedupePlantJobs([
    { test: "tests/a_test.gd", args: ["--plant-mix"], checks: ["check A"] },
    { test: "tests/a_test.gd", args: ["--plant-mix"], checks: [] },
  ]);
  assert.equal(emptyThenNamed.length, 1);
  assert.deepEqual(emptyThenNamed[0].checks, ["check A"]);
  assert.equal(namedThenEmpty.length, 1);
  assert.deepEqual(namedThenEmpty[0].checks, ["check A"]);

  const wrongFailRun = { ok: false, exit: 1, timedOut: false, scriptErrors: 0, checks: ["other"] };
  const rightFailRun = {
    ok: false,
    exit: 1,
    timedOut: false,
    scriptErrors: 0,
    checks: ["check A"],
  };
  assert.equal(judgePlantRun(wrongFailRun, emptyThenNamed[0].checks).caught, false);
  assert.equal(judgePlantRun(wrongFailRun, namedThenEmpty[0].checks).caught, false);
  assert.equal(judgePlantRun(rightFailRun, emptyThenNamed[0].checks).caught, true);
  assert.equal(judgePlantRun(rightFailRun, namedThenEmpty[0].checks).caught, true);

  const overlapping = dedupePlantJobs([
    { test: "tests/a_test.gd", args: ["--plant-dup"], checks: ["A", "B", "A"] },
    { test: "tests/a_test.gd", args: ["--plant-dup"], checks: ["B", "C", "A"] },
  ]);
  assert.equal(overlapping.length, 1);
  assert.deepEqual(overlapping[0].checks, ["A", "B", "C"]);
  assert.deepEqual(dedupePlantJobs(overlapping), overlapping);

  const bare = dedupePlantJobs([
    { test: "tests/a_test.gd", args: ["--plant-bare"], checks: [] },
    { test: "tests/a_test.gd", args: ["--plant-bare"], checks: [] },
  ]);
  assert.equal(bare.length, 1);
  assert.deepEqual(bare[0].checks, []);

  const distinct = dedupePlantJobs([
    { test: "tests/a_test.gd", args: ["--x", "--y"], checks: ["1"] },
    { test: "tests/a_test.gd", args: ["--y", "--x"], checks: ["2"] },
    { test: "tests/b_test.gd", args: ["--x", "--y"], checks: ["3"] },
    { test: "tests/a_test.gd", args: ["--x"], checks: ["4"] },
    { test: "tests/a\0b_test.gd", args: ["--x"], checks: ["5"] },
    { test: "tests/a_test.gd", args: ["b", "--x"], checks: ["6"] },
    { test: "tests/a_test.gd", args: ["b\0--x"], checks: ["7"] },
    { test: "tests/a_test.gd", args: ["--x\0--y"], checks: ["8"] },
    { test: "tests/a_test.gd", checks: ["9"] },
  ]);
  assert.equal(distinct.length, 9);
  assert.deepEqual(dedupePlantJobs(distinct), distinct);
});

test("shardPlantJobs partitions disjointly with duration balance, permutation invariance, timing fallbacks, and bounds checks", () => {
  const jobs = [
    { test: "tests/flume_heavy_test.gd", args: ["--p1"], checks: ["f1"] },
    { test: "tests/flume_heavy_test.gd", args: ["--p2"], checks: ["f2"] },
    { test: "tests/flume_heavy_test.gd", args: ["--p3"], checks: ["f3"] },
    { test: "tests/flume_heavy_test.gd", args: ["--p4"], checks: ["f4"] },
    { test: "tests/trapper_heavy_test.gd", args: ["--t1"], checks: ["t1"] },
    { test: "tests/trapper_heavy_test.gd", args: ["--t2"], checks: ["t2a"] },
    { test: "tests/trapper_heavy_test.gd", args: ["--t2"], checks: ["t2b"] },
    { test: "tests/trapper_heavy_test.gd", args: ["--t3"], checks: ["t3"] },
    { test: "tests/trapper_heavy_test.gd", args: ["--t4"], checks: ["t4"] },
    { test: "tests/trapper_heavy_test.gd", args: ["--t5"], checks: ["t5"] },
    { test: "tests/trapper_heavy_test.gd", args: ["--t6"], checks: ["t6"] },
    ...Array.from({ length: 8 }, (_, i) => ({
      test: "tests/unmeasured_test.gd",
      args: [`--u${i + 1}`],
      checks: [`u${i + 1}`],
    })),
    { test: "tests/fast_tick_test.gd", args: ["--k1"], checks: ["k1"] },
    { test: "tests/fast_tick_test.gd", args: ["--k2"], checks: ["k2"] },
    { test: "tests/fast_tick_test.gd", args: ["--k3"], checks: ["k3"] },
  ];
  const timings = {
    "tests/flume_heavy_test.gd": 120_000,
    "tests/trapper_heavy_test.gd": 110_000,
    "tests/fast_tick_test.gd": 1_000,
  };
  const expectedDeduped = dedupePlantJobs(jobs);
  const jobKey = (job) => JSON.stringify([job.test, job.args]);
  const expectedByKey = new Map(expectedDeduped.map((job) => [jobKey(job), job.checks]));

  for (const total of [1, 2, 3, 4]) {
    const shards = Array.from({ length: total }, (_, i) =>
      shardPlantJobs(jobs, { index: i + 1, total }, timings),
    );
    const seen = new Map();
    for (const shard of shards) {
      for (const job of shard) {
        const key = jobKey(job);
        assert.equal(seen.has(key), false, `duplicate job ${key} in ${total}-shard split`);
        seen.set(key, job.checks);
      }
    }
    assert.deepEqual([...seen.keys()].sort(), [...expectedByKey.keys()].sort());
    for (const [key, checks] of expectedByKey) {
      assert.deepEqual(seen.get(key), checks);
    }
  }

  const unsharded = shardPlantJobs(jobs, null, timings);
  const oneOfOne = shardPlantJobs(jobs, { index: 1, total: 1 }, timings);
  assert.deepEqual(unsharded, oneOfOne);
  assert.equal(unsharded.length, expectedDeduped.length);
  const rankMs = (job) => timings[job.test] ?? DEFAULT_ESTIMATE_MS;
  for (let i = 1; i < unsharded.length; i++) {
    assert.ok(rankMs(unsharded[i - 1]) >= rankMs(unsharded[i]));
  }

  const uniqueJobs = expectedDeduped;
  const reversed = [...uniqueJobs].reverse();
  const rotated = [...uniqueJobs.slice(7), ...uniqueJobs.slice(0, 7)];
  for (let index = 1; index <= 4; index++) {
    const base = shardPlantJobs(uniqueJobs, { index, total: 4 }, timings);
    assert.deepEqual(shardPlantJobs(reversed, { index, total: 4 }, timings), base);
    assert.deepEqual(shardPlantJobs(rotated, { index, total: 4 }, timings), base);
  }

  const fourShards = Array.from({ length: 4 }, (_, i) =>
    shardPlantJobs(uniqueJobs, { index: i + 1, total: 4 }, timings),
  );
  for (const shard of fourShards) {
    assert.equal(shard.filter((job) => job.test === "tests/flume_heavy_test.gd").length, 1);
  }

  const strideNames = [
    ["tests/a_heavy_test.gd", 120_000],
    ["tests/b_tiny_test.gd", 500],
    ["tests/c_tiny_test.gd", 500],
    ["tests/d_tiny_test.gd", 500],
    ["tests/e_heavy_test.gd", 120_000],
    ["tests/f_tiny_test.gd", 500],
    ["tests/g_tiny_test.gd", 500],
    ["tests/h_tiny_test.gd", 500],
    ["tests/i_heavy_test.gd", 120_000],
    ["tests/j_tiny_test.gd", 500],
    ["tests/k_tiny_test.gd", 500],
    ["tests/l_tiny_test.gd", 500],
    ["tests/m_heavy_test.gd", 120_000],
  ];
  const strideJobs = strideNames.map(([testName]) => ({
    test: testName,
    args: ["--plant"],
    checks: ["c"],
  }));
  const strideTimings = Object.fromEntries(strideNames);
  for (let index = 1; index <= 4; index++) {
    const assigned = shardPlantJobs(strideJobs, { index, total: 4 }, strideTimings);
    assert.equal(assigned.filter((job) => job.test.includes("heavy")).length, 1);
  }

  const badTimingJobs = [
    { test: "tests/zero_test.gd", args: ["--p"], checks: ["z"] },
    { test: "tests/neg_test.gd", args: ["--p"], checks: ["n"] },
    { test: "tests/nan_test.gd", args: ["--p"], checks: ["nan"] },
    { test: "tests/undef_test.gd", args: ["--p"], checks: ["u"] },
  ];
  const badTimings = {
    "tests/zero_test.gd": 0,
    "tests/neg_test.gd": -5,
    "tests/nan_test.gd": Number.NaN,
    "tests/undef_test.gd": undefined,
  };
  for (let index = 1; index <= 4; index++) {
    assert.equal(shardPlantJobs(badTimingJobs, { index, total: 4 }, badTimings).length, 1);
  }
  assert.equal(shardPlantJobs(badTimingJobs, { index: 1, total: 4 }, null).length, 1);

  const twoJobs = badTimingJobs.slice(0, 2);
  const sparse = Array.from({ length: 4 }, (_, i) =>
    shardPlantJobs(twoJobs, { index: i + 1, total: 4 }, {}),
  );
  assert.deepEqual(
    sparse.map((s) => s.length),
    [1, 1, 0, 0],
  );
  assert.equal(sparse.flat().length, 2);

  for (const invalid of [
    { index: 0, total: 2 },
    { index: 3, total: 2 },
    { index: 1, total: 0 },
    { index: 1.5, total: 2 },
    { index: 1, total: -1 },
    { index: Number.NaN, total: 2 },
  ]) {
    assert.throws(() => shardPlantJobs(jobs, invalid, timings), /out of range/);
    assert.throws(() => shardPlantJobs([], invalid, timings), /out of range/);
  }
});

test("collectPlantWork parses directives, merges duplicate flags, skips missing files, shards disjointly, and restricts unread to primary shard", () => {
  const sources = {
    "tests/flume_test.gd": [
      "# PLANT --plant-late -> [late check]",
      "# PLANT --plant-never-given-back -> [lens 15 m off: pump], [lens 20 m off: pump], [lens 25 m off: pump]",
      "# PLANT --plant-never-taken -> [horn not painted twice]",
      "# PLANT --plant-never-taken -> [horn stays thinned]",
    ].join("\n"),
    "tests/trapper_test.gd": [
      "# PLANT --plant-no-flight -> [disc flies]",
      "# PLANT --plant-no-flight -> [disc hangs]",
      "# PLANT --plant-bad oops missing arrow",
    ].join("\n"),
    "tests/deleted_test.gd": null,
  };
  const tests = [
    "tests/trapper_test.gd",
    "tests/flume_test.gd",
    "tests/deleted_test.gd",
    "tests/flume_test.gd",
  ];
  const timings = {
    "tests/flume_test.gd": 90_000,
    "tests/trapper_test.gd": 120_000,
  };
  const readSource = (rel) => sources[rel] ?? null;

  const unsharded = collectPlantWork(tests, readSource, { shard: null, timings });
  assert.equal(unsharded.allJobs.length, 4);
  assert.equal(unsharded.jobs.length, 4);
  assert.equal(unsharded.unread.length, 1);
  assert.match(unsharded.unread[0], /sketches\/core-loop\/tests\/trapper_test\.gd:3/);

  const neverTaken = unsharded.allJobs.find((job) => job.flag === "--plant-never-taken");
  assert.deepEqual(neverTaken.checks, ["horn not painted twice", "horn stays thinned"]);
  const noFlight = unsharded.allJobs.find((job) => job.flag === "--plant-no-flight");
  assert.deepEqual(noFlight.checks, ["disc flies", "disc hangs"]);
  const givenBack = unsharded.allJobs.find((job) => job.flag === "--plant-never-given-back");
  assert.deepEqual(givenBack.checks, [
    "lens 15 m off: pump",
    "lens 20 m off: pump",
    "lens 25 m off: pump",
  ]);

  const sharded = Array.from({ length: 4 }, (_, i) =>
    collectPlantWork(tests, readSource, { shard: { index: i + 1, total: 4 }, timings }),
  );
  assert.equal(sharded[0].unread.length, 1);
  assert.deepEqual(sharded[1].unread, []);
  assert.deepEqual(sharded[2].unread, []);
  assert.deepEqual(sharded[3].unread, []);

  const seen = new Set();
  for (const s of sharded) {
    assert.equal(s.allJobs.length, 4);
    for (const job of s.jobs) {
      const key = JSON.stringify([job.test, job.args]);
      assert.equal(seen.has(key), false);
      seen.add(key);
    }
  }
  assert.equal(seen.size, 4);
});

test("shouldSkipEmptyShard skips only when boot, tests, plants, and unread are all absent", () => {
  assert.equal(
    shouldSkipEmptyShard({ runBootHere: false, testCount: 0, plantCount: 0, unreadCount: 0 }),
    true,
  );
  assert.equal(shouldSkipEmptyShard({ runBootHere: false, testCount: 0, plantCount: 0 }), true);
  assert.equal(
    shouldSkipEmptyShard({ runBootHere: false, testCount: 0, plantCount: 1, unreadCount: 0 }),
    false,
  );
  assert.equal(
    shouldSkipEmptyShard({ runBootHere: false, testCount: 0, plantCount: 0, unreadCount: 1 }),
    false,
  );
  assert.equal(
    shouldSkipEmptyShard({ runBootHere: true, testCount: 0, plantCount: 0, unreadCount: 0 }),
    false,
  );
  assert.equal(
    shouldSkipEmptyShard({ runBootHere: false, testCount: 1, plantCount: 0, unreadCount: 0 }),
    false,
  );
  assert.equal(
    shouldSkipEmptyShard({ runBootHere: true, testCount: 2, plantCount: 3, unreadCount: 1 }),
    false,
  );
});

test("the tests that fit the change run before the shortest ones and past the budget", () => {
  const picked = new Map([
    ["tests/short_test.gd", { tier: 2, why: "names it" }],
    ["tests/fit_test.gd", { tier: 3, why: "canary" }],
    ["tests/pack_test.gd", { tier: 0, required: true, why: "pack" }],
  ]);
  const timings = {
    "tests/short_test.gd": 100,
    "tests/fit_test.gd": 40_000,
    "tests/pack_test.gd": 100,
    "tests/endless_test.gd": 400_000,
  };
  const ranked = ["bot_a", "endless_test", "fit_test", "untimed_test", "pack_test"].map((name) => ({
    test: `tests/${name}.gd`,
    score: 1,
  }));
  const bots = (name) => name.includes("bot_");
  assert.equal(addFitting(picked, ranked, { timings, width: 1, bots }), 3);
  assert.equal(picked.get("tests/fit_test.gd").fits, 1);
  assert.equal(picked.get("tests/pack_test.gd").why, "pack");
  assert.ok(!picked.has("tests/endless_test.gd") && !picked.has("tests/bot_a.gd"));
  const out = plan({ picked, timings, budgetMs: 1, width: 1 });
  assert.deepEqual(out.parallel.map((row) => row.test).sort(), [
    "tests/fit_test.gd",
    "tests/pack_test.gd",
    "tests/untimed_test.gd",
  ]);
  assert.deepEqual(
    out.deferred.map((row) => row.test),
    ["tests/short_test.gd"],
  );
});

test("fitting tests stop at their share of time once the first few are in", () => {
  const names = Array.from({ length: 12 }, (_, i) => `tests/t${i}_test.gd`);
  const timings = Object.fromEntries(names.map((name) => [name, 10_000]));
  const picked = new Map();
  const ranked = names.map((name) => ({ test: name, score: 1 }));
  assert.equal(addFitting(picked, ranked, { timings, width: 1 }), 6);
});

test("a change to the game is read on both sides; a change to a test is not one", (t) => {
  const repo = mkdtempSync(path.join(os.tmpdir(), "fit-"));
  t.after(() => rmSync(repo, { recursive: true, force: true }));
  const run = (...args) => execFileSync("git", ["-C", repo, ...args], { encoding: "utf8" }).trim();
  const put = (rel, text) => {
    const file = path.join(repo, "sketches/core-loop", rel);
    mkdirSync(path.dirname(file), { recursive: true });
    writeFileSync(file, text);
  };
  run("init", "-q");
  run("config", "user.email", "t@example.com");
  run("config", "user.name", "t");
  put("src/rig.gd", "func spin_wheel():\n\tone()\n");
  put("tests/far_test.gd", "func _init():\n\tpass\n");
  run("add", ".");
  run("commit", "-qm", "a");
  const base = run("rev-parse", "HEAD");
  put("src/rig.gd", "func spin_wheel():\n\ttwo()\n");
  put("tests/far_test.gd", "func _init():\n\tplay_match()\n");
  run("commit", "-qam", "b");
  const changes = readChanges(base, ["src/rig.gd", "tests/far_test.gd"], { cwd: repo });
  assert.equal(changes.length, 1);
  assert.match(changes[0].old, /one\(\)/);
  assert.match(changes[0].now, /two\(\)/);

  const far = "tests/far_test.gd";
  const read = (text) => {
    const index = indexFromFiles(
      new Map([
        ["src/rig.gd", changes[0].now],
        [far, text],
      ]),
    );
    const known = readTests(index.tests.map((name) => [name, index.files.get(name)]));
    return guardFindings(index, known, changes, {
      touched: ["src/rig.gd", far],
      isNew: new Set([far]),
    });
  };
  assert.match(
    read("func _init():\n\tplay_match()\n")[0],
    /far_test\.gd.*"# guards: src\/rig\.gd spin_wheel"/,
  );
  assert.deepEqual(read("# guards: src/rig.gd spin_wheel\n"), []);
  assert.match(read("# guards: src/rig.gd turn_wheel\n")[0], /turn_wheel, which is gone/);
});

test("--guards-only starts no game and takes no place in the queue, and a guards line that names a gone function is exit 1", (t) => {
  const scripts = path.dirname(fileURLToPath(import.meta.url));
  const repo = realpathSync(mkdtempSync(path.join(os.tmpdir(), "guards-only-")));
  t.after(() => rmSync(repo, { recursive: true, force: true }));
  const run = (...args) => execFileSync("git", args, { cwd: repo, encoding: "utf8" });
  mkdirSync(path.join(repo, "sketches/core-loop/tests"), { recursive: true });
  mkdirSync(path.join(repo, "sketches/core-loop/src"));
  cpSync(scripts, path.join(repo, "scripts"), { recursive: true });
  writeFileSync(path.join(repo, "sketches/core-loop/src/rig.gd"), "func spin():\n\tpass\n");
  const home = mkdtempSync(path.join(os.tmpdir(), "guards-only-home-"));
  t.after(() => rmSync(home, { recursive: true, force: true }));
  const queued = path.join(home, "queued");
  mkdirSync(path.join(home, ".local/bin"), { recursive: true });
  writeFileSync(path.join(home, ".local/bin/cpuq"), `#!/bin/sh\n: > '${queued}'\n`, {
    mode: 0o755,
  });
  const env = { ...process.env, HOME: home, GODOT_BIN: "/no/engine" };
  // quirk: each of these alone keeps a job out of the queue, which would hide that this one asks for a place.
  for (const name of ["CPUQ_HELD", "CI", "GITHUB_ACTIONS", "NODE_TEST_CONTEXT"]) delete env[name];
  run("init", "-q", "-b", "trunk");
  for (const [guards, status] of [
    ["spin", 0],
    ["turn", 1],
  ]) {
    writeFileSync(
      path.join(repo, "sketches/core-loop/tests/one_test.gd"),
      `extends SceneTree\n# guards: src/rig.gd ${guards}\n`,
    );
    run("add", ".");
    run("-c", "user.name=t", "-c", "user.email=t@localhost", "commit", "-q", "-m", guards);
    const res = spawnSync(
      process.execPath,
      [path.join(repo, "scripts/sketch-fast.mjs"), "--guards-only", "--base", "HEAD"],
      { cwd: repo, encoding: "utf8", env },
    );
    assert.equal(res.status, status, res.stderr + res.stdout);
    assert.doesNotMatch(res.stdout, /^selected /m);
    assert.equal(existsSync(queued), false);
    const onGitHub = spawnSync(
      process.execPath,
      [path.join(repo, "scripts/sketch-fast.mjs"), "--guards-only", "--base", "HEAD"],
      { cwd: repo, encoding: "utf8", env: { ...env, GITHUB_ACTIONS: "true" } },
    );
    assert.deepEqual(
      onGitHub.stdout.match(/^::error .*$/gm),
      status ? ["::error title=tests say what they guard and what turns them red::1 to say"] : null,
    );
  }
  const workflow = readFileSync(path.join(scripts, "../.github/workflows/ci.yml"), "utf8");
  const lint = workflow.split(/^ {2}(?=\S)/m).find((job) => job.startsWith("lint:"));
  assert.match(lint, /sketch-fast\.mjs --guards-only --base "\$PR_BASE_SHA"/);
});

test("a test that only gained a guards line is not a changed test", () => {
  const part = (name, lines) =>
    `diff --git a/sketches/core-loop/tests/${name} b/sketches/core-loop/tests/${name}\n--- a/x\n+++ b/x\n${lines}\n`;
  const diff = [
    part("said_test.gd", "@@ -1,0 +2 @@\n+# guards: src/a.gd one"),
    part("both_test.gd", "@@ -1,0 +2 @@\n+# guards: src/a.gd one\n@@ -9 +10 @@\n-\tx()\n+\ty()"),
    part("mode_test.gd", "old mode 100644\nnew mode 100755"),
  ].join("");
  assert.deepEqual([...guardsOnly(diff)], ["tests/said_test.gd"]);
});

test("a change to the code runs the plants of the tests that fit it best, the cheap ones", () => {
  const picked = new Map([
    ["a", { fits: 1 }],
    ["b", { fits: 2 }],
    ["c", { fits: 3 }],
    ["d", { fits: 9 }],
    ["e", { tier: 1 }],
    ["f", { fits: 4 }],
    ["g", { fits: 5 }],
  ]);
  const timings = { a: 30_000, b: 10_000, c: 1_000, d: 100, e: 100, g: 200 };
  const plants = { a: 2, b: 2, c: 0, d: 1, e: 1, f: 1, g: 1 };
  assert.deepEqual(
    coveringPlants(picked, (name) => plants[name], timings),
    ["g", "b", "a"],
  );
  assert.deepEqual(
    coveringPlants(picked, (name) => plants[name] * 2, timings),
    ["g", "b"],
  );
});

test("a new plant flag needs its PLANT line; an old one is left alone", () => {
  const ask = 'if T.plant_active("--plant-late"):';
  assert.deepEqual(undeclaredPlants(ask), ["--plant-late"]);
  assert.deepEqual(undeclaredPlants(ask, ask), []);
  assert.deepEqual(undeclaredPlants(`# PLANT --plant-late -> [the end]\n${ask}`), []);
});

test("a test no pull request has time for goes to the full run, unless it is the one that changed", () => {
  const long = "# smoke: timeout=600s\nextends SceneTree\n";
  assert.equal(outlastsPull(long, undefined), true);
  assert.equal(outlastsPull(long, 40_000), false);
  assert.equal(outlastsPull(long, 416), true, "a time from a run that broke off");
  assert.equal(outlastsPull(long, 300_000), true);
  assert.equal(outlastsPull("extends SceneTree\n", undefined), false);
  assert.equal(outlastsPull("# smoke: solo timeout=3600s\n", 300_000), true);
  const picked = new Map([
    ["tests/fits_test.gd", { tier: 2, fits: 1, why: "fits" }],
    ["tests/changed_test.gd", { tier: 0, why: "changed" }],
  ]);
  const out = plan({ picked, timings: {}, budgetMs: 1e9, width: 1, tooLong: () => true });
  assert.deepEqual(
    out.parallel.map((row) => row.test),
    ["tests/changed_test.gd"],
  );
  assert.deepEqual(
    out.deferred.map((row) => row.test),
    ["tests/fits_test.gd"],
  );
  const apart = plan({
    picked,
    timings: {},
    budgetMs: 1e9,
    width: 1,
    apart: (one) => one === "tests/changed_test.gd",
  });
  assert.deepEqual(apart.alone, ["tests/changed_test.gd"]);
  assert.deepEqual(
    apart.parallel.map((row) => row.test),
    ["tests/fits_test.gd"],
    "only a changed test is handed on, and it is not played twice",
  );
});

test("a pull request's budget counts GitHub's seconds, and never drops a test that is pinned", () => {
  const github = budgetMsOf({ budgetS: 168, ciGodotOnly: true });
  assert.equal(Math.round(github), 100_000);
  assert.equal(budgetMsOf({ budgetS: 168, ciGodotOnly: false }), 168_000);
  const runner = readFileSync(new URL("./sketch-fast.mjs", import.meta.url), "utf8");
  assert.match(runner, /budgetMs: budgetMsOf\(options\)/, "the lane uses it");
  const picked = new Map([
    ["tests/required_test.gd", { tier: 2, required: true, why: "required" }],
    ["tests/fits_test.gd", { tier: 2, fits: 1, why: "fits" }],
    ["tests/changed_test.gd", { tier: 0, why: "changed" }],
    ["tests/names_test.gd", { tier: 1, why: "names it" }],
  ]);
  const timings = Object.fromEntries([...picked.keys()].map((name) => [name, 30_000]));
  const kept = (budgetMs) => plan({ picked, timings, budgetMs, width: 1 }).parallel.length;
  assert.equal(kept(168_000), 4);
  assert.equal(kept(github), 3);
  assert.equal(kept(1), 3);
});

test("a long test that a pull request does run gets the time it asks for, up to 15 minutes", () => {
  assert.equal(pullTimeoutMs("# smoke: timeout=600s\n", undefined, {}), 600_000);
  assert.equal(pullTimeoutMs("# smoke: timeout=3600s\n", undefined, {}), 900_000);
  assert.equal(pullTimeoutMs("extends SceneTree\n", undefined, {}), 180_000);
  assert.equal(pullTimeoutMs("# smoke: bots timeout=1500s\n", undefined, {}), 1_500_000);
  const runner = readFileSync(new URL("./sketch-fast.mjs", import.meta.url), "utf8");
  assert.match(runner, /const limitFor = \(test\) =>\s*pullTimeoutMs\(/, "the runner uses it");
});

test("a new test has a minute, a slower one says why, an old one is left alone", () => {
  const rows = [
    { test: "new", ok: true, ms: 70_000 },
    { test: "said", ok: true, ms: 70_000 },
    { test: "quick", ok: true, ms: 5_000 },
    { test: "old", ok: true, ms: 70_000 },
  ];
  const source = (name) =>
    name === "said" ? "# slow: rides a whole park\n" : "extends SceneTree\n";
  const isNew = new Set(["new", "said", "quick"]);
  const slowAt = (ciGodotOnly, all = rows) => slowNewTests(all, isNew, source, { ciGodotOnly });
  assert.deepEqual(slowAt(false), ["new took 70 s"]);
  assert.deepEqual(slowAt(true), [], "GitHub takes 1.68 times as long over the same test");
  assert.deepEqual(slowAt(true, [{ test: "new", ok: true, ms: 110_000 }]), ["new took 110 s"]);
});

test("a slow new test turns its own pull request red and is only named in a batch", () => {
  const verdict = (slow, joined) => slowTestsVerdict(slow, { joined, ciGodotOnly: true });
  const alone = verdict(["new took 110 s"], false);
  assert.equal(alone.ok, false);
  assert.match(alone.note, /^new took 110 s; \d+ s is the limit/);
  assert.deepEqual(verdict(["new took 110 s"], true), {
    ok: true,
    note: `only reported in a batch: ${alone.note}`,
  });
  for (const joined of [false, true]) assert.deepEqual(verdict([], joined), { ok: true });
});

test("the plant line tells the dead ones of the trunk from the caught ones", () => {
  assert.equal(plantNote([{ caught: true }]), "1 plant caught");
  assert.equal(
    plantNote([{ caught: true }, { was_dead: true }]),
    "1 plant caught, 1 dead before this change",
  );
});

test("work that is not committed is named, and with no commit at all the run stops", () => {
  const status =
    " M sketches/core-loop/src/game.gd\n?? notes.txt\n?? sketches/core-loop/tests/new_test.gd\n";
  const loose = uncommittedCode(status);
  assert.deepEqual(loose, [
    "sketches/core-loop/src/game.gd",
    "sketches/core-loop/tests/new_test.gd",
  ]);
  assert.equal(unseenWork(loose, 0).stop, true);
  assert.equal(unseenWork(loose, 2).stop, false);
  assert.match(unseenWork(loose, 2).text, /game\.gd, .*new_test\.gd/);
  assert.equal(unseenWork([], 0), null);
});

test("a test the change deletes is not read, and the ones that stand are", () => {
  const changed = ["tests/gone_test.gd", "tests/here_test.gd", "src/rig.gd"];
  const exists = (rel) => rel !== "tests/gone_test.gd";
  assert.deepEqual(standingTests(changed, exists), ["tests/here_test.gd"]);
});

test("a test too long for a pull request is owed when it guards a changed function and was not played", () => {
  const guards = (rel, name) => `# guards: ${rel} ${name}\n`;
  const known = readTests([
    ["tests/owed_test.gd", guards("src/a.gd", "hit")],
    ["tests/played_test.gd", guards("src/a.gd", "hit")],
    ["tests/short_test.gd", guards("src/a.gd", "hit")],
    ["tests/other_function_test.gd", guards("src/a.gd", "miss")],
    ["tests/other_file_test.gd", guards("src/b.gd", "hit")],
    ["tests/unguarded_test.gd", ""],
  ]);
  const owed = guardedButUnplayed({
    known,
    parts: [{ rel: "src/a.gd", name: "hit" }],
    played: new Set(["tests/played_test.gd"]),
    isOwed: (name) => name !== "tests/short_test.gd",
  });
  assert.deepEqual(owed, ["tests/owed_test.gd"]);
});

test("a list of owed full runs is read only for its own commit and only when it names tests", () => {
  const list = (head, tests) => JSON.stringify({ head, tests });
  assert.deepEqual(readOwed(list("abc", ["tests/a_test.gd"]), "abc"), ["tests/a_test.gd"]);
  assert.throws(() => readOwed(list("old", ["tests/a_test.gd"]), "abc"), /is for old/);
  assert.throws(() => readOwed(list("abc"), "abc"), /names no tests/);
  assert.throws(() => readOwed(list("abc", ["src/a.gd"]), "abc"), /names no tests/);
});

test("one stop is final in a full run and where one follows; otherwise a stopped test is run again", async () => {
  const runs = async (stoppedIsFinal) => {
    let again = 0;
    const first = { timedOut: true, scriptErrors: 0 };
    const { kind } = await confirmFailure({
      first,
      stoppedIsFinal,
      rerunHead: async () => (again++, first),
      runOnBase: async () => null,
    });
    return [kind, again];
  };
  assert.deepEqual(await runs(true), ["no-verdict", 0]);
  assert.deepEqual(await runs(false), ["no-verdict", 1]);
  const asked = (...args) => sketchFast.oneStopIsFinal(parseArgs(args));
  assert.equal(asked("--full", "owed.json"), true);
  assert.equal(asked("--owe", "owed.json"), true, "its full run follows in the next step");
  assert.equal(asked(), false, "on a person's computer nothing follows");
});

test("a test told over several files is found with all of them, and its unplayed files are owed", () => {
  const head = ["tests/long_test.gd", "extends SceneTree\n"];
  const more = ["tests/long_more_test.gd", 'extends "res://tests/long_test.gd"\n'];
  const lone = ["tests/lone_test.gd", "extends SceneTree\n"];
  assert.deepEqual([...shareFiles([head, more, lone])].sort(), [more[0], head[0]]);

  const dir = path.join(import.meta.dirname, "..", "sketches", "core-loop");
  const names = readdirSync(path.join(dir, "tests")).filter((name) => name.endsWith("_test.gd"));
  const texts = names.map((name) => [
    `tests/${name}`,
    readFileSync(path.join(dir, "tests", name), "utf8"),
  ]);
  const shares = shareFiles(texts);
  // quirk: off_shift_parts_test has a like name but is a test of its own.
  const family = texts
    .map(([name]) => name)
    .filter((name) =>
      /\/(boss_win_fall|enemy_ground|off_shift|wreck_pose)(?!_parts)\w*_test\.gd$/.test(name),
    );
  assert.deepEqual(
    family.filter((name) => !shares.has(name)),
    [],
  );
  assert.ok(!shares.has("tests/off_shift_parts_test.gd"));

  const guard = "# guards: src/a.gd hit\n";
  const known = readTests([head, more, lone].map(([name, text]) => [name, text + guard]));
  const owed = guardedButUnplayed({
    known,
    parts: [{ rel: "src/a.gd", name: "hit" }],
    played: new Set([head[0]]),
    isOwed: (name) => shareFiles([head, more, lone]).has(name),
  });
  assert.deepEqual(owed, [more[0]]);
});

test("every file a SHARES table names guards all that its head file guards", () => {
  const dir = path.join(import.meta.dirname, "..", "sketches", "core-loop", "tests");
  const guarded = (name) =>
    guardsOf(readFileSync(path.join(dir, `${name}.gd`), "utf8")).map((g) => `${g.rel} ${g.name}`);
  // quirk: these two families give each file guards of its own, by what its part looks at.
  const apart = new Set(["camp_tumble_test.gd", "smash_groups_test.gd"]);
  let tables = 0;
  const missing = [];
  for (const file of readdirSync(dir).filter((name) => name.endsWith("_test.gd"))) {
    const text = readFileSync(path.join(dir, file), "utf8");
    const table = /^const SHARES := \{([^}]*)\}/m.exec(text)?.[1];
    if (!table || apart.has(file)) continue;
    tables += 1;
    const wanted = guarded(file.slice(0, -3));
    for (const [, name] of table.matchAll(/"(\w+_test)"\s*:/g)) {
      const has = new Set(guarded(name));
      missing.push(...wanted.filter((one) => !has.has(one)).map((one) => `${name}.gd: ${one}`));
    }
  }
  assert.ok(tables > 0, "no SHARES table found");
  assert.deepEqual(missing, []);
});

test("a run waits for a place in the queue unless a look says that no engine starts", () => {
  const asked = [];
  const waits = (argv, looked) =>
    needsPlace(argv, (args) => {
      asked.push(args);
      return looked;
    });
  const quiet = { status: 0, stdout: "selected 0 tests\nstarts no engine\n" };
  assert.equal(waits(["--base", "x"], quiet), false);
  assert.equal(waits(["--base", "x"], { status: 2, stdout: "" }), false);
  assert.equal(waits(["--base", "x"], { status: 0, stdout: "selected 0 tests\n" }), true);
  assert.equal(waits(["--base", "x"], { ...quiet, status: 1 }), true);
  assert.equal(waits(["--base", "x"], { status: null, stdout: null }), true);
  assert.deepEqual(asked[0], ["--dry-run", "--base", "x"]);
  asked.length = 0;
  assert.equal(waits(["--pre", "12"], quiet), true);
  assert.equal(waits(["--guards-only"], quiet), false);
  assert.deepEqual(asked, [], "the look itself can fetch or take long here");
  assert.throws(() => parseArgs(["--receipt", "--guards-only"]), /--receipt requires a value/);
  assert.throws(() => parseArgs(["--receipt"]), /--receipt requires a value/);
  const runner = readFileSync(new URL("./sketch-fast.mjs", import.meta.url), "utf8");
  assert.ok(
    runner.includes(
      "if (queueTicket(job) && needsPlace(process.argv.slice(2), look)) await enterQueue(job);",
    ),
  );
});

test("a changed test that also fits the change best is still a changed one, so its length never drops it", () => {
  const picked = new Map([["tests/long_test.gd", { tier: 0, why: "changed" }]]);
  addFitting(picked, [{ test: "tests/long_test.gd" }], { timings: {}, width: 4 });
  const out = plan({ picked, timings: {}, budgetMs: 1e9, width: 4, tooLong: () => true });
  assert.deepEqual(out.deferred, []);
  assert.equal(out.parallel[0].test, "tests/long_test.gd");
});

test("a time beside other games is never taken for the time of a test", () => {
  const results = [
    { test: "tests/a_test.gd", ok: true, ms: 200, beside: true },
    { test: "tests/b_test.gd", ok: true, ms: 100 },
  ];
  assert.deepEqual(timingsFromReceipt({ results }), { "tests/b_test.gd": 100 });
});

test("over its limit without company, or long for a new test: a solo test plays again alone", () => {
  const runner = readFileSync(new URL("./sketch-fast.mjs", import.meta.url), "utf8");
  assert.match(runner, /ms > limitFor\(row\.test\) && running\.size === 0/);
  assert.match(runner, /doubt: \(row, \{ ms \}\)[\s\S]{0,300}slowNewTests\(/);
});
