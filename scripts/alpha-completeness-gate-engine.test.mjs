import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { promisify } from "node:util";
import { DEFAULT_PROJECT, runGate } from "./alpha-completeness-gate.mjs";

const GATE_CLI = path.resolve(import.meta.dirname, "alpha-completeness-gate.mjs");
const execFileAsync = promisify(execFile);
const BEHAVIORAL_LIMIT_S = 600;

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
    for (const boss of bh.bosses)
      for (const phase of (boss.phase_diffs ?? []).filter((p) => p.opens_calmly))
        assert.ok(phase.threat_at_s <= 10, `a calm opening lasts at most 10 s: ${boss.id}`);
    for (const id of ["brindle", "waking", "mind"]) {
      const phases = bh.bosses.find((b) => b.id === id)?.phase_diffs ?? [];
      assert.equal(phases.length, 4, `every phase is played: ${id}`);
      for (const phase of phases)
        assert.equal(phase.active_delta, true, `a phase threatens in time: ${id} ${phase.phase}`);
    }
    for (const [id, stands, threats] of [
      ["planted_frozen_boss", false, 0],
      ["planted_unseen_boss", true, 1],
      ["planted_frozen_finale", false, 0],
      ["planted_unseen_opening", false, 1],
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

test("CLI exits non-zero on failure and exits 0 with --allow-failures", async () => {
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
