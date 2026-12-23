import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { DEFAULT_PROJECT, runGate } from "./alpha-completeness-gate.mjs";

test("live headless Godot planted-fault proofs catch behavioral faults", async (t) => {
  const tmpDir = mkdtempSync(path.join(os.tmpdir(), "alpha-gate-behavioral-"));
  try {
    const plantedBehav = await runGate({
      out: path.join(tmpDir, "planted-behavioral"),
      only: "behavioral",
      plant: "behav_placebo_flash,behav_dead_mutation,behav_boss_stub,behav_boss_phase_clamp",
      project: DEFAULT_PROJECT,
      timeoutSec: 480,
    });
    const { elapsed_ms, part_elapsed_ms } = plantedBehav.probe_meta.behavioral;
    t.diagnostic(`probe ms behavioral planted: ${elapsed_ms} ${JSON.stringify(part_elapsed_ms)}`);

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
  } finally {
    rmSync(tmpDir, { recursive: true, force: true });
  }
});
