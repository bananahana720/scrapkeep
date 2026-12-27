import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { evaluate } from "../alpha-bands.mjs";
import { ROWS_FILE } from "../alpha-bands.mjs";
import { buildReceipt as buildAudio3Stem } from "./audio-3stem-dj-receipt.mjs";
import { buildReceipt as buildLookCutaway } from "./look-cutaway-cvd-receipt.mjs";
import { ROWS as MODEL_ROWS, summarizeAllModels } from "./model-receipts.mjs";
import { buildReceipt as buildProgressionPatch } from "./progression-patch-receipt.mjs";
import {
  combineReceipts as combineReleaseGateInstalled,
  produce as produceReleaseGateInstalled,
} from "./release-gate-installed-receipt.mjs";
import { LOOPS, buildAlphaReceipt as buildSittingAlpha } from "./sitting-played-receipt.mjs";
import { buildAlphaReceipt as buildSixPilotsAlpha } from "./six-pilots-receipt.mjs";
import { buildReceipt as buildStagesElites } from "./stages-elites-haulers-receipt.mjs";
import {
  buildReceipt as buildWardensPosture,
  PLANT_PREFIXES,
  TESTS as POSTURE_TESTS,
} from "./wardens-posture-receipt.mjs";
import { BUDGET_TESTS, buildAlphaReceipt as buildWordsAlpha } from "./words-on-screen-receipt.mjs";

const HEAD = "0123456789abcdef0123456789abcdef01234567";
const OTHER = "ffffffffffffffffffffffffffffffffffffffff";
const SPEC = JSON.parse(readFileSync(ROWS_FILE, "utf8"));

function makePassLog(testName, extraLines = [], checks = 6) {
  const lines = Array.from({ length: checks }, (_, i) => `[check ${i}] ok -> PASS`);
  lines.push(...extraLines.map((l) => `${l} ok -> PASS`));
  lines.push(`${testName}: PASS (${checks + extraLines.length} checks)`);
  return lines.join("\n");
}

function makeSubReceipt(overrides = {}) {
  return {
    head: HEAD,
    pass: true,
    measured: "sub ok; plant caught",
    plant_caught: true,
    ...overrides,
  };
}

test("wardens-posture-receipt passes when all 8 posture/fairness tests pass with fairness plants, and voids if a plant is missing", () => {
  const logs = Object.fromEntries(
    POSTURE_TESTS.map((t) => [t, makePassLog(t, PLANT_PREFIXES[t] ?? [])]),
  );
  const ok = buildWardensPosture(logs, HEAD);
  assert.equal(ok.pass, true);
  assert.equal(ok.plant_caught, true);

  const missingPlant = {
    ...logs,
    bot_fairness_test: makePassLog("bot_fairness_test", [
      "[F1 drops below the line with the drain planted]",
    ]),
  };
  const bad = buildWardensPosture(missingPlant, HEAD);
  assert.equal(bad.pass, false);
  assert.match(bad.measured, /missing planted check/);
});

test("sitting-played-receipt buildAlphaReceipt verifies 6 loops + archetype_synergies_elevation_test plants", () => {
  const allOn = Object.fromEntries(LOOPS.map((l) => [l, true]));
  const off = (k) => ({ off: k, fired: { ...allOn, [k]: false } });
  const sitting = [
    ...Array.from({ length: 22 }, (_, i) => `[c${i}] ok -> PASS`),
    `RECEIPT ${JSON.stringify({ seconds: 240, loops: {}, fired: allOn })}`,
    `CONTROL ${JSON.stringify({ seconds: 230, ...off("heat") })}`,
    `CONTROL ${JSON.stringify({ seconds: 235, ...off("called_shot") })}`,
  ].join("\n");
  const elev = makePassLog("archetype_synergies_elevation_test", [
    "[planted negative control: duplicate evolution ingredient caught]",
    "[planted control: single part wakes neither W52 synergy]",
    "[planted control: single part readies no evolution]",
  ]);
  const r = buildSittingAlpha(sitting, elev, HEAD);
  assert.equal(r.pass, true);
  assert.equal(r.plant_caught, true);

  const missingPlant = makePassLog("archetype_synergies_elevation_test", []);
  const bad = buildSittingAlpha(sitting, missingPlant, HEAD);
  assert.equal(bad.pass, false);
  assert.equal(bad.plant_caught, false);

  const badSittingRunner = buildSittingAlpha(sitting, elev, HEAD, { sittingRunnerOk: false });
  assert.equal(badSittingRunner.pass, false);
  assert.match(badSittingRunner.measured, /runner failed/);
});

test("progression-patch-receipt integrates Rewards.tla, EarnedSave.tla, and Patch unlock tests cleanly", () => {
  const tests = [
    "pilot_locks_test",
    "slice1_patch_and_w1_craft_test",
    "w50_ui_stage_d_test",
    "w50_player_systems_test",
    "w50_3d_assets_test",
  ];
  const logs = Object.fromEntries(tests.map((t) => [t, makePassLog(t)]));
  const pass = buildProgressionPatch(logs, HEAD, {
    rewardsReceipt: makeSubReceipt(),
    earnedReceipt: makeSubReceipt(),
  });
  assert.equal(pass.pass, true);
  assert.equal(pass.plant_caught, true);

  const stale = buildProgressionPatch(logs, HEAD, {
    rewardsReceipt: makeSubReceipt({ head: OTHER }),
    earnedReceipt: makeSubReceipt(),
  });
  assert.equal(stale.pass, false);

  const voidPlant = buildProgressionPatch(logs, HEAD, {
    rewardsReceipt: makeSubReceipt({ plant_caught: false }),
    earnedReceipt: makeSubReceipt(),
  });
  assert.equal(voidPlant.pass, false);
  assert.equal(voidPlant.plant_caught, false);
});

test("six-pilots-receipt buildAlphaReceipt checks 6 base pilots + Patch + WeaponCadence.tla", () => {
  const pilots = [
    "pylon_engineer",
    "runner_gunner",
    "demolitions_caster",
    "tarn",
    "tally",
    "remembered_cannon",
  ];
  const reqs = [
    "the run reaches stage 3 and quits 0",
    "the dam's exit is taken",
    "the flume is entered",
    "Brindle's arena is entered",
    "Brindle goes down",
    "stage 3 opens",
    "no script error or ERROR line",
    "stages 1, 2 and 3 in order",
  ];
  const lines = [];
  for (const p of pilots) {
    for (const r of reqs) lines.push(`[${p}: ${r}] ok -> PASS`);
  }
  lines.push(`world1_run_test: PASS (${lines.length} checks)`);
  const patchLog = makePassLog("slice1_patch_and_w1_craft_test");
  const r = buildSixPilotsAlpha(lines.join("\n"), patchLog, makeSubReceipt(), HEAD);
  assert.equal(r.pass, true);
  assert.equal(r.plant_caught, true);

  const badCadence = buildSixPilotsAlpha(
    lines.join("\n"),
    patchLog,
    makeSubReceipt({ plant_caught: false }),
    HEAD,
  );
  assert.equal(badCadence.pass, false);
  assert.equal(badCadence.plant_caught, false);
});

test("stages-elites-haulers, look-cutaway-cvd, and audio-3stem-dj enforce sub-receipts and plants", () => {
  const seTests = [
    "park_table_test",
    "park_landmarks_test",
    "park_warden_wiring_test",
    "elite_affix_test",
    "dig_plated_elite_test",
    "living_map_director_elevation_test",
    "neutral_works_experience_test",
    "hazards_hit_everyone_test",
  ];
  const seLogs = Object.fromEntries(seTests.map((t) => [t, makePassLog(t)]));
  const seOk = buildStagesElites(seLogs, HEAD, {
    mapReceipt: makeSubReceipt(),
    hazardsReceipt: makeSubReceipt(),
  });
  assert.equal(seOk.pass, true);
  assert.equal(seOk.plant_caught, true);
  assert.equal(
    buildStagesElites(seLogs, HEAD, {
      mapReceipt: makeSubReceipt({ plant_caught: false }),
      hazardsReceipt: makeSubReceipt(),
    }).plant_caught,
    false,
  );

  const cvdLogs = {
    colour_cvd_test: makePassLog("colour_cvd_test", [
      "[planted: the judge names four faults]",
      "[planted: red and blue are not close]",
    ]),
    ui_text_floor_test: makePassLog("ui_text_floor_test"),
    reticle_over_pilot_test: makePassLog("reticle_over_pilot_test"),
  };
  assert.equal(buildLookCutaway(cvdLogs, HEAD, { standInsReceipt: makeSubReceipt() }).pass, true);
  assert.equal(
    buildLookCutaway(cvdLogs, HEAD, { standInsReceipt: makeSubReceipt({ pass: false }) }).pass,
    false,
  );

  const audioLogs = {
    sound_musical_test: makePassLog("sound_musical_test"),
    set_director_test: makePassLog("set_director_test"),
  };
  assert.equal(
    buildAudio3Stem(audioLogs, HEAD, {
      soundLevelsReceipt: makeSubReceipt(),
      soundArbiterReceipt: makeSubReceipt(),
    }).pass,
    true,
  );
  assert.equal(
    buildAudio3Stem(audioLogs, HEAD, {
      soundLevelsReceipt: makeSubReceipt({ plant_caught: false }),
      soundArbiterReceipt: makeSubReceipt(),
    }).plant_caught,
    false,
  );
});

test("words-on-screen-receipt buildAlphaReceipt, summarizeAllModels, and release-gate-installed work with alpha-bands", () => {
  const budgetRuns = Object.fromEntries(
    BUDGET_TESTS.map((t) => [
      t,
      { ok: true, log: `[word budget] 18 HUD words -> PASS\n${t}: PASS (1 checks)` },
    ]),
  );
  const wordsOk = buildWordsAlpha({
    lint: { status: 0, output: "words: 3896 player strings read\nsketch-lint pass: 0 findings" },
    budget: { status: 0, runs: budgetRuns },
    plant: { caught: true },
    filmReport: { head: HEAD, pass: true, open_findings: 0 },
    controlFilmReport: { head: HEAD, plant_caught: true },
    head: HEAD,
  });
  assert.equal(wordsOk.pass, true);
  assert.equal(wordsOk.plant_caught, true);

  const wordsMissedFilmPlant = buildWordsAlpha({
    lint: { status: 0, output: "words: 3896 player strings read\nsketch-lint pass: 0 findings" },
    budget: { status: 0, runs: budgetRuns },
    plant: { caught: true },
    filmReport: { head: HEAD, pass: true, open_findings: 0 },
    controlFilmReport: { head: HEAD, plant_caught: false },
    head: HEAD,
  });
  assert.equal(wordsMissedFilmPlant.pass, false);
  assert.equal(wordsMissedFilmPlant.plant_caught, false);

  const modelCount = Object.keys(MODEL_ROWS).length;
  const allModels = Object.fromEntries(Object.keys(MODEL_ROWS).map((id) => [id, makeSubReceipt()]));
  const modelsOk = summarizeAllModels(allModels, HEAD);
  assert.equal(modelsOk.pass, true);
  assert.equal(modelsOk.plant_caught, true);
  assert.match(
    modelsOk.measured,
    new RegExp(`${modelCount} of ${modelCount} TLA\\+ formal models passed live TLC`),
  );

  const missingMutant = {
    ...allModels,
    "run-always-ends": makeSubReceipt({ plant_caught: false }),
  };
  assert.equal(summarizeAllModels(missingMutant, HEAD).pass, false);
  assert.equal(summarizeAllModels(missingMutant, HEAD).plant_caught, false);

  const rg = combineReleaseGateInstalled(makeSubReceipt(), makeSubReceipt(), HEAD);
  assert.equal(rg.pass, true);
  assert.equal(rg.plant_caught, true);

  const staleHead = "b".repeat(40);
  const staleRelease = combineReleaseGateInstalled(
    makeSubReceipt({ head: staleHead }),
    makeSubReceipt(),
    HEAD,
  );
  assert.equal(staleRelease.pass, false);
  assert.match(staleRelease.measured, /release gate head .* does not match/);

  const staleInstalled = combineReleaseGateInstalled(
    makeSubReceipt(),
    makeSubReceipt({ head: staleHead }),
    HEAD,
  );
  assert.equal(staleInstalled.pass, false);
  assert.match(staleInstalled.measured, /installed build head .* does not match/);

  const dir = mkdtempSync(path.join(tmpdir(), "alpha-rgi-"));
  try {
    const releaseFile = path.join(dir, "release.json");
    writeFileSync(releaseFile, JSON.stringify(makeSubReceipt()));
    const staleReleaseFile = path.join(dir, "stale-release.json");
    writeFileSync(staleReleaseFile, JSON.stringify(makeSubReceipt({ head: staleHead })));
    const installedFile = path.join(dir, "installed.json");
    writeFileSync(installedFile, JSON.stringify(makeSubReceipt()));
    const staleInstalledFile = path.join(dir, "stale-installed.json");
    writeFileSync(staleInstalledFile, JSON.stringify(makeSubReceipt({ head: staleHead })));
    assert.equal(
      produceReleaseGateInstalled({
        releaseReceiptPath: releaseFile,
        installedReceiptPath: installedFile,
        head: HEAD,
      }).pass,
      true,
    );
    assert.equal(
      produceReleaseGateInstalled({
        releaseReceiptPath: staleReleaseFile,
        installedReceiptPath: installedFile,
        head: HEAD,
      }).pass,
      false,
    );
    assert.equal(
      produceReleaseGateInstalled({
        releaseReceiptPath: releaseFile,
        installedReceiptPath: staleInstalledFile,
        head: HEAD,
      }).pass,
      false,
    );
    const explicitApp = path.join(dir, "explicit-target.AppImage");
    const forwarded = produceReleaseGateInstalled({
      releaseReceiptPath: releaseFile,
      head: HEAD,
      appImagePath: explicitApp,
    });
    assert.equal(forwarded.pass, false);
    assert.match(forwarded.measured, /explicit-target\.AppImage/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }

  const missingFilmHead = buildWordsAlpha({
    lint: { status: 0, output: "words: 3896 player strings read\nsketch-lint pass: 0 findings" },
    budget: { status: 0, runs: budgetRuns },
    plant: { caught: true },
    filmReport: { pass: true, open_findings: 0 },
    controlFilmReport: { head: HEAD, plant_caught: true },
    head: HEAD,
  });
  assert.equal(missingFilmHead.pass, false);

  const staleProducerRows = SPEC.rows
    .filter((r) => r.source === "receipt")
    .filter((r) => /posture_bands_(dam|pit|sinkhole|islands)|hidden_pilots_test/.test(r.producer));
  assert.deepEqual(staleProducerRows, []);

  const evaluated = evaluate(SPEC, {
    runs: [],
    findings: [],
    playFindings: { rows: [], problems: [] },
    ledger: { rows: [], problems: [] },
    today: "2026-12-02",
    sitting: true,
    head: HEAD,
    frames: {},
    challenge: null,
    receipts: {
      "alpha-clarity-words-film": wordsOk,
      "alpha-formal-models-11": modelsOk,
      "alpha-release-gate-installed": rg,
    },
  });
  assert.equal(evaluated.find((r) => r.id === "alpha-clarity-words-film").verdict, "pass");
  assert.equal(evaluated.find((r) => r.id === "alpha-formal-models-11").verdict, "pass");
  assert.equal(evaluated.find((r) => r.id === "alpha-release-gate-installed").verdict, "pass");
});
