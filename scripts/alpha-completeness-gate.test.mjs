import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { promisify } from "node:util";
import {
  DEFAULT_PROJECT,
  parseArgs,
  renderMarkdown,
  runGate,
  scanMossReferences,
  summarizeReport,
} from "./alpha-completeness-gate.mjs";

const GATE_CLI = path.resolve(import.meta.dirname, "alpha-completeness-gate.mjs");
const execFileAsync = promisify(execFile);

test("parseArgs supports flags, defaults, and rejects invalid --only", () => {
  const d = parseArgs([]);
  assert.equal(d.only, "");
  assert.equal(d.allowFailures, false);
  assert.equal(d.json, false);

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
      primitive_fallbacks: [{ id: "camp", mesh_class: "BoxMesh" }],
      greybox_rows: [],
      empty_recipes: [{ row_id: "r1" }],
      floating_props: [{ prop: "PlantedFloatingProp" }],
      detached_rig_pieces: [],
      cross_world_leaks: [{ space: "park_pit" }],
      sites_issues: [{ map: "park_dam" }],
      world_fx_issues: [],
    },
    behavioral: {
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
      elite_affixes: [{ affix_id: "stamp", verdict: "dead_default_tier_gated" }],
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
      preservation_checks: {
        workshop_treepick_and_companion: { ok: true },
        moss_bubble_radio: { ok: true },
        legacy_save_deserialization: { ok: true },
      },
      reference_census: {
        total_references: 12,
        files_count: 4,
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
  assert.equal(summary.failures_by_section.moss, 0);
  assert.equal(summary.failure_count, 11);
  assert.equal(summary.behavioral.micro_mutations.verdicts.hud_flash_placebo, 1);
  assert.equal(summary.behavioral.micro_mutations.verdicts.dead_no_delta, 1);
  assert.equal(summary.behavioral.bosses.inherits_stub_boss, 1);
  assert.equal(summary.behavioral.bosses.phase_min_clamped, 1);
  assert.equal(summary.behavioral.wardens.with_objective_diamond, 1);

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

test("scanMossReferences enumerates and categorizes live Moss references in sketches/core-loop", () => {
  const census = scanMossReferences(DEFAULT_PROJECT);
  assert.ok(
    census.total_references > 50,
    `expected >50 Moss references, got ${census.total_references}`,
  );
  assert.ok(census.counts.runtime_mechanics > 0, "expected runtime_mechanics references");
  assert.ok(census.counts.ui_controls > 0, "expected ui_controls references");
  assert.ok(census.counts.lore_and_strings > 0, "expected lore_and_strings references");
  assert.ok(census.counts.work_orders_and_sets > 0, "expected work_orders_and_sets references");
  assert.ok(census.by_token.bay_gd > 0, "expected bay.gd reference");
  assert.ok(census.by_token.shop_gd > 0, "expected shop.gd reference");
  assert.ok(census.by_token.shop_counter > 0, "expected ShopCounter reference");
  assert.ok(census.by_token.talk_button > 0, "expected TalkButton reference");
  assert.ok(census.by_token.moss_scale > 0, "expected moss_scale reference");
  assert.ok(census.by_token.moss_jukebox > 0, "expected moss_jukebox reference");
  assert.ok(census.by_token.work_orders > 0, "expected work_orders reference");

  const tmpDir = mkdtempSync(path.join(os.tmpdir(), "alpha-gate-moss-scan-"));
  try {
    mkdirSync(path.join(tmpDir, "src/ui"), { recursive: true });
    writeFileSync(
      path.join(tmpDir, "src/ui/sample_shop.gd"),
      'const LABEL := "Moss Closed"\nconst SCALE := "moss_scale"\n',
      "utf8",
    );
    const fx = scanMossReferences(tmpDir);
    assert.equal(fx.by_token.moss_closed, 1);
    assert.equal(fx.counts.ui_controls, 2);
  } finally {
    rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("live headless Godot planted-fault proofs catch spatial, behavioral, and Moss faults", async () => {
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
        timeoutSec: 120,
      }),
      runGate({
        out: outPlantedMoss,
        only: "moss",
        plant: "moss_treepick_broken,moss_bubble_broken,moss_save_corrupt",
        project: DEFAULT_PROJECT,
        timeoutSec: 120,
      }),
      runGate({
        out: outPlantedSpatial,
        only: "spatial",
        plant:
          "spatial_prim_box,spatial_floating_prop,spatial_detached_rig,spatial_greybox_row,spatial_w1_leak",
        project: DEFAULT_PROJECT,
        timeoutSec: 120,
      }),
      runGate({
        out: outPlantedBehav,
        only: "behavioral",
        plant: "behav_placebo_flash,behav_dead_mutation,behav_boss_stub,behav_boss_phase_clamp",
        project: DEFAULT_PROJECT,
        timeoutSec: 200,
      }),
    ]);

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
    assert.equal(plantedMoss.sections.moss.preservation_checks.moss_bubble_radio.ok, false);
    assert.equal(
      plantedMoss.sections.moss.preservation_checks.legacy_save_deserialization.ok,
      false,
    );

    const sp = plantedSpatial.sections.spatial;
    assert.equal(sp.spaces_checked.length, 11);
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
      sp.greybox_rows.some((r) => r.planted === true && r.recipe === "greybox:bowl"),
      "spatial probe must catch planted greybox row",
    );
    assert.ok(
      sp.cross_world_leaks.some((l) => l.planted === true),
      "spatial probe must catch planted W1 cross-world leak",
    );

    const bh = plantedBehav.sections.behavioral;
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
    );
    assert.ok(
      plantedClamp &&
        plantedClamp.early_phase_clamp?.clamped_under_3s === true &&
        plantedClamp.verdict === "fail",
    );
  } finally {
    rmSync(tmpDir, { recursive: true, force: true });
  }
});

test("CLI exits non-zero on failure without --allow-failures and exits 0 with --allow-failures while writing receipts", async () => {
  const tmpDir = mkdtempSync(path.join(os.tmpdir(), "alpha-gate-cli-"));
  try {
    const outFail = path.join(tmpDir, "fail");
    const outAllowed = path.join(tmpDir, "allowed");
    const [failResult, allowedResult] = await Promise.all([
      execFileAsync(
        process.execPath,
        [GATE_CLI, "--only=moss", "--plant=moss_save_corrupt", "--out", outFail, "--json"],
        { encoding: "utf8", timeout: 120_000 },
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
          "--out",
          outAllowed,
          "--allow-failures",
          "--json",
        ],
        { encoding: "utf8", timeout: 120_000 },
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
