import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, unlinkSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { CONTRACT_PACKS } from "./ci/contract-packs.mjs";
import {
  checkFormalSync,
  formatFormalSyncReport,
  inferSpecForCfg,
  parseTlaCfg,
  parseTlaModule,
} from "./formal-sync-check.mjs";
import { FORMAL_DIR, MANIFEST_REL } from "./gate/model-receipts.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const scriptPath = path.join(root, "scripts", "formal-sync-check.mjs");
const workflowPath = path.join(root, ".github", "workflows", "ci.yml");

const SYNTHETIC_ROWS = {
  "sample-safe": {
    spec: "SampleSafe.tla",
    real: [{ cfg: "sample-today.cfg", minStates: 10 }],
    plants: [{ cfg: "sample-broken-rule.cfg", rule: "SafeInv" }],
  },
};

const VALID_SHA = "0123456789abcdef0123456789abcdef01234567";

function makeSyntheticRepo(dir, { srcRel = "sketches/core-loop/src/combat/sample.gd" } = {}) {
  const modelsDir = path.join(dir, FORMAL_DIR, "models");
  mkdirSync(modelsDir, { recursive: true });
  mkdirSync(path.dirname(path.join(dir, srcRel)), { recursive: true });
  writeFileSync(path.join(dir, srcRel), "extends RefCounted\n");

  const manifest = {
    "sample-safe": {
      spec: "SampleSafe.tla",
      sync: VALID_SHA,
      files: [srcRel],
    },
  };
  writeFileSync(path.join(dir, MANIFEST_REL), JSON.stringify(manifest, null, 2));

  const tla = [
    "---- MODULE SampleSafe ----",
    `(* Covers ${srcRel} *)`,
    "EXTENDS Naturals",
    "CONSTANTS GuardOn, Limit",
    "VARIABLES state",
    "TypeOK == state \\in 0..Limit",
    "Init == state = 0",
    "Next == state' = IF GuardOn THEN 0 ELSE Limit + 1",
    "Spec == Init /\\ [][Next]_state",
    "SafeInv == state <= Limit",
    "====",
    "",
  ].join("\n");
  writeFileSync(path.join(modelsDir, "SampleSafe.tla"), tla);

  writeFileSync(
    path.join(modelsDir, "sample-today.cfg"),
    [
      "SPECIFICATION Spec",
      "CONSTANTS",
      "  GuardOn = TRUE",
      "  Limit = 2",
      "INVARIANTS TypeOK SafeInv",
      "",
    ].join("\n"),
  );

  writeFileSync(
    path.join(modelsDir, "sample-broken-rule.cfg"),
    [
      "SPECIFICATION Spec",
      "CONSTANTS",
      "  GuardOn = FALSE",
      "  Limit = 2",
      "INVARIANTS TypeOK SafeInv",
      "",
    ].join("\n"),
  );
  return { modelsDir, manifest };
}

function runGit(cwd, args) {
  const ran = spawnSync("git", args, {
    cwd,
    encoding: "utf8",
    env: {
      PATH: process.env.PATH,
      HOME: process.env.HOME,
      GIT_AUTHOR_NAME: "Test",
      GIT_AUTHOR_EMAIL: "test@example.com",
      GIT_COMMITTER_NAME: "Test",
      GIT_COMMITTER_EMAIL: "test@example.com",
    },
  });
  assert.equal(ran.error, undefined, ran.error?.message);
  assert.equal(ran.status, 0, `git ${args.join(" ")} failed: ${ran.stderr}`);
  return ran.stdout.trim();
}

function hasFormalSyncStep(workflowText) {
  const lintBlock = workflowText.match(/\n  lint:\n((?:(?: {4}.*)?\n)+?)(?=  \S|$)/)?.[1] ?? "";
  return (
    lintBlock.includes("formal:sync") &&
    lintBlock.includes("scripts/formal-sync-check.mjs") &&
    lintBlock.includes("--budget 5")
  );
}

test("formal-sync-check passes cleanly on the real repository (12 models, 128 cfgs, 47 src files) and CLI exits 0", () => {
  const report = checkFormalSync({ root });
  assert.equal(report.ok, true, formatFormalSyncReport(report));
  assert.deepEqual(report.errors, []);
  assert.equal(report.summary.models, 12);
  assert.equal(report.summary.specs, 12);
  assert.equal(report.summary.cfgs, 128);
  assert.equal(report.summary.coveredFiles, 47);

  const ran = spawnSync(process.execPath, [scriptPath, "--json"], {
    cwd: root,
    encoding: "utf8",
    timeout: 10_000,
  });
  assert.equal(ran.error, undefined, ran.error?.message);
  assert.equal(ran.status, 0, ran.stderr);
  const parsed = JSON.parse(ran.stdout);
  assert.equal(parsed.ok, true);
  assert.equal(parsed.summary.models, 12);
  assert.equal(parsed.summary.cfgs, 128);
});

test("parseTlaModule, parseTlaCfg, and inferSpecForCfg handle comments, multi-line sections, and RunFlow legacy cfgs", () => {
  const tla = parseTlaModule(
    [
      "---- MODULE Demo ----",
      "(* block (* nested *) comment sketches/core-loop/src/combat/demo.gd *)",
      "CONSTANTS A, B",
      "VARIABLES x, y",
      "\\* line comment",
      "Init == x = 0 /\\ y = 0",
      "LOCAL Helper(v) == v + 1",
      "====",
    ].join("\n"),
  );
  assert.equal(tla.moduleName, "Demo");
  assert.equal(tla.hasEnd, true);
  assert.deepEqual([...tla.constants].sort(), ["A", "B"]);
  assert.deepEqual([...tla.variables].sort(), ["x", "y"]);
  assert.ok(tla.defs.has("Init") && tla.defs.has("Helper"));
  assert.deepEqual(tla.srcRefs, ["sketches/core-loop/src/combat/demo.gd"]);

  const cfg = parseTlaCfg(
    [
      "\\* leading comment",
      "SPECIFICATION Spec",
      "CONSTANTS",
      "  A = 1",
      "  B <- Helper",
      "INVARIANTS",
      "  TypeOK",
      "  SafeInv",
      "PROPERTIES LiveProp",
    ].join("\n"),
  );
  assert.equal(cfg.hasSpecOrInit, true);
  assert.deepEqual(cfg.specSymbols, ["Spec"]);
  assert.deepEqual(cfg.constants, ["A", "B"]);
  assert.deepEqual(cfg.invariants, ["TypeOK", "SafeInv"]);
  assert.deepEqual(cfg.properties, ["LiveProp"]);
  assert.equal(parseTlaCfg("SPECIFICATION\nINVARIANTS TypeOK\n").hasSpecOrInit, false);
  assert.equal(parseTlaCfg("INIT\nINVARIANTS TypeOK\n").hasSpecOrInit, false);
  assert.equal(parseTlaCfg("SPECIFICATION\nNEXT Next\nINVARIANTS TypeOK\n").hasSpecOrInit, false);
  assert.equal(parseTlaCfg("SPECIFICATION\n  Spec\n").hasSpecOrInit, true);
  assert.equal(parseTlaCfg("INIT Init\nNEXT Next\n").hasSpecOrInit, true);

  assert.equal(inferSpecForCfg("today-store.cfg")?.spec, "RunFlow.tla");
  assert.equal(inferSpecForCfg("untimed.cfg")?.spec, "RunFlow.tla");
  assert.equal(inferSpecForCfg("weaponcadence-today.cfg")?.spec, "WeaponCadence.tla");
  assert.equal(inferSpecForCfg("mystery-orphan.cfg"), null);
});

test("formal-sync-check catches all 9 planted structural and coverage faults", () => {
  const baseDir = mkdtempSync(path.join(os.tmpdir(), "formal-sync-planted-"));
  try {
    const cleanDir = path.join(baseDir, "clean");
    makeSyntheticRepo(cleanDir);
    const clean = checkFormalSync({
      root: cleanDir,
      rows: SYNTHETIC_ROWS,
      contractPacks: CONTRACT_PACKS,
    });
    assert.equal(clean.ok, true, formatFormalSyncReport(clean));

    const badJsonDir = path.join(baseDir, "bad-json");
    makeSyntheticRepo(badJsonDir);
    writeFileSync(path.join(badJsonDir, MANIFEST_REL), "{ not valid json");
    const badJson = checkFormalSync({ root: badJsonDir, rows: SYNTHETIC_ROWS });
    assert.equal(badJson.ok, false);
    assert.ok(badJson.errors.some((e) => e.code === "MANIFEST_JSON"));

    const badSchemaDir = path.join(baseDir, "bad-schema");
    makeSyntheticRepo(badSchemaDir);
    writeFileSync(
      path.join(badSchemaDir, MANIFEST_REL),
      JSON.stringify({
        "sample-safe": {
          spec: "SampleSafe.tla",
          sync: "not-a-sha",
          files: [
            "sketches/core-loop/src/combat/sample.gd",
            "sketches/core-loop/src/combat/sample.gd",
          ],
        },
      }),
    );
    const badSchema = checkFormalSync({ root: badSchemaDir, rows: SYNTHETIC_ROWS });
    assert.equal(badSchema.ok, false);
    assert.ok(
      badSchema.errors.some((e) => e.code === "MANIFEST_SCHEMA" && e.detail.includes("SHA")),
    );
    assert.ok(
      badSchema.errors.some((e) => e.code === "MANIFEST_SCHEMA" && e.detail.includes("duplicate")),
    );

    const missingSrcDir = path.join(baseDir, "missing-src");
    makeSyntheticRepo(missingSrcDir);
    unlinkSync(path.join(missingSrcDir, "sketches/core-loop/src/combat/sample.gd"));
    const missingSrc = checkFormalSync({ root: missingSrcDir, rows: SYNTHETIC_ROWS });
    assert.equal(missingSrc.ok, false);
    assert.ok(missingSrc.errors.some((e) => e.code === "SRC_FILE_EXISTS"));

    const rogueTlaDir = path.join(baseDir, "rogue-tla");
    const { modelsDir: rogueModels } = makeSyntheticRepo(rogueTlaDir);
    writeFileSync(path.join(rogueModels, "RogueModel.tla"), "---- MODULE RogueModel ----\n====\n");
    const rogueTla = checkFormalSync({ root: rogueTlaDir, rows: SYNTHETIC_ROWS });
    assert.equal(rogueTla.ok, false);
    assert.ok(
      rogueTla.errors.some((e) => e.code === "SPEC_PARITY" && e.detail.includes("RogueModel.tla")),
    );

    const rowsMismatchDir = path.join(baseDir, "rows-mismatch");
    makeSyntheticRepo(rowsMismatchDir);
    const rowsMismatch = checkFormalSync({
      root: rowsMismatchDir,
      rows: {
        ...SYNTHETIC_ROWS,
        "extra-model": { spec: "Extra.tla", real: [], plants: [] },
      },
    });
    assert.equal(rowsMismatch.ok, false);
    assert.ok(
      rowsMismatch.errors.some((e) => e.code === "SPEC_PARITY" && e.detail.includes("extra-model")),
    );

    const brokenInvDir = path.join(baseDir, "broken-inv");
    const { modelsDir: brokenInvModels } = makeSyntheticRepo(brokenInvDir);
    const strippedTla = readFileSync(path.join(brokenInvModels, "SampleSafe.tla"), "utf8").replace(
      "SafeInv == state <= Limit",
      "",
    );
    writeFileSync(path.join(brokenInvModels, "SampleSafe.tla"), strippedTla);
    const brokenInv = checkFormalSync({ root: brokenInvDir, rows: SYNTHETIC_ROWS });
    assert.equal(brokenInv.ok, false);
    assert.ok(
      brokenInv.errors.some((e) => e.code === "CFG_SYMBOLS" && e.detail.includes("SafeInv")),
    );
    assert.ok(
      brokenInv.errors.some((e) => e.code === "ROWS_PLANT_PARITY" && e.detail.includes("SafeInv")),
    );

    const brokenCfgDir = path.join(baseDir, "broken-cfg");
    const { modelsDir: brokenCfgModels } = makeSyntheticRepo(brokenCfgDir);
    writeFileSync(path.join(brokenCfgModels, "mystery-orphan.cfg"), "SPECIFICATION Spec\n");
    writeFileSync(
      path.join(brokenCfgModels, "sample-today.cfg"),
      "SPECIFICATION Spec\nCONSTANTS\n  MissingConst = TRUE\nINVARIANTS TypeOK SafeInv\n",
    );
    const brokenCfg = checkFormalSync({ root: brokenCfgDir, rows: SYNTHETIC_ROWS });
    assert.equal(brokenCfg.ok, false);
    assert.ok(brokenCfg.errors.some((e) => e.code === "CFG_PARITY"));
    assert.ok(
      brokenCfg.errors.some((e) => e.code === "CFG_SYMBOLS" && e.detail.includes("MissingConst")),
    );

    const badHeaderDir = path.join(baseDir, "bad-header");
    const { modelsDir: badHeaderModels } = makeSyntheticRepo(badHeaderDir);
    const badHeaderTla = readFileSync(path.join(badHeaderModels, "SampleSafe.tla"), "utf8").replace(
      "MODULE SampleSafe",
      "MODULE WrongModule",
    );
    writeFileSync(path.join(badHeaderModels, "SampleSafe.tla"), badHeaderTla);
    const badHeader = checkFormalSync({ root: badHeaderDir, rows: SYNTHETIC_ROWS });
    assert.equal(badHeader.ok, false);
    assert.ok(badHeader.errors.some((e) => e.code === "TLA_SYNTAX"));

    const uncoveredDir = path.join(baseDir, "uncovered-src");
    makeSyntheticRepo(uncoveredDir, {
      srcRel: "sketches/core-loop/src/world/unreferenced_formal_gap.gd",
    });
    const uncovered = checkFormalSync({
      root: uncoveredDir,
      rows: SYNTHETIC_ROWS,
      contractPacks: CONTRACT_PACKS,
    });
    assert.equal(uncovered.ok, false);
    assert.ok(uncovered.errors.some((e) => e.code === "CONTRACT_PACK_COVERAGE"));
  } finally {
    rmSync(baseDir, { recursive: true, force: true });
  }
});

test("formal-sync-check --base and --check-git-drift catch unbacked sync bumps and drifted covered files in an ephemeral git repo", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "formal-sync-git-"));
  try {
    makeSyntheticRepo(dir);
    runGit(dir, ["init", "-q"]);
    runGit(dir, ["add", "."]);
    runGit(dir, ["commit", "-q", "-m", "initial"]);
    const baseSha = runGit(dir, ["rev-parse", "HEAD"]);

    const manifestAbs = path.join(dir, MANIFEST_REL);
    const syncedManifest = JSON.parse(readFileSync(manifestAbs, "utf8"));
    syncedManifest["sample-safe"].sync = baseSha;
    writeFileSync(manifestAbs, JSON.stringify(syncedManifest, null, 2));
    runGit(dir, ["add", MANIFEST_REL]);
    runGit(dir, ["commit", "-q", "-m", "pin sync sha"]);
    const pinnedSha = runGit(dir, ["rev-parse", "HEAD"]);

    const cleanDrift = checkFormalSync({
      root: dir,
      rows: SYNTHETIC_ROWS,
      checkGitDrift: true,
    });
    assert.equal(cleanDrift.ok, true, formatFormalSyncReport(cleanDrift));

    writeFileSync(
      path.join(dir, "sketches/core-loop/src/combat/sample.gd"),
      "extends RefCounted\nconst CHANGED := true\n",
    );
    runGit(dir, ["add", "sketches/core-loop/src/combat/sample.gd"]);
    runGit(dir, ["commit", "-q", "-m", "modify covered src"]);

    const drifted = checkFormalSync({
      root: dir,
      rows: SYNTHETIC_ROWS,
      checkGitDrift: true,
    });
    assert.equal(drifted.ok, false);
    assert.ok(drifted.errors.some((e) => e.code === "GIT_DRIFT"));

    const movedHead = runGit(dir, ["rev-parse", "HEAD"]);
    syncedManifest["sample-safe"].sync = movedHead;
    writeFileSync(manifestAbs, JSON.stringify(syncedManifest, null, 2));
    runGit(dir, ["add", MANIFEST_REL]);
    runGit(dir, ["commit", "-q", "-m", "bump sync without tlc fixture"]);

    const unbacked = checkFormalSync({
      root: dir,
      rows: SYNTHETIC_ROWS,
      base: pinnedSha,
    });
    assert.equal(unbacked.ok, false);
    assert.ok(unbacked.errors.some((e) => e.code === "SYNC_WITHOUT_FIXTURES"));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test(".github/workflows/ci.yml wires budgeted formal:sync step in lint job and planted removal is caught", () => {
  const workflow = readFileSync(workflowPath, "utf8");
  assert.equal(hasFormalSyncStep(workflow), true, "expected formal:sync step in ci.yml lint job");

  const stripped = workflow.replace(/.*formal-sync-check\.mjs.*\n?/g, "");
  assert.equal(
    hasFormalSyncStep(stripped),
    false,
    "planted removal of formal-sync-check.mjs step must be caught",
  );
});

test("formal-sync-check rejects bare SPECIFICATION, directory-as-src-file, and non-git --check-git-drift without crashing", () => {
  const baseDir = mkdtempSync(path.join(os.tmpdir(), "formal-sync-hardening-"));
  try {
    const bareSpecDir = path.join(baseDir, "bare-spec");
    const { modelsDir: bareModels } = makeSyntheticRepo(bareSpecDir);
    writeFileSync(
      path.join(bareModels, "sample-today.cfg"),
      "SPECIFICATION\nCONSTANTS\n  GuardOn = TRUE\n  Limit = 2\nINVARIANTS TypeOK SafeInv\n",
    );
    const bareSpec = checkFormalSync({ root: bareSpecDir, rows: SYNTHETIC_ROWS });
    assert.equal(bareSpec.ok, false);
    assert.ok(
      bareSpec.errors.some(
        (e) => e.code === "CFG_SYMBOLS" && e.detail.includes("sample-today.cfg"),
      ),
      formatFormalSyncReport(bareSpec),
    );

    const dirSrcDir = path.join(baseDir, "dir-as-src");
    makeSyntheticRepo(dirSrcDir);
    const srcAbs = path.join(dirSrcDir, "sketches/core-loop/src/combat/sample.gd");
    unlinkSync(srcAbs);
    mkdirSync(srcAbs);
    const dirSrc = checkFormalSync({ root: dirSrcDir, rows: SYNTHETIC_ROWS });
    assert.equal(dirSrc.ok, false);
    assert.ok(
      dirSrc.errors.some((e) => e.code === "SRC_FILE_EXISTS" && e.detail.includes("not a file")),
      formatFormalSyncReport(dirSrc),
    );

    const nonGitDir = path.join(baseDir, "non-git");
    makeSyntheticRepo(nonGitDir);
    const nonGitDrift = checkFormalSync({
      root: nonGitDir,
      rows: SYNTHETIC_ROWS,
      checkGitDrift: true,
    });
    assert.equal(nonGitDrift.ok, false);
    assert.ok(
      nonGitDrift.errors.some(
        (e) => e.code === "GIT_DRIFT" && e.detail.includes("failed to check git drift"),
      ),
      formatFormalSyncReport(nonGitDrift),
    );

    const ran = spawnSync(
      process.execPath,
      [scriptPath, "--root", nonGitDir, "--check-git-drift", "--json"],
      { cwd: root, encoding: "utf8", timeout: 10_000 },
    );
    assert.equal(ran.error, undefined, ran.error?.message);
    assert.equal(ran.status, 1, ran.stderr);
    assert.equal(ran.stderr, "");
    const parsed = JSON.parse(ran.stdout);
    assert.equal(parsed.ok, false);
    assert.ok(parsed.errors.some((e) => e.code === "GIT_DRIFT"));
  } finally {
    rmSync(baseDir, { recursive: true, force: true });
  }
});

test("formal-sync-check --base handles missing base ref, newly added manifest via gitOptional, and git errors cleanly", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "formal-sync-base-"));
  try {
    writeFileSync(path.join(dir, "README.md"), "# init\n");
    runGit(dir, ["init", "-q"]);
    runGit(dir, ["add", "README.md"]);
    runGit(dir, ["commit", "-q", "-m", "before manifest"]);
    const preManifestSha = runGit(dir, ["rev-parse", "HEAD"]);

    makeSyntheticRepo(dir);
    runGit(dir, ["add", "."]);
    runGit(dir, ["commit", "-q", "-m", "add manifest without tlc fixture"]);

    const newManifest = checkFormalSync({
      root: dir,
      rows: SYNTHETIC_ROWS,
      base: preManifestSha,
    });
    assert.equal(newManifest.ok, false);
    assert.ok(
      newManifest.errors.some(
        (e) => e.code === "SYNC_WITHOUT_FIXTURES" && e.detail.includes("sample-safe"),
      ),
      formatFormalSyncReport(newManifest),
    );

    const missingRef = checkFormalSync({
      root: dir,
      rows: SYNTHETIC_ROWS,
      base: "nonexistent-ref-xyz",
    });
    assert.equal(missingRef.ok, false);
    assert.ok(
      missingRef.errors.some(
        (e) =>
          e.code === "SYNC_WITHOUT_FIXTURES" &&
          e.detail.includes("failed to inspect --base nonexistent-ref-xyz"),
      ),
      formatFormalSyncReport(missingRef),
    );

    const showFail = checkFormalSync({
      root: dir,
      rows: SYNTHETIC_ROWS,
      base: preManifestSha,
      gitRunner: (_cwd, args) => {
        if (args[0] === "diff") return `${MANIFEST_REL}\n`;
        throw new Error("corrupt git object store");
      },
    });
    assert.equal(showFail.ok, false);
    assert.ok(
      showFail.errors.some(
        (e) => e.code === "SYNC_WITHOUT_FIXTURES" && e.detail.includes("corrupt git object store"),
      ),
      formatFormalSyncReport(showFail),
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
