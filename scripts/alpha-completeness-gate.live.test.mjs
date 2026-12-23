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

test("live headless Godot planted-fault proofs catch spatial and Moss faults", async (t) => {
  const tmpDir = mkdtempSync(path.join(os.tmpdir(), "alpha-gate-planted-"));
  try {
    const outCleanMoss = path.join(tmpDir, "clean-moss");
    const outPlantedMoss = path.join(tmpDir, "planted-moss");
    const outPlantedSpatial = path.join(tmpDir, "planted-spatial");

    const [cleanMoss, plantedMoss, plantedSpatial] = await Promise.all([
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
        plant: "moss_treepick_broken,moss_bubble_broken,moss_save_corrupt,hybrid_broken",
        project: DEFAULT_PROJECT,
        timeoutSec: 120,
      }),
      runGate({
        out: outPlantedSpatial,
        only: "spatial",
        plant:
          "spatial_prim_box,spatial_floating_prop,spatial_detached_rig,spatial_greybox_row,spatial_w1_leak",
        project: DEFAULT_PROJECT,
        timeoutSec: 180,
      }),
    ]);

    for (const { only, plant, probe_meta } of [cleanMoss, plantedMoss, plantedSpatial]) {
      t.diagnostic(`probe ms ${only}${plant ? " planted" : ""}: ${probe_meta[only].elapsed_ms}`);
    }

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
