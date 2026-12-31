import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { classifyAffected } from "./affected.mjs";
import {
  CONTRACT_PACKS,
  CONTRACT_PACK_IDS,
  contractPackTests,
  matchContractPacks,
  normalizeContractPath,
  validateContractPacks,
} from "./contract-packs.mjs";
import { parseKnownFailingTsv } from "../ledger-audit.mjs";
import { gitLines } from "../lib/git.mjs";
import { SHARD_RULES, UNKNOWN_BOT_NAME } from "../sketch-fast.mjs";
import { isBot, isSolo } from "../sketch-smoke.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
const sketchDir = path.join(root, "sketches", "core-loop");
const knownFailingPath = path.join(root, "project-guide", "handoff", "KNOWN-FAILING.tsv");
const manifestPath = path.join(sketchDir, "formal", "sync-manifest.json");

function readExistingTopLevelTests() {
  const seen = new Set();
  for (const pack of CONTRACT_PACKS) {
    for (const rel of pack.tests) {
      if (existsSync(path.join(sketchDir, rel))) seen.add(rel);
    }
  }
  return seen;
}

function readKnownFailingNames() {
  const { rows } = parseKnownFailingTsv(readFileSync(knownFailingPath, "utf8"));
  return rows.map((row) => row.test).filter(Boolean);
}

test("CONTRACT_PACKS defines C1-C7 with required: true, concrete existing tests, and zero KNOWN-FAILING/SOLO/BOT/SHARD overlap", () => {
  const existing = readExistingTopLevelTests();
  const knownFailing = readKnownFailingNames();
  assert.ok(knownFailing.length >= 1, "expected KNOWN-FAILING.tsv rows");
  assert.deepEqual(
    CONTRACT_PACKS.map((p) => p.id),
    [...CONTRACT_PACK_IDS],
  );
  assert.deepEqual(
    validateContractPacks(CONTRACT_PACKS, { existingTests: existing, knownFailing }),
    [],
  );

  const shardTestSet = new Set(SHARD_RULES.flatMap((rule) => rule.tests));
  for (const pack of CONTRACT_PACKS) {
    assert.equal(pack.required, true, `${pack.id} must be required`);
    for (const rel of pack.tests) {
      const abs = path.join(sketchDir, rel);
      assert.equal(existsSync(abs), true, `${pack.id}: missing test ${rel}`);
      const src = readFileSync(abs, "utf8");
      assert.equal(isSolo(src), false, `${pack.id}: ${rel} must not be [SOLO]`);
      assert.equal(isBot(src), false, `${pack.id}: ${rel} must not be [BOTS]`);
      assert.equal(
        UNKNOWN_BOT_NAME.test(path.posix.basename(rel)),
        false,
        `${pack.id}: ${rel} must not match UNKNOWN_BOT_NAME`,
      );
      assert.equal(shardTestSet.has(rel), false, `${pack.id}: ${rel} must not overlap SHARD_RULES`);
    }
  }
});

test("CONTRACT_PACKS path normalization and domain triggers route C1-C7 cleanly without unrelated bloat", () => {
  assert.equal(
    normalizeContractPath("./sketches/core-loop/src/world/park/park_dam.json.uid"),
    "src/world/park/park_dam.json",
  );
  assert.equal(normalizeContractPath("res://src/core/sim_clock.gd"), "src/core/sim_clock.gd");
  assert.equal(normalizeContractPath("scripts/lib/linings.mjs"), "scripts/lib/linings.mjs");

  const expectedByPath = [
    ["sketches/core-loop/src/world/park/park_dam.json", "C1"],
    ["sketches/core-loop/src/core/shape_bounds.gd", "C1"],
    ["sketches/core-loop/tools/park_graph.gd", "C1"],
    ["scripts/lib/linings.mjs", "C1"],
    ["sketches/core-loop/src/core/sim_clock.gd", "C2"],
    ["sketches/core-loop/src/core/work_tick.gd", "C2"],
    ["sketches/core-loop/src/core/challenge_dials.gd", "C2"],
    ["sketches/core-loop/src/core/damage_rule.gd", "C2"],
    ["sketches/core-loop/src/combat/pit_fight.gd", "C2"],
    ["sketches/core-loop/src/combat/pit_hoist_rig.gd", "C2"],
    ["sketches/core-loop/src/combat/chaser.gd", "C2"],
    ["sketches/core-loop/src/combat/spatial_hash.gd", "C2"],
    ["sketches/core-loop/src/presentation/enemy_motion.gd", "C2"],
    ["sketches/core-loop/src/presentation/machine_body.gd", "C2"],
    ["sketches/core-loop/src/presentation/enemy_gait.gd", "C2"],
    ["sketches/core-loop/src/presentation/pilot_antics.gd", "C2"],
    ["sketches/core-loop/src/build/run_clock.gd", "C2"],
    ["sketches/core-loop/src/world/director.gd", "C2"],
    ["sketches/core-loop/src/ui/hud.gd", "C3"],
    ["sketches/core-loop/src/presentation/presentation.gd", "C3"],
    ["sketches/core-loop/tools/flash_capture.gd", "C3"],
    ["sketches/core-loop/design-v3/ui-audit/principles.json", "C3"],
    ["sketches/core-loop/src/core/safe_store.gd", "C4"],
    ["sketches/core-loop/src/presentation/reward_ceremony.gd", "C4"],
    ["sketches/core-loop/src/presentation/audio.gd", "C5"],
    ["sketches/core-loop/src/core/ambient_kinds.gd", "C5"],
    ["sketches/core-loop/assets/music_ace/brindle/manifest.json", "C5"],
    ["sketches/core-loop/tools/test_batch_driver.gd", "C6"],
    ["sketches/core-loop/src/core/signal_lifetime.gd", "C6"],
    ["sketches/core-loop/src/ui/tuning_panel.gd", "C6"],
    ["sketches/core-loop/src/movement/tuning.gd", "C6"],
    ["sketches/core-loop/src/world/contraptions.gd", "C6"],
    ["sketches/core-loop/src/boss/boss.gd", "C7"],
    ["sketches/core-loop/src/core/damage_rule.gd", "C7"],
    ["sketches/core-loop/formal/sync-manifest.json", "C7"],
    ["sketches/core-loop/formal/models/BrindleReel.tla", "C7"],
  ];

  for (const [file, packId] of expectedByPath) {
    const matched = matchContractPacks([file]);
    assert.ok(
      matched.some((entry) => entry.id === packId && entry.required === true),
      `expected ${file} to trigger required pack ${packId}, got ${matched.map((m) => m.id).join(",")}`,
    );
    const aggregated = contractPackTests([file]);
    assert.ok(aggregated.tests.size >= 5, `expected ${file} to yield pack tests`);
  }

  const unrelatedPaths = [
    "README.md",
    "docs/overview.md",
    "package.json",
    "scripts/check-docs.mjs",
    "sketches/core-loop/src/world/unreferenced.gd",
    "sketches/core-loop/assets/music_ace/STEMS.sha256",
  ];
  for (const file of unrelatedPaths) {
    assert.deepEqual(
      matchContractPacks([file]),
      [],
      `unrelated path ${file} must trigger zero contract packs`,
    );
  }
});

test("all 47 files in formal/sync-manifest.json trigger at least one required contract pack", () => {
  const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  const covered = new Set();
  for (const [id, entry] of Object.entries(manifest)) {
    for (const file of entry.files) {
      covered.add(file);
      const matched = matchContractPacks([file]);
      assert.ok(
        matched.some((pack) => pack.required === true),
        `formal model ${id} file ${file} must trigger at least one required pack`,
      );
    }
  }
  assert.equal(covered.size, 47);
});

test("classifyAffected enables godot lane for C1-C7 triggers including formal/ and scripts/lib/linings.mjs without adding output keys", () => {
  const docsOnly = classifyAffected(["README.md"]);
  assert.equal(docsOnly.godot, false);
  const full = classifyAffected([], { full: true });
  const baselineKeys = Object.keys(docsOnly).sort();
  assert.deepEqual(Object.keys(full).sort(), baselineKeys);

  const linings = classifyAffected(["scripts/lib/linings.mjs"]);
  assert.equal(linings.godot, true);
  assert.equal(linings.node, true);
  assert.equal(linings.ready, true);
  assert.deepEqual(Object.keys(linings).sort(), baselineKeys);
  assert.equal(Object.hasOwn(linings, "contractPacks"), false);
  assert.equal(Object.hasOwn(linings, "contract_packs"), false);
  assert.equal(Object.hasOwn(linings, "packs"), false);

  const formal = classifyAffected(["sketches/core-loop/formal/models/BrindleReel.tla"]);
  assert.equal(formal.godot, true);
  assert.equal(formal.godot_shards, 1);
  assert.deepEqual(Object.keys(formal).sort(), baselineKeys);
});

test("validateContractPacks catches planted faults: required: false, missing test, duplicate ID, wildcard test, and KNOWN-FAILING overlap", () => {
  const existing = readExistingTopLevelTests();
  const knownFailing = readKnownFailingNames();

  const optionalPack = CONTRACT_PACKS.map((p) => (p.id === "C3" ? { ...p, required: false } : p));
  const optionalErrs = validateContractPacks(optionalPack, { existingTests: existing });
  assert.ok(
    optionalErrs.some((msg) => msg.includes("C3") && msg.includes("required")),
    `expected required: false rejection, got ${optionalErrs.join("; ")}`,
  );

  const missingTestPack = CONTRACT_PACKS.map((p) =>
    p.id === "C1" ? { ...p, tests: [...p.tests, "tests/nonexistent_planted_test.gd"] } : p,
  );
  const missingErrs = validateContractPacks(missingTestPack, { existingTests: existing });
  assert.ok(
    missingErrs.some((msg) => msg.includes("nonexistent_planted_test.gd")),
    `expected missing test rejection, got ${missingErrs.join("; ")}`,
  );

  const duplicateIdPacks = [...CONTRACT_PACKS, CONTRACT_PACKS[0]];
  const dupErrs = validateContractPacks(duplicateIdPacks);
  assert.ok(
    dupErrs.some((msg) => msg.includes("duplicate pack id")),
    `expected duplicate id rejection, got ${dupErrs.join("; ")}`,
  );

  const wildcardPack = CONTRACT_PACKS.map((p) =>
    p.id === "C2" ? { ...p, tests: ["tests/stepped_*.gd"] } : p,
  );
  const wildcardErrs = validateContractPacks(wildcardPack);
  assert.ok(
    wildcardErrs.some((msg) => msg.includes("C2") && msg.includes("invalid test path")),
    `expected wildcard test rejection, got ${wildcardErrs.join("; ")}`,
  );

  const knownFailingPack = CONTRACT_PACKS.map((p) =>
    p.id === "C6" ? { ...p, tests: [...p.tests, "tests/park_swap_test.gd"] } : p,
  );
  const kfErrs = validateContractPacks(knownFailingPack, { knownFailing });
  assert.ok(
    kfErrs.some((msg) => msg.includes("park_swap_test.gd") && msg.includes("KNOWN-FAILING")),
    `expected KNOWN-FAILING rejection, got ${kfErrs.join("; ")}`,
  );
});

function expandTriggerBranches(pattern) {
  const expandSource = (src) => {
    let inClass = false;
    let groupStart = -1;
    for (let i = 0; i < src.length; i++) {
      const ch = src[i];
      if (ch === "\\") {
        i += 1;
        continue;
      }
      if (inClass) {
        if (ch === "]") inClass = false;
        continue;
      }
      if (ch === "[") {
        inClass = true;
        continue;
      }
      if (ch === "(" && src.slice(i, i + 3) === "(?:") {
        groupStart = i;
        break;
      }
    }
    if (groupStart < 0) return [src];

    let depth = 0;
    inClass = false;
    let groupEnd = -1;
    const alts = [];
    let altStart = groupStart + 3;
    for (let i = groupStart + 3; i < src.length; i++) {
      const ch = src[i];
      if (ch === "\\") {
        i += 1;
        continue;
      }
      if (inClass) {
        if (ch === "]") inClass = false;
        continue;
      }
      if (ch === "[") {
        inClass = true;
        continue;
      }
      if (ch === "(") {
        depth += 1;
        continue;
      }
      if (ch === ")") {
        if (depth === 0) {
          alts.push(src.slice(altStart, i));
          groupEnd = i;
          break;
        }
        depth -= 1;
        continue;
      }
      if (ch === "|" && depth === 0) {
        alts.push(src.slice(altStart, i));
        altStart = i + 1;
      }
    }
    if (groupEnd < 0) return [src];
    const before = src.slice(0, groupStart);
    const after = src.slice(groupEnd + 1);
    return alts.flatMap((alt) => expandSource(`${before}${alt}${after}`));
  };

  return expandSource(pattern.source).map((source) => new RegExp(source, pattern.flags));
}

function findDeadTriggerBranches(packs, trackedPaths) {
  const dead = [];
  for (const pack of packs) {
    for (const pattern of pack.triggers) {
      for (const branch of expandTriggerBranches(pattern)) {
        if (!trackedPaths.some((file) => branch.test(file))) {
          dead.push(`${pack.id}: /${branch.source}/`);
        }
      }
    }
  }
  return dead;
}

test("every C1-C7 trigger regex and alternation branch matches at least one tracked repo file without pack bloat", () => {
  const tracked = [
    ...new Set(
      gitLines(["ls-files"], { cwd: root })
        .map((file) => normalizeContractPath(file))
        .filter(Boolean),
    ),
  ];
  assert.ok(tracked.length > 1000, `expected full tracked file list, got ${tracked.length}`);
  assert.deepEqual(findDeadTriggerBranches(CONTRACT_PACKS, tracked), []);

  const bloated = tracked.filter((file) => matchContractPacks([file]).length >= 4);
  assert.deepEqual(bloated, [], `files matched >= 4 packs: ${bloated.join(", ")}`);

  const plantedDead = CONTRACT_PACKS.map((pack) =>
    pack.id === "C4"
      ? { ...pack, triggers: [...pack.triggers, /^src\/world\/(?:fender_run|stations)\.gd$/] }
      : pack,
  );
  const plantedFindings = findDeadTriggerBranches(plantedDead, tracked);
  assert.ok(
    plantedFindings.some((msg) => msg.includes("C4") && msg.includes("stations")),
    `expected planted dead branch to be caught, got ${plantedFindings.join("; ")}`,
  );
});
