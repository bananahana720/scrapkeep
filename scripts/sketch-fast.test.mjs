import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import "./lib/receipt.test.mjs";
import { citedPages } from "./ci/affected.mjs";
import { shuffleFiles } from "./ci/node-tests.mjs";
import { mainRedLedger, parseLedger } from "./known-failing.mjs";
import {
  godotRun,
  interpretBatchOutput,
  nodeTestsForPaths,
  defaultWidth,
  mergedBranch,
  carriedPrs,
  failingChecks,
  hygieneFindings,
  bridgeFindings,
  canaries,
  classify,
  folderGuards,
  cacheableBaseRun,
  settleBaseEntry,
  trustedBaseEntry,
  LEDGER_FLAKE_RUNS,
  classifyFailure,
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
  unmatchedTestPatterns,
  runBootTask,
  seedBaseGodot,
  shardLanePlan,
  shouldRunBoot,
  splitBatch,
  takeBatchPacked,
  placeholderIncrease,
  plan,
  referrers,
  selectTests,
  baseTexts,
  timingsFromReceipt,
  DEFAULT_ESTIMATE_MS,
  usableBaseRun,
  LOG_HEAD_LINES,
  LOG_TAIL_LINES,
  cappedLog,
  failedRunLog,
  failedRunLogName,
  redRunKeeper,
  requeuedRows,
  runsToSettle,
  receiptBaseName,
  signalReason,
  checkLabels,
  removedChecks,
  checksRemoved,
  nothingCompared,
  longestStages,
} from "./sketch-fast.mjs";
import { IMPORT_TRIES, importTry, importWithRetry, scriptErrorCount } from "./sketch-smoke.mjs";
import { cwdDecidesRepository, git } from "./lib/git.mjs";
import { runProcess } from "./lib/proc.mjs";

const files = (entries) => indexFromFiles(new Map(Object.entries(entries)));
const READER = 'const SourceScan := preload("res://tests/support/source_scan.gd")\n';
const GUARD = {
  "tests/support/source_scan.gd": "",
  "tests/folder_guard_test.gd": READER + 'SourceScan.sources(_t, ["res://src"])',
};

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

test("classify gives a cited page outside the sketch the Godot stage under its res:// name and keeps its usual route", () => {
  const outside = citedPages().filter((page) => !page.startsWith("sketches/core-loop/"));
  assert.ok(outside.length > 0);
  for (const page of outside) {
    const out = classify([page]);
    assert.deepEqual(out.godot, [path.posix.relative("sketches/core-loop", page)], page);
    if (page.endsWith(".md")) assert.deepEqual(out.docs, [page], page);
  }
  assert.deepEqual(classify(["docs/art/reference/MOTION-SPEC.md"]), {
    godot: ["../../docs/art/reference/MOTION-SPEC.md"],
    node: [],
    docs: ["docs/art/reference/MOTION-SPEC.md"],
    other: [],
  });
  assert.deepEqual(classify(["docs/art/reference/GROUNDING.md", "scripts/x.mjs"]), {
    godot: [],
    node: ["scripts/x.mjs"],
    docs: ["docs/art/reference/GROUNDING.md"],
    other: [],
  });
});

test("a change to the motion spec alone picks unit_suite_test at tier 0", () => {
  const index = files({
    "tests/unit_suite_test.gd": "",
    "tests/unit/code_citations_case.gd":
      'const CITING: Array[String] = [\n\t"res://../../docs/art/reference/MOTION-SPEC.md",\n]\n',
  });
  const { picked } = selectTests(index, classify(["docs/art/reference/MOTION-SPEC.md"]).godot);
  assert.deepEqual(picked.get("tests/unit_suite_test.gd"), {
    tier: 0,
    why: "always (content pins)",
  });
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

test("selection reads code and machine-read headers: a name or a folder scan said only in a comment picks nothing", () => {
  const index = files({
    ...GUARD,
    "src/a.gd": "extends Node\n",
    "src/b.gd": "extends Node # once loaded res://src/a.gd\n",
    "tests/said_test.gd": "extends SceneTree\n# leans on res://src/a.gd\n",
    "tests/header_test.gd": "extends SceneTree\n# fast-lane sources: res://src/a.gd\n",
    "tests/code_test.gd": 'extends SceneTree\nconst A := preload("res://src/a.gd")\n',
    "tests/scan_said_test.gd": "extends SceneTree\n# source_scan.gd .matching( once lived here\n",
    "tests/quirk_test.gd": "extends SceneTree\n# quirk: Godot reads res://src/a.gd early\n",
    "addons/x/y.gd": 'const L := "res://src/a.gd" # an addon is read as written\nvar s := "o\n',
  });
  assert.deepEqual(referrers(index, "src/a.gd").sort(), [
    "addons/x/y.gd",
    "tests/code_test.gd",
    "tests/header_test.gd",
  ]);
  assert.deepEqual(folderGuards(index), ["tests/folder_guard_test.gd"]);
  assert.throws(
    () => files({ ...GUARD, "src/open.gd": 'var a := "open\n' }),
    /cannot judge the comments of src\/open\.gd/,
  );
});

test("selection takes changed tests, direct and stem-named tests, and one step through non-hub files", () => {
  const index = files({
    ...GUARD,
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

test("a change picks every top-level test that loads a test naming it, however many tests away", () => {
  const index = files({
    ...GUARD,
    "src/core/leaf.gd": "",
    "tests/direct_test.gd": 'preload("res://src/core/leaf.gd")',
    "tests/extends_direct_test.gd": 'extends "res://tests/direct_test.gd"\n',
    "tests/loads_extender_test.gd": 'const E := preload("res://tests/extends_direct_test.gd")\n',
    "tests/unrelated_test.gd": "extends SceneTree\n",
  });
  const { picked } = selectTests(index, ["src/core/leaf.gd"]);
  assert.deepEqual([...picked.keys()].sort(), [
    "tests/direct_test.gd",
    "tests/extends_direct_test.gd",
    "tests/folder_guard_test.gd",
    "tests/loads_extender_test.gd",
  ]);
  assert.deepEqual(picked.get("tests/direct_test.gd"), { tier: 1, why: "names src/core/leaf.gd" });
  for (const reader of ["tests/extends_direct_test.gd", "tests/loads_extender_test.gd"])
    assert.deepEqual(picked.get(reader), {
      tier: 1,
      why: "reaches tests/direct_test.gd, which names src/core/leaf.gd",
    });
  assert.equal(picked.has("tests/unrelated_test.gd"), false);
});

test("a hub's own tests are selected but nothing is reached through a hub", () => {
  const entries = { ...GUARD, "src/leaf.gd": "", "src/hub.gd": 'preload("res://src/leaf.gd")' };
  for (let i = 0; i < 4; i++) entries[`tests/h${i}_test.gd`] = 'preload("res://src/hub.gd")';
  const index = files(entries);
  const throughHub = selectTests(index, ["src/leaf.gd"], { hub: 3 });
  assert.deepEqual([...throughHub.picked.keys()], ["tests/folder_guard_test.gd"]);
  const hubChanged = selectTests(index, ["src/hub.gd"], { hub: 3 });
  assert.deepEqual([...hubChanged.picked.keys()].sort(), [
    "tests/folder_guard_test.gd",
    "tests/h0_test.gd",
    "tests/h1_test.gd",
    "tests/h2_test.gd",
    "tests/h3_test.gd",
  ]);
  assert.deepEqual(hubChanged.hubs, ["src/hub.gd"]);
});

test("a changed script under src/ or tools/ picks every top-level test that scans folders through the shared reader", () => {
  const index = files({
    ...GUARD,
    "tests/ui_guard_test.gd": READER + 'SourceScan.matching(_t, ["res://src/ui"], PATTERN)',
    "tests/rows_guard_test.gd": READER + 'SourceScan.captures(_t, ["res://src/core"], PATTERN)',
    "tests/one_file_test.gd": READER + 'SourceScan.text(_t, "res://src/core/flow.gd")',
    "tests/other_sources_test.gd": "var all := Library.sources(_t)",
    "tests/unit/deep_case.gd": READER + 'SourceScan.sources(_t, ["res://src"])',
    "src/world/anything.gd": "",
    "tools/anything_tool.gd": "",
  });
  const guards = [
    "tests/folder_guard_test.gd",
    "tests/rows_guard_test.gd",
    "tests/ui_guard_test.gd",
  ];
  for (const rel of [
    "src/world/anything.gd",
    "tools/anything_tool.gd",
    "src/world/new_unreferenced.gd",
  ]) {
    const { picked } = selectTests(index, [rel]);
    assert.deepEqual([...picked.keys()].sort(), guards, rel);
    assert.equal(picked.get("tests/ui_guard_test.gd").why, `folder guard: ${rel}`, rel);
  }
  for (const rel of [
    "assets/models/x.glb",
    "src/world/park/park_dam.json",
    "tests/one_file_test.gd",
  ])
    assert.equal(selectTests(index, [rel]).picked.has("tests/ui_guard_test.gd"), false, rel);
});

test("the folder guards and the tests that read a changed file's source are tier 0, so a tight budget defers only behaviour picks", () => {
  const index = files({
    ...GUARD,
    "tests/ui_guard_test.gd": READER + 'SourceScan.matching(_t, ["res://src/ui"], PATTERN)',
    "tests/one_file_test.gd": READER + 'SourceScan.text(_t, "res://src/core/flow.gd")',
    "tests/behaviour_test.gd": 'preload("res://src/core/flow.gd")',
    "tests/said_reader_test.gd":
      'preload("res://src/core/flow.gd")\n# once read through res://tests/support/source_scan.gd\n',
    "src/core/flow.gd": "",
  });
  const { picked } = selectTests(index, ["src/core/flow.gd"]);
  assert.deepEqual(Object.fromEntries([...picked].map(([test, row]) => [test, row.tier])), {
    "tests/folder_guard_test.gd": 0,
    "tests/ui_guard_test.gd": 0,
    "tests/one_file_test.gd": 0,
    "tests/behaviour_test.gd": 1,
    "tests/said_reader_test.gd": 1,
  });
  assert.equal(picked.get("tests/one_file_test.gd").why, "names src/core/flow.gd");
  assert.equal(picked.get("tests/ui_guard_test.gd").why, "folder guard: src/core/flow.gd");
  const out = plan({
    picked,
    timings: { "tests/behaviour_test.gd": 1000, "tests/said_reader_test.gd": 1000 },
    budgetMs: 1000,
    width: 1,
  });
  assert.deepEqual(
    out.deferred.map((row) => row.test),
    ["tests/behaviour_test.gd", "tests/said_reader_test.gd"],
  );
  assert.deepEqual(out.parallel.map((row) => row.test).sort(), [
    "tests/folder_guard_test.gd",
    "tests/one_file_test.gd",
    "tests/ui_guard_test.gd",
  ]);
});

test("a test that reads a changed file other than a script through the shared reader is tier 0 too", () => {
  const index = files({
    ...GUARD,
    "tests/rows_reader_test.gd": READER + 'SourceScan.text(_t, "res://src/core/flow.json")',
    "tests/rows_behaviour_test.gd": 'var rows := load("res://src/core/flow.json")',
    "src/core/flow.json": "{}",
  });
  const { picked } = selectTests(index, ["src/core/flow.json"]);
  assert.deepEqual(Object.fromEntries([...picked].map(([test, row]) => [test, row.tier])), {
    "tests/rows_reader_test.gd": 0,
    "tests/rows_behaviour_test.gd": 1,
  });
});

test("a top-level test that reaches a folder scan through one other test file is a folder guard", () => {
  const index = files({
    ...GUARD,
    "tests/support/scanner.gd": READER + 'SourceScan.sources(t, ["res://src/world"])',
    "tests/through_helper_test.gd": 'const Scanner := preload("res://tests/support/scanner.gd")',
    "tests/through_guard_test.gd": 'const Guard := preload("res://tests/folder_guard_test.gd")',
    "tests/support/one_file.gd": READER + 'SourceScan.text(t, "res://src/core/flow.gd")',
    "tests/through_one_file_test.gd": 'const One := preload("res://tests/support/one_file.gd")',
  });
  const { picked } = selectTests(index, ["src/world/anything.gd"]);
  assert.deepEqual([...picked.keys()].sort(), [
    "tests/folder_guard_test.gd",
    "tests/through_guard_test.gd",
    "tests/through_helper_test.gd",
  ]);
  assert.equal(
    picked.get("tests/through_helper_test.gd").why,
    "folder guard: src/world/anything.gd",
  );
});

test("a top-level test that reaches a folder scan through two other test files is a folder guard", () => {
  const index = files({
    ...GUARD,
    "tests/support/scanner.gd": READER + 'SourceScan.captures(t, ["res://src"], PATTERN)',
    "tests/support/rows.gd": 'const Scanner := preload("res://tests/support/scanner.gd")',
    "tests/two_hops_test.gd": 'const Rows := preload("res://tests/support/rows.gd")',
    "tests/unrelated_test.gd": "",
  });
  const { picked } = selectTests(index, ["tools/anything_tool.gd"]);
  assert.deepEqual([...picked.keys()].sort(), [
    "tests/folder_guard_test.gd",
    "tests/two_hops_test.gd",
  ]);
});

test("a folder guard is also a test that lists a folder of scanning helpers, builds a path from parts, or calls the reader by a string name", () => {
  const scan = 'SourceScan.sources(t, ["res://src"])';
  const index = files({
    "tests/support/source_scan.gd": "",
    "tests/unit/scan_case.gd": READER + scan,
    "tests/suite_test.gd":
      'const CASE_DIR := "res://tests/unit/"\nfunc _run() -> void:\n\tfor file in DirAccess.get_files_at(CASE_DIR):\n\t\tload(CASE_DIR + file)',
    "tests/checks/scanner.gd": READER + scan,
    "tests/parts_test.gd": 'var s = load("res://tests/" + "checks/scanner.gd")',
    "tests/built_reader_test.gd":
      'const S := preload("res://tests/support/" + "source_scan.gd")\nvar all = S.sources(t, ["res://src"])',
    "tests/by_name_test.gd": READER + 'var rows = SourceScan.call("captures", t, ["res://src"], P)',
    "tests/plain_test.gd":
      'const T := preload("res://tests/support/t.gd")\nvar s := "my_scanner.gd"',
    "tests/one_file_test.gd": READER + 'SourceScan.text(_t, "res://src/core/flow.gd")',
  });
  assert.deepEqual([...selectTests(index, ["src/world/a.gd"]).picked.keys()].sort(), [
    "tests/built_reader_test.gd",
    "tests/by_name_test.gd",
    "tests/parts_test.gd",
    "tests/suite_test.gd",
  ]);
});

test("a test that only mentions a folder of scanning tests is not a folder guard; one that lists it is", () => {
  const index = (extra) =>
    files({
      ...GUARD,
      "tests/note_test.gd": `const HOME := "res://tests/"\nconst HINT := 'res://tests'\nfunc _run() -> void:\n\tprint("run the tests under %s" % HOME)\n${extra}`,
    });
  const picked = (extra) => [...selectTests(index(extra), ["src/world/a.gd"]).picked.keys()].sort();
  assert.deepEqual(picked(""), ["tests/folder_guard_test.gd"]);
  assert.deepEqual(picked("\tvar names := DirAccess.get_files_at(HOME)\n"), [
    "tests/folder_guard_test.gd",
    "tests/note_test.gd",
  ]);
  assert.deepEqual(picked("\tvar dir := DirAccess.open(HINT)\n"), [
    "tests/folder_guard_test.gd",
    "tests/note_test.gd",
  ]);
});

test("no row a warm batch takes carries earlier runs: plan's rows carry none, and a row handed back from a batch runs alone", () => {
  const { parallel } = plan({
    picked: new Map([
      ["tests/a_test.gd", { tier: 0, why: "changed" }],
      ["tests/b_test.gd", { tier: 1, why: "direct" }],
    ]),
    timings: {},
    budgetMs: 900_000,
    width: 2,
  });
  assert.equal(parallel.length, 2);
  for (const row of parallel) assert.equal(Object.hasOwn(row, "earlier"), false, row.test);
  const back = requeuedRows(parallel, {
    unfinished: ["tests/a_test.gd", "tests/b_test.gd"],
    earlier: { "tests/a_test.gd": [{ test: "tests/a_test.gd", ok: false }] },
  });
  for (const row of back) assert.equal(row.alone, true, row.test);
});

test("the folder-guard selection fails when no top-level test scans folders through the shared reader", () => {
  const index = files({
    "tests/support/source_scan.gd": "",
    "tests/one_file_test.gd": READER + 'SourceScan.text(_t, "res://src/core/flow.gd")',
    "tests/other_sources_test.gd": "var all := Library.sources(_t)",
    "tests/unit/deep_case.gd": READER + 'SourceScan.sources(_t, ["res://src"])',
    "src/core/flow.gd": "",
  });
  for (const rel of ["src/core/flow.gd", "tools/anything_tool.gd"])
    assert.throws(() => selectTests(index, [rel]), /no top-level test scans folders/, rel);
  assert.throws(() => selectTests(files({}), ["src/a.gd"]), /no top-level test scans folders/);
  assert.equal(selectTests(index, ["assets/x.bin"]).picked.size, 0);
});

test("the folder-guard search reads the index the same number of times however many files it reaches", () => {
  const reads = (hops) => {
    const entries = { ...GUARD };
    for (let at = 0; at < hops; at++)
      entries[`tests/support/hop_${at}.gd`] =
        `const N := preload("res://${at === 0 ? "tests/folder_guard_test.gd" : `tests/support/hop_${at - 1}.gd`}")`;
    entries["tests/chain_test.gd"] = `const N := preload("res://tests/support/hop_${hops - 1}.gd")`;
    const counted = new Map(Object.entries(entries));
    let walks = 0;
    for (const name of ["entries", "keys", "values", Symbol.iterator]) {
      const own = counted[name].bind(counted);
      counted[name] = () => {
        walks++;
        return own();
      };
    }
    const guards = selectTests(indexFromFiles(counted), ["src/world/a.gd"]).picked;
    assert.ok(guards.has("tests/chain_test.gd"), `chain of ${hops}`);
    return walks;
  };
  assert.equal(reads(40), reads(2));
});

test("unit_suite always runs, park data pulls every park test, and movement changes name shard proofs", () => {
  const index = files({
    ...GUARD,
    "src/movement/ball.gd": "",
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
  assert.deepEqual(unmapped, ["src/movement/ball.gd"]);
  assert.equal(selectTests(index, []).picked.size, 0);
});

const STAND_INS = {
  ...GUARD,
  "src/actor.gd": "extends Node3D\n\nfunc flash() -> void:\n\tpass\n",
  "src/enemy.gd":
    'extends "res://src/actor.gd"\n\nfunc is_dead() -> bool:\n\treturn false\n\n\n@warning_ignore("unused_parameter") func knock(force: float) -> void:\n\tpass\n\n\nstatic func charging() -> bool:\n\treturn false\n',
  "tests/doubles/enemy_double.gd":
    "extends Node\n\nvar spawned := 0\n\n\nclass Fake:\n\textends Node3D\n\n\tfunc is_dead() -> bool:\n\t\treturn false\n\n\tstatic func flash() -> void:\n\t\tpass\n\n\tfunc _private() -> void:\n\t\tpass\n\n\nfunc spawn() -> Node3D:\n\treturn Fake.new()\n",
  "tests/doubles/sub_double.gd":
    'extends "res://src/enemy.gd"\n\nfunc spawned_by_test() -> void:\n\tpass\n',
  "tests/doubles/lone_double.gd":
    "extends Node\n\nfunc is_dead() -> bool:\n\treturn false\n\n\nfunc _hidden() -> void:\n\tpass\n",
  "tests/support/top_fake.gd":
    "extends Node\n\nfunc is_dead() -> bool:\n\treturn false\n\n\nfunc knock(_force: float) -> void:\n\tpass\n",
  "tests/support/harness.gd": 'const D := preload("res://tests/doubles/enemy_double.gd")\n',
  "tests/direct_test.gd": 'const D := preload("res://tests/doubles/enemy_double.gd")\n',
  "tests/through_test.gd": 'const H := preload("res://tests/support/harness.gd")\n',
  "tests/namer_test.gd":
    'const D := preload("res://tests/doubles/enemy_double.gd")\nconst R := preload("res://src/rows.gd")\n',
  "tests/sub_test.gd": 'const S := preload("res://tests/doubles/sub_double.gd")\n',
  "tests/lone_test.gd": 'const L := preload("res://tests/doubles/lone_double.gd")\n',
  "tests/top_test.gd": 'const T := preload("res://tests/support/top_fake.gd")\n',
  "tests/unrelated_test.gd": "extends SceneTree\n",
};
const ROWS = "extends Node\n\nfunc read(enemy) -> void:\n\tenemy.flash()\n";
const rowsPicks = (head, before, extra = {}) => {
  const index = files({ ...STAND_INS, "src/rows.gd": head, ...extra });
  const options = before === undefined ? {} : { before: new Map([["src/rows.gd", before]]) };
  return selectTests(index, ["src/rows.gd"], options).picked;
};
const keys = (picked) => [...picked.keys()].sort();

test("a changed script that newly calls a method a stand-in lacks picks every test that loads the stand-in at tier 2", () => {
  const head = ROWS + "\tif enemy.charging():\n\t\tpass\n";
  const picked = rowsPicks(head, ROWS);
  const why =
    "src/rows.gd newly calls charging, which the stand-in tests/doubles/enemy_double.gd lacks";
  for (const test of ["tests/direct_test.gd", "tests/through_test.gd"])
    assert.deepEqual(picked.get(test), { tier: 2, why }, test);
  assert.deepEqual(picked.get("tests/top_test.gd"), {
    tier: 2,
    why: "src/rows.gd newly calls charging, which the stand-in tests/support/top_fake.gd lacks",
  });
  assert.deepEqual(picked.get("tests/namer_test.gd"), { tier: 1, why: "names src/rows.gd" });
  assert.deepEqual(keys(picked), [
    "tests/direct_test.gd",
    "tests/folder_guard_test.gd",
    "tests/namer_test.gd",
    "tests/through_test.gd",
    "tests/top_test.gd",
  ]);
  assert.equal(
    rowsPicks(ROWS + "\tenemy.knock(1.0)\n", ROWS).get("tests/direct_test.gd")?.why,
    "src/rows.gd newly calls knock, which the stand-in tests/doubles/enemy_double.gd lacks",
  );
});

test("a fresh call the stand-in defines, a call the base already made, or no base text picks only today's tests", () => {
  const today = ["tests/folder_guard_test.gd", "tests/namer_test.gd"];
  const charging = ROWS + "\tif enemy.charging():\n\t\tpass\n";
  assert.deepEqual(keys(rowsPicks(ROWS + "\tenemy.is_dead()\n", ROWS)), today);
  assert.deepEqual(keys(rowsPicks(ROWS + "\tenemy.unknown()\n", ROWS)), today);
  assert.deepEqual(keys(rowsPicks(charging, charging)), today);
  assert.deepEqual(keys(rowsPicks(charging)), today);
  const index = files({ ...STAND_INS, "src/rows.gd": charging });
  assert.deepEqual(
    [...selectTests(index, ["src/rows.gd"], { before: new Map([["src/other.gd", ROWS]]) }).picked],
    [...selectTests(index, ["src/rows.gd"]).picked],
  );
});

test("a stand-in fakes a script through that script's res:// parent, and a double that extends the script never lacks what it inherits", () => {
  const charging = ROWS + "\tif enemy.charging():\n\t\tpass\n";
  const picked = rowsPicks(charging, ROWS);
  assert.equal(picked.has("tests/direct_test.gd"), true);
  assert.equal(picked.has("tests/sub_test.gd"), false);
  assert.equal(picked.has("tests/lone_test.gd"), false);
  const orphaned = rowsPicks(charging, ROWS, {
    "src/enemy.gd": STAND_INS["src/enemy.gd"].replace(
      'extends "res://src/actor.gd"',
      "extends Node",
    ),
  });
  assert.equal(orphaned.has("tests/direct_test.gd"), false);
});

test("a fresh call with no stand-in in the tree fails rather than picking nothing", () => {
  const index = files({
    ...GUARD,
    "src/enemy.gd": STAND_INS["src/enemy.gd"],
    "src/rows.gd": ROWS + "\tenemy.knock(1.0)\n",
    "tests/doubles/lone_double.gd": STAND_INS["tests/doubles/lone_double.gd"],
  });
  assert.throws(
    () => selectTests(index, ["src/rows.gd"], { before: new Map([["src/rows.gd", ROWS]]) }),
    /no class body under tests\/doubles or tests\/support fakes a src or tools script/,
  );
  assert.deepEqual(keys(selectTests(index, ["src/rows.gd"]).picked), [
    "tests/folder_guard_test.gd",
  ]);
});

test("baseTexts reads each changed script's base code from one git diff and skips new, moved and unchanged scripts", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-fast-base-texts-"));
  try {
    const run = (...args) => git(args, { cwd: dir });
    const put = (rel, text) => {
      mkdirSync(path.dirname(path.join(dir, "sketches/core-loop", rel)), { recursive: true });
      writeFileSync(path.join(dir, "sketches/core-loop", rel), text);
    };
    run("init", "-q", "-b", "main");
    run("config", "user.email", "test@example.invalid");
    run("config", "user.name", "Test");
    run("config", "commit.gpgsign", "false");
    const open = "extends Node\n\nfunc a() -> void:\n\tpass";
    const dashes =
      "extends Node\n-- not a header\n+++ not one either\nvar kept := 1\nvar gone := 2\n";
    const noted = "extends Node\nvar x := 1 # an old note\n";
    put("src/open.gd", open);
    put("src/dashes.gd", dashes);
    put("src/noted.gd", noted);
    put("src/old.gd", "extends Node\nfunc moved() -> void:\n\tpass\n");
    put("src/same.gd", "extends Node\n");
    put("src/uid_only.gd", "extends Node\n");
    put("src/uid_only.gd.uid", "uid://aaaa\n");
    run("add", "sketches");
    run("commit", "-q", "-m", "base");
    const base = run("rev-parse", "HEAD");
    put("src/open.gd", open + "\n\nfunc b() -> void:\n\tpass\n");
    put(
      "src/dashes.gd",
      dashes
        .replace("-- not a header\n", "++ added at the top\n")
        .replace("var gone := 2\n", "var added := 3"),
    );
    put("src/noted.gd", noted + "var y := 2\n");
    put("src/new.gd", "extends Node\n");
    put("src/uid_only.gd.uid", "uid://bbbb\n");
    run("mv", "sketches/core-loop/src/old.gd", "sketches/core-loop/src/moved.gd");
    run("add", "sketches");
    run("commit", "-q", "-m", "head");
    const rels = [
      "src/open.gd",
      "src/dashes.gd",
      "src/noted.gd",
      "src/new.gd",
      "src/moved.gd",
      "src/same.gd",
      "src/uid_only.gd",
    ];
    const diffs = git(["diff", "--no-renames", "-U999999", base, "HEAD"], { cwd: dir });
    assert.match(diffs, /^--- not a header$/m);
    assert.match(diffs, /^\+\+\+ added at the top$/m);
    let calls = 0;
    const texts = baseTexts(base, rels, {
      cwd: dir,
      spawn: (...args) => {
        calls++;
        return spawnSync(...args);
      },
    });
    assert.equal(calls, 1);
    const code = (rel, text) => indexFromFiles(new Map([[rel, text]])).files.get(rel);
    assert.deepEqual(
      [...texts].sort(([a], [b]) => a.localeCompare(b)),
      [
        ["src/dashes.gd", code("src/dashes.gd", dashes)],
        ["src/noted.gd", code("src/noted.gd", noted)],
        ["src/open.gd", code("src/open.gd", open)],
      ],
    );
    assert.equal(texts.get("src/open.gd").endsWith("\tpass"), true);
    assert.equal(texts.get("src/noted.gd").includes("an old note"), false);
    assert.equal(baseTexts("no-such-ref", []).size, 0);
    assert.throws(
      () => baseTexts("no-such-ref", rels, { cwd: dir }),
      /git -c diff\.suppressBlankEmpty=false -c core\.quotePath=false diff .* failed/,
    );
    const outside = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-fast-no-repo-"));
    try {
      assert.throws(
        () => baseTexts(base, rels, { cwd: outside }),
        /git -c diff\.suppressBlankEmpty=false -c core\.quotePath=false diff .* failed/,
      );
    } finally {
      rmSync(outside, { recursive: true, force: true });
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("baseTexts reads base text past a user's blank-line setting and a path git would quote or tab-end", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-fast-base-settings-"));
  try {
    const run = (...args) => git(args, { cwd: dir });
    const put = (rel, text) => {
      mkdirSync(path.dirname(path.join(dir, "sketches/core-loop", rel)), { recursive: true });
      writeFileSync(path.join(dir, "sketches/core-loop", rel), text);
    };
    run("init", "-q", "-b", "main");
    run("config", "user.email", "test@example.invalid");
    run("config", "user.name", "Test");
    run("config", "commit.gpgsign", "false");
    run("config", "diff.suppressBlankEmpty", "true");
    run("config", "core.quotePath", "true");
    const rels = ["src/a.gd", "src/two words.gd", "src/café.gd"];
    const text = "extends Node\n\nfunc a() -> void:\n\tpass\n";
    for (const rel of rels) put(rel, text);
    run("add", "sketches");
    run("commit", "-q", "-m", "base");
    const base = run("rev-parse", "HEAD");
    for (const rel of rels) put(rel, text + "\nfunc b() -> void:\n\tpass\n");
    run("add", "sketches");
    run("commit", "-q", "-m", "head");
    const code = (rel) => indexFromFiles(new Map([[rel, text]])).files.get(rel);
    assert.deepEqual(
      [...baseTexts(base, rels, { cwd: dir })].sort(([a], [b]) => a.localeCompare(b)),
      rels.toSorted((a, b) => a.localeCompare(b)).map((rel) => [rel, code(rel)]),
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("baseTexts fails on a diff it cannot read rather than guessing a base text", () => {
  const printed = (stdout) => () => ({ status: 0, stdout, stderr: "" });
  const header =
    "diff --git a/x b/x\n--- a/sketches/core-loop/src/a.gd\n+++ b/sketches/core-loop/src/a.gd\n";
  for (const [stdout, error] of [
    ["stray line\n", /before any file header/],
    [`${header}@@ -1 +1 @@\n-a\n+b\n@@ -9 +9 @@\n-c\n`, /inside the hunk of src\/a\.gd/],
    [`${header}@@ -1 +1 @@\n-a\n\n+b\n`, /inside the hunk of src\/a\.gd/],
    [
      "diff --git a/x b/x\n--- a/other/a.gd\n+++ b/other/a.gd\n@@ -1 +1 @@\n-a\n+b\n",
      /not under sketches\/core-loop\//,
    ],
  ])
    assert.throws(() => baseTexts("base", ["src/a.gd"], { spawn: printed(stdout) }), error, stdout);
  assert.deepEqual(
    [...baseTexts("base", ["src/a.gd"], { spawn: printed(`${header}@@ -1 +1 @@\n-a\n+b\n`) })],
    [["src/a.gd", "a\n"]],
  );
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
    solo: (test) => test.includes("solo"),
    bots: (test) => test.includes("bot_"),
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
  assert.deepEqual(settleLedgerFlake(prRed, Array(LEDGER_FLAKE_RUNS).fill(red)), {
    kind: "pr-red",
    newChecks: [],
    ledgerRuns: LEDGER_FLAKE_RUNS,
  });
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

test("failing checks keep the brackets inside their label (LEAD-356)", () => {
  const output = [
    "[CK-5 rock_a / rock_b normalized proportions [0.1, 0.2, 0.3] / [0.4, 0.5, 0.6] differ by over 15%] -> FAIL",
    "[d: the control word is placed over the title's place ([P: (1.0, 2.0), S: (3.0, 4.0)] vs [P: (0.0, 0.0), S: (8.0, 2.0)])]  -> FAIL",
    "[relic x cooldown in (0, 1]] 0.0 -> FAIL",
    "  [pin within 2 s] got [1, 2] want [3] -> FAIL",
    "[] got 3 -> FAIL",
    "",
  ].join("\n");
  assert.deepEqual(failingChecks(output), [
    "CK-5 rock_a / rock_b normalized proportions [0.1, 0.2, 0.3] / [0.4, 0.5, 0.6] differ by over 15%",
    "[] got 3",
    "d: the control word is placed over the title's place ([P: (1.0, 2.0), S: (3.0, 4.0)] vs [P: (0.0, 0.0), S: (8.0, 2.0)])",
    "pin within 2 s",
    "relic x cooldown in (0, 1]",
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
  assert.throws(() => parseArgs(["--test"]), /^Error: --test requires a test name or glob$/);
  assert.throws(
    () => parseArgs(["--test", "--base-check"]),
    /^Error: --test requires a test name or glob$/,
  );
  assert.throws(() => parseArgs(["--test", "-x"]), /^Error: --test requires a test name or glob$/);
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

test("a changed test whose code and runner reads match the base is not run for itself, and the tests that reach it still are", () => {
  const rel = "tests/kest_kit_test.gd";
  const extender = "tests/kest_set_piece_test.gd";
  const head = "extends SceneTree\n# smoke: timeout=300s\n\nfunc _init() -> void:\n\tquit(0)\n";
  const tree = (text) => ({
    [rel]: text,
    [extender]: 'extends "res://tests/kest_kit_test.gd"\n',
    "tests/other_test.gd": "extends SceneTree\n",
  });
  const index = files(tree(head));
  const against = (base) =>
    selectTests(index, [rel], { before: new Map([[rel, files(tree(base)).files.get(rel)]]) });

  const skipped = against(
    "extends SceneTree\n# smoke: timeout=300s\n\n# quits at once\nfunc _init() -> void:\n\tquit(0)\n",
  );
  assert.deepEqual(skipped.same, [rel]);
  assert.equal(skipped.picked.has(rel), false);
  assert.deepEqual(skipped.picked.get(extender), {
    tier: 1,
    why: "reaches the changed test tests/kest_kit_test.gd",
  });
  assert.equal(skipped.picked.has("tests/other_test.gd"), false);
  for (const [label, base] of [
    [
      "a comment after the header",
      head.replace("extends SceneTree\n", "extends SceneTree # the batch swaps this line\n"),
    ],
    ["a space after the header", head.replace("extends SceneTree\n", "extends SceneTree \n")],
  ]) {
    assert.notEqual(base, head, label);
    const selection = against(base);
    assert.deepEqual(selection.same, [rel], label);
    assert.equal(selection.picked.has(rel), false, label);
  }

  const kept = [
    ["a changed # smoke: field", head.replace("timeout=300s", "timeout=200s")],
    ["a trimmed # smoke: line", head.replace("timeout=300s", "timeout=300s (slow under load)")],
    ["two spaces in the first code line", head.replace("extends SceneTree", "extends  SceneTree")],
    ["a changed code token", head.replace("quit(0)", "quit(1)")],
    ["a base that reads empty", ""],
  ];
  for (const [label, base] of kept) {
    assert.notEqual(base, head, label);
    const selection = against(base);
    assert.equal(selection.picked.get(rel)?.why, "changed", label);
    assert.deepEqual(selection.same, [], label);
  }
  const quirkHead =
    "# quirk: Godot reads the header first\n# smoke: timeout=300s\nextends SceneTree\n\nfunc _init() -> void:\n\tquit(0)\n";
  const quirkBase = quirkHead.replace("timeout=300s", "timeout=200s");
  const underQuirk = selectTests(files(tree(quirkHead)), [rel], {
    before: new Map([[rel, files(tree(quirkBase)).files.get(rel)]]),
  });
  assert.equal(underQuirk.picked.get(rel)?.why, "changed");
  assert.deepEqual(underQuirk.same, []);
  const unbased = selectTests(index, [rel], { before: new Map() });
  assert.equal(unbased.picked.get(rel)?.why, "changed");
  assert.deepEqual(unbased.same, []);
});

test("a changed test whose lambda body moves a line out of an if inside a call is run", () => {
  const rel = "tests/kest_signal_test.gd";
  const head = [
    "extends SceneTree",
    "",
    "func _init() -> void:",
    "\tvar seen := []",
    "\tchanged.connect(func(fact: Dictionary):",
    '\t\tif fact.phase == "windup":',
    "\t\t\tseen.append(fact)",
    "\t\tseen.append(1))",
    "\tquit(0)",
    "",
  ].join("\n");
  const base = head.replace("\t\t\tseen.append(fact)", "\t\tseen.append(fact)");
  assert.notEqual(base, head);
  const index = files({ [rel]: head });
  const selection = selectTests(index, [rel], {
    before: new Map([[rel, files({ [rel]: base }).files.get(rel)]]),
  });
  assert.equal(selection.picked.get(rel)?.why, "changed");
  assert.deepEqual(selection.same, []);
});

for (const [label, edit] of [
  ["loses a blank line", (text) => text.replace("\tvar seen := at\n\n", "\tvar seen := at\n")],
  ["gains a trailing space", (text) => text.replace("\tvar seen := at\n", "\tvar seen := at \n")],
])
  test(`a changed test whose multi-line string ${label} is run`, () => {
    const rel = "tests/kest_gameplay_test.gd";
    const head = [
      "extends SceneTree",
      "",
      'const BASE_GAMEPLAY := """func _commit(at: Vector3) -> void:',
      "\tvar seen := at",
      "",
      "\tif seen.y > 0.0:",
      '\t\treturn"""',
      "",
      "func _init() -> void:",
      "\tquit(0 if BASE_GAMEPLAY.length() > 0 else 1)",
      "",
    ].join("\n");
    const base = edit(head);
    assert.notEqual(base, head);
    const selection = selectTests(files({ [rel]: head }), [rel], {
      before: new Map([[rel, files({ [rel]: base }).files.get(rel)]]),
    });
    assert.equal(selection.picked.get(rel)?.why, "changed");
    assert.deepEqual(selection.same, []);
  });

test("a skipped test that another skipped test reaches is picked back and stays on the same list", () => {
  const kit = "tests/kest_kit_test.gd";
  const piece = "tests/kest_set_piece_test.gd";
  const tree = (note) => ({
    [kit]: `extends SceneTree\n${note}\nfunc _init() -> void:\n\tquit(0)\n`,
    [piece]: `extends "res://tests/kest_kit_test.gd"\n${note}\n`,
  });
  const index = files(tree(""));
  const based = files(tree("# a note"));
  const selection = selectTests(index, [kit, piece], {
    before: new Map([kit, piece].map((test) => [test, based.files.get(test)])),
  });
  assert.deepEqual(selection.same, [kit, piece]);
  assert.equal(selection.picked.has(kit), false);
  assert.deepEqual(selection.picked.get(piece), {
    tier: 1,
    why: "reaches the changed test tests/kest_kit_test.gd",
  });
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
  assert.deepEqual([...picked.keys()].filter((test) => test.includes("dress")).sort(), [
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
  const stage = (name, ok, detail, stageMs) => {
    stages.push({ name, ok, detail, stageMs });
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
      return { ok: true, killed: false, reason: null, ms: 25 };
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
  assert.deepEqual(stages, [
    { name: "boot", ok: true, detail: { note: "300 frames" }, stageMs: 25 },
  ]);

  const failPool = lanePool(2);
  let failStopped = false;
  let stopCalls = 0;
  let queuedRan = false;
  const failStages = [];
  const failBoot = runBootTask({
    inLane: failPool,
    shouldStop: () => failStopped,
    run: async () => {
      await new Promise((r) => setTimeout(r, 10));
      return { ok: false, killed: false, reason: "the test exited with code 1" };
    },
    onStop: () => {
      failStopped = true;
      stopCalls++;
    },
    stage: (name, ok, detail) => {
      failStages.push({ name, ok, detail });
      return ok;
    },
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
  assert.equal(batchable("extends SceneTree\nvar warm := true\n"), false);
  assert.equal(batchable("extends SceneTree\nfunc f():\n\tOS.execute('x', [])\n"), false);
});

test("batchable reads code and machine-read headers, never another comment", () => {
  assert.equal(batchable("extends SceneTree\n# the warm cache\n"), true);
  assert.equal(batchable("extends SceneTree\nvar a := 1 # get_ticks_msec, cold, hitch\n"), true);
  assert.equal(batchable('extends SceneTree\nvar s := "a warm string"\n'), false);
  assert.equal(batchable("# narration\n# smoke: solo\nextends SceneTree\n"), false);
  assert.equal(batchable("# a header\n\n\textends SceneTree\n"), true);
  assert.equal(batchable("# only comments\n"), false);
  assert.equal(batchable(""), false);
  assert.throws(
    () => batchable('extends SceneTree\nvar a := "open\n', "tests/x_test.gd"),
    /cannot judge the comments of tests\/x_test\.gd: an unclosed string/,
  );
  assert.throws(() => batchable("extends SceneTree\r\n"), /carriage return/);
});

test("takeBatchPacked packs batchable rows past a solo row within the test and time caps", () => {
  const rows = (list) => list.map(([test, ms, ok = true]) => ({ test, ms, ok }));
  const can = (row) => row.ok;
  const q1 = rows([
    ["a", 10_000],
    ["b", 10_000],
    ["c", 10_000, false],
    ["d", 1],
  ]);
  assert.deepEqual(
    takeBatchPacked(q1, can).map((row) => row.test),
    ["a", "b", "d"],
  );
  assert.deepEqual(
    q1.map((row) => row.test),
    ["c"],
  );
  assert.deepEqual(takeBatchPacked(q1, can), []);
  const q2 = rows([
    ["a", 100_000],
    ["b", 30_000],
    ["c", 1],
  ]);
  assert.deepEqual(
    takeBatchPacked(q2, can).map((row) => row.test),
    ["a"],
  );
  assert.deepEqual(
    q2.map((row) => row.test),
    ["b", "c"],
  );
  const q3 = rows(Array.from({ length: 10 }, (_, i) => [`t${i}`, 1]));
  assert.equal(takeBatchPacked(q3, can).length, 8);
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

test("nodeTestsForPaths: a park prop recipe or file faces the far-mesh fault check, other sketch paths do not", () => {
  assert.deepEqual(nodeTestsForPaths(["assets/models/park/props/dam/cable_drum_a_lod2.glb"]), [
    "scripts/budget-audit.test.mjs",
    "scripts/far-faults.test.mjs",
  ]);
  assert.deepEqual(nodeTestsForPaths(["tools/blender/park/props/kit.py", "src/game.gd"]), [
    "scripts/far-faults.test.mjs",
    "scripts/palette-gd.test.mjs",
    "tests/palette-kit.test.js",
  ]);
  assert.deepEqual(nodeTestsForPaths(["tools/model_audit.py"]), ["scripts/far-faults.test.mjs"]);
  assert.deepEqual(nodeTestsForPaths(["tests/support/teardown_noise.gd"]), [
    "scripts/lib/godot-test-runner.test.mjs",
  ]);
  assert.deepEqual(nodeTestsForPaths(["tests/support/teardown_noise.gd.uid"]), []);
  assert.deepEqual(nodeTestsForPaths(["src/core/palette.gd"]), [
    "scripts/palette-gd.test.mjs",
    "tests/palette-kit.test.js",
  ]);
  assert.deepEqual(
    nodeTestsForPaths(["tools/icons/generate_icons.py", "tools/blender/common.py"]),
    ["scripts/palette-gd.test.mjs", "tests/palette-kit.test.js"],
  );
  assert.deepEqual(
    nodeTestsForPaths(["src/world/park/park_dam.json", "assets/models/world_one/ambush_altar.glb"]),
    ["scripts/budget-audit.test.mjs"],
  );
  assert.deepEqual(nodeTestsForPaths(["src/world/park/park_dam.json", "src/game.gd"]), []);
  for (const file of [
    "docs/park/props/a.md",
    "../../docs/park/props/a.md",
    "x/assets/models/park/props/dam/a_lod2.glb",
  ])
    assert.deepEqual(nodeTestsForPaths([file]), [], file);
});

test("nodeTestsForPaths: a formal model page, a Python meter and the special cue table face the Node test that reads them", () => {
  for (const file of [
    ".agents/skills/scrapkeep-verify-formal/references/coverage.md",
    ".agents/skills/scrapkeep-verify-formal/models/RunFlow.tla",
  ])
    assert.deepEqual(nodeTestsForPaths([file]), ["scripts/gate/model-receipts.test.mjs"], file);
  for (const file of [
    "tools/ace/package_core_packs.py",
    "tools/ace/package_phase_tracks.py",
    "tools/ace/package_music.py",
    "tools/ace/package_render_music.py",
    "tools/ace/repage.py",
    "tools/ace/cut_stingers.py",
    "design-v3/score/check_mix.py",
    "design-v3/score/check_score.py",
    "design-v3/sound/evolve.py",
    "design-v3/sound/cut_loops.py",
    "tools/blender/anim_pilot_drop.py",
    "tools/blender/anim_rivet_drop.py",
    "tools/blender/render_pilot_trio.py",
  ])
    assert.deepEqual(nodeTestsForPaths([file]), ["scripts/music/python-meters.test.mjs"], file);
  assert.deepEqual(nodeTestsForPaths(["src/combat/special_cues.gd"]), [
    "scripts/audio-gate.test.mjs",
    "scripts/registry-refs.test.mjs",
  ]);
  for (const file of [
    ".agents/skills/scrapkeep-verify-formal/SKILL.md",
    "sketches/core-loop/.agents/skills/scrapkeep-verify-formal/references/coverage.md",
    "tools/ace/repage_test.py",
    "tools/ace/package_render_music_test.py",
    "tools/ace/repage.py.bak",
    "sketches/core-loop/tools/ace/repage.py",
    "x/design-v3/score/check_mix.py",
    "design-v3/sound/radio-briefs/build_hybrid.py",
    "tools/blender/compose_pilot_reactions.py",
    "src/combat/special_cues.gd.uid",
    "x/src/combat/special_cues.gd",
  ])
    assert.deepEqual(nodeTestsForPaths([file]), [], file);
});

test("nodeTestsForPaths: the budget audit tool, the budgets and the registry face the budget audit test", () => {
  for (const file of [
    "tools/budget_audit.mjs",
    "assets/asset_budgets.json",
    "assets/models/pilot_patch_anim.glb",
    "assets/models/world_one/ambush_altar.glb.import",
  ])
    assert.deepEqual(nodeTestsForPaths([file]), ["scripts/budget-audit.test.mjs"]);
  assert.deepEqual(nodeTestsForPaths(["assets/registry.json"]), [
    "scripts/budget-audit.test.mjs",
    "scripts/registry-refs.test.mjs",
  ]);
  assert.deepEqual(nodeTestsForPaths(["assets/registry.json.bak", "tools/budget_audit.py"]), []);
});

test("nodeTestsForPaths: a registry fragment, the fold and a loader script face the registry check", () => {
  for (const file of [
    "assets/registry.d/hero.json",
    "tools/fold_registry.py",
    "src/presentation/hero_assets.gd",
    "src/combat/vault.gd",
    "src/boss/boss.gd",
    "src/build/consumables.gd",
    "src/world/contraptions.gd",
  ])
    assert.deepEqual(nodeTestsForPaths([file]), ["scripts/registry-refs.test.mjs"], file);
  for (const file of [
    "assets/registry.json.bak",
    "assets/registry.d",
    "tools/fold_registry.pyc",
    "src/game.gd",
    "src/core/palette.gd",
    "src/world/park/park_dam.json",
    "src/presentation/hero_assets.gd.uid",
  ])
    assert.ok(!nodeTestsForPaths([file]).includes("scripts/registry-refs.test.mjs"), file);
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
  const files = {
    "base:sketches/core-loop/tests/a_test.gd": 't.eq("one", 1, 1)\nt.eq("two", 2, 2)\n',
    "head:sketches/core-loop/tests/b_test.gd": 't.eq("one", 1, 1)\n',
    "base:sketches/core-loop/tests/gone_test.gd": 't.eq("three", 3, 3)\n',
    "head:sketches/core-loop/tests/new_test.gd": 't.eq("four", 4, 4)\n',
  };
  const show = (ref, file) => files[`${ref}:${file}`] ?? null;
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

test("seedBaseGodot copies head .godot into base without scrapkeep-import.json", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "fast-seed-base-"));
  try {
    const headSketch = path.join(dir, "head");
    const baseSketch = path.join(dir, "base");
    mkdirSync(path.join(headSketch, ".godot"), { recursive: true });
    mkdirSync(baseSketch, { recursive: true });
    writeFileSync(path.join(headSketch, ".godot", "cache.bin"), "abc");
    writeFileSync(path.join(headSketch, ".godot", "scrapkeep-import.json"), '{"tree":"x"}');
    assert.equal(seedBaseGodot(headSketch, baseSketch), true);
    assert.equal(existsSync(path.join(baseSketch, ".godot", "cache.bin")), true);
    assert.equal(existsSync(path.join(baseSketch, ".godot", "scrapkeep-import.json")), false);
    assert.equal(seedBaseGodot(headSketch, baseSketch), false, "existing .godot is untouched");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("parseArgs refuses an argument it does not know, and a flag with no value", () => {
  assert.throws(
    () => parseArgs(["--test fx_library_test --test machine_fx_test"]),
    /unknown argument "--test fx_library_test --test machine_fx_test".*one --test <name> per test/,
  );
  assert.throws(() => parseArgs(["fx_library_test"]), /unknown argument "fx_library_test"/);
  assert.throws(() => parseArgs(["--tests", "fx_library_test"]), /unknown argument "--tests"/);
  assert.throws(() => parseArgs(["--shuffle", "--base=origin/main"]), /unknown argument/);
  for (const flag of ["--base", "--budget", "--receipt", "--width", "--pre"]) {
    assert.throws(() => parseArgs([flag]), new RegExp(`${flag} requires a value`));
  }
  for (const flag of ["--base", "--budget", "--receipt", "--width", "--pre"]) {
    assert.throws(() => parseArgs([flag, "--shuffle"]), new RegExp(`${flag} requires a value`));
    assert.throws(() => parseArgs([flag, ""]), new RegExp(`${flag} requires a value`));
  }
  assert.equal(parseArgs(["--budget", "600", "--width", "3", "--pre", "#12"]).width, 3);
  assert.deepEqual(parseArgs(["--test", "fx_library_test", "--test", "machine_fx_*"]).tests, [
    "fx_library_test",
    "machine_fx_*",
  ]);
});

test("sketch:fast prints one line and exits 2 on an argument it does not know", () => {
  const ran = spawnSync(
    process.execPath,
    [path.join(import.meta.dirname, "sketch-fast.mjs"), "--tests", "fx_library_test"],
    { encoding: "utf8" },
  );
  assert.equal(ran.status, 2);
  assert.equal(ran.stdout, "");
  assert.match(ran.stderr, /^sketch:fast: unknown argument "--tests"[^\n]*\n$/);
});

test("sketch:fast prints one line and exits 2 on --budget, --width or --pre with no value", () => {
  for (const args of [
    ["--budget", "--dry-run"],
    ["--width", "--dry-run"],
    ["--pre", "--dry-run"],
    ["--dry-run", "--budget"],
  ]) {
    const ran = spawnSync(
      process.execPath,
      [path.join(import.meta.dirname, "sketch-fast.mjs"), ...args],
      { encoding: "utf8" },
    );
    const flag = args.find((arg) => arg !== "--dry-run");
    assert.equal(ran.status, 2, args.join(" "));
    assert.equal(ran.stdout, "", args.join(" "));
    assert.match(ran.stderr, new RegExp(`^sketch:fast: ${flag} requires a value[^\\n]*\\n$`));
  }
});

function scratchFastRepo() {
  const dir = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-fast-pre-"));
  try {
    return scratchFastRepoIn(dir);
  } catch (err) {
    rmSync(dir, { recursive: true, force: true });
    throw err;
  }
}

function scratchFastRepoIn(dir) {
  const work = path.join(dir, "work");
  const remote = path.join(dir, "remote.git");
  const tmp = path.join(dir, "tmp");
  const marker = path.join(dir, "checkouts");
  mkdirSync(tmp);
  git(["init", "-q", "--bare", remote], { cwd: dir });
  git(["init", "-q", "-b", "main", work], { cwd: dir });
  for (const [key, value] of [
    ["user.email", "test@example.invalid"],
    ["user.name", "Test"],
    ["commit.gpgsign", "false"],
  ])
    git(["config", key, value], { cwd: work });
  mkdirSync(path.join(work, "sketches/core-loop/tests"), { recursive: true });
  writeFileSync(
    path.join(work, "sketches/core-loop/tests/fx_library_test.gd"),
    "extends SceneTree\n",
  );
  git(["add", "sketches"], { cwd: work });
  git(["commit", "-q", "-m", "initial"], { cwd: work });
  git(["remote", "add", "origin", remote], { cwd: work });
  git(["push", "-q", "origin", "HEAD:refs/pull/7/head"], { cwd: work });
  writeFileSync(
    path.join(work, ".git/hooks/post-checkout"),
    [
      "#!/bin/sh",
      `pwd >> "${marker}"`,
      '[ "$SKETCH_FAST_TEST_STOP" = 1 ] || exit 0',
      "pid=$PPID",
      'while [ "${pid:-1}" -gt 1 ]; do',
      '  case "$(ps -o command= -p "$pid")" in *sketch-fast.mjs*) kill -TERM "$pid"; exit 0;; esac',
      "  pid=$(ps -o ppid= -p \"$pid\" | tr -d ' ')",
      "done",
      "",
    ].join("\n"),
    { mode: 0o755 },
  );
  cpSync(import.meta.dirname, path.join(work, "scripts"), { recursive: true });
  const run = (args, env = {}) =>
    spawnSync(process.execPath, [path.join(work, "scripts", "sketch-fast.mjs"), ...args], {
      cwd: work,
      encoding: "utf8",
      env: { ...cwdDecidesRepository(), TMPDIR: tmp, ...env },
    });
  return { dir, work, tmp, marker, run };
}

test("the scratch checkout of --pre is gone after an unmatched --test, a plan-only run and a stop signal", () => {
  const { dir, work, tmp, marker, run } = scratchFastRepo();
  try {
    const ways = [
      {
        args: ["--test", "no_such_test"],
        status: 2,
        stderr: /no tests\/\*\.gd matched no_such_test/,
      },
      { args: ["--test", "fx_library_test", "--dry-run"], status: 0, stderr: /^$/ },
      { args: ["--base", "main"], stop: true, signal: "SIGTERM" },
    ];
    for (const way of ways) {
      rmSync(marker, { force: true });
      const ran = run(["--pre", "7", ...way.args], way.stop ? { SKETCH_FAST_TEST_STOP: "1" } : {});
      const label = way.args.join(" ") + (way.stop ? " (stopped)" : "");
      assert.equal(ran.signal, way.signal ?? null, `${label}: ${ran.stderr}`);
      assert.equal(ran.status, way.status ?? null, `${label}: ${ran.stderr}`);
      if (way.stderr) assert.match(ran.stderr, way.stderr, label);
      const made = readFileSync(marker, "utf8").trim().split("\n");
      assert.equal(made.length, 1, `${label}: one scratch checkout was made`);
      assert.equal(existsSync(made[0]), false, `${label}: ${made[0]} is still on disk`);
      assert.deepEqual(readdirSync(tmp), [], label);
      assert.deepEqual(
        git(["worktree", "list", "--porcelain"], { cwd: work })
          .split("\n")
          .filter((line) => line.startsWith("worktree ")).length,
        1,
        `${label}: git worktree list still names the scratch checkout`,
      );
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a finished run gives every stage row its own length, prints its three longest stages and says when it compares nothing", () => {
  const { dir, work, run } = scratchFastRepo();
  try {
    const ran = run(["--base", "main", "--pre", "7", "--ci-godot-only"]);
    assert.equal(ran.status, 0, ran.stdout + ran.stderr);
    const head = git(["rev-parse", "HEAD"], { cwd: work });
    const sentence = `Nothing compared: main plus #7 already contains the head ${head.slice(0, 8)}, so the commit it compares against is the head itself: no file counts as changed and a test red on the head is red on that base too.`;
    const lines = ran.stdout.trim().split("\n");
    assert.equal(lines[0], `sketch:fast: ${sentence}`);
    assert.match(lines.at(-2), /^sketch:fast pass in \d+s on /);
    assert.ok(lines.at(-2).endsWith(` ${sentence}`), lines.at(-2));
    assert.match(
      lines.at(-1),
      /^longest stages: (?:base checkout|tree hygiene|godot) \d+\.\ds, (?:base checkout|tree hygiene|godot) \d+\.\ds, (?:base checkout|tree hygiene|godot) \d+\.\ds$/,
    );
    const receiptDir = path.join(work, "artifacts/local/receipts");
    const files = readdirSync(receiptDir).filter((file) => file.endsWith(".json"));
    assert.equal(files.length, 1, files.join(", "));
    const receipt = JSON.parse(readFileSync(path.join(receiptDir, files[0]), "utf8"));
    assert.equal(receipt.nothing_compared, sentence);
    assert.deepEqual(
      receipt.stages.map((row) => row.name),
      ["base checkout", "tree hygiene", "godot"],
    );
    let end = 0;
    for (const row of receipt.stages) {
      assert.ok(Number.isInteger(row.stage_ms) && row.stage_ms >= 0, JSON.stringify(row));
      assert.ok(Number.isInteger(row.ms) && row.ms >= end, JSON.stringify(row));
      assert.ok(row.stage_ms <= row.ms, JSON.stringify(row));
      end = row.ms;
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("nothingCompared names a base that already contains the head and the --test form with no base, and stays quiet once the head has merged the base", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-fast-shapes-"));
  try {
    const run = (...args) => git(args, { cwd: dir });
    run("init", "-q", "-b", "main");
    run("config", "user.email", "test@example.invalid");
    run("config", "user.name", "Test");
    run("config", "commit.gpgsign", "false");
    const commit = (file) => {
      writeFileSync(path.join(dir, file), file);
      run("add", file);
      run("commit", "-q", "-m", file);
    };
    commit("a");
    run("switch", "-q", "-c", "feat");
    commit("f");
    run("switch", "-q", "main");
    commit("b");
    run("switch", "-q", "feat");
    run("merge", "-q", "--no-edit", "main");
    const head = run("rev-parse", "HEAD");
    const ask = (more) => ({ head, base: "main", namedMode: false, baseCheck: true, ...more });

    const mergedBase = run("merge-base", "main", "HEAD");
    assert.notEqual(mergedBase, head);
    assert.equal(nothingCompared(ask({ comparedTo: mergedBase })), null);

    run("switch", "-q", "main");
    run("merge", "-q", "--no-edit", "feat");
    run("switch", "-q", "feat");
    const containing = run("merge-base", "main", "HEAD");
    assert.equal(containing, head);
    assert.equal(
      nothingCompared(ask({ comparedTo: containing })),
      `Nothing compared: main already contains the head ${head.slice(0, 8)}, so the commit it compares against is the head itself: no file counts as changed and a test red on the head is red on that base too.`,
    );
    assert.match(
      nothingCompared(ask({ comparedTo: containing, namedMode: true, pre: ["12", "34"] })),
      /^Nothing compared: main plus #12, #34 already contains the head /,
    );
    assert.equal(
      nothingCompared(ask({ comparedTo: head, namedMode: true, baseCheck: false })),
      `Nothing compared: --test without --base-check runs the named tests on the head ${head.slice(0, 8)} alone and checks out no base, so a test red on the head gets no base verdict.`,
    );

    for (const bad of [
      { comparedTo: undefined },
      { comparedTo: "" },
      { comparedTo: head.slice(0, 8) },
      { comparedTo: head, head: undefined },
      { comparedTo: head, base: "" },
      { comparedTo: head, base: undefined },
      { comparedTo: head, namedMode: undefined },
      { comparedTo: head, baseCheck: "yes" },
    ])
      assert.throws(() => nothingCompared(ask(bad)), TypeError, JSON.stringify(bad));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("longestStages names the three longest stage rows by their own length, leaves out the tests row when its two parts are listed, and refuses rows it cannot read", () => {
  const receipt = {
    stages: [
      { name: "tree hygiene", ok: true, ms: 400, stage_ms: 400 },
      { name: "machine slot", ok: true, ms: 90_400, stage_ms: 90_000 },
      { name: "import", ok: true, ms: 150_400, stage_ms: 60_000 },
      { name: "boot", ok: true, ms: 170_000, stage_ms: 19_600 },
      { name: "base import", ok: true, ms: 400_000, stage_ms: 249_600 },
      { name: "parallel lanes", ok: true, ms: 600_400, stage_ms: 450_000 },
      { name: "solo tests", ok: true, ms: 4_200_400, stage_ms: 3_600_000 },
      { name: "tests", ok: true, ms: 4_200_400, stage_ms: 4_050_000 },
    ],
  };
  assert.equal(
    longestStages(receipt.stages),
    "longest stages: solo tests 3600.0s, parallel lanes 450.0s, base import 249.6s",
  );
  assert.equal(
    longestStages(receipt.stages.filter((row) => !/^(parallel|solo) /.test(row.name))),
    "longest stages: tests 4050.0s, base import 249.6s, machine slot 90.0s",
  );
  assert.equal(
    longestStages(receipt.stages.slice(0, 2)),
    "longest stages: machine slot 90.0s, tree hygiene 0.4s",
  );
  for (const bad of [
    undefined,
    null,
    [],
    {},
    [{ name: "import", ms: 5 }],
    [{ stage_ms: 5 }],
    [null],
  ])
    assert.throws(() => longestStages(bad), TypeError, JSON.stringify(bad));
});

test("unmatchedTestPatterns names each pattern that matches no test, even beside one that does", () => {
  const allTests = ["tests/fx_library_test.gd", "tests/machine_fx_test.gd"];
  assert.deepEqual(unmatchedTestPatterns(allTests, ["fx_library_test", "machine_fx_*"]), []);
  assert.deepEqual(
    unmatchedTestPatterns(allTests, ["fx_library_test", "fx_libary_test", "tests/kill_*"]),
    ["fx_libary_test", "tests/kill_*"],
  );
  assert.deepEqual(unmatchedTestPatterns(allTests, []), []);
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
    solo: (test) => test.includes("bot_"),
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

test("interpretBatchOutput falls back to solo reruns when outside-batch errors occur", () => {
  const tests = ["tests/a_test.gd", "tests/b_test.gd"];
  const cleanOutput = [
    "BATCH START tests/a_test.gd",
    "[ok] a -> PASS",
    "a_test: PASS (1 checks)",
    "BATCH END tests/a_test.gd exit=0 ms=15",
    "BATCH START tests/b_test.gd",
    "[ok] b -> PASS",
    "b_test: PASS (1 checks)",
    "BATCH END tests/b_test.gd exit=0 ms=18",
    "BATCH DONE 2 tests",
  ].join("\n");

  const clean = interpretBatchOutput(cleanOutput, tests, { code: 0, platform: "linux" });
  assert.equal(clean.outsideError, false);
  assert.equal(clean.unexpectedExit, false);
  assert.equal(clean.runs.length, 2);
  assert.deepEqual(clean.unfinished, []);

  const dirtyOutput = `${cleanOutput}\nSCRIPT ERROR: leaked timer on teardown\n`;
  const dirty = interpretBatchOutput(dirtyOutput, tests, { code: 0, platform: "linux" });
  assert.equal(dirty.outsideError, true);
  assert.deepEqual(dirty.runs, []);
  assert.deepEqual(dirty.unfinished, tests);

  const macNoise = `${cleanOutput}\nERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.\n`;
  const onMac = interpretBatchOutput(macNoise, tests, { code: 0, platform: "darwin" });
  assert.equal(onMac.outsideError, false);
  assert.equal(onMac.runs.length, 2);
  const onLinux = interpretBatchOutput(macNoise, tests, { code: 0, platform: "linux" });
  assert.equal(onLinux.outsideError, true);
  assert.deepEqual(onLinux.runs, []);
  assert.deepEqual(onLinux.unfinished, tests);

  const unexpectedCrash = interpretBatchOutput(cleanOutput, tests, {
    code: 1,
    platform: "linux",
  });
  assert.equal(unexpectedCrash.unexpectedExit, true);
  assert.deepEqual(unexpectedCrash.runs, []);
  assert.deepEqual(unexpectedCrash.unfinished, tests);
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
  const coveredByCi = ["scripts/sketch-lint.test.mjs", "tests/palette-kit.test.js"];
  const args = {
    changedNode: ["scripts/sketch-lint.mjs", "scripts/audio-gate.mjs"],
    changedPaths: ["src/core/palette.gd", "assets/models/park/props/dam/barrel.glb"],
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
    "tests/palette-kit.test.js",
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

test("selectStage1NodeTests runs the Node test a changed path outside the sketch faces", () => {
  const args = {
    changedNode: [],
    allNodeTests: ["scripts/gate/model-receipts.test.mjs", "scripts/music/python-meters.test.mjs"],
    readText: () => "",
  };
  assert.deepEqual(
    selectStage1NodeTests({
      ...args,
      changedPaths: [".agents/skills/scrapkeep-verify-formal/references/coverage.md"],
    }),
    ["scripts/gate/model-receipts.test.mjs"],
  );
  assert.deepEqual(
    selectStage1NodeTests({
      ...args,
      changedPaths: [
        "tools/ace/repage.py",
        ".agents/skills/scrapkeep-verify-formal/models/RunFlow.tla",
        "docs/art/reference/MOTION-SPEC.md",
      ],
    }),
    ["scripts/gate/model-receipts.test.mjs", "scripts/music/python-meters.test.mjs"],
  );
  assert.deepEqual(
    selectStage1NodeTests({
      ...args,
      changedPaths: [".agents/skills/scrapkeep-verify-formal/SKILL.md"],
    }),
    [],
  );
});

test("interpretBatchOutput keeps a macOS batch whose exit lines hold the resources line and flags it for the leak warning", () => {
  const tests = ["tests/a_test.gd", "tests/b_test.gd"];
  const output = [
    "BATCH START tests/a_test.gd",
    "a_test: PASS (1 checks)",
    "BATCH END tests/a_test.gd exit=0 ms=15",
    "BATCH START tests/b_test.gd",
    "b_test: PASS (1 checks)",
    "BATCH END tests/b_test.gd exit=0 ms=18",
    "BATCH DONE 2 tests",
    "ERROR: 1 resources still in use at exit (run with --verbose for details).",
  ].join("\n");
  const onMac = interpretBatchOutput(output, tests, { code: 0, platform: "darwin" });
  assert.deepEqual([onMac.runs.length, onMac.outsideError, onMac.linuxLeak], [2, false, true]);
  const onLinux = interpretBatchOutput(output, tests, { code: 0, platform: "linux" });
  assert.deepEqual([onLinux.runs.length, onLinux.outsideError], [0, true]);
  assert.deepEqual(onLinux.unfinished, tests);
  const quiet = interpretBatchOutput(output.replace(/\nERROR: .*$/, ""), tests, {
    code: 0,
    platform: "darwin",
  });
  assert.equal(quiet.linuxLeak, false);
});

test("a red run keeps what the known-red rule needs after its log is dropped, as keepRed drops it before confirm", () => {
  const ledger = [
    "test\tkind\tcause\towner\tadded\treview\tcheck",
    "a_test\tred\tred on main at 0d422144b on 2026-11-28: why\tcoordinator\t2026-11-28\t2026-12-05\tstage 1: draw matches",
  ].join("\n");
  const tmp = mkdtempSync(path.join(os.tmpdir(), "sketch-fast-keep-red-"));
  try {
    keptRedShapes(tmp, ledger);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

function keptRedShapes(tmp, ledger) {
  writeFileSync(path.join(tmp, "not-a-folder"), "");
  const settle = (res, folder = "logs") => {
    const records = [];
    const said = [];
    const keepRed = redRunKeeper({
      records,
      directory: path.join(tmp, folder),
      root: tmp,
      head: "a".repeat(40),
      base: "b".repeat(40),
      log: (line) => said.push(line),
    });
    const run = godotRun("tests/a_test.gd", res, {
      started: Date.now(),
      killed: false,
      platform: "linux",
    });
    assert.equal(typeof run.output, "string");
    const kept = keepRed("head")(run);
    assert.equal("output" in kept, false, "keepRed drops the log from the run it hands on");
    assert.equal(records.length, 1);
    if (folder === "logs") {
      assert.equal(records[0].log, `logs/a_test.head-1.log`);
      assert.match(readFileSync(path.join(tmp, records[0].log), "utf8"), /-> FAIL/);
    } else {
      assert.equal(records[0].log, null);
      assert.match(said[0], /not written .*; the verdict still stands$/);
    }
    return mainRedLedger(parseLedger(ledger).rows, { today: "2026-11-30" }).settle(
      "tests/a_test.gd",
      { kind: "pr-red", newChecks: [] },
      [kept],
    ).kind;
  };
  const red = "[stage 1: draw matches] got 1 -> FAIL\na_test: FAIL (1 of 9 checks)\n";
  assert.equal(settle({ exit: 1, signal: null, timedOut: false, output: red }), "main-red");
  assert.equal(
    settle({ exit: 1, signal: null, timedOut: false, output: red }, "not-a-folder/logs"),
    "main-red",
    "a log that cannot be written leaves the failure record",
  );
  assert.equal(
    settle({ exit: null, signal: "SIGSEGV", timedOut: false, output: red }),
    "pr-red",
    "a crash after the covered check",
  );
  assert.equal(
    settle({ exit: 1, signal: null, timedOut: false, output: `FAIL: abandoned\n${red}` }),
    "pr-red",
    "a FAIL line the row does not name",
  );
  assert.equal(
    settle({ exit: 1, signal: null, timedOut: false, output: red.replace(/a_test: FAIL.*\n/, "") }),
    "pr-red",
    "no verdict line",
  );
  const green = godotRun(
    "tests/a_test.gd",
    { exit: 0, signal: null, timedOut: false, output: "a_test: PASS (9 checks)\n" },
    { started: Date.now(), killed: false, platform: "linux" },
  );
  assert.deepEqual([green.ok, green.failure], [true, null]);
}

test("a listed test is a known red only when every run of it qualifies, its first run in a warm batch included", () => {
  const ledger = [
    "test\tkind\tcause\towner\tadded\treview\tcheck",
    "a_test\tred\tred on main at 0d422144b on 2026-11-28: why\tcoordinator\t2026-11-28\t2026-12-05\tstage 1: draw matches",
  ].join("\n");
  const settle = (runs) => {
    const lines = [];
    const kind = mainRedLedger(parseLedger(ledger).rows, {
      log: (line) => lines.push(line),
      today: "2026-11-30",
    }).settle("tests/a_test.gd", { kind: "pr-red", newChecks: [] }, runs).kind;
    return { kind, said: lines.at(-1) };
  };
  const alone = (output, res = {}) =>
    godotRun(
      "tests/a_test.gd",
      { exit: 1, signal: null, timedOut: false, output, ...res },
      { started: Date.now(), killed: false, platform: "linux" },
    );
  const listed = "[stage 1: draw matches] got 1 -> FAIL\na_test: FAIL (1 of 9 checks)\n";
  const other = "[stage 2: draw matches] got 1 -> FAIL\na_test: FAIL (1 of 9 checks)\n";
  const green = "[b] ok -> PASS\nb_test: PASS (1 checks)\n";
  const batch = (...sections) =>
    interpretBatchOutput(
      [
        ...sections.flatMap(([test, body, exit]) => [
          `BATCH START ${test}`,
          ...body.trimEnd().split("\n"),
          `BATCH END ${test} exit=${exit} ms=10`,
        ]),
        `BATCH DONE ${sections.length} tests`,
      ].join("\n"),
      sections.map(([test]) => test),
      { code: Math.max(...sections.map(([, , exit]) => exit)), platform: "linux" },
    ).runs.find((run) => run.test === "tests/a_test.gd");

  const both = settle([alone(listed), alone(listed)]);
  assert.equal(both.kind, "main-red");
  assert.match(both.said, /^ {2}known red on main: a_test /);
  for (const [why, bad, said] of [
    ["a check its row does not name", alone(other), /does not name: stage 2: draw matches;/],
    ["a crash", alone(listed, { exit: null, signal: "SIGSEGV" }), /stopped \(SIGSEGV\)/],
    ["a kill at its limit", alone(listed, { exit: null, timedOut: true }), /stopped \(time-out\)/],
    ["an error line", alone(`SCRIPT ERROR: x\n${listed}`), /does not name: ERROR-LINE;/],
  ]) {
    const firstBad = settle([bad, alone(listed)]);
    assert.equal(firstBad.kind, "pr-red", `the first run bad: ${why}`);
    assert.match(firstBad.said, /counts as this change's red: run 1 of 2: /, why);
    assert.match(firstBad.said, said, why);
    const rerunBad = settle([alone(listed), bad]);
    assert.equal(rerunBad.kind, "pr-red", `the rerun bad: ${why}`);
    assert.match(rerunBad.said, /counts as this change's red: run 2 of 2: /, why);
    assert.match(rerunBad.said, said, why);
  }

  const inBatch = batch(["tests/a_test.gd", listed, 1], ["tests/b_test.gd", green, 0]);
  assert.deepEqual(inBatch.failure, {
    labels: ["stage 1: draw matches"],
    errorLine: false,
    failVerdict: true,
  });
  assert.equal(
    batch(["tests/a_test.gd", green.replaceAll("b_test", "a_test"), 0]).failure,
    null,
    "a green batch run carries no failure",
  );
  assert.equal(settle([inBatch, alone(listed), alone(listed)]).kind, "main-red");
  for (const [why, first, said] of [
    [
      "a check its row does not name",
      batch(["tests/a_test.gd", other, 1], ["tests/b_test.gd", green, 0]),
      /does not name: stage 2: draw matches;/,
    ],
    [
      "an error line in its own part of the batch",
      batch(["tests/a_test.gd", `ERROR: x\n${listed}`, 1]),
      /does not name: ERROR-LINE;/,
    ],
    [
      "an error line in another test's part, which may be this test's",
      batch(["tests/a_test.gd", listed, 1], ["tests/b_test.gd", `SCRIPT ERROR: y\n${green}`, 0]),
      /does not name: ERROR-LINE;/,
    ],
    [
      "no FAIL verdict line",
      batch(["tests/a_test.gd", listed.replace(/a_test: FAIL.*\n/, ""), 1]),
      /ended without its FAIL verdict line/,
    ],
    ["an exit code the driver gave", batch(["tests/a_test.gd", listed, 70]), /exit code 70/],
  ]) {
    const result = settle([first, alone(listed), alone(listed)]);
    assert.equal(result.kind, "pr-red", why);
    assert.match(result.said, /counts as this change's red: run 1 of 3 \(in a warm batch\): /, why);
    assert.match(result.said, said, why);
  }
});

test("a warm-batch run that was cut short or thrown away reaches the known-red rule with the test's later runs, and never qualifies", async () => {
  const ledger = [
    "test\tkind\tcause\towner\tadded\treview\tcheck",
    "a_test\tred\tred on main at 0d422144b on 2026-11-28: why\tcoordinator\t2026-11-28\t2026-12-05\tstage 1: draw matches",
    "b_test\tred\tred on main at 0d422144b on 2026-11-28: why\tcoordinator\t2026-11-28\t2026-12-05\tstage 1: draw matches",
  ].join("\n");
  const listed = "[stage 1: draw matches] got 1 -> FAIL\na_test: FAIL (1 of 9 checks)";
  const green = (name) => `[ok] fine -> PASS\n${name}: PASS (1 checks)`;
  const alone = (output = listed) =>
    godotRun(
      "tests/a_test.gd",
      { exit: 1, signal: null, timedOut: false, output },
      { started: Date.now(), killed: false, platform: "linux" },
    );
  const tests = ["tests/a_test.gd", "tests/b_test.gd", "tests/c_test.gd"];
  const rows = tests.map((test) => ({ test, ms: 100 }));
  const part = (test, body, exit) => [
    `BATCH START ${test}`,
    body,
    ...(exit === undefined ? [] : [`BATCH END ${test} exit=${exit} ms=10`]),
  ];
  const interpret = (lines, options) =>
    interpretBatchOutput(lines.join("\n"), tests, { platform: "linux", ...options });
  const settleRequeued = (batch, test = "tests/a_test.gd") => {
    const row = requeuedRows(rows, batch).find((entry) => entry.test === test);
    assert.equal(row.alone, true);
    const lines = [];
    const first = alone();
    const kind = mainRedLedger(parseLedger(ledger).rows, {
      log: (line) => lines.push(line),
      today: "2026-11-30",
    }).settle(
      test,
      { kind: "pr-red", newChecks: [] },
      runsToSettle(row.earlier, first, { reruns: [alone()] }),
    ).kind;
    return { kind, said: lines.at(-1), earlier: row.earlier };
  };

  const crashed = interpret(
    [...part("tests/b_test.gd", green("b_test"), 0), ...part("tests/a_test.gd", listed)],
    { code: null, signal: "SIGSEGV" },
  );
  assert.deepEqual(crashed.unfinished, tests, "a crash throws the whole batch away");
  const cut = settleRequeued(crashed);
  assert.equal(
    cut.kind,
    "pr-red",
    "the listed test crashed the batch, then failed only its check twice",
  );
  assert.match(
    cut.said,
    /counts as this change's red: run 1 of 3 \(in a warm batch\): the warm batch ended while it ran, before its BATCH END line, so this run cannot speak for the test$/,
  );
  assert.equal(
    requeuedRows(rows, crashed).find((row) => row.test === "tests/c_test.gd").earlier.length,
    0,
    "a test that had not started did not run, so it carries nothing",
  );
  const passedThenRed = settleRequeued(crashed, "tests/b_test.gd");
  assert.equal(passedThenRed.kind, "pr-red", "green in a thrown-away batch, then red alone");
  assert.match(
    passedThenRed.said,
    /run 1 of 3 \(in a warm batch\): its warm batch was discarded \(an unexpected exit\)/,
  );

  const keptCut = interpret(
    [...part("tests/b_test.gd", green("b_test"), 0), ...part("tests/a_test.gd", listed)],
    { code: 0 },
  );
  assert.deepEqual(
    [keptCut.outsideError, keptCut.unexpectedExit, keptCut.runs.map((run) => run.test)],
    [false, false, ["tests/b_test.gd"]],
    "the batch is kept: it exited 0 and its finished test passed",
  );
  assert.deepEqual(keptCut.unfinished, ["tests/a_test.gd", "tests/c_test.gd"]);
  const cutInKept = settleRequeued(keptCut);
  assert.equal(
    cutInKept.kind,
    "pr-red",
    "the listed test was cut from a kept batch, then failed only its check twice",
  );
  assert.match(
    cutInKept.said,
    /counts as this change's red: run 1 of 3 \(in a warm batch\): the warm batch ended while it ran, before its BATCH END line, so this run cannot speak for the test$/,
  );
  assert.deepEqual(
    cutInKept.earlier.map((run) => [run.test, run.batched, run.failure]),
    [["tests/a_test.gd", true, null]],
  );

  const sleeper = [
    `console.log(${JSON.stringify(part("tests/a_test.gd", listed, 1).join("\n"))});`,
    `console.log(${JSON.stringify(part("tests/b_test.gd", "[ok] begun -> PASS").join("\n"))});`,
    "setTimeout(() => {}, 60000);",
  ].join("\n");
  const limited = await runProcess(process.execPath, ["-e", sleeper], { timeoutMs: 1500 });
  assert.equal(limited.timedOut, true, "the batch ran past its total time limit");
  const stopped = interpret(limited.output.split("\n"), {
    code: limited.exit,
    signal: limited.signal,
  });
  assert.equal(
    stopped.unexpectedExit,
    true,
    `a batch stopped at its time limit: exit ${limited.exit} ${limited.signal}`,
  );
  assert.deepEqual(
    [stopped.runs, stopped.unfinished],
    [[], tests],
    "the stopped batch is thrown away whole",
  );
  const redBeforeStop = settleRequeued(stopped);
  assert.equal(
    redBeforeStop.kind,
    "pr-red",
    "red in a batch stopped at its time limit, then red alone",
  );
  assert.match(
    redBeforeStop.said,
    /run 1 of 3 \(in a warm batch\): its warm batch was discarded \(an unexpected exit\)/,
  );
  const runningAtStop = settleRequeued(stopped, "tests/b_test.gd");
  assert.equal(runningAtStop.kind, "pr-red");
  assert.match(
    runningAtStop.said,
    /run 1 of 3 \(in a warm batch\): the warm batch ended while it ran, before its BATCH END line/,
  );

  const outside = interpret(
    [...part("tests/a_test.gd", listed, 1), "BATCH DONE 1 tests", "SCRIPT ERROR: leaked timer"],
    { code: 1 },
  );
  assert.equal(outside.outsideError, true);
  const tainted = settleRequeued(outside);
  assert.equal(tainted.kind, "pr-red", "red in a batch tainted by an error outside every part");
  assert.match(
    tainted.said,
    /run 1 of 3 \(in a warm batch\): its warm batch was discarded \(an error line outside every test's part\), so this run cannot speak for the test$/,
  );
  assert.equal(tainted.earlier[0].failure.errorLine, true);
  assert.equal("output" in tainted.earlier[0], false);

  const zeroes = interpret(
    [...part("tests/a_test.gd", listed, 0), ...part("tests/b_test.gd", green("b_test"), 0)],
    { code: 1 },
  );
  assert.equal(zeroes.unexpectedExit, true);
  const unexpected = settleRequeued(zeroes);
  assert.equal(unexpected.kind, "pr-red", "the batch exited 1 while every finished test exited 0");
  assert.match(unexpected.said, /its warm batch was discarded \(an unexpected exit\)/);

  const errorInCut = interpret(
    [...part("tests/a_test.gd", listed, 1), ...part("tests/b_test.gd", "SCRIPT ERROR: y")],
    { code: 1 },
  );
  assert.deepEqual([errorInCut.outsideError, errorInCut.unexpectedExit], [false, false]);
  assert.equal(errorInCut.runs[0].failure.errorLine, true, "an error line in the cut part counts");
  assert.deepEqual(errorInCut.unfinished, ["tests/b_test.gd", "tests/c_test.gd"]);
  const inCut = mainRedLedger(parseLedger(ledger).rows, { today: "2026-11-30" }).settle(
    "tests/a_test.gd",
    { kind: "pr-red", newChecks: [] },
    runsToSettle([errorInCut.runs[0]], alone(), { reruns: [alone()] }),
  ).kind;
  assert.equal(inCut, "pr-red");

  const clean = interpret(
    [
      ...part("tests/a_test.gd", listed, 1),
      ...part("tests/b_test.gd", green("b_test"), 0),
      ...part("tests/c_test.gd", green("c_test"), 0),
      "BATCH DONE 3 tests",
    ],
    { code: 1 },
  );
  assert.deepEqual([clean.unfinished, clean.earlier], [[], {}]);
  assert.equal(
    mainRedLedger(parseLedger(ledger).rows, { today: "2026-11-30" }).settle(
      "tests/a_test.gd",
      { kind: "pr-red", newChecks: [] },
      runsToSettle([clean.runs[0]], alone(), { reruns: [alone()] }),
    ).kind,
    "main-red",
    "a clean batch with the listed check only, then alone and rerun listed",
  );

  const twice = requeuedRows(
    rows.map((row) => ({ ...row, earlier: [{ test: row.test, first: true }] })),
    crashed,
  ).find((row) => row.test === "tests/a_test.gd");
  assert.deepEqual(
    twice.earlier.map((run) => (run.first ? "first" : run.discarded ? "cut" : "?")),
    ["first", "cut"],
    "a test requeued again keeps every earlier run",
  );
  assert.throws(
    () => requeuedRows([rows[0]], crashed),
    /tests\/b_test\.gd came back from a batch it was not in/,
  );
  for (const bad of [
    [undefined, { reruns: [] }],
    [[], {}],
    [[], undefined],
  ])
    assert.throws(() => runsToSettle(bad[0], alone(), bad[1]), TypeError);
  assert.deepEqual(runsToSettle(["batch"], "first", { reruns: ["rerun", "more"] }), [
    "batch",
    "first",
    "rerun",
    "more",
  ]);
});
