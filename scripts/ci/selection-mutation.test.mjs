import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  ALWAYS,
  CONTRACT_PACKS,
  buildIndex,
  canaries,
  plan,
  selectTests,
  shardLanePlan,
} from "../sketch-fast.mjs";
import { validateContractPacks } from "./contract-packs.mjs";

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

test("selection mutation proof: park data change triggers map-standard PATH_RULES", () => {
  const index = buildIndex(sketchDir);
  const parkSel = selectTests(index, ["src/world/parks/dam.gd"]);
  assert.ok(parkSel.picked.has("tests/park_fight_bowl_test.gd"));
  assert.ok(parkSel.picked.has("tests/park_rhythm_test.gd"));
});

const PACK_PROBES = [
  ["C1", "src/world/park/park_dam.json"],
  ["C2", "src/core/sim_clock.gd"],
  ["C3", "src/ui/hud.gd"],
  ["C4", "src/core/safe_store.gd"],
  ["C5", "src/presentation/audio.gd"],
  ["C6", "tools/test_batch_driver.gd"],
  ["C7", "formal/models/BrindleReel.tla"],
];

function assertShardUnionAndDisjointness(lanePlan, shardPlans) {
  const expectedParallel = new Set(lanePlan.parallel.map((row) => row.test));
  const expectedSolo = new Set(lanePlan.solo.map((row) => row.test));
  const seenParallel = new Set();
  const seenSolo = new Set();

  for (const shard of shardPlans) {
    let seenOptional = false;
    for (const row of shard.parallel) {
      if (row.required === true) {
        assert.equal(seenOptional, false, `required ${row.test} must precede optional rows`);
      } else if (row.tier > 0) {
        seenOptional = true;
      }
      assert.equal(seenParallel.has(row.test), false, `duplicate parallel test ${row.test}`);
      seenParallel.add(row.test);
    }
    for (const row of shard.solo) {
      assert.equal(seenSolo.has(row.test), false, `duplicate solo test ${row.test}`);
      seenSolo.add(row.test);
    }
  }

  assert.deepEqual([...seenParallel].sort(), [...expectedParallel].sort());
  assert.deepEqual([...seenSolo].sort(), [...expectedSolo].sort());
}

test("selection mutation proof: every C1-C7 domain path triggers its required contract pack and planted trigger removal is caught", () => {
  const index = buildIndex(sketchDir);

  for (const [packId, probePath] of PACK_PROBES) {
    const pack = CONTRACT_PACKS.find((entry) => entry.id === packId);
    assert.ok(pack, `missing pack ${packId}`);

    const selection = selectTests(index, [probePath]);
    assert.ok(
      selection.contractPacks.some((entry) => entry.id === packId),
      `${probePath} must trigger ${packId}`,
    );
    for (const testPath of pack.tests) {
      const picked = selection.picked.get(testPath);
      assert.ok(picked, `${packId} must pick ${testPath} on ${probePath}`);
      assert.equal(picked.tier, 0, `${packId} ${testPath} must be tier 0`);
      assert.equal(picked.required, true, `${packId} ${testPath} must be required: true`);
      assert.ok(
        picked.contractPacks?.includes(packId),
        `${packId} ${testPath} must record contractPacks`,
      );
    }

    const stripped = CONTRACT_PACKS.map((entry) =>
      entry.id === packId
        ? { ...entry, triggers: entry.triggers.filter((re) => !re.test(probePath)) }
        : entry,
    );
    const mutatedSel = selectTests(index, [probePath], { contractPacks: stripped });
    assert.equal(
      mutatedSel.contractPacks.some((entry) => entry.id === packId),
      false,
      `planted removal of ${packId} triggers must stop ${probePath} from matching ${packId}`,
    );
  }

  const unrelated = selectTests(index, ["src/unreferenced_hidden_module.gd"]);
  assert.deepEqual(unrelated.contractPacks, []);
});

test("selection mutation proof: planted required: false fails both validateContractPacks and tight-budget plan()", () => {
  const index = buildIndex(sketchDir);
  const probePath = "formal/models/BrindleReel.tla";
  const c7 = CONTRACT_PACKS.find((entry) => entry.id === "C7");

  const mutatedPacks = CONTRACT_PACKS.map((entry) =>
    entry.id === "C7" ? { ...entry, required: false } : entry,
  );
  const schemaErrors = validateContractPacks(mutatedPacks);
  assert.ok(
    schemaErrors.some((msg) => msg.includes("C7") && msg.includes("required")),
    `expected validateContractPacks to reject required: false, got ${schemaErrors.join("; ")}`,
  );

  const strictSel = selectTests(index, [probePath]);
  const strictPlan = plan({
    picked: strictSel.picked,
    timings: realTimings,
    budgetMs: 1,
    width: 4,
  });
  const strictKept = new Set([...strictPlan.parallel, ...strictPlan.solo].map((row) => row.test));
  for (const testPath of c7.tests) {
    assert.ok(strictKept.has(testPath), `required C7 test ${testPath} must survive budgetMs: 1`);
  }

  const weakenedSel = selectTests(index, [probePath], { contractPacks: mutatedPacks });
  const weakenedPlan = plan({
    picked: weakenedSel.picked,
    timings: realTimings,
    budgetMs: 1,
    width: 4,
  });
  const weakenedDeferred = new Set(weakenedPlan.deferred.map((row) => row.test));
  for (const testPath of c7.tests) {
    assert.ok(
      weakenedDeferred.has(testPath),
      `planted required: false must drop ${testPath} into deferred at budgetMs: 1`,
    );
  }
});

test("selection mutation proof: 100% of triggered C1-C7 packs survive 500x5s optional overflow at budget 120s and 1ms while required precedes optional", () => {
  const index = buildIndex(sketchDir);

  for (const [packId, probePath] of PACK_PROBES) {
    const pack = CONTRACT_PACKS.find((entry) => entry.id === packId);
    const selection = selectTests(index, [probePath]);
    const overflowPicked = new Map(selection.picked);
    const overflowTimings = { ...realTimings };

    for (let i = 0; i < 500; i++) {
      const fakeTest = `tests/synthetic_optional_${String(i).padStart(3, "0")}_test.gd`;
      overflowPicked.set(fakeTest, { tier: (i % 3) + 1, why: "synthetic overflow" });
      overflowTimings[fakeTest] = 5_000;
    }

    for (const budgetMs of [120_000, 1]) {
      const planned = plan({
        picked: overflowPicked,
        timings: overflowTimings,
        budgetMs,
        width: 4,
      });
      const keptSet = new Set([...planned.parallel, ...planned.solo].map((row) => row.test));
      const deferredSet = new Set(planned.deferred.map((row) => row.test));

      for (const testPath of pack.tests) {
        assert.ok(
          keptSet.has(testPath),
          `${packId} test ${testPath} must survive 500x5s overflow at budgetMs=${budgetMs}`,
        );
        assert.equal(
          deferredSet.has(testPath),
          false,
          `${packId} test ${testPath} must never defer at budgetMs=${budgetMs}`,
        );
      }

      assert.ok(
        planned.deferred.length > 0,
        `${packId}: excess 500x5s optional tests must defer at budgetMs=${budgetMs}`,
      );
      if (budgetMs === 1) {
        assert.ok(
          planned.deferred.length >= 500,
          `${packId}: all 500 synthetic optional tests must defer at budgetMs=1`,
        );
      }

      let seenNonRequired = false;
      for (const row of planned.parallel) {
        if (row.required === true) {
          assert.equal(
            seenNonRequired,
            false,
            `${packId}: required ${row.test} must run strictly before non-required rows`,
          );
        } else {
          seenNonRequired = true;
        }
      }
    }
  }
});

test("selection mutation proof: deterministic shard union and disjointness across N in {2, 4} including small required sets and planted shard faults", () => {
  const index = buildIndex(sketchDir);
  const allProbes = PACK_PROBES.map(([, file]) => file);
  const selection = selectTests(index, allProbes);
  const overflowPicked = new Map(selection.picked);
  const overflowTimings = { ...realTimings };
  for (let i = 0; i < 60; i++) {
    const fakeTest = `tests/shard_optional_${String(i).padStart(2, "0")}_test.gd`;
    overflowPicked.set(fakeTest, { tier: 1, why: "shard overflow" });
    overflowTimings[fakeTest] = 4_000;
  }

  for (const budgetMs of [120_000, 1]) {
    const lanePlan = plan({
      picked: overflowPicked,
      timings: overflowTimings,
      budgetMs,
      width: 4,
    });
    for (const total of [2, 4]) {
      const shardsA = Array.from({ length: total }, (_, idx) =>
        shardLanePlan(lanePlan, { index: idx + 1, total }, 4),
      );
      const shardsB = Array.from({ length: total }, (_, idx) =>
        shardLanePlan(lanePlan, { index: idx + 1, total }, 4),
      );
      assert.deepEqual(
        shardsA.map((s) => s.parallel.map((r) => r.test)),
        shardsB.map((s) => s.parallel.map((r) => r.test)),
      );
      assertShardUnionAndDisjointness(lanePlan, shardsA);

      assert.throws(
        () => assertShardUnionAndDisjointness(lanePlan, shardsA.slice(0, -1)),
        /Expected values to be strictly deep-equal/,
      );
      const dupShards = shardsA.map((s, idx) =>
        idx === 1 ? { ...s, parallel: [...s.parallel, shardsA[0].parallel[0]] } : s,
      );
      assert.throws(
        () => assertShardUnionAndDisjointness(lanePlan, dupShards),
        /duplicate parallel test/,
      );
    }
  }

  const tinyPicked = new Map([
    ["tests/damage_rule_test.gd", { tier: 0, required: true, why: "contract C7" }],
    ["tests/telegraph_slope_test.gd", { tier: 0, required: true, why: "contract C7" }],
  ]);
  const tinyPlan = plan({ picked: tinyPicked, timings: realTimings, budgetMs: 1, width: 4 });
  const tinyShards = Array.from({ length: 4 }, (_, idx) =>
    shardLanePlan(tinyPlan, { index: idx + 1, total: 4 }, 4),
  );
  assertShardUnionAndDisjointness(tinyPlan, tinyShards);
  assert.equal(tinyShards.filter((s) => s.parallel.length === 0).length, 2);
});
