import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { codeRefs, GENERATORS, LOADER, registryRows } from "../registry-refs.mjs";
import {
  ALWAYS,
  buildIndex,
  canaries,
  folderGuards,
  indexFromFiles,
  isTopLevelTest,
  nodeTestsForPaths,
  plan,
  referrers,
  selectTests,
} from "../sketch-fast.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
const sketchDir = path.join(root, "sketches", "core-loop");
const realTimings = JSON.parse(
  readFileSync(path.join(root, "scripts", "sketch-fast.timings.json"), "utf8"),
).tests;

test("selection mutation proof: GDScript change reaches ALWAYS pins, direct tests and real canaries", () => {
  const index = buildIndex(sketchDir);
  const selection = selectTests(index, ["src/core/palette.gd"]);
  for (const pin of ALWAYS) {
    assert.ok(selection.picked.has(pin), `expected ALWAYS pin ${pin} to be selected`);
  }
  assert.ok(
    selection.picked.size > ALWAYS.length,
    `expected direct/transitive tests for src/core/palette.gd, got ${selection.picked.size}`,
  );

  const hidden = selectTests(index, ["src/unreferenced_hidden_module.gd"]);
  assert.ok(hidden.unmapped.includes("src/unreferenced_hidden_module.gd"));
  for (const pin of ALWAYS) {
    assert.ok(hidden.picked.has(pin), `expected ALWAYS pin ${pin} on unmapped file`);
  }
  const realCanaries = canaries(index, realTimings);
  assert.ok(realCanaries.length >= 1, "expected real production canaries to be non-empty");

  const planned = plan({
    picked: selection.picked,
    timings: realTimings,
    budgetMs: 120_000,
    width: 4,
  });
  const ranTests = new Set([...planned.parallel, ...planned.solo].map((r) => r.test));
  for (const pin of ALWAYS) {
    assert.ok(ranTests.has(pin), `expected ALWAYS pin ${pin} to stay inside 120s PR budget`);
  }
});

test("selection mutation proof: a changed world script runs the folder guards that scan src/world", () => {
  const index = buildIndex(sketchDir);
  const { picked } = selectTests(index, ["src/world/camp_sandbox.gd"]);
  for (const guard of ["tests/profile_purity_test.gd", "tests/context_heading_test.gd"])
    assert.ok(picked.has(guard), `expected ${guard} for src/world/camp_sandbox.gd`);
});

test("selection mutation proof: a changed world script runs a test that scans src through another test", () => {
  const index = buildIndex(sketchDir);
  const { picked } = selectTests(index, ["src/world/camp_sandbox.gd"]);
  assert.ok(
    picked.has("tests/sound_own_recipes_test.gd"),
    "expected tests/sound_own_recipes_test.gd, which scans src through tests/sound_twins_test.gd",
  );
});

test("selection mutation proof: a change to the shared source reader runs every top-level test that loads a test naming it", () => {
  const index = buildIndex(sketchDir);
  const reader = "tests/support/source_scan.gd";
  const namers = referrers(index, reader).filter(isTopLevelTest);
  const loaders = [
    ...new Set(namers.flatMap((namer) => referrers(index, namer).filter(isTopLevelTest))),
  ].sort();
  assert.ok(
    loaders.includes("tests/sound_own_recipes_test.gd"),
    `expected tests/sound_own_recipes_test.gd, which loads tests/sound_twins_test.gd, among the tests that load a namer of ${reader}; got ${loaders.join(", ")}`,
  );
  const { picked } = selectTests(index, [reader]);
  assert.deepEqual(
    loaders.filter((test) => !picked.has(test)),
    [],
    `selectTests must follow a top-level test that loads a test naming ${reader}`,
  );
});

test("selection mutation proof: each park file sound_twins_test reads runs sound_own_recipes_test, which reads them through it", () => {
  const index = buildIndex(sketchDir);
  const parks = [...index.files.keys()].filter(
    (file) =>
      /^src\/world\/park\/[^/]+\.json$/.test(file) &&
      referrers(index, file).includes("tests/sound_twins_test.gd"),
  );
  assert.ok(parks.length > 0, "expected tests/sound_twins_test.gd to name at least one park file");
  assert.deepEqual(
    parks.filter(
      (file) => !selectTests(index, [file]).picked.has("tests/sound_own_recipes_test.gd"),
    ),
    [],
    "selectTests must follow tests/sound_own_recipes_test.gd, which loads tests/sound_twins_test.gd, a test naming each of these",
  );
  assert.ok(
    index.files.has("src/world/park/park_pit.json"),
    "expected src/world/park/park_pit.json in the index",
  );
  assert.ok(
    !selectTests(index, ["src/world/park/park_pit.json"]).picked.has(
      "tests/sound_own_recipes_test.gd",
    ),
    "expected src/world/park/park_pit.json, which sound_twins_test does not read, not to pick tests/sound_own_recipes_test.gd",
  );
});

test("selection mutation proof: a change to interact.gd or interactables.gd runs device_props_asset_test, which pins their source", () => {
  const index = buildIndex(sketchDir);
  const pinned = ["src/world/interact.gd", "src/world/interactables.gd"];
  assert.deepEqual(
    pinned.filter((file) => !index.files.has(file)),
    [],
    "expected both pinned files in the index",
  );
  assert.deepEqual(
    pinned.filter(
      (file) => !selectTests(index, [file]).picked.has("tests/device_props_asset_test.gd"),
    ),
    [],
    "each needs its whole res:// path in INHERITED_PINS of tests/device_props_asset_test.gd",
  );
});

test("selection mutation proof: a display change runs the tests that reach display settings only through the game", () => {
  const { picked } = selectTests(buildIndex(sketchDir), ["src/presentation/display.gd"]);
  const reached = [
    "tests/settings_rows_test.gd",
    "tests/ui_settings_paged_test.gd",
    "tests/menu_structure_test.gd",
    "tests/ui_pause_menu_test.gd",
    "tests/presentation_comfort_test.gd",
    "tests/active_flashes_test.gd",
  ];
  assert.deepEqual(
    reached.filter((name) => !picked.has(name)),
    [],
    "each needs `# fast-lane sources: res://src/presentation/display.gd` on line 2",
  );
});

test("selection mutation proof: the unit suite, which lists tests/unit/, is a folder guard because its cases scan src", () => {
  const index = buildIndex(sketchDir);
  const { picked } = selectTests(index, ["src/world/camp_sandbox.gd"]);
  assert.equal(picked.get("tests/unit_suite_test.gd")?.tier, 0, "unit_suite always runs");
  assert.ok(
    folderGuards(index).includes("tests/unit_suite_test.gd"),
    "expected tests/unit_suite_test.gd among the folder guards: it runs every case under tests/unit/",
  );
});

test("selection mutation proof: the actives' firing test runs for an active, not for every combat script", () => {
  const index = buildIndex(sketchDir);
  const effects = selectTests(index, ["src/combat/effects.gd"]).picked;
  assert.ok(
    effects.has("tests/unit_suite_test.gd"),
    "expected src/combat/effects.gd to pick tests/unit_suite_test.gd",
  );
  assert.ok(
    !effects.has("tests/active_flashes_test.gd"),
    "expected src/combat/effects.gd not to pick tests/active_flashes_test.gd: its source scan lives in tests/unit/active_flashes_case.gd",
  );
  const torch = selectTests(index, ["src/combat/actives/cutting_torch.gd"]).picked;
  assert.equal(
    torch.get("tests/active_flashes_test.gd")?.tier,
    2,
    "expected src/combat/actives/cutting_torch.gd to pick tests/active_flashes_test.gd at tier 2",
  );
});

test("selection mutation proof: the folder guards are exactly today's list", () => {
  assert.deepEqual(
    [...folderGuards(buildIndex(sketchDir))].sort(),
    [
      "tests/app_shell_test.gd",
      "tests/boss_owners_test.gd",
      "tests/colour_meanings_test.gd",
      "tests/context_heading_test.gd",
      "tests/craft_mesh_helper_owners_test.gd",
      "tests/dev_boundaries_owners_test.gd",
      "tests/every_script_compiles_test.gd",
      "tests/identity_value_lint_test.gd",
      "tests/movement_owners_test.gd",
      "tests/new_world_cost_test.gd",
      "tests/presentation_random_lint_test.gd",
      "tests/profile_purity_test.gd",
      "tests/retired_retry_text_test.gd",
      "tests/sound_own_recipes_test.gd",
      "tests/sound_render_pin_test.gd",
      "tests/sound_twins_test.gd",
      "tests/spine_event_kinds_test.gd",
      "tests/table_invariants_test.gd",
      "tests/test_tool_owners_test.gd",
      "tests/threat_sites_test.gd",
      "tests/ui_tokens_test.gd",
      "tests/unit_suite_test.gd",
    ],
    "the folder guards changed: a guard runs on every change to the folders it scans, so if you added or removed one on purpose, update this list in the same change; if you did not, the search in scripts/sketch-fast.mjs now finds a guard it should not, or misses one",
  );
});

test("selection mutation proof: a change that newly calls a method the spine spawner's stand-in enemy lacks runs every test that loads that stand-in", () => {
  const standIn = "tests/doubles/spine_spawner_double.gd";
  const windup = "src/presentation/windup_rows.gd";
  const real = buildIndex(sketchDir);
  const files = new Map(real.files);
  const text = files.get(standIn);
  const lacking = text.replace("\tfunc is_charging() -> bool:\n\t\treturn false\n\n", "");
  assert.notEqual(lacking, text, `expected ${standIn} to define is_charging() for this proof`);
  files.set(standIn, lacking);
  const c11 = indexFromFiles(files);
  const head = c11.files.get(windup);
  assert.equal(head.split("enemy.is_charging()").length, 2, "expected one is_charging call");
  const before = new Map([[windup, head.replace("enemy.is_charging()", 'enemy.get("_charging")')]]);
  const loaders = referrers(c11, standIn).filter(isTopLevelTest);
  assert.ok(loaders.length > 0, `expected top-level tests that load ${standIn}`);
  const { picked } = selectTests(c11, [windup], { before });
  for (const test of loaders)
    assert.ok(picked.get(test)?.tier <= 2, `expected ${test} at tier 2 or lower`);

  const names = (selection) => [...selection.picked.values()].map((row) => row.why);
  const unchanged = names(selectTests(c11, [windup], { before: new Map([[windup, head]]) }));
  assert.deepEqual(
    unchanged.filter((why) => why.includes(standIn)),
    [],
  );
  const planted = "tests/doubles/lacks_is_charging_double.gd";
  const plantedIndex = indexFromFiles(
    new Map([
      ...real.files,
      [
        planted,
        [
          "extends RefCounted",
          "",
          "class Dummy:",
          "\textends Node3D",
          "",
          '\tfunc take_damage(amount: float, _source := "") -> float:',
          "\t\treturn amount",
          "",
          "\tfunc is_dead() -> bool:",
          "\t\treturn false",
          "",
        ].join("\n"),
      ],
      [
        "tests/lacks_is_charging_test.gd",
        `extends SceneTree\n\nconst Double := preload("res://${planted}")\n`,
      ],
    ]),
  );
  const present = names(selectTests(plantedIndex, [windup], { before }));
  assert.ok(
    present.some((why) =>
      why.includes(`newly calls is_charging, which the stand-in ${planted} lacks`),
    ),
    `expected the lever to fire on the real tree through the planted stand-in ${planted}`,
  );
  assert.deepEqual(
    present.filter((why) => why.includes(standIn)),
    [],
  );
});

test("selection mutation proof: a changed test whose code runs as on the base is not run for itself, and the test that reads it as text still is", () => {
  const rel = "tests/posture_bands_test.gd";
  const reader = "tests/arena_posture_record_test.gd";
  const index = buildIndex(sketchDir);
  const head = index.files.get(rel);
  assert.ok(head?.includes("extends SceneTree"), `expected ${rel} in the tree`);
  assert.ok(index.files.has(reader), `expected ${reader} in the tree`);
  const lines = head.split("\n");
  const spaced = [...lines.slice(0, 5), "", ...lines.slice(5)].join("\n");
  assert.notEqual(spaced, head);
  const skipped = selectTests(index, [rel], { before: new Map([[rel, spaced]]) });
  assert.deepEqual(skipped.same, [rel]);
  assert.equal(skipped.picked.has(rel), false);
  assert.equal(skipped.picked.get(reader)?.why, `reaches the changed test ${rel}`);
  assert.deepEqual([...skipped.shards.keys()], []);

  assert.match(lines[0], /^# smoke:.*\btimeout=\d+s\b/, `expected a # smoke: timeout in ${rel}`);
  const timed = [lines[0].replace(/\btimeout=\d+s\b/, "timeout=61s"), ...lines.slice(1)].join("\n");
  assert.notEqual(timed, head, `expected ${rel} to time out at other than 61 s`);
  const kept = selectTests(index, [rel], { before: new Map([[rel, timed]]) });
  assert.equal(kept.picked.get(rel)?.why, "changed");
  assert.deepEqual(kept.same, []);
});

test("selection mutation proof: park data change triggers map-standard PATH_RULES", () => {
  const index = buildIndex(sketchDir);
  const parkSel = selectTests(index, ["src/world/parks/dam.gd"]);
  assert.ok(parkSel.picked.has("tests/park_fight_bowl_test.gd"));
  assert.ok(parkSel.picked.has("tests/park_rhythm_test.gd"));
});

test("selection mutation proof: a change to any park file or a stage page runs the park schema test", () => {
  const index = buildIndex(sketchDir);
  const parks = [...index.files.keys()]
    .filter((file) => /^src\/world\/park\/park_[^/]*\.json$/.test(file))
    .sort();
  assert.deepEqual(parks, [
    "src/world/park/park_crown.json",
    "src/world/park/park_dam.json",
    "src/world/park/park_flume.json",
    "src/world/park/park_islands.json",
    "src/world/park/park_pit.json",
    "src/world/park/park_sinkhole.json",
    "src/world/park/park_test.json",
  ]);
  const missing = [...parks, "design-v3/park/stages/1-park_dam.md"].filter(
    (file) => !selectTests(index, [file]).picked.has("tests/park_schema_test.gd"),
  );
  assert.deepEqual(missing, []);
});

test("selection mutation proof: a change to each part the bot driver preloads runs the bot-run tests", () => {
  const index = buildIndex(sketchDir);
  const parts = [
    ...(index.files.get("tools/bot_driver.gd") ?? "").matchAll(
      /preload\("res:\/\/(tools\/[^"]+\.gd)"\)/g,
    ),
  ].map((match) => match[1]);
  assert.ok(
    parts.length >= 6,
    `expected tools/bot_driver.gd to preload at least six tools scripts, got ${parts.join(", ")}`,
  );
  const missing = parts.flatMap((part) => {
    const { picked } = selectTests(index, [part]);
    return ["tests/skill_band_test.gd", "tests/matchup_lab_driver_test.gd"]
      .filter((test) => !picked.has(test))
      .map((test) => `${part} misses ${test}`);
  });
  assert.deepEqual(missing, []);
});

test("selection mutation proof: a change to the bot tree picker runs the five tree-pick tests at tier 0", () => {
  const index = buildIndex(sketchDir);
  assert.ok(index.files.has("tools/bot_tree_picks.gd"));
  const { picked } = selectTests(index, ["tools/bot_tree_picks.gd"]);
  const notTierZero = [
    "tests/late_offer_test.gd",
    "tests/tree_bot_test.gd",
    "tests/tree_bot_later_seeds_test.gd",
    "tests/bot_cadence_band_test.gd",
    "tests/seed_replay_test.gd",
  ].filter((test) => picked.get(test)?.tier !== 0);
  assert.deepEqual(notTierZero, []);
});

test("selection mutation proof: a consumables change under a one-millisecond budget keeps movement_owners and every folder guard, and defers no tier 0 pick", () => {
  const index = buildIndex(sketchDir);
  const guards = folderGuards(index);
  const { picked } = selectTests(index, ["src/build/consumables.gd"]);
  assert.equal(picked.get("tests/movement_owners_test.gd")?.tier, 0);
  const { parallel, solo, deferred } = plan({
    picked,
    timings: realTimings,
    budgetMs: 1,
    width: 1,
  });
  assert.ok(guards.length > 0, "expected the live tree to hold folder guards");
  assert.ok(deferred.length > 0, "expected a one-millisecond budget to defer some picks");
  const kept = new Set([...parallel, ...solo].map((row) => row.test));
  for (const guard of guards) assert.ok(kept.has(guard), `expected ${guard} to be kept`);
  assert.ok(kept.has("tests/movement_owners_test.gd"));
  assert.deepEqual(
    deferred.filter((row) => row.tier === 0).map((row) => row.test),
    [],
  );
});

test("selection mutation proof: every file the registry names with a function or constant runs the registry check when it changes", () => {
  const named = new Set();
  for (const { row } of registryRows(sketchDir))
    for (const keys of [["path"], LOADER, ...GENERATORS])
      for (const ref of codeRefs(keys.reduce((value, key) => value?.[key], row)))
        if (ref.name !== null) named.add(path.posix.normalize(ref.file));
  assert.ok(named.size > 0, "expected the registry to name at least one function or constant");
  const outside = [...named]
    .filter((file) => !nodeTestsForPaths([file]).includes("scripts/registry-refs.test.mjs"))
    .sort();
  assert.deepEqual(
    outside,
    [],
    "these files are named with a function or constant by a registry row, so a rename there breaks the registry; widen the asset registry refs rule of NODE_PATH_RULES in scripts/sketch-fast.mjs to cover them",
  );
});

test("selection mutation proof: every test a change to anything but a top-level test plans at tier 0 has a timing row", () => {
  const index = buildIndex(sketchDir);
  const { picked } = selectTests(
    index,
    [...index.files.keys()].filter((file) => !isTopLevelTest(file)),
  );
  const tierZero = [...picked].filter(([, row]) => row.tier === 0).map(([test]) => test);
  assert.ok(
    tierZero.length > 0,
    "expected a change to anything but a top-level test to plan at least one tier 0 pick",
  );
  const missing = tierZero.filter((test) => typeof realTimings[test] !== "number").sort();
  assert.deepEqual(
    missing,
    [],
    "these tests run at tier 0 and have no row in scripts/sketch-fast.timings.json, so each is charged 180 s against the budget and defers the other picks; add a row for each to scripts/sketch-fast.timings.json by hand, or fold a passing receipt that ran it with node scripts/sketch-fast.mjs --fold-timings <receipt>",
  );
});
