import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { promisify } from "node:util";
import {
  assertCleanGodotOutput,
  DEFAULT_PROJECT,
  ensureProjectImported,
  parseArgs,
  renderMarkdown,
  runGate,
  runGodotSection,
  scanMossReferences,
  summarizeReport,
  validateProbeSections,
} from "./alpha-completeness-gate.mjs";

const GATE_CLI = path.resolve(import.meta.dirname, "alpha-completeness-gate.mjs");
const execFileAsync = promisify(execFile);
const BEHAVIORAL_LIMIT_S = 600;
const NOT_RUN =
  process.env.SCRAPKEEP_NOT_IMPORTED === "1" &&
  !existsSync(path.join(DEFAULT_PROJECT, ".godot", "uid_cache.bin")) &&
  "NOT RUN: the game is not imported on this machine. The node step of gate:pc imports it and runs this";

test("parseArgs supports flags, defaults, and rejects invalid --only", () => {
  const d = parseArgs([]);
  assert.equal(d.only, "");
  assert.equal(d.allowFailures, false);
  assert.equal(d.json, false);
  assert.equal(parseArgs(["--limit=90"]).limitS, 90);
  assert.equal(parseArgs(["--limit", "90"]).limitS, 90);

  const p = parseArgs([
    "--out",
    "/tmp/out-dir",
    "--only=spatial",
    "--json",
    "--allow-failures",
    "--plant=spatial_prim_box",
  ]);
  assert.equal(p.out, "/tmp/out-dir");
  assert.equal(p.only, "spatial");
  assert.equal(p.json, true);
  assert.equal(p.allowFailures, true);
  assert.equal(p.plant, "spatial_prim_box");

  assert.throws(() => parseArgs(["--only", "bogus"]), /invalid --only/);
  assert.throws(() => parseArgs(["--unknown-flag"]), /unknown option/);
});

test("summarizeReport fails closed on empty sections, missing sections, and all_preserved: false", () => {
  const emptySummary = summarizeReport({});
  assert.equal(emptySummary.passing, false);
  assert.ok(emptySummary.failure_count >= 1);
  assert.ok(emptySummary.schema_errors.length >= 1);

  const emptyMoss = summarizeReport({ moss: {} });
  assert.equal(emptyMoss.passing, false);
  assert.ok(emptyMoss.failures_by_section.moss >= 1);
  assert.equal(emptyMoss.moss.all_preserved, false);

  const falseAllPreserved = summarizeReport({
    moss: {
      all_preserved: false,
      hybrid_economy_wired: { ok: true },
      reference_census: { counts: { runtime_mechanics: 0, ui_controls: 0, tuning_and_cli: 0 } },
      preservation_checks: {
        workshop_treepick_and_companion: { ok: true },
        moss_bubble_radio: { ok: true },
        legacy_save_deserialization: { ok: true },
      },
    },
  });
  assert.equal(falseAllPreserved.passing, false);
  assert.equal(falseAllPreserved.failures_by_section.moss, 1);
  assert.equal(falseAllPreserved.moss.all_preserved, false);

  const missingRequested = summarizeReport(
    {
      spatial: {
        spaces_checked: ["camp"],
        actors_checked: { pilots: 1 },
      },
    },
    { requestedSections: ["spatial", "moss"] },
  );
  assert.equal(missingRequested.passing, false);
  assert.ok(missingRequested.failures_by_section.moss >= 1);

  const emptySpatial = summarizeReport({ spatial: {} });
  assert.equal(emptySpatial.passing, false);
  assert.ok(emptySpatial.failures_by_section.spatial >= 1);

  const emptyBehav = summarizeReport({ behavioral: {} });
  assert.equal(emptyBehav.passing, false);
  assert.ok(emptyBehav.failures_by_section.behavioral >= 1);
});

test("validateProbeSections, assertCleanGodotOutput, and ensureProjectImported fail closed", () => {
  assert.throws(() => validateProbeSections({}, ["moss"]), /section 'moss' is missing/);
  assert.throws(
    () =>
      validateProbeSections(
        {
          spatial: {
            spaces_checked: ["camp"],
            actors_checked: { pilots: 1, enemies: 1, wardens: 1, bosses: 1, actives: 1 },
          },
        },
        ["spatial"],
      ),
    /spatial\.spaces_checked=1 < required 11/,
  );
  assert.throws(
    () =>
      validateProbeSections(
        {
          behavioral: {
            default_systems: {
              heat: true,
              posts: true,
              approach: true,
              overtime: true,
              set_director: true,
              jury_rig: true,
            },
            pilot_abilities: [],
            actives: [],
            micro_mutations: [],
            grapple_mutations: [],
            pair_bonds: [],
            contracts: [],
            meta_options: [],
            elite_affixes: [],
            wardens: [],
            bosses: [],
          },
        },
        ["behavioral"],
      ),
    /behavioral\.pilot_abilities=0 < required 42/,
  );
  assert.throws(
    () =>
      validateProbeSections(
        {
          moss: {
            preservation_checks: { a: { ok: true } },
            reference_census: { files_scanned: 0 },
          },
        },
        ["moss"],
      ),
    /moss\.preservation_checks=1 < required 3/,
  );

  assert.throws(
    () => assertCleanGodotOutput("moss", "", "SCRIPT ERROR: Parse Error: Unexpected token"),
    /script\/parse error/,
  );
  assert.throws(
    () => assertCleanGodotOutput("spatial", "Parse Error: Identifier not declared", ""),
    /script\/parse error/,
  );
  assert.doesNotThrow(() => assertCleanGodotOutput("moss", "alpha_completeness_probe: ok", ""));

  const tmpDir = mkdtempSync(path.join(os.tmpdir(), "alpha-gate-unimported-"));
  try {
    assert.throws(() => ensureProjectImported(tmpDir), /not imported/);
    mkdirSync(path.join(tmpDir, ".godot"), { recursive: true });
    writeFileSync(path.join(tmpDir, ".godot", "uid_cache.bin"), "", "utf8");
    assert.throws(() => ensureProjectImported(tmpDir), /empty or invalid/);
    writeFileSync(path.join(tmpDir, ".godot", "uid_cache.bin"), "uid-bytes", "utf8");
    assert.doesNotThrow(() => ensureProjectImported(tmpDir));
  } finally {
    rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("summarizeReport and renderMarkdown aggregate failures accurately across all sections", () => {
  const sections = {
    spatial: {
      spaces_checked: ["camp", "park_dam"],
      actors_checked: {
        pilots: 7,
        enemies: 39,
        wardens: 6,
        bosses: 3,
        actives: 8,
        companion_configs: 4,
      },
      park_props_checked: { park_dam: 40 },
      primitive_fallbacks: [{ id: "camp", mesh_class: "BoxMesh" }],
      greybox_rows: [],
      empty_recipes: [{ row_id: "r1" }],
      anchor_field_markers: [{ row_id: "af1" }],
      floating_props: [{ prop: "PlantedFloatingProp" }],
      detached_rig_pieces: [],
      cross_world_leaks: [{ space: "park_pit" }],
      sites_issues: [{ map: "park_dam" }],
      world_fx_issues: [],
    },
    behavioral: {
      default_systems: {
        heat: true,
        posts: true,
        approach: true,
        overtime: true,
        set_director: true,
        jury_rig: true,
      },
      no_input_baseline: { slots_tested: 42, false_passes: 0, failures: [] },
      pilot_abilities: [{ pilot: "sable", slot: "weapon", verdict: "pass" }],
      actives: [{ id: "a1", verdict: "pass" }],
      micro_mutations: [
        { source: "items", verdict: "pass" },
        { source: "items", verdict: "hud_flash_placebo" },
        { source: "attachments", verdict: "dead_no_delta" },
      ],
      grapple_mutations: [{ mutation_id: "hot_wire", verdict: "pass" }],
      pair_bonds: [{ bond_id: "b1", verdict: "hud_flash_placebo" }],
      contracts: [{ code_id: "code_glass_rail", verdict: "pass" }],
      meta_options: [{ id: "spare_reroll", profile_toggle_ok: true }],
      elite_affixes: [{ affix_id: "stamp", verdict: "fail_brute_only_no_non_brute_behavior" }],
      wardens: [
        { id: "warden_s1_reactor", verdict: "dead_no_counterattack", has_objective_diamond: true },
      ],
      bosses: [
        {
          id: "waking",
          verdict: "fail",
          inherits_stub_boss: true,
          early_phase_clamp: { clamped_under_3s: true },
          issues: ["inherits_stub_boss", "phase_min_seconds_clamp"],
        },
      ],
    },
    moss: {
      all_preserved: true,
      hybrid_economy_wired: { ok: true },
      preservation_checks: {
        workshop_treepick_and_companion: { ok: true },
        moss_bubble_radio: { ok: true },
        legacy_save_deserialization: { ok: true },
      },
      reference_census: {
        total_references: 12,
        files_count: 4,
        files_scanned: 10,
        counts: {
          runtime_mechanics: 3,
          ui_controls: 4,
          lore_and_strings: 2,
          work_orders_and_sets: 2,
          tuning_and_cli: 1,
        },
      },
    },
  };

  const summary = summarizeReport(sections);
  assert.equal(summary.passing, false);
  assert.equal(summary.failures_by_section.spatial, 5);
  assert.equal(summary.failures_by_section.behavioral, 6);
  assert.equal(summary.failures_by_section.moss, 8);
  assert.equal(summary.failure_count, 19);
  assert.equal(summary.spatial.anchor_field_markers, 1);
  assert.equal(summary.behavioral.micro_mutations.verdicts.hud_flash_placebo, 1);
  assert.equal(summary.behavioral.micro_mutations.verdicts.dead_no_delta, 1);
  assert.equal(summary.behavioral.bosses.inherits_stub_boss, 1);
  assert.equal(summary.behavioral.bosses.phase_min_clamped, 1);
  assert.equal(summary.behavioral.wardens.with_objective_diamond, 1);

  sections.behavioral.default_systems.heat = false;
  const disabled = summarizeReport(sections);
  assert.deepEqual(disabled.behavioral.disabled_systems, ["heat"]);
  assert.equal(disabled.failure_count, summary.failure_count + 1);

  const md = renderMarkdown({
    profile: "default",
    only: "",
    plant: "",
    elapsed_ms: 420,
    summary,
    sections,
  });
  assert.match(md, /Alpha Completeness Gate Report/);
  assert.match(md, /Overall: \*\*FAIL\*\*/);
  assert.match(md, /hud_flash_placebo=1/);
  assert.match(md, /inherits_stub_boss/);
  assert.match(md, /Preservation checks: \*\*ALL PASS\*\*/);
});

test("scanMossReferences enumerates live Moss references and throws on non-ENOENT read errors", () => {
  const census = scanMossReferences(DEFAULT_PROJECT);
  assert.ok(census.files_scanned > 50, `expected >50 scanned files, got ${census.files_scanned}`);
  assert.ok(
    census.total_references > 50,
    `expected >50 Moss references, got ${census.total_references}`,
  );
  assert.equal(census.counts.runtime_mechanics, 0);
  assert.equal(census.counts.ui_controls, 0);
  assert.equal(census.counts.tuning_and_cli, 0);
  assert.ok(census.counts.lore_and_strings > 0);
  assert.ok(census.counts.work_orders_and_sets > 0);
  assert.ok(census.by_token.moss_jukebox > 0, "expected moss_jukebox reference");
  assert.ok(census.by_token.work_orders > 0, "expected work_orders reference");

  const tmpDir = mkdtempSync(path.join(os.tmpdir(), "alpha-gate-moss-scan-"));
  const unreadable = path.join(tmpDir, "src/ui/locked.gd");
  try {
    mkdirSync(path.join(tmpDir, "src/ui"), { recursive: true });
    writeFileSync(
      path.join(tmpDir, "src/ui/sample_shop.gd"),
      'const LABEL := "Moss Closed"\nconst SCALE := "moss_scale"\nvar counter = ShopCounter.new()\nvar talk = TalkButton.new()\nvar stage = MossBay.new()\nvar prop = "moss_hover_barge"\n',
      "utf8",
    );
    const fx = scanMossReferences(tmpDir);
    assert.equal(fx.files_scanned, 1);
    assert.equal(fx.by_token.moss_closed, 1);
    assert.equal(fx.counts.ui_controls, 3);
    assert.equal(fx.counts.tuning_and_cli, 1);
    assert.equal(fx.counts.runtime_mechanics, 2);

    if (typeof process.getuid === "function" && process.getuid() !== 0) {
      writeFileSync(unreadable, 'const X := "Moss"\n', "utf8");
      chmodSync(unreadable, 0o000);
      assert.throws(() => scanMossReferences(tmpDir), /EACCES|permission denied/i);
    }
  } finally {
    if (existsSync(unreadable)) {
      try {
        chmodSync(unreadable, 0o644);
      } catch {
        void 0;
      }
    }
    rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("a section fails over its game time or on a clock that stands still, not on a slow machine", async () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "alpha-gate-clock-"));
  const engine = path.join(dir, "engine.mjs");
  writeFileSync(
    engine,
    `#!${process.execPath}
import { writeFileSync } from "node:fs";
const out = process.argv.find((a) => a.startsWith("--out=")).slice(6);
const plant = process.argv.find((a) => a.startsWith("--plant="))?.slice(8);
let second = 0;
setInterval(() => {
  if (plant !== "stands_still") console.log("game clock " + second + " s");
  second += 1;
  if (plant === "too_long" && second === 2) process.exit(3);
  if (second < 8) return;
  writeFileSync(out, JSON.stringify({ sections: { moss: { ok: true } } }));
  process.exit(0);
}, 500);
`,
  );
  chmodSync(engine, 0o755);
  const play = (plant) =>
    runGodotSection({
      godot: engine,
      projectDir: dir,
      section: "moss",
      plant,
      limitS: 60,
      stallS: 2,
    });
  try {
    const [slow, still, long] = await Promise.allSettled([
      play("slow"),
      play("stands_still"),
      play("too_long"),
    ]);
    assert.deepEqual(slow.value?.data, { ok: true }, String(slow.reason));
    assert.match(String(still.reason), /stood still for 2 s/);
    assert.match(String(long.reason), /over its limit of 60 game seconds/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("live headless Godot planted-fault proofs catch spatial, behavioral, and Moss faults", async (t) => {
  if (NOT_RUN) return t.skip(NOT_RUN);
  const tmpDir = mkdtempSync(path.join(os.tmpdir(), "alpha-gate-planted-"));
  try {
    const outCleanMoss = path.join(tmpDir, "clean-moss");
    const outPlantedMoss = path.join(tmpDir, "planted-moss");
    const outPlantedSpatial = path.join(tmpDir, "planted-spatial");
    const outPlantedBehav = path.join(tmpDir, "planted-behavioral");

    const [cleanMoss, plantedMoss, plantedSpatial, plantedBehav] = await Promise.all([
      runGate({
        out: outCleanMoss,
        only: "moss",
        plant: "",
        project: DEFAULT_PROJECT,
        limitS: 60,
      }),
      runGate({
        out: outPlantedMoss,
        only: "moss",
        plant: "moss_treepick_broken,moss_bubble_broken,moss_save_corrupt,hybrid_broken",
        project: DEFAULT_PROJECT,
        limitS: 60,
      }),
      runGate({
        out: outPlantedSpatial,
        only: "spatial",
        plant:
          "spatial_prim_box,spatial_floating_prop,spatial_detached_rig,spatial_greybox_row,spatial_w1_leak",
        project: DEFAULT_PROJECT,
        limitS: 60,
      }),
      runGate({
        out: outPlantedBehav,
        only: "behavioral",
        plant:
          "behav_placebo_flash,behav_dead_mutation,behav_boss_stub,behav_boss_phase_clamp,behav_boss_dead_phase",
        project: DEFAULT_PROJECT,
        limitS: BEHAVIORAL_LIMIT_S,
      }),
    ]);

    assert.match(cleanMoss.git_sha, /^[a-f0-9]{40}$/);
    assert.equal(typeof cleanMoss.git_dirty, "boolean");
    assert.equal(cleanMoss.summary.moss.passing, true);
    assert.equal(plantedMoss.summary.moss.hybrid_economy_wired, false);
    assert.equal(cleanMoss.summary.moss.all_preserved, true);
    assert.equal(cleanMoss.summary.moss.preservation_failed, 0);
    assert.ok(existsSync(path.join(outCleanMoss, "report.json")));
    assert.ok(existsSync(path.join(outCleanMoss, "report.md")));

    assert.equal(plantedMoss.summary.moss.all_preserved, false);
    assert.equal(plantedMoss.summary.moss.preservation_failed, 3);
    assert.equal(
      plantedMoss.sections.moss.preservation_checks.workshop_treepick_and_companion.ok,
      false,
    );
    assert.equal(
      plantedMoss.sections.moss.preservation_checks.workshop_treepick_and_companion.checks
        .treepick_picked,
      false,
    );
    assert.equal(plantedMoss.sections.moss.preservation_checks.moss_bubble_radio.ok, false);
    assert.equal(
      plantedMoss.sections.moss.preservation_checks.legacy_save_deserialization.ok,
      false,
    );

    const sp = plantedSpatial.sections.spatial;
    assert.equal(sp.spaces_checked.length, 11);
    assert.equal(Object.keys(sp.park_props_checked).length, 6);
    for (const [mapId, cnt] of Object.entries(sp.park_props_checked)) {
      assert.ok(cnt > 0, `expected >0 park_props scanned on ${mapId}, got ${cnt}`);
    }
    assert.ok(
      sp.primitive_fallbacks.some(
        (p) => p.node_path.includes("PlantedPrimBox") && p.mesh_class === "BoxMesh",
      ),
      "spatial probe must catch planted BoxMesh fallback",
    );
    assert.ok(
      sp.floating_props.some((p) => p.prop === "PlantedFloatingProp"),
      "spatial probe must catch planted floating prop via Jolt downward raycast",
    );
    assert.ok(
      sp.detached_rig_pieces.some((p) => p.piece === "PlantedDetachedRing"),
      "spatial probe must catch planted detached rig piece",
    );
    assert.ok(
      sp.greybox_rows.some(
        (r) => r.row_id === "planted_greybox_row" && r.recipe === "greybox:bowl",
      ),
      "spatial probe must catch real injected greybox row through _scan_recipe_doc",
    );
    assert.ok(
      sp.cross_world_leaks.some(
        (l) =>
          l.space === "park_pit" &&
          l.leak_kind === "w1_asset_mounted" &&
          String(l.node_path).includes("PlantedW1Leak"),
      ),
      "spatial probe must catch real mounted W1 asset in W2 park_pit",
    );

    const bh = plantedBehav.sections.behavioral;
    assert.deepEqual(plantedBehav.summary.behavioral.disabled_systems, []);
    assert.equal(bh.no_input_baseline.slots_tested, 42);
    assert.equal(
      bh.no_input_baseline.false_passes,
      0,
      `no-input baseline must have 0 false passes, got: ${JSON.stringify(bh.no_input_baseline.failures)}`,
    );

    const plantedPlacebo = bh.micro_mutations.find(
      (m) => m.mutation_id === "planted_placebo_flash",
    );
    const plantedDead = bh.micro_mutations.find((m) => m.mutation_id === "planted_dead_mutation");
    assert.ok(plantedPlacebo, "behavioral probe must emit planted placebo trial");
    assert.equal(plantedPlacebo.verdict, "hud_flash_placebo");
    assert.ok(plantedDead, "behavioral probe must emit planted dead trial");
    assert.equal(plantedDead.verdict, "dead_no_delta");

    const plantedStub = bh.bosses.find((b) => b.id === "planted_stub_boss");
    const plantedClamp = bh.bosses.find((b) => b.id === "planted_clamp_boss");
    assert.ok(
      plantedStub && plantedStub.inherits_stub_boss === true && plantedStub.verdict === "fail",
      "real GDScript stub_boss inheritance check must fail planted_stub_boss",
    );
    assert.ok(
      plantedClamp &&
        plantedClamp.early_phase_clamp?.clamped_under_3s === true &&
        plantedClamp.early_phase_clamp?.bypassed_clamped_under_3s === false &&
        plantedClamp.verdict === "fail",
      "real early phase clamp detector must flip between clamped and bypassed boss",
    );
    for (const [id, stands, threats] of [
      ["planted_frozen_boss", false, 0],
      ["planted_unseen_boss", true, 1],
    ]) {
      const [dead] = bh.bosses.find((b) => b.id === id)?.phase_diffs ?? [];
      assert.deepEqual(
        [dead?.stands, Math.min(dead?.hazards_peak, 1), dead?.active_delta],
        [stands, threats, false],
        `a dead phase must be named: ${id}`,
      );
    }
  } finally {
    rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("CLI exits 2 on an unimported project even with --allow-failures", async () => {
  const project = mkdtempSync(path.join(os.tmpdir(), "alpha-gate-unimported-"));
  try {
    const result = await execFileAsync(
      process.execPath,
      [GATE_CLI, "--only=moss", "--project", project, "--allow-failures", "--json"],
      { encoding: "utf8", timeout: 30_000 },
    ).then(
      () => ({ code: 0, stderr: "" }),
      (err) => ({ code: err.code ?? 1, stderr: err.stderr || "" }),
    );
    assert.equal(result.code, 2);
    assert.match(result.stderr, /not imported/);
  } finally {
    rmSync(project, { recursive: true, force: true });
  }
});

test("CLI exits non-zero on failure and exits 0 with --allow-failures", async (t) => {
  if (NOT_RUN) return t.skip(NOT_RUN);
  const tmpDir = mkdtempSync(path.join(os.tmpdir(), "alpha-gate-cli-"));
  try {
    const outFail = path.join(tmpDir, "fail");
    const outAllowed = path.join(tmpDir, "allowed");

    const [failResult, allowedResult] = await Promise.all([
      execFileAsync(
        process.execPath,
        [
          GATE_CLI,
          "--only=moss",
          "--plant=moss_save_corrupt",
          "--limit=60",
          "--out",
          outFail,
          "--json",
        ],
        { encoding: "utf8" },
      ).then(
        () => ({ code: 0 }),
        (err) => ({ code: err.code ?? 1 }),
      ),
      execFileAsync(
        process.execPath,
        [
          GATE_CLI,
          "--only=moss",
          "--plant=moss_save_corrupt",
          "--limit=60",
          "--out",
          outAllowed,
          "--allow-failures",
          "--json",
        ],
        { encoding: "utf8" },
      ),
    ]);

    assert.equal(
      failResult.code,
      1,
      "CLI must exit 1 when failures exist without --allow-failures",
    );
    assert.ok(existsSync(path.join(outFail, "report.json")));
    assert.ok(existsSync(path.join(outFail, "report.md")));
    const failJson = JSON.parse(readFileSync(path.join(outFail, "report.json"), "utf8"));
    assert.equal(failJson.summary.passing, false);

    const parsed = JSON.parse(allowedResult.stdout);
    assert.equal(parsed.passing, false);
    assert.equal(parsed.moss.preservation_failed, 1);
    assert.ok(existsSync(path.join(outAllowed, "report.json")));
    assert.ok(existsSync(path.join(outAllowed, "report.md")));
  } finally {
    rmSync(tmpDir, { recursive: true, force: true });
  }
});
