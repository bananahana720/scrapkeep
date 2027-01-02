import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  MANIFEST_REL,
  ROWS,
  brokeRule,
  buildReceipt,
  cfgRules,
  checkDrift,
  coveredFiles,
  findJar,
  formatDriftReport,
  parseTlc,
  readModelSync,
  syncCommit,
  syncMovesWithoutFixtures,
  timedOut,
} from "./model-receipts.mjs";
import {
  listFormalConfigs,
  loadFormalConfigs,
  renderFormalConfigByName,
} from "./formal-configs.ts";
import { REPO_ROOT } from "../lib/cli.ts";
import { gitLines, gitOptional, gitRun } from "../lib/git.ts";
import { receiptRow } from "../world1-bands.mjs";

const HEAD = "3adc2fd0e8563b13c87f921b2ae85763467fec03";
const FORMAL = new URL("../../sketches/core-loop/formal/", import.meta.url);
const cfg = (name) => cfgRules(renderFormalConfigByName(name));

const fmtCount = (n) => n.toLocaleString("en-US");

function tlcClean(generated, distinct, spec = "RunFlow") {
  return [
    "TLC2 Version 2.19 of 08 August 2024 (rev: 5a47802)",
    `Parsing file <tmp>/${spec}.tla`,
    `Semantic processing of module ${spec}`,
    `Progress(27) at 2026-11-17 05:40:46: ${fmtCount(generated)} states generated, ${fmtCount(distinct)} distinct states found, 0 states left on queue.`,
    "Model checking completed. No error has been found.",
    `${generated} states generated, ${distinct} distinct states found, 0 states left on queue.`,
    "Finished in 00s at (2026-11-17 05:40:46)",
    "",
  ].join("\n");
}

function tlcInvariant(rule, generated = 123, distinct = 72, spec = "RunFlow") {
  return [
    "TLC2 Version 2.19 of 08 August 2024 (rev: 5a47802)",
    `Parsing file <tmp>/${spec}.tla`,
    `Semantic processing of module ${spec}`,
    `Error: Invariant ${rule} is violated.`,
    "Error: The behavior up to this point is:",
    "State 1: <Initial predicate>",
    `State 2: <Step line 10, col 3 to line 12, col 20 of module ${spec}>`,
    `${generated} states generated, ${distinct} distinct states found, 38 states left on queue.`,
    "Finished in 00s at (2026-11-17 05:40:48)",
    "",
  ].join("\n");
}

function tlcTemporal(generated = 4105, distinct = 1444, spec = "RunFlow") {
  return [
    "TLC2 Version 2.19 of 08 August 2024 (rev: 5a47802)",
    `Parsing file <tmp>/${spec}.tla`,
    `Semantic processing of module ${spec}`,
    `Progress(27) at 2026-11-17 05:40:47: ${fmtCount(generated)} states generated, ${fmtCount(distinct)} distinct states found, 0 states left on queue.`,
    "Error: Temporal properties were violated.",
    "",
    "Error: The following behavior constitutes a counter-example:",
    "",
    "State 1: <Initial predicate>",
    "State 2: Stuttering",
    `${generated} states generated, ${distinct} distinct states found, 0 states left on queue.`,
    "Finished in 00s at (2026-11-17 05:40:47)",
    "",
  ].join("\n");
}

function tlcError(line) {
  return [
    "TLC2 Version 2.19 of 08 August 2024 (rev: 5a47802)",
    line,
    "Usage: java tlc2.TLC [-option] inputfile",
    "",
  ].join("\n");
}

function syntheticClean(entry, spec) {
  const mod = spec.replace(/\.tla$/, "");
  return parseTlc(tlcClean(entry.minStates * 3, entry.minStates, mod));
}

function syntheticPlant(plant, rules, spec) {
  const mod = spec.replace(/\.tla$/, "");
  if (rules.properties.includes(plant.rule)) return parseTlc(tlcTemporal(4105, 1444, mod));
  assert.ok(rules.invariants.includes(plant.rule), `${plant.cfg} checks ${plant.rule}`);
  return parseTlc(tlcInvariant(plant.rule, 123, 72, mod));
}

const out = {
  clean: parseTlc(tlcClean(4137, 1444, "RunFlow")),
  vanish: parseTlc(tlcTemporal(4105, 1444, "RunFlow")),
  endguard: parseTlc(tlcInvariant("EndsOnce", 123, 72, "RunFlow")),
  rewardsClean: parseTlc(tlcClean(294957, 98319, "Rewards")),
  rewardsTwo: parseTlc(tlcClean(24027798, 8009266, "Rewards")),
  ledger: parseTlc(tlcInvariant("AtMostOnce", 240, 120, "Rewards")),
  midsave: parseTlc(tlcInvariant("NeverLost", 210, 95, "Rewards")),
  hazardClean: parseTlc(tlcClean(137943, 45981, "HazardCycle")),
  hitAnywhere: parseTlc(tlcInvariant("BallOnlyWhereTold", 180, 90, "HazardCycle")),
};

test("a finished clean run is clean, with the final state counts", () => {
  assert.deepEqual(out.clean, {
    outcome: "clean",
    rules: [],
    temporal: false,
    deadlock: false,
    generated: 4137,
    distinct: 1444,
    error: null,
  });
  assert.equal(out.rewardsClean.outcome, "clean");
  assert.ok(out.rewardsClean.distinct > 0);
  const commaCounts = parseTlc(
    "Model checking completed. No error has been found.\n12,345 states generated, 6,789 distinct states found, 0 states left on queue.\n",
  );
  assert.equal(commaCounts.outcome, "clean");
  assert.equal(commaCounts.generated, 12345);
  assert.equal(commaCounts.distinct, 6789);
});

test("a violated invariant is named and a temporal break is flagged", () => {
  assert.equal(out.endguard.outcome, "violated");
  assert.deepEqual(out.endguard.rules, ["EndsOnce"]);
  assert.equal(out.endguard.distinct, 72);
  assert.equal(out.vanish.outcome, "violated");
  assert.equal(out.vanish.temporal, true);
  assert.deepEqual(out.vanish.rules, []);
  assert.equal(out.vanish.distinct, 1444);
  assert.deepEqual(out.ledger.rules, ["AtMostOnce"]);
  assert.deepEqual(out.midsave.rules, ["NeverLost"]);
  const dead = parseTlc(
    "Error: Deadlock reached.\n10 states generated, 5 distinct states found, 2 states left on queue.",
  );
  assert.equal(dead.outcome, "violated");
  assert.equal(dead.deadlock, true);
});

test("a TLC that refused its options, a run cut short and no output are errors, never clean", () => {
  const bad = parseTlc(tlcError("Error: Error: unrecognized option: -noGenerateSpecTE"));
  assert.equal(bad.outcome, "error");
  assert.match(bad.error, /unrecognized option/);
  const parseErr = parseTlc(tlcError("Parse Error: unexpected token at line 1"));
  assert.equal(parseErr.outcome, "error");
  assert.match(parseErr.error, /Parse Error/);
  const semErr = parseTlc(tlcError("Semantic errors: *** Errors: 1"));
  assert.equal(semErr.outcome, "error");
  assert.match(semErr.error, /Semantic errors/);
  const starErr = parseTlc(tlcError("*** Errors: 2"));
  assert.equal(starErr.outcome, "error");
  assert.match(starErr.error, /\*\*\* Errors/);
  const clean = tlcClean(4137, 1444, "RunFlow");
  assert.equal(
    parseTlc(clean.slice(0, clean.indexOf("Model checking completed"))).outcome,
    "error",
  );
  assert.equal(parseTlc("").outcome, "error");
});

test("a plant counts as caught only on the rule it names", () => {
  assert.equal(brokeRule(out.vanish, cfg("broken-vanish.cfg"), "WardenGoneOpens"), true);
  assert.equal(brokeRule(out.endguard, cfg("broken-endguard.cfg"), "EndsOnce"), true);
  assert.equal(brokeRule(out.ledger, cfg("rewards-broken-ledger.cfg"), "AtMostOnce"), true);
  assert.equal(brokeRule(out.midsave, cfg("rewards-broken-midsave.cfg"), "NeverLost"), true);
  assert.equal(
    brokeRule(out.hitAnywhere, cfg("hazard-broken-hitanywhere.cfg"), "BallOnlyWhereTold"),
    true,
  );
  assert.equal(brokeRule(out.ledger, cfg("rewards-broken-midsave.cfg"), "NeverLost"), false);
  assert.equal(brokeRule(out.vanish, cfg("broken-endguard.cfg"), "EndsOnce"), false);
  assert.equal(brokeRule(out.clean, cfg("broken-vanish.cfg"), "WardenGoneOpens"), false);
  assert.equal(brokeRule(timedOut(30), cfg("broken-endguard.cfg"), "EndsOnce"), false);
  assert.equal(
    brokeRule(
      parseTlc(tlcError("Error: Error: unrecognized option: -noGenerateSpecTE")),
      cfg("broken-endguard.cfg"),
      "EndsOnce",
    ),
    false,
  );
});

test("every config the producer runs exists and checks the rule it is read for", () => {
  for (const row of Object.values(ROWS)) {
    for (const r of row.real) assert.ok(cfg(r.cfg).invariants.length > 0, r.cfg);
    for (const p of row.plants) {
      const r = cfg(p.cfg);
      assert.ok([...r.invariants, ...r.properties].includes(p.rule), `${p.cfg} checks ${p.rule}`);
    }
  }
});

test("each model's coverage page names a sync commit", () => {
  for (const [id, row] of Object.entries(ROWS))
    assert.match(readModelSync(REPO_ROOT, id, row).sync ?? "", /^[0-9a-f]{7,40}$/);
  assert.equal(
    syncCommit("text\n\n`bbd157f44` (branch w43/x; before it, `3adc2fd0e`)\n"),
    "bbd157f44",
  );
  assert.equal(syncCommit("Sync commit: 04a7311c4\n"), "04a7311c4");
  assert.equal(syncCommit("no commit here"), null);
});

const flow = ROWS["run-always-ends"];
const plantsOf = (vanish, endguard) => [
  { ...flow.plants[0], rules: cfg(flow.plants[0].cfg), parsed: vanish },
  { ...flow.plants[1], rules: cfg(flow.plants[1].cfg), parsed: endguard },
];
const synced = { sync: "bbd157f44", files: [] };
const row = {
  id: "run-always-ends",
  plant: "the model without the vanished-Warden fallback must show a run that never ends",
  producer: "x",
};
const receipt = (real, plants, drift = synced) =>
  buildReceipt({ head: HEAD, real: [{ ...flow.real[0], parsed: real }], plants, drift });

test("the code's config clean and both plants caught: a passing receipt the done table accepts", () => {
  const r = receipt(out.clean, plantsOf(out.vanish, out.endguard));
  assert.equal(r.pass, true);
  assert.equal(r.plant_caught, true);
  assert.equal(
    r.measured,
    "today-store: no break in 1,444 distinct states; plants: broken-vanish broke WardenGoneOpens in 1,444 states; broken-endguard broke EndsOnce in 72 states",
  );
  assert.deepEqual(receiptRow(row, r, HEAD), { measured: r.measured, pass: true });
});

test("a break on the code's config fails the receipt and names the rule", () => {
  const r = receipt(out.endguard, plantsOf(out.vanish, out.endguard));
  assert.equal(r.pass, false);
  assert.equal(r.plant_caught, true);
  assert.match(r.measured, /^today-store: broke EndsOnce/);
});

test("a plant that shows no break, or breaks another rule, is not caught, so the done table voids the receipt", () => {
  const r = receipt(out.clean, plantsOf(out.vanish, out.clean));
  assert.equal(r.plant_caught, false);
  assert.equal(r.pass, false);
  assert.match(r.measured, /broken-endguard did not break EndsOnce \(no break\)/);
  assert.match(receiptRow(row, r, HEAD).measured, /^void, the planted fault was not shown caught/);
  assert.equal(receipt(out.clean, plantsOf(out.endguard, out.endguard)).plant_caught, false);
});

test("a covered file changed since the sync commit fails the receipt until the model is synced", () => {
  const r = receipt(out.clean, plantsOf(out.vanish, out.endguard), {
    sync: "bbd157f44",
    files: ["sketches/core-loop/src/core/flow.gd"],
  });
  assert.equal(r.pass, false);
  assert.equal(r.plant_caught, true);
  assert.match(
    r.measured,
    /^model not synced: sketches\/core-loop\/src\/core\/flow\.gd changed since bbd157f44; /,
  );
  assert.equal(
    receipt(out.clean, plantsOf(out.vanish, out.endguard), { sync: null, files: [] }).pass,
    false,
  );
});

test("a receipt for another head is stale", () => {
  const r = receipt(out.clean, plantsOf(out.vanish, out.endguard));
  assert.equal(receiptRow(row, r, "ffffffffffffffffffff").noData, true);
});

test("a run stopped by the timeout is a miss that says it did not finish", () => {
  const r = receipt(timedOut(30), plantsOf(out.vanish, out.endguard));
  assert.equal(r.pass, false);
  assert.match(r.measured, /^today-store: stopped: did not finish in 30 min/);
  assert.equal(receipt(out.clean, plantsOf(timedOut(30), out.endguard)).plant_caught, false);
});

test("the covered files are every source file the coverage page cites", () => {
  assert.deepEqual(
    coveredFiles(
      "`sketches/core-loop/src/core/flow.gd:12` and sketches/core-loop/src/build/build.gd, again `sketches/core-loop/src/core/flow.gd`",
    ),
    ["sketches/core-loop/src/build/build.gd", "sketches/core-loop/src/core/flow.gd"],
  );
  const page = (id) => readModelSync(REPO_ROOT, id).files;
  for (const f of [
    "core/flow.gd",
    "core/run_state.gd",
    "build/build.gd",
    "game.gd",
    "presentation/launch_take.gd",
    "ui/pause_menu.gd",
    "ui/screens.gd",
  ]) {
    assert.ok(page("run-always-ends").includes(`sketches/core-loop/src/${f}`), f);
  }
  for (const f of [
    "core/flow.gd",
    "core/run_state.gd",
    "game.gd",
    "core/profile.gd",
    "core/safe_store.gd",
    "core/run_store.gd",
    "core/progress.gd",
  ]) {
    assert.ok(page("rewards-banked-once").includes(`sketches/core-loop/src/${f}`), f);
  }
});

test("the rewards receipt checks the old-key route and two games, fails on a break in either, and names what it cannot see", () => {
  const rw = ROWS["rewards-banked-once"];
  assert.deepEqual(
    rw.real.map((r) => r.cfg),
    ["rewards-today-one.cfg", "rewards-today-two-once.cfg", "rewards-today-two-lost.cfg"],
  );
  assert.equal(cfg("rewards-today-one.cfg").invariants.includes("NeverLost"), true);
  assert.equal(cfg("rewards-today-two-lost.cfg").invariants.includes("NeverLost"), true);
  assert.equal(cfg("rewards-today-two-once.cfg").invariants.includes("AtMostOnce"), true);
  assert.deepEqual(
    rw.plants.map((p) => [p.cfg, p.rule]),
    [
      ["rewards-broken-ledger.cfg", "AtMostOnce"],
      ["rewards-broken-midsave.cfg", "NeverLost"],
      ["rewards-broken-legacyrun.cfg", "NeverLost"],
      ["rewards-broken-stale.cfg", "AtMostOnce"],
      ["rewards-broken-nolock.cfg", "AtMostOnce"],
    ],
  );
  const caughtBy = { AtMostOnce: out.ledger, NeverLost: out.midsave };
  const plants = rw.plants.map((p) => ({ ...p, rules: cfg(p.cfg), parsed: caughtBy[p.rule] }));
  const real = (second) => [
    { ...rw.real[0], parsed: out.rewardsClean },
    { ...rw.real[1], parsed: second },
    { ...rw.real[2], parsed: { ...out.rewardsTwo, distinct: rw.real[2].minStates } },
  ];
  const r = buildReceipt({
    head: HEAD,
    real: real(out.ledger),
    plants,
    drift: synced,
    gaps: rw.gaps,
  });
  assert.equal(r.pass, false);
  assert.equal(r.plant_caught, true);
  assert.match(
    r.measured,
    /two games on one profile paying once \(finding R-2\), rewards-today-two-once: broke AtMostOnce/,
  );
  const held = buildReceipt({
    head: HEAD,
    real: real(out.rewardsTwo),
    plants,
    drift: synced,
    gaps: rw.gaps,
  });
  assert.equal(held.pass, true);
  assert.match(held.measured, /older build's run file \(W1-117\), rewards-today-one: no break/);
  assert.match(
    held.measured,
    /finding R-2\), rewards-today-two-once: no break in 8,009,266 distinct states/,
  );
  assert.match(held.measured, /not checked: the profile's save lock is taken as perfect/);
  assert.doesNotMatch(
    held.measured,
    /not modelled \(the model holds the old and new reward keys as one flag\)/,
  );
  assert.match(held.measured, /finding R-1\) stays unpaid: .* card W1-121/);
});

test("a code config with fewer distinct states than its pin is a miss, and every code config carries a pin", () => {
  for (const specRow of Object.values(ROWS))
    for (const r of specRow.real)
      assert.ok(Number.isInteger(r.minStates) && r.minStates > 0, r.cfg);
  const rw = ROWS["rewards-banked-once"];
  const plants = rw.plants.map((p) => ({
    ...p,
    rules: cfg(p.cfg),
    parsed: p.rule === "AtMostOnce" ? out.ledger : out.midsave,
  }));
  const real = (one) => [
    { ...rw.real[0], parsed: one },
    { ...rw.real[1], parsed: out.rewardsTwo },
    { ...rw.real[2], parsed: { ...out.rewardsTwo, distinct: rw.real[2].minStates } },
  ];
  assert.equal(
    buildReceipt({ head: HEAD, real: real(out.rewardsClean), plants, drift: synced, gaps: rw.gaps })
      .pass,
    true,
  );
  const shrunk = buildReceipt({
    head: HEAD,
    real: real({ ...out.rewardsClean, distinct: rw.real[0].minStates - 1 }),
    plants,
    drift: synced,
    gaps: rw.gaps,
  });
  assert.equal(shrunk.pass, false);
  assert.match(
    shrunk.measured,
    /rewards-today-one: no break in 98,318 distinct states \(fewer than the 98,319 pinned\)/,
  );
  assert.equal(out.clean.distinct, ROWS["run-always-ends"].real[0].minStates);
  assert.equal(out.rewardsClean.distinct, rw.real[0].minStates);
  assert.equal(out.rewardsTwo.distinct, rw.real[1].minStates);
  assert.equal(out.hazardClean.outcome, "clean");
  assert.equal(out.hazardClean.distinct, ROWS["hazards-hit-everyone"].real[0].minStates);
});

test("the hazards row's pin and plants hold under synthetic TLC runs, and its page covers the code it models", () => {
  const { row: hzRow, held } = checkRow("hazards-hit-everyone", {
    rules: [
      "BallOnlyWhereTold",
      "EnemyStruck",
      "RollingNeverSought",
      "StalledSought",
      "TellBeforeStrike",
    ],
    files: [
      "combat/silt_boil.gd",
      "world/events/hazard_hits.gd",
      "world/events/natural.gd",
      "world/events/storm_seek.gd",
    ],
  });
  assert.equal(hzRow.plants.length, 6);
  assert.match(held.measured, /hazard-today: no break in 45,981 distinct states/);
  assert.match(held.measured, /hazard-broken-hitanywhere broke BallOnlyWhereTold/);
});

test("the flood row's pins and plants match synthetic TLC output", () => {
  const { row: fl, held } = checkRow("flood-never-held", {
    rules: [
      "FullWaterFreesItsSlot",
      "FullWaterNeverHeld",
      "HoldEnds",
      "NeverEndsUnderBall",
      "NeverRisesUnderBall",
      "WithinCap",
    ],
    files: ["world/event_director.gd"],
  });
  assert.equal(fl.real.length, 3);
  assert.equal(fl.plants.length, 9);
  assert.match(held.measured, /flood-today-timed: no break in 31,616 distinct states/);
  assert.match(held.measured, /flood-today-noclock: no break in 1,792 distinct states/);
  assert.match(held.measured, /flood-today-longfill: no break in 63,392 distinct states/);
  assert.match(held.measured, /flood-broken-nohold broke HoldEnds/);
  assert.match(held.measured, /flood-broken-endstop-hold broke HoldEnds/);
});

test("the destructibles row's pin and plants match synthetic TLC output, and its page covers the code it models", () => {
  const { row: ds, held } = checkRow("destructibles-safe", {
    rules: [
      "NoColliderAfterShatter",
      "NoLineOnRubble",
      "PaysOnce",
      "RetryNoFarm",
      "TierCapNeverStacks",
    ],
    files: [
      "world/destructibles.gd",
      "world/world.gd",
      "movement/player_ball.gd",
      "core/flow.gd",
      "core/run_state.gd",
      "build/build.gd",
      "build/scrap_field.gd",
    ],
  });
  assert.deepEqual(ds.plants.map((p) => p.rule).sort(), [
    "NoColliderAfterShatter",
    "NoLineOnRubble",
    "NoLineOnRubble",
    "NoLineOnRubble",
    "PaysOnce",
    "PaysOnce",
    "RetryNoFarm",
    "RetryNoFarm",
    "TierCapNeverStacks",
  ]);
  assert.match(held.measured, /destructibles-today: no break in 83,322 distinct states/);
});

test("the flood row checks the step past the live time and no longer names PF-2 as a gap", () => {
  const fl = ROWS["flood-never-held"];
  assert.ok(
    fl.plants.some((p) => p.cfg === "flood-broken-endstop.cfg" && p.rule === "FullWaterNeverHeld"),
  );
  assert.ok(
    fl.plants.some((p) => p.cfg === "flood-broken-endstop-hold.cfg" && p.rule === "HoldEnds"),
  );
  assert.ok(cfg("flood-today-longfill.cfg").properties.includes("HoldEnds"));
  assert.ok(fl.gaps.every((g) => !/PF-2/.test(g)));
});

function checkRow(id, { rules, files }) {
  const specRow = ROWS[id];
  const real = specRow.real.map((r) => {
    const parsed = syntheticClean(r, specRow.spec);
    assert.equal(parsed.outcome, "clean", r.cfg);
    assert.equal(parsed.distinct, r.minStates, r.cfg);
    return { ...r, parsed };
  });
  assert.deepEqual([...new Set(specRow.plants.map((p) => p.rule))].sort(), rules);
  const unrelated = parseTlc(tlcInvariant("UnrelatedRule", 10, 5));
  const temporalViolation = parseTlc(tlcTemporal());
  const plants = specRow.plants.map((p) => {
    const pRules = cfg(p.cfg);
    const parsed = syntheticPlant(p, pRules, specRow.spec);
    assert.equal(brokeRule(parsed, pRules, p.rule), true, `${p.cfg} breaks ${p.rule}`);
    assert.equal(brokeRule(real[0].parsed, pRules, p.rule), false, `${p.cfg} clean`);
    assert.equal(brokeRule(unrelated, pRules, p.rule), false, `${p.cfg} wrong rule`);
    assert.equal(brokeRule(timedOut(30), pRules, p.rule), false, `${p.cfg} timeout`);
    if (pRules.properties.includes(p.rule)) {
      assert.equal(
        brokeRule(parseTlc(tlcInvariant(p.rule)), pRules, p.rule),
        false,
        `${p.cfg} invariant does not satisfy property`,
      );
    } else {
      assert.equal(
        brokeRule(temporalViolation, pRules, p.rule),
        false,
        `${p.cfg} temporal does not satisfy invariant`,
      );
    }
    return { ...p, rules: pRules, parsed };
  });
  const held = buildReceipt({ head: HEAD, real, plants, drift: synced, gaps: specRow.gaps });
  assert.equal(held.pass, true);
  assert.equal(held.plant_caught, true);
  const shrunk = buildReceipt({
    head: HEAD,
    real: [
      { ...real[0], parsed: { ...real[0].parsed, distinct: real[0].minStates - 1 } },
      ...real.slice(1),
    ],
    plants,
    drift: synced,
    gaps: specRow.gaps,
  });
  assert.equal(shrunk.pass, false);
  const broken = buildReceipt({
    head: HEAD,
    real: [{ ...real[0], parsed: plants[0].parsed }, ...real.slice(1)],
    plants,
    drift: synced,
    gaps: specRow.gaps,
  });
  assert.equal(broken.pass, false);
  const covered = readModelSync(REPO_ROOT, id).files;
  for (const f of files) assert.ok(covered.includes(`sketches/core-loop/src/${f}`), f);
  return { row: specRow, held };
}

test("the yard lock row runs the full played game and the storeless flow now that P7 closed YL-1 and YL-2", () => {
  const { row: ylRow, held } = checkRow("yard-lock-safe", {
    rules: [
      "LockAlwaysOpens",
      "NoLockInWardenFight",
      "OvertimeOnlyAfterWin",
      "StartCardOnce",
      "WallOnlyWhileLocked",
      "YardPaysOnce",
    ],
    files: [
      "world/stage_locks.gd",
      "world/overtime.gd",
      "world/lock_rows.gd",
      "core/flow.gd",
      "core/beacon.gd",
      "game.gd",
      "world/world.gd",
      "movement/player_ball.gd",
      "movement/rigid_ball.gd",
      "combat/weapons.gd",
    ],
  });
  assert.deepEqual(
    ylRow.real.map((r) => r.cfg),
    ["yardlock-today.cfg", "yardlock-today-nostore.cfg"],
  );
  for (const r of ylRow.real)
    assert.ok(cfg(r.cfg).properties.includes("LockAlwaysOpens"), `${r.cfg} checks LockAlwaysOpens`);
  assert.ok(cfg("yardlock-today-nostore.cfg").invariants.includes("NoLockInWardenFight"));
  assert.ok(ylRow.plants.some((p) => p.cfg === "yardlock-broken-lockedyields.cfg"));
  assert.ok(ylRow.plants.some((p) => p.cfg === "yardlock-broken-deadspends.cfg"));
  assert.ok(ylRow.gaps.every((g) => !/YL-1|YL-2/.test(g)));
  assert.equal(parseTlc(tlcClean(439023, 146341, "YardLock")).outcome, "clean");
  assert.match(held.measured, /yardlock-today: no break in 146,341 distinct states/);
  assert.match(held.measured, /yardlock-broken-lockedyields broke NoLockInWardenFight/);
  assert.match(held.measured, /yardlock-broken-maxs broke LockAlwaysOpens/);
});

test("the earned save row runs the two-refusal and sustained-refusal tables now that P9 closed ES-2 and ES-3", () => {
  const { row: esRow, held } = checkRow("earned-save-safe", {
    rules: ["SaveOnce"],
    files: ["core/flow.gd", "core/run_state.gd", "core/run_store.gd", "core/safe_store.gd"],
  });
  assert.deepEqual(
    esRow.real.map((r) => r.cfg),
    [
      "earnedsave-today.cfg",
      "earnedsave-today-inprocess.cfg",
      "earnedsave-today-clearfail.cfg",
      "earnedsave-today-sustained.cfg",
    ],
  );
  assert.ok(esRow.plants.some((p) => p.cfg === "earnedsave-broken-spendowed.cfg"));
  assert.ok(esRow.plants.some((p) => p.cfg === "earnedsave-broken-clearflush.cfg"));
  assert.ok(esRow.plants.some((p) => p.cfg === "earnedsave-broken-newrunflush.cfg"));
  assert.ok(esRow.gaps.every((g) => !/ES-2|ES-3/.test(g)));
  assert.ok(esRow.gaps.some((g) => /crash/.test(g)) && esRow.gaps.some((g) => /allfail/.test(g)));
  const clearFlushCfg = renderFormalConfigByName("earnedsave-broken-clearflush.cfg");
  assert.match(clearFlushCfg, /^\s*ClearFlushes = FALSE$/m);
  assert.match(clearFlushCfg, /^\s*MaxFails = 2$/m);
  assert.match(clearFlushCfg, /^\s*ExitLands = TRUE$/m);
  assert.match(clearFlushCfg, /^\s*Quits = TRUE$/m);
  const newRunFlushCfg = renderFormalConfigByName("earnedsave-broken-newrunflush.cfg");
  assert.match(newRunFlushCfg, /^\s*NewRunFlushes = FALSE$/m);
  assert.match(newRunFlushCfg, /^\s*MaxFails = 2$/m);
  assert.match(newRunFlushCfg, /^\s*Quits = FALSE$/m);
  assert.match(held.measured, /earnedsave-today: no break in 3,014 distinct states/);
  assert.match(held.measured, /earnedsave-today-inprocess: no break in 3,361 distinct states/);
  assert.match(held.measured, /earnedsave-today-clearfail: no break in 6,407 distinct states/);
  assert.match(held.measured, /earnedsave-today-sustained: no break in 11,102 distinct states/);
  assert.match(held.measured, /earnedsave-broken-clearflush broke SaveOnce/);
  assert.match(held.measured, /earnedsave-broken-newrunflush broke SaveOnce/);
});

test("the deferred effects row holds on the code and every plant breaks its rule", () => {
  const { row: defRow, held } = checkRow("deferred-effects-safe", {
    rules: ["NoEchoAcrossAttempt", "ProcDepthOne", "ShotBitsCap"],
    files: [
      "combat/combat.gd",
      "combat/bolts.gd",
      "combat/effects.gd",
      "core/flow.gd",
      "build/shot_bits.gd",
    ],
  });
  assert.equal(defRow.plants.length, 24);
  assert.match(held.measured, /deferred-today: no break in 9,955,877 distinct states/);
  assert.match(held.measured, /deferred-broken-ungated broke NoEchoAcrossAttempt/);
  assert.match(held.measured, /deferred-broken-nestproc broke ProcDepthOne/);
});

test("the brindle presses row pins 635 states and every plant breaks its rule", () => {
  const { row: brRow, held } = checkRow("brindle-presses", {
    rules: ["CuedPromiseKept", "NoLongReelGap", "NoTransitionCommit", "TellFloor"],
    files: ["boss/boss.gd", "boss/boss_rules.gd"],
  });
  assert.equal(brRow.plants.length, 5);
  assert.match(held.measured, /brindlereel-today: no break in 635 distinct states/);
  assert.match(held.measured, /brindlereel-broken-stop broke NoLongReelGap/);
  assert.match(held.measured, /brindlereel-broken-dropcue broke CuedPromiseKept/);
});

test("the economy transaction row holds on synthetic TLC and every planted mutant breaks its rule", () => {
  const { row: econRow, held } = checkRow("economy-transaction-safe", {
    rules: [
      "ContractAtMostOnce",
      "EntranceDocRoundTrip",
      "NoInfiniteArbitrage",
      "NonNegativeBalances",
      "RewindRestoresContracts",
      "RewindRestoresRng",
    ],
    files: ["build/fabricators.gd", "build/shop.gd", "core/run_state.gd", "world/trade_pockets.gd"],
  });
  assert.equal(econRow.plants.length, 6);
  assert.match(held.measured, /economy-today: no break in 2,154,670 distinct states/);
  assert.match(held.measured, /economy-broken-contract-rewind broke RewindRestoresContracts/);
  assert.match(held.measured, /economy-broken-rng-rewind broke RewindRestoresRng/);
});

test("the sound arbiter row's pin and plants match synthetic TLC output, and its page covers the code it models", () => {
  const { row: sa, held } = checkRow("sound-arbiter-safe", {
    rules: [
      "BossMusicInArena",
      "DeathClearsUltFlight",
      "DeckObeysArbiter",
      "NoStaleShot",
      "NoStaleTrim",
      "OneMelodyNoClash",
      "UltimateRestoresChampion",
      "WardenOwnsFightMusic",
    ],
    files: [
      "presentation/music_arbiter.gd",
      "presentation/melody_lease.gd",
      "presentation/deck_moves.gd",
      "presentation/audio.gd",
      "presentation/ace_sequencer.gd",
    ],
  });
  assert.deepEqual(sa.plants.map((p) => p.rule).sort(), [
    "BossMusicInArena",
    "DeathClearsUltFlight",
    "DeckObeysArbiter",
    "NoStaleShot",
    "NoStaleTrim",
    "OneMelodyNoClash",
    "UltimateRestoresChampion",
    "WardenOwnsFightMusic",
  ]);
  assert.match(held.measured, /sound-today: no break in 4,890 distinct states/);
});

test("the weapon cadence row covers all six pilots, pins 12,415 states, and wires all 16 plants", () => {
  const { row: wc, held } = checkRow("weapon-cadence-safe", {
    rules: [
      "BoundedReadyAfterInterrupt",
      "NoShotOutsidePlay",
      "OneVolleyPerPress",
      "RefundNeverExceedsSpend",
      "RestAfterBoundary",
      "WindowPaysAtMostOnce",
    ],
    files: ["combat/combat.gd", "combat/weapon_driver.gd"],
  });
  assert.deepEqual(
    wc.real.map((r) => [r.cfg, r.minStates]),
    [["weaponcadence-today.cfg", 12415]],
  );
  assert.equal(wc.plants.length, 16);
  for (const name of [
    "weaponcadence-broken-double-snap.cfg",
    "weaponcadence-broken-detline-double.cfg",
    "weaponcadence-broken-snap-hold-lock.cfg",
    "weaponcadence-broken-beats-hold-repeat.cfg",
    "weaponcadence-broken-beats-skip.cfg",
    "weaponcadence-broken-lock-stuck.cfg",
  ])
    assert.ok(
      wc.plants.some((p) => p.cfg === name),
      name,
    );
  assert.ok(wc.gaps.every((g) => !/phase E2 modes/.test(g)));
  assert.match(held.measured, /weaponcadence-today: no break in 12,415 distinct states/);
  const covered = readModelSync(REPO_ROOT, "weapon-cadence-safe", wc).files;
  assert.deepEqual(covered, [
    "sketches/core-loop/src/combat/combat.gd",
    "sketches/core-loop/src/combat/weapon_driver.gd",
  ]);
});

test("findJar resolves XDG_DATA_HOME/tlc/tla2tools-1.7.4.jar instead of retired astack path", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-tlc-"));
  const prevXdg = process.env.XDG_DATA_HOME;
  const prevTla = process.env.TLA2TOOLS;
  try {
    delete process.env.TLA2TOOLS;
    process.env.XDG_DATA_HOME = tmp;
    const expected = path.join(tmp, "tlc/tla2tools-1.7.4.jar");
    mkdirSync(path.dirname(expected), { recursive: true });
    writeFileSync(expected, "");
    assert.equal(findJar(), expected);
    const retired = path.join(tmp, "astack/tlc/tla2tools-1.7.4.jar");
    rmSync(expected);
    mkdirSync(path.dirname(retired), { recursive: true });
    writeFileSync(retired, "");
    assert.equal(findJar(), null);
  } finally {
    if (prevXdg === undefined) delete process.env.XDG_DATA_HOME;
    else process.env.XDG_DATA_HOME = prevXdg;
    if (prevTla === undefined) delete process.env.TLA2TOOLS;
    else process.env.TLA2TOOLS = prevTla;
    rmSync(tmp, { recursive: true, force: true });
  }
});

function isBrokenPlantCfg(name) {
  return (name.startsWith("broken-") || name.includes("-broken-")) && name.endsWith(".cfg");
}

function plantCompletenessGaps(catalog, rows) {
  const catalogBroken = new Set(
    listFormalConfigs(catalog)
      .map((item) => item.cfgName)
      .filter(isBrokenPlantCfg),
  );
  const registered = new Set(
    Object.values(rows)
      .flatMap((r) => r.plants.map((p) => p.cfg))
      .filter(isBrokenPlantCfg),
  );
  return {
    total: catalogBroken.size,
    unregistered: [...catalogBroken].filter((name) => !registered.has(name)).sort(),
    missingInCatalog: [...registered].filter((name) => !catalogBroken.has(name)).sort(),
  };
}

test("every broken plant cfg in formal-configs.json matches ROWS.plants (all 108 plants, zero unregistered, zero missing)", () => {
  const catalog = loadFormalConfigs();
  const live = plantCompletenessGaps(catalog, ROWS);
  assert.equal(live.total, 108);
  assert.deepEqual(
    live.unregistered,
    [],
    `unregistered broken plant cfgs missing from scripts/gate/model-receipts.mjs: ${live.unregistered.join(", ")}`,
  );
  assert.deepEqual(
    live.missingInCatalog,
    [],
    `scripts/gate/model-receipts.mjs references missing broken cfgs: ${live.missingInCatalog.join(", ")}`,
  );

  const omitted = structuredClone(ROWS);
  omitted["deferred-effects-safe"].plants = omitted["deferred-effects-safe"].plants.filter(
    (p) => p.cfg !== "deferred-broken-nestproc.cfg",
  );
  omitted["run-always-ends"].plants = omitted["run-always-ends"].plants.filter(
    (p) => p.cfg !== "broken-vanish.cfg",
  );
  assert.deepEqual(plantCompletenessGaps(catalog, omitted).unregistered, [
    "broken-vanish.cfg",
    "deferred-broken-nestproc.cfg",
  ]);
});

test("every .tla spec is backed by scripts/gate/formal-configs.json with zero legacy .sh, .cfg, or TLC .out fixtures on disk", () => {
  const modelsDir = fileURLToPath(new URL("models/", FORMAL));
  const entries = readdirSync(modelsDir).sort();
  const specs = entries.filter((name) => name.endsWith(".tla"));
  const legacyShells = entries.filter((name) => name.endsWith(".sh"));
  const legacyCfgs = entries.filter((name) => name.endsWith(".cfg"));
  assert.deepEqual(legacyShells, []);
  assert.deepEqual(legacyCfgs, []);
  assert.equal(specs.length, 12, specs.join(", "));
  const tlcFixturesDir = fileURLToPath(new URL("fixtures/tlc/", import.meta.url));
  const legacyOuts = existsSync(tlcFixturesDir)
    ? readdirSync(tlcFixturesDir).filter((name) => name.endsWith(".out"))
    : [];
  assert.deepEqual(legacyOuts, []);
  const catalog = loadFormalConfigs();
  const catalogSpecs = new Set(Object.values(catalog).map((m) => m.spec));
  for (const spec of specs) {
    assert.ok(
      catalogSpecs.has(spec),
      `${spec} must be declared in scripts/gate/formal-configs.json`,
    );
  }
});

test("all rewards synthetic runs (including rewards-today-two-lost 19,042,013 pin and all 5 broken plants) match ROWS", () => {
  const rw = ROWS["rewards-banked-once"];
  const real = rw.real.map((r) => {
    const parsed = syntheticClean(r, rw.spec);
    assert.equal(parsed.outcome, "clean", r.cfg);
    assert.ok(parsed.distinct >= r.minStates, `${r.cfg}: ${parsed.distinct} < ${r.minStates}`);
    return { ...r, parsed };
  });
  const plants = rw.plants.map((p) => {
    const rules = cfg(p.cfg);
    const parsed = syntheticPlant(p, rules, rw.spec);
    assert.equal(brokeRule(parsed, rules, p.rule), true, `${p.cfg} breaks ${p.rule}`);
    return { ...p, rules, parsed };
  });
  const built = buildReceipt({ head: HEAD, real, plants, drift: synced, gaps: rw.gaps });
  assert.equal(built.pass, true);
  assert.equal(built.plant_caught, true);
  assert.match(built.measured, /19,042,013 distinct states/);
});

test("syncMovesWithoutFixtures reads sync-manifest.json and fails when a sync SHA moves without a fixture", () => {
  const baseManifest = JSON.stringify({
    "rewards-banked-once": {
      spec: "Rewards.tla",
      sync: "1111111111111111111111111111111111111111",
      files: ["sketches/core-loop/src/core/progress.gd"],
    },
  });
  const movedManifest = JSON.stringify({
    "rewards-banked-once": {
      spec: "Rewards.tla",
      sync: "2222222222222222222222222222222222222222",
      files: ["sketches/core-loop/src/core/progress.gd"],
    },
  });
  const filesOnlyManifest = JSON.stringify({
    "rewards-banked-once": {
      spec: "Rewards.tla",
      sync: "1111111111111111111111111111111111111111",
      files: ["sketches/core-loop/src/core/progress.gd", "sketches/core-loop/src/core/profile.gd"],
    },
  });

  const syncOnly = syncMovesWithoutFixtures({
    changedPaths: [MANIFEST_REL],
    readBase: () => baseManifest,
    readHead: () => movedManifest,
  });
  assert.equal(syncOnly.ok, false, "sync-only manifest edit fails");
  assert.deepEqual(syncOnly.unbacked, [`${MANIFEST_REL}#rewards-banked-once`]);

  const filesOnly = syncMovesWithoutFixtures({
    changedPaths: [MANIFEST_REL],
    readBase: () => baseManifest,
    readHead: () => filesOnlyManifest,
  });
  assert.equal(filesOnly.ok, true, "non-sync manifest edit passes");

  const withFixture = syncMovesWithoutFixtures({
    changedPaths: [MANIFEST_REL, "scripts/gate/fixtures/tlc/rewards-today-two-lost.out"],
    readBase: () => baseManifest,
    readHead: () => movedManifest,
  });
  assert.equal(withFixture.ok, true, "sync move backed by a fixture passes");
});

test("checkDrift and --check-drift CLI catch a drifted file (exit 1) and pass when synced (exit 0)", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "scrapkeep-drift-cli-"));
  try {
    const manifestDir = path.join(tmp, "sketches", "core-loop", "formal");
    const srcDir = path.join(tmp, "sketches", "core-loop", "src", "core");
    mkdirSync(manifestDir, { recursive: true });
    mkdirSync(srcDir, { recursive: true });
    const trackedFile = "sketches/core-loop/src/core/run_state.gd";
    writeFileSync(path.join(tmp, trackedFile), "var cogs := 0\n");

    const runGit = (args) => {
      const r = spawnSync("git", args, { cwd: tmp, encoding: "utf8" });
      assert.equal(r.status, 0, `git ${args.join(" ")} failed: ${r.stderr}`);
      return r.stdout.trim();
    };
    runGit(["init", "-q"]);
    runGit(["config", "user.email", "test@example.com"]);
    runGit(["config", "user.name", "Test"]);
    runGit(["add", "."]);
    runGit(["commit", "-q", "-m", "init"]);
    const baseSha = runGit(["rev-parse", "HEAD"]);

    writeFileSync(
      path.join(manifestDir, "sync-manifest.json"),
      JSON.stringify(
        {
          "economy-transaction-safe": {
            spec: "EconomyTransaction.tla",
            sync: baseSha,
            files: [trackedFile],
          },
        },
        null,
        2,
      ),
    );
    runGit(["add", "."]);
    runGit(["commit", "-q", "-m", "add manifest"]);

    const syncedReport = checkDrift({
      root: tmp,
      rows: { "economy-transaction-safe": ROWS["economy-transaction-safe"] },
    });
    assert.equal(syncedReport.ok, true);
    assert.equal(syncedReport.synced, 1);
    assert.equal(syncedReport.drifted_count, 0);
    assert.match(formatDriftReport(syncedReport), /^model-drift CLEAN: 1\/1 synced/);

    const cliScript = path.join(REPO_ROOT, "scripts", "gate", "model-receipts.mjs");
    const cliSynced = spawnSync(
      process.execPath,
      [cliScript, "--check-drift", "--row", "economy-transaction-safe", "--json"],
      { cwd: tmp, encoding: "utf8" },
    );
    assert.equal(cliSynced.status, 0, cliSynced.stderr);
    const syncedJson = JSON.parse(cliSynced.stdout);
    assert.equal(syncedJson.ok, true);
    assert.equal(syncedJson.drifted_count, 0);

    writeFileSync(path.join(tmp, trackedFile), "var cogs := 10\n");
    runGit(["add", "."]);
    runGit(["commit", "-q", "-m", "drift run_state"]);

    const cliDrifted = spawnSync(
      process.execPath,
      [cliScript, "--check-drift", "--row", "economy-transaction-safe", "--json"],
      { cwd: tmp, encoding: "utf8" },
    );
    assert.equal(cliDrifted.status, 1, "drifted file returns exit 1");
    const driftedJson = JSON.parse(cliDrifted.stdout);
    assert.equal(driftedJson.ok, false);
    assert.equal(driftedJson.drifted_count, 1);
    assert.deepEqual(driftedJson.drifted[0].changed_files, [trackedFile]);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("live repo check: working tree and tip commit never move a coverage sync line without a fixture", () => {
  const dirtyChanged = [
    ...new Set([
      ...gitLines(["diff", "--name-only", "HEAD"], { cwd: REPO_ROOT }),
      ...gitLines(["ls-files", "--others", "--exclude-standard"], { cwd: REPO_ROOT }),
    ]),
  ];
  let ranAssertion = false;
  if (dirtyChanged.length > 0) {
    const dirtyCheck = syncMovesWithoutFixtures({
      changedPaths: dirtyChanged,
      readBase: (rel) => gitOptional(["show", `HEAD:${rel}`], { cwd: REPO_ROOT }) ?? "",
      readHead: (rel) => {
        const full = path.join(REPO_ROOT, rel);
        return statSync(full, { throwIfNoEntry: false })?.isFile()
          ? readFileSync(full, "utf8")
          : "";
      },
    });
    assert.equal(
      dirtyCheck.ok,
      true,
      `uncommitted sync-only move without fixture: ${dirtyCheck.unbacked.join(", ")}`,
    );
    ranAssertion = true;
  }
  const hasParent =
    gitRun(["rev-parse", "--verify", "-q", "HEAD^1"], { cwd: REPO_ROOT }).status === 0;
  if (hasParent) {
    const tipChanged = gitLines(["diff", "--name-only", "HEAD^1", "HEAD"], { cwd: REPO_ROOT });
    const tipCheck = syncMovesWithoutFixtures({
      changedPaths: tipChanged,
      readBase: (rel) => gitOptional(["show", `HEAD^1:${rel}`], { cwd: REPO_ROOT }) ?? "",
      readHead: (rel) => gitOptional(["show", `HEAD:${rel}`], { cwd: REPO_ROOT }) ?? "",
    });
    assert.equal(
      tipCheck.ok,
      true,
      `tip commit moved coverage sync without fixture: ${tipCheck.unbacked.join(", ")}`,
    );
    ranAssertion = true;
  } else if (process.env.SCRAPKEEP_WHOLE_TESTS === "1") {
    assert.fail(
      "live syncMovesWithoutFixtures guard requires parent commit HEAD^1 (CI checkout must use fetch-depth >= 2)",
    );
  }
  if (process.env.SCRAPKEEP_WHOLE_TESTS === "1") {
    assert.equal(ranAssertion, true, "live syncMovesWithoutFixtures guard executed 0 assertions");
  }
});
