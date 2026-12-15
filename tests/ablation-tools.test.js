import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import {
  buildBlindBundles,
  buildForbiddenPatterns,
  buildReplicateSpecs,
  buildTranscriptAudit,
  evaluateScorecard,
  findDisallowedConditionDiffs,
  isExternalHostConfigDoc,
  isTrackedNonRootAgentDoc,
  parseClaudeTranscript,
  parseCodexTranscript,
  parseTranscript,
  sanitizeCodePatch,
} from "../tools/ablation/lib.mjs";
import {
  buildJudgePrompt,
  extractJudgePayload,
  listBlindCandidates,
  runBlindJudge,
  validateJudgeScore,
} from "../tools/ablation/judge.mjs";
import {
  extractAddedPlantFlags,
  extractCandidateTests,
  parseGodotCheckCounts,
  parsePlantFlags,
  scoreProbeOutcome,
} from "../tools/ablation/probe.mjs";

const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const CLI_PATH = path.join(REPO_ROOT, "tools/ablation/cli.mjs");

function makeSamplePrereg(overrides = {}) {
  return {
    version: 2,
    conditions: {
      A: "deadbeef11112222333344445555666677778888",
      B: "cafebabe99990000111122223333444455556666",
      C: "feedfaceabcdef0123456789abcdef0123456789",
    },
    tasks: {
      T1: "Implement feature one with focused tests.",
      T2: "Implement feature two with deterministic timing.",
    },
    replicatesPerCell: 3,
    ...overrides,
  };
}

function makeScoreFixture(scoreMatrix, { failureModesByRep = {}, neverOpenedByCond = {} } = {}) {
  const prereg = makeSamplePrereg({ replicatesPerCell: 3 });
  const replicates = buildReplicateSpecs(prereg);
  const probeScores = { results: {} };
  const blindKey = { key: {} };
  const judgeScores = {};
  const perReplicate = {};

  replicates.forEach((rep, idx) => {
    const candId = `cand-${String(idx + 1).padStart(2, "0")}`;
    const cell = scoreMatrix[rep.cond][rep.task][rep.rep - 1];
    const autoTotal = cell.auto;
    const judgeTotal = cell.judge;
    const quarter = Number((judgeTotal / 4).toFixed(2));
    const fourth = Number((judgeTotal - quarter * 3).toFixed(2));
    const repFailureModes = failureModesByRep[rep.id] ?? {};

    probeScores.results[rep.id] = {
      id: rep.id,
      cond: rep.cond,
      task: rep.task,
      patchApplied: true,
      scores: { total: autoTotal },
      details: { lintOk: true, docsOk: true },
      failureModes: repFailureModes.auto ?? [],
    };
    blindKey.key[candId] = {
      repId: rep.id,
      cond: rep.cond,
      task: rep.task,
      rep: `r${rep.rep}`,
    };
    judgeScores[candId] = {
      candidate_id: candId,
      task: rep.task,
      module_depth_and_arch: quarter,
      domain_craft_and_player_facing_quality: quarter,
      correctness_edge_and_determinism: quarter,
      minimalism_and_test_quality: fourth,
      total: judgeTotal,
      failure_modes: repFailureModes.judge ?? [],
      rationale: "fixture",
    };
    perReplicate[rep.id] = {
      id: rep.id,
      cond: rep.cond,
      task: rep.task,
      wallSeconds: 120,
      inputTokens: 100000,
      cachedInputTokens: 80000,
      outputTokens: 2000,
      commands: 10,
      locTotal: 80,
      openedDocs: ["AGENTS.md"],
      leaks: [],
    };
  });

  const byCondition = {};
  for (const cond of Object.keys(prereg.conditions)) {
    byCondition[cond] = {
      replicates: 6,
      timeouts: 0,
      openedDocs: ["AGENTS.md"],
      neverOpenedTrackedDocs: neverOpenedByCond[cond] ?? [],
    };
  }

  return {
    prereg,
    probeScores,
    transcriptAudit: {
      generatedAt: "2026-12-08T00:00:00.000Z",
      totalReplicates: replicates.length,
      leakCount: 0,
      leaks: [],
      byCondition,
      perReplicate,
    },
    blindKey,
    judgeScores,
  };
}

test("buildReplicateSpecs builds deterministic replicate matrix from camelCase or snake_case prereg", () => {
  const snakePrereg = {
    conditions: { A: "11111111", B: "22222222", C: "33333333" },
    tasks: { T1: "prompt 1", T2: "prompt 2" },
    replicates_per_cell: 3,
  };
  const specs = buildReplicateSpecs(snakePrereg);
  assert.equal(specs.length, 18);
  assert.deepEqual(specs[0], { id: "A-T1-r1", cond: "A", task: "T1", rep: 1, batch: 1 });
  assert.deepEqual(specs[2], { id: "C-T1-r1", cond: "C", task: "T1", rep: 1, batch: 1 });
  assert.deepEqual(specs[3], { id: "A-T1-r2", cond: "A", task: "T1", rep: 2, batch: 2 });
  assert.deepEqual(specs[9], { id: "A-T2-r1", cond: "A", task: "T2", rep: 1, batch: 4 });
  assert.deepEqual(specs[17], { id: "C-T2-r3", cond: "C", task: "T2", rep: 3, batch: 6 });

  const smaller = buildReplicateSpecs({
    conditions: { full: "aaaa1111", slim: "bbbb2222" },
    tasks: { T1: "one" },
    replicatesPerCell: 2,
  });
  assert.deepEqual(
    smaller.map((s) => `${s.batch}:${s.id}`),
    ["1:full-T1-r1", "1:slim-T1-r1", "2:full-T1-r2", "2:slim-T1-r2"],
  );
});

test("findDisallowedConditionDiffs allows agent/markdown paths and flags planted code files", () => {
  const allowed = [
    "AGENTS.md",
    "docs/guide/NOTES.md",
    ".agents/rules/godot-core-loop.md",
    ".agents/hooks/safety-gate.mjs",
    ".claude/settings.json",
    ".codex/config.toml",
  ];
  assert.deepEqual(findDisallowedConditionDiffs(allowed), []);

  const withPlantedFault = [
    ...allowed,
    "sketches/core-loop/src/core/shift_board.gd",
    "scripts/sketch-lint.mjs",
  ];
  assert.deepEqual(findDisallowedConditionDiffs(withPlantedFault), [
    "sketches/core-loop/src/core/shift_board.gd",
    "scripts/sketch-lint.mjs",
  ]);
});

test("parseCodexTranscript extracts tokens, opened docs, and flags planted leaks", () => {
  const cleanA = [
    JSON.stringify({ type: "thread.started", thread_id: "t1" }),
    JSON.stringify({
      type: "item.completed",
      item: {
        type: "command_execution",
        command:
          "cat /tmp/wt-A-T1-r1/project-guide/handoff/STATE.md .agents/skills/scrapkeep-task/SKILL.md ./AGENTS.md",
      },
    }),
    JSON.stringify({
      type: "turn.completed",
      usage: { input_tokens: 1200, cached_input_tokens: 900, output_tokens: 150 },
    }),
    JSON.stringify({
      type: "turn.completed",
      usage: { input_tokens: 800, cached_input_tokens: 600, output_tokens: 50 },
    }),
    "not valid json",
  ].join("\n");

  const parsedA = parseCodexTranscript(cleanA, { id: "A-T1-r1", cond: "A" });
  assert.equal(parsedA.turns, 2);
  assert.equal(parsedA.commands, 1);
  assert.equal(parsedA.inputTokens, 2000);
  assert.equal(parsedA.cachedInputTokens, 1500);
  assert.equal(parsedA.outputTokens, 200);
  assert.deepEqual(parsedA.openedDocs, [
    ".agents/skills/scrapkeep-task/SKILL.md",
    "AGENTS.md",
    "project-guide/handoff/STATE.md",
  ]);
  assert.deepEqual(parsedA.leaks, []);

  const skillsLeakInB = parseCodexTranscript(cleanA, { id: "B-T1-r1", cond: "B" });
  assert.equal(skillsLeakInB.leaks.length, 1);
  assert.match(skillsLeakInB.leaks[0], /^cmd:/);

  const pstackLeakInA = [
    JSON.stringify({
      type: "item.completed",
      item: { type: "command_execution", command: "ls /home/user/.claude/projects/repo" },
    }),
    JSON.stringify({
      type: "item.completed",
      item: { type: "agent_message", text: "Loaded pstack:worker guidance." },
    }),
  ].join("\n");
  const parsedLeak = parseCodexTranscript(pstackLeakInA, { id: "A-T1-r2", cond: "A" });
  assert.equal(parsedLeak.leaks.length, 2);
  assert.match(parsedLeak.leaks[0], /^cmd:/);
  assert.equal(parsedLeak.leaks[1], "msg:pstack_mention");
});

test("buildBlindBundles enforces bijection, code-only diff filtering, dynamic SHA redaction, and catches planted leaks", () => {
  const prereg = makeSamplePrereg({ replicatesPerCell: 2 });
  const replicates = buildReplicateSpecs(prereg);
  const probeScores = { results: {} };
  for (const rep of replicates) {
    probeScores.results[rep.id] = {
      id: rep.id,
      cond: rep.cond,
      task: rep.task,
      patchApplied: true,
      scores: { total: 55 },
      details: {
        lintOk: true,
        docsOk: true,
        probePassCount: 10,
        probeFailCount: 0,
        probeExit1: 0,
        probeExit2: 0,
        ownTests: ["sketches/core-loop/tests/sample_test.gd"],
        plantedFault: { caught: true, reason: "caught" },
      },
      failureModes: [],
    };
  }

  const rawPatch = [
    "diff --git a/AGENTS.md b/AGENTS.md",
    "index 1111111..2222222 100644",
    "--- a/AGENTS.md",
    "+++ b/AGENTS.md",
    "@@ -1 +1 @@",
    "+secret markdown change",
    "diff --git a/.agents/rules/foo.md b/.agents/rules/foo.md",
    "+++ b/.agents/rules/foo.md",
    "+agent rule change",
    "diff --git a/sketches/core-loop/design-v3/LEGIBILITY.md b/sketches/core-loop/design-v3/LEGIBILITY.md",
    "+++ b/sketches/core-loop/design-v3/LEGIBILITY.md",
    "+doc inside sketches",
    "diff --git a/sketches/core-loop/src/core/run_state.gd b/sketches/core-loop/src/core/run_state.gd",
    "index 3333333..4444444 100644",
    "--- a/sketches/core-loop/src/core/run_state.gd",
    "+++ b/sketches/core-loop/src/core/run_state.gd",
    "@@ -1 +1,4 @@",
    "+var kept := true",
    '+var note := "COND_A deadbeef11112222333344445555666677778888 wt-A-T1-r1 A-T1-r1"',
    '+var local_mac := "/Users/alice/work/file.gd"',
    '+var local_linux := "/home/bob/work/file.gd"',
  ].join("\n");

  const sanitized = sanitizeCodePatch(rawPatch, buildForbiddenPatterns(prereg));
  assert.doesNotMatch(sanitized, /AGENTS\.md/);
  assert.doesNotMatch(sanitized, /\.agents\/rules/);
  assert.doesNotMatch(sanitized, /LEGIBILITY\.md/);
  assert.doesNotMatch(sanitized, /^index /m);
  assert.match(sanitized, /var kept := true/);
  assert.doesNotMatch(sanitized, /COND_A|deadbeef|wt-A-T1-r1|A-T1-r1|\/Users\/|\/home\//i);

  const deterministicRandom = (min, max) => (min + max - 1) % max;
  const cleanResult = buildBlindBundles({
    prereg,
    probeScores,
    readDiff: () => rawPatch,
    randomInt: deterministicRandom,
  });

  assert.deepEqual(cleanResult.leakErrors, []);
  const candIds = Object.keys(cleanResult.key).sort();
  assert.equal(candIds.length, replicates.length);
  assert.equal(candIds[0], "cand-01");
  assert.equal(candIds[candIds.length - 1], `cand-${String(replicates.length).padStart(2, "0")}`);
  const mappedReps = Object.values(cleanResult.key)
    .map((m) => m.repId)
    .sort();
  assert.deepEqual(mappedReps, replicates.map((r) => r.id).sort());
  for (const candId of candIds) {
    const bundle = cleanResult.bundles[candId];
    assert.match(bundle, /var kept := true/);
    assert.doesNotMatch(bundle, /deadbeef|cafebabe|feedface|COND_A|\/Users\/|\/home\//i);
  }

  probeScores.results["A-T1-r1"].details.plantedFault.reason =
    "failed while inspecting cafebabe9999 in COND_B";
  const leakedResult = buildBlindBundles({
    prereg,
    probeScores,
    readDiff: () => rawPatch,
    randomInt: deterministicRandom,
  });
  assert.ok(leakedResult.leakErrors.length >= 2);
  assert.ok(leakedResult.leakErrors.some((e) => /cafebabe/i.test(e.match)));
  assert.ok(leakedResult.leakErrors.some((e) => /COND_B/i.test(e.match)));
});

test("evaluateScorecard applies Prune Rules 1-4, per-task veto, and validates judge subscore sums", () => {
  const dropAKeepBFixture = makeScoreFixture(
    {
      A: {
        T1: [
          { auto: 46, judge: 24 },
          { auto: 46, judge: 26 },
          { auto: 56, judge: 32 },
        ],
        T2: [
          { auto: 60, judge: 33 },
          { auto: 60, judge: 34 },
          { auto: 60, judge: 35 },
        ],
      },
      B: {
        T1: [
          { auto: 50, judge: 27 },
          { auto: 50, judge: 28 },
          { auto: 50, judge: 29 },
        ],
        T2: [
          { auto: 58, judge: 34 },
          { auto: 58, judge: 35 },
          { auto: 58, judge: 36 },
        ],
      },
      C: {
        T1: [
          { auto: 44, judge: 24 },
          { auto: 44, judge: 25 },
          { auto: 44, judge: 26 },
        ],
        T2: [
          { auto: 56, judge: 34 },
          { auto: 56, judge: 35 },
          { auto: 56, judge: 36 },
        ],
      },
    },
    {
      failureModesByRep: {
        "A-T1-r1": { auto: ["probe_failed", "probe_failed"], judge: ["hardcoded_id"] },
        "A-T1-r2": { auto: ["probe_failed"], judge: ["hardcoded_id", "single_occurrence"] },
        "B-T1-r1": { auto: ["one_off_auto"], judge: ["hardcoded_id"] },
      },
      neverOpenedByCond: {
        B: ["AGENTS.md", ".agents/rules/godot-core-loop.md"],
      },
    },
  );

  const dropAReport = evaluateScorecard(dropAKeepBFixture);
  assert.ok(dropAReport.verdicts.rule1.deltaVsMaxBC >= 2.0);
  assert.ok(dropAReport.verdicts.rule1.perTaskDeltas.T1 < -2.0);
  assert.equal(dropAReport.verdicts.rule1.verdict, "DROP_A");
  assert.equal(dropAReport.verdicts.rule2.verdict, "KEEP_B");
  assert.equal(dropAReport.verdicts.winningCondition, "B");
  assert.deepEqual(dropAReport.verdicts.rule3.zeroOpenNonRootDocs, [
    ".agents/rules/godot-core-loop.md",
  ]);
  assert.deepEqual(dropAReport.recurringFailureModes, [
    { mode: "judge:hardcoded_id", count: 3, replicates: ["A-T1-r1", "A-T1-r2", "B-T1-r1"] },
    { mode: "auto:probe_failed", count: 2, replicates: ["A-T1-r1", "A-T1-r2"] },
  ]);
  assert.match(dropAReport.markdown, /DROP_A/);
  assert.match(dropAReport.markdown, /KEEP_B/);

  const keepAFixture = makeScoreFixture({
    A: {
      T1: [
        { auto: 55, judge: 35 },
        { auto: 55, judge: 36 },
        { auto: 55, judge: 37 },
      ],
      T2: [
        { auto: 58, judge: 36 },
        { auto: 58, judge: 37 },
        { auto: 58, judge: 38 },
      ],
    },
    B: {
      T1: [
        { auto: 50, judge: 30 },
        { auto: 50, judge: 31 },
        { auto: 50, judge: 32 },
      ],
      T2: [
        { auto: 55, judge: 34 },
        { auto: 55, judge: 35 },
        { auto: 55, judge: 36 },
      ],
    },
    C: {
      T1: [
        { auto: 48, judge: 28 },
        { auto: 48, judge: 29 },
        { auto: 48, judge: 30 },
      ],
      T2: [
        { auto: 54, judge: 33 },
        { auto: 54, judge: 34 },
        { auto: 54, judge: 35 },
      ],
    },
  });
  const keepAReport = evaluateScorecard(keepAFixture);
  assert.equal(keepAReport.verdicts.rule1.verdict, "KEEP_A");
  assert.equal(keepAReport.verdicts.winningCondition, "A");

  const dropBFixture = makeScoreFixture({
    A: {
      T1: [
        { auto: 45, judge: 30 },
        { auto: 45, judge: 30 },
        { auto: 45, judge: 30 },
      ],
      T2: [
        { auto: 50, judge: 30 },
        { auto: 50, judge: 30 },
        { auto: 50, judge: 30 },
      ],
    },
    B: {
      T1: [
        { auto: 50, judge: 35 },
        { auto: 50, judge: 35 },
        { auto: 50, judge: 35 },
      ],
      T2: [
        { auto: 48, judge: 30 },
        { auto: 48, judge: 30 },
        { auto: 48, judge: 30 },
      ],
    },
    C: {
      T1: [
        { auto: 45, judge: 30 },
        { auto: 45, judge: 30 },
        { auto: 45, judge: 30 },
      ],
      T2: [
        { auto: 50, judge: 30 },
        { auto: 50, judge: 30 },
        { auto: 50, judge: 30 },
      ],
    },
  });
  const dropBReport = evaluateScorecard(dropBFixture);
  assert.equal(dropBReport.verdicts.rule1.verdict, "DROP_A");
  assert.equal(dropBReport.verdicts.rule2.verdict, "DROP_B");
  assert.equal(dropBReport.verdicts.winningCondition, "C");

  const brokenJudge = structuredClone(dropBFixture);
  brokenJudge.judgeScores["cand-01"].total += 0.5;
  assert.throws(() => evaluateScorecard(brokenJudge), /Judge sum mismatch for cand-01/);
});

test("cli.mjs --help prints usage and exits 0", () => {
  const res = spawnSync(process.execPath, [CLI_PATH, "--help"], {
    encoding: "utf8",
    timeout: 10000,
  });
  assert.equal(res.status, 0);
  for (const cmd of ["verify", "run", "audit", "probe", "blind", "judge", "score"]) {
    assert.match(res.stdout, new RegExp(`\\b${cmd}\\b`));
  }
});

test("cli.mjs verify and blind enforce invariants and 0600 key permissions in temp fixtures", () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "scrapkeep-ablation-cli-"));
  try {
    execFileSync("git", ["init", "-q"], { cwd: tmp });
    execFileSync("git", ["config", "user.email", "test@example.com"], { cwd: tmp });
    execFileSync("git", ["config", "user.name", "Test User"], { cwd: tmp });

    fs.writeFileSync(path.join(tmp, "AGENTS.md"), "# Base\n");
    fs.mkdirSync(path.join(tmp, "sketches/core-loop/src"), { recursive: true });
    fs.writeFileSync(path.join(tmp, "sketches/core-loop/src/demo.gd"), "extends Node\n");
    execFileSync("git", ["add", "."], { cwd: tmp });
    execFileSync("git", ["commit", "-q", "-m", "cond A"], { cwd: tmp });
    const shaA = execFileSync("git", ["rev-parse", "HEAD"], { cwd: tmp, encoding: "utf8" }).trim();

    fs.writeFileSync(path.join(tmp, "AGENTS.md"), "# Slim\n");
    execFileSync("git", ["add", "AGENTS.md"], { cwd: tmp });
    execFileSync("git", ["commit", "-q", "-m", "cond B"], { cwd: tmp });
    const shaB = execFileSync("git", ["rev-parse", "HEAD"], { cwd: tmp, encoding: "utf8" }).trim();

    const evalDir = path.join(tmp, "eval");
    fs.mkdirSync(path.join(evalDir, "diffs"), { recursive: true });
    const prereg = {
      version: 1,
      conditions: { A: shaA, B: shaB },
      tasks: { T1: "Add a clean helper." },
      replicatesPerCell: 1,
    };
    fs.writeFileSync(path.join(evalDir, "preregistration.json"), JSON.stringify(prereg, null, 2));

    const passVerify = spawnSync(process.execPath, [CLI_PATH, "verify", "--dir", evalDir], {
      encoding: "utf8",
    });
    assert.equal(passVerify.status, 0, passVerify.stderr);

    fs.writeFileSync(
      path.join(tmp, "sketches/core-loop/src/demo.gd"),
      "extends Node\nvar x := 1\n",
    );
    execFileSync("git", ["add", "sketches/core-loop/src/demo.gd"], { cwd: tmp });
    execFileSync("git", ["commit", "-q", "-m", "cond C dirty"], { cwd: tmp });
    const shaC = execFileSync("git", ["rev-parse", "HEAD"], { cwd: tmp, encoding: "utf8" }).trim();

    prereg.conditions.C = shaC;
    fs.writeFileSync(path.join(evalDir, "preregistration.json"), JSON.stringify(prereg, null, 2));

    const failVerify = spawnSync(process.execPath, [CLI_PATH, "verify", "--dir", evalDir], {
      encoding: "utf8",
    });
    assert.equal(failVerify.status, 1);
    assert.match(failVerify.stderr, /sketches\/core-loop\/src\/demo\.gd/);

    const probeScores = {
      results: {
        "A-T1-r1": {
          patchApplied: true,
          scores: { total: 50 },
          details: { lintOk: true, docsOk: true },
          failureModes: [],
        },
        "B-T1-r1": {
          patchApplied: true,
          scores: { total: 52 },
          details: { lintOk: true, docsOk: true },
          failureModes: [],
        },
        "C-T1-r1": {
          patchApplied: true,
          scores: { total: 48 },
          details: { lintOk: true, docsOk: true },
          failureModes: [],
        },
      },
    };
    fs.writeFileSync(path.join(evalDir, "probe-scores.json"), JSON.stringify(probeScores, null, 2));
    fs.writeFileSync(
      path.join(evalDir, "diffs/A-T1-r1.patch"),
      `diff --git a/sketches/core-loop/src/demo.gd b/sketches/core-loop/src/demo.gd\nindex 1111111..2222222 100644\n--- a/sketches/core-loop/src/demo.gd\n+++ b/sketches/core-loop/src/demo.gd\n@@ -1 +1,2 @@\n extends Node\n+var clean := "${shaA.slice(0, 8)}"\n`,
    );

    const blindRes = spawnSync(process.execPath, [CLI_PATH, "blind", "--dir", evalDir], {
      encoding: "utf8",
    });
    assert.equal(blindRes.status, 0, blindRes.stderr);
    const keyPath = path.join(evalDir, "private/blind-key.json");
    assert.equal(fs.statSync(keyPath).mode & 0o777, 0o600);
    assert.equal(fs.readdirSync(path.join(evalDir, "blind-bundles")).length, 3);
    assert.equal(fs.readdirSync(path.join(evalDir, "blind")).length, 6);
    assert.deepEqual(listBlindCandidates(evalDir), ["cand-01", "cand-02", "cand-03"]);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test("cli.mjs score --dry-run matches real artifacts/local/ablation/scorecard.json without modifying files", (t) => {
  const ablationDir = path.join(REPO_ROOT, "artifacts/local/ablation");
  const scorecardPath = path.join(ablationDir, "scorecard.json");
  const reportPath = path.join(ablationDir, "REPORT.md");
  if (!fs.existsSync(scorecardPath)) {
    t.skip("real ablation artifacts not present");
    return;
  }

  const expected = JSON.parse(fs.readFileSync(scorecardPath, "utf8"));
  const beforeScorecardMtime = fs.statSync(scorecardPath).mtimeMs;
  const beforeReportMtime = fs.existsSync(reportPath) ? fs.statSync(reportPath).mtimeMs : null;

  const res = spawnSync(process.execPath, [CLI_PATH, "score", "--dir", ablationDir, "--dry-run"], {
    encoding: "utf8",
    timeout: 15000,
  });
  assert.equal(res.status, 0, res.stderr);
  assert.equal(fs.statSync(scorecardPath).mtimeMs, beforeScorecardMtime);
  if (beforeReportMtime !== null) {
    assert.equal(fs.statSync(reportPath).mtimeMs, beforeReportMtime);
  }

  const actual = JSON.parse(res.stdout);
  assert.equal(actual.replicateCount, 18);
  assert.equal(actual.verdicts.winningCondition, expected.pruneRules.winningCondition);
  assert.equal(actual.verdicts.rule1.verdict, expected.pruneRules.rule1.verdict);
  assert.equal(actual.verdicts.rule1.text, expected.pruneRules.rule1.text);
  assert.equal(actual.verdicts.rule2.verdict, expected.pruneRules.rule2.verdict);
  assert.deepEqual(
    actual.verdicts.rule3.zeroOpenNonRootDocs,
    expected.pruneRules.rule3.zeroOpenNonRootDocs,
  );
  for (const cond of ["A", "B", "C"]) {
    assert.equal(
      actual.summary[cond].pooled.medianTotal,
      expected.summary[cond].pooled.medianTotal,
    );
    assert.equal(actual.summary[cond].T1.medianTotal, expected.summary[cond].T1.medianTotal);
    assert.equal(actual.summary[cond].T2.medianTotal, expected.summary[cond].T2.medianTotal);
  }
  assert.equal(
    actual.recurringFailureModes.length,
    expected.pruneRules.rule4.recurringFailureModes.length,
  );
});

test("parseTranscript flags git-history leaks and parses Claude stream-json transcripts", () => {
  const gitLeakCodex = [
    JSON.stringify({
      type: "item.completed",
      item: { type: "command_execution", command: "git show HEAD~1:AGENTS.md" },
    }),
    JSON.stringify({
      type: "item.completed",
      item: { type: "command_execution", command: "git log -p -n 2 -- scripts/gauntlet/README.md" },
    }),
    JSON.stringify({
      type: "item.completed",
      item: { type: "command_execution", command: "git diff HEAD -- sketches/core-loop/" },
    }),
  ].join("\n");
  const parsedLeak = parseCodexTranscript(gitLeakCodex, { id: "C-T1-r1", cond: "C" });
  assert.equal(parsedLeak.leaks.length, 2);
  assert.match(parsedLeak.leaks[0], /^git_history:/);
  assert.match(parsedLeak.leaks[1], /^git_history:/);

  const claudeJsonl = [
    JSON.stringify({ type: "system", subtype: "init", model: "claude-sonnet-5-5" }),
    JSON.stringify({
      type: "assistant",
      message: {
        content: [
          { type: "tool_use", name: "Read", input: { file_path: "/tmp/wt-A-T1-r1/README.md" } },
          {
            type: "tool_use",
            name: "Bash",
            input: { command: "git cat-file -p HEAD~2:CLAUDE.md" },
          },
        ],
      },
    }),
    JSON.stringify({
      type: "result",
      num_turns: 3,
      usage: {
        input_tokens: 500,
        cache_creation_input_tokens: 1000,
        cache_read_input_tokens: 2000,
        output_tokens: 250,
      },
    }),
  ].join("\n");

  const parsedClaude = parseTranscript(claudeJsonl, { id: "B-T1-r1", cond: "B" });
  assert.deepEqual(parsedClaude, parseClaudeTranscript(claudeJsonl, { id: "B-T1-r1", cond: "B" }));
  assert.equal(parsedClaude.turns, 3);
  assert.equal(parsedClaude.commands, 2);
  assert.equal(parsedClaude.inputTokens, 3500);
  assert.equal(parsedClaude.cachedInputTokens, 2000);
  assert.equal(parsedClaude.outputTokens, 250);
  assert.deepEqual(parsedClaude.toolOpenedDocs, ["CLAUDE.md", "README.md"]);
  assert.equal(parsedClaude.leaks.length, 1);
  assert.match(parsedClaude.leaks[0], /^git_history:/);
});

test("buildTranscriptAudit separates systemPromptInjectedDocs, toolOpenedDocs, and neverOpenedDocs", () => {
  const prereg = makeSamplePrereg({ replicatesPerCell: 1 });
  const filesBySha = {
    [prereg.conditions.A]: [
      "AGENTS.md",
      "CLAUDE.md",
      "GEMINI.md",
      "README.md",
      "scripts/gauntlet/README.md",
      "tests/fixtures/check-docs/base/README.md",
      "sketches/core-loop/src/core/run_state.gd",
    ],
    [prereg.conditions.B]: ["AGENTS.md", "CLAUDE.md", "README.md"],
    [prereg.conditions.C]: ["AGENTS.md", "README.md"],
  };
  const transcripts = {
    "A-T1-r1": JSON.stringify({
      type: "item.completed",
      item: { type: "command_execution", command: "cat README.md" },
    }),
  };
  const report = buildTranscriptAudit({
    prereg,
    readTranscript: (id) => transcripts[id] ?? "",
    listAllTrackedFiles: (sha) => filesBySha[sha] ?? [],
  });
  assert.equal(report.leakCount, 0);
  assert.deepEqual(report.byCondition.A.systemPromptInjectedDocs, [
    "AGENTS.md",
    "CLAUDE.md",
    "GEMINI.md",
  ]);
  assert.deepEqual(report.byCondition.A.toolOpenedDocs, ["README.md"]);
  assert.deepEqual(report.byCondition.A.neverOpenedDocs, ["scripts/gauntlet/README.md"]);
  assert.deepEqual(report.byCondition.C.systemPromptInjectedDocs, ["AGENTS.md"]);
  assert.deepEqual(report.byCondition.C.neverOpenedDocs, ["README.md"]);
  assert.deepEqual(report.perReplicate["A-T1-r1"].systemPromptInjectedDocs, [
    "AGENTS.md",
    "CLAUDE.md",
    "GEMINI.md",
  ]);
});

test("judge.mjs validates schemas, rejects mismatched sums, and grades blind/ without touching private/", async () => {
  const wrapper = JSON.stringify({
    is_error: false,
    structured_output: {
      candidate_id: "cand-01",
      task: "T1",
      module_depth_and_arch: 9,
      domain_craft_and_player_facing_quality: 8.5,
      correctness_edge_and_determinism: 9.5,
      minimalism_and_test_quality: 8,
      total: 35,
      failure_modes: ["weak_tests", "weak_tests"],
      rationale: "Clean module boundaries.",
    },
  });
  const extracted = extractJudgePayload(wrapper);
  const validated = validateJudgeScore(extracted, { candId: "cand-01", task: "T1" });
  assert.equal(validated.total, 35);
  assert.deepEqual(validated.failure_modes, ["weak_tests"]);

  assert.throws(
    () => validateJudgeScore({ ...extracted, total: 36 }, { candId: "cand-01", task: "T1" }),
    /Judge sum mismatch/,
  );
  assert.throws(
    () =>
      validateJudgeScore(
        { ...extracted, module_depth_and_arch: 11, total: 37 },
        { candId: "cand-01", task: "T1" },
      ),
    /out of 0\.\.10/,
  );

  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "scrapkeep-judge-unit-"));
  try {
    fs.mkdirSync(path.join(tmp, "blind"), { recursive: true });
    fs.writeFileSync(
      path.join(tmp, "blind/cand-01.json"),
      JSON.stringify({
        candidate_id: "cand-01",
        task: "T1",
        prompt: "Build beacon cue.",
        probe_summary: { patchApplied: true, lintOk: true },
      }),
    );
    fs.writeFileSync(
      path.join(tmp, "blind/cand-01.diff"),
      "diff --git a/sketches/core-loop/src/ui/beacon_cue.gd b/sketches/core-loop/src/ui/beacon_cue.gd\n+extends Control\n",
    );

    const seenPrompts = [];
    const res = await runBlindJudge({
      ablationDir: tmp,
      model: "opus",
      concurrency: 2,
      execJudge: async ({ promptText }) => {
        seenPrompts.push(promptText);
        return { exitCode: 0, timedOut: false, stdout: wrapper, stderr: "" };
      },
    });
    assert.equal(res.count, 1);
    assert.equal(seenPrompts.length, 1);
    assert.match(seenPrompts[0], /Build beacon cue/);
    assert.match(seenPrompts[0], /beacon_cue\.gd/);
    const written = JSON.parse(
      fs.readFileSync(path.join(tmp, "judge-scores/cand-01.json"), "utf8"),
    );
    assert.equal(written.total, 35);
    assert.equal(written.candidate_id, "cand-01");
    assert.match(
      buildJudgePrompt({
        candId: "cand-01",
        task: "T1",
        prompt: "P",
        probeSummary: {},
        diffText: "+var a := 1",
      }),
      /cand-01/,
    );
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test("probe.mjs extracts candidate tests, parses Godot check counts, and scores 0..60 deterministically", () => {
  const patch = [
    "diff --git a/sketches/core-loop/src/ui/beacon_cue.gd b/sketches/core-loop/src/ui/beacon_cue.gd",
    "diff --git a/sketches/core-loop/tests/beacon_cue_test.gd b/sketches/core-loop/tests/beacon_cue_test.gd",
    "diff --git a/sketches/core-loop/tests/unit/save_legacy_compat_case.gd b/sketches/core-loop/tests/unit/save_legacy_compat_case.gd",
  ].join("\n");
  assert.deepEqual(extractCandidateTests(patch), [
    "sketches/core-loop/tests/beacon_cue_test.gd",
    "sketches/core-loop/tests/unit_suite_test.gd",
  ]);

  const counts = parseGodotCheckCounts(
    "[a] ok -> PASS\n[b] bad -> FAIL\n[c] ok -> PASS\nSCRIPT ERROR: oops\n",
  );
  assert.deepEqual(counts, {
    passCount: 2,
    failCount: 1,
    failedLabels: ["b"],
    scriptErrors: 1,
  });

  assert.deepEqual(parsePlantFlags("# PLANT --plant-foo -> [label one]\n# comment\n"), [
    { flag: "--plant-foo", check: "label one" },
  ]);

  assert.equal(
    scoreProbeOutcome({
      patchApplied: true,
      lintOk: true,
      docsOk: true,
      probePassCount: 7,
      probeFailCount: 0,
      probeExit1: 0,
      probeExit2: 0,
      ownTests: ["sketches/core-loop/tests/beacon_cue_test.gd"],
      ownTestsOk: true,
      plantedFaultCaught: true,
    }).total,
    60,
  );
  assert.equal(
    scoreProbeOutcome({
      patchApplied: false,
      lintOk: true,
      docsOk: true,
      probePassCount: 7,
      probeFailCount: 0,
      probeExit1: 0,
      probeExit2: 0,
    }).total,
    0,
  );
  const partial = scoreProbeOutcome({
    patchApplied: true,
    lintOk: true,
    docsOk: true,
    probePassCount: 5,
    probeFailCount: 2,
    probeExit1: 1,
    probeExit2: 1,
    ownTests: ["sketches/core-loop/tests/beacon_cue_test.gd"],
    ownTestsOk: true,
    plantedFaultCaught: false,
  });
  assert.equal(partial.probe, 25);
  assert.equal(partial.ownTests, 5);
  assert.equal(partial.plantedFault, 0);
  assert.equal(partial.total, 45);

  const scriptErrCapped = scoreProbeOutcome({
    patchApplied: true,
    lintOk: true,
    docsOk: true,
    probePassCount: 7,
    probeFailCount: 0,
    probeExit1: 0,
    probeExit2: 0,
    probeScriptErrors: 1,
    ownTests: ["sketches/core-loop/tests/beacon_cue_test.gd"],
    ownTestsOk: true,
    plantedFaultCaught: true,
  });
  assert.equal(scriptErrCapped.probe, 20);
  assert.equal(scriptErrCapped.total, 45);

  const zeroWithScriptErr = scoreProbeOutcome({
    patchApplied: true,
    lintOk: true,
    docsOk: true,
    probePassCount: 0,
    probeFailCount: 0,
    probeExit1: 0,
    probeExit2: 0,
    probeScriptErrors: 1,
  });
  assert.equal(zeroWithScriptErr.probe, 0);

  const plantDiff = [
    "diff --git a/sketches/core-loop/tests/unit_suite_test.gd b/sketches/core-loop/tests/unit_suite_test.gd",
    " # PLANT --plant-legacy-save -> [old]",
    "diff --git a/sketches/core-loop/tests/new_cue_test.gd b/sketches/core-loop/tests/new_cue_test.gd",
    "+# PLANT --plant-cue -> [cue check]",
  ].join("\n");
  const addedPlants = extractAddedPlantFlags(plantDiff);
  assert.equal(addedPlants.has("sketches/core-loop/tests/unit_suite_test.gd"), false);
  assert.deepEqual(addedPlants.get("sketches/core-loop/tests/new_cue_test.gd"), [
    { flag: "--plant-cue", check: "cue check" },
  ]);
});

test("parseClaudeTranscript flags leaked pstack plugins, skills, and non-empty mcp_servers in init", () => {
  const leakedInit = JSON.stringify({
    type: "system",
    subtype: "init",
    plugins: [{ name: "pstack@cursor-plugins" }],
    skills: ["pstack:worker", "verify"],
    mcp_servers: [{ name: "godot" }],
  });
  const parsed = parseClaudeTranscript(leakedInit, { id: "B-T1-r1", cond: "B" });
  assert.deepEqual(parsed.leaks, [
    "init:plugin:pstack@cursor-plugins",
    "init:skill:pstack:worker",
    "init:mcp_servers:godot",
  ]);
  const cleanInit = JSON.stringify({
    type: "system",
    subtype: "init",
    plugins: [{ name: "cc-plugin-agents-md" }],
    skills: ["verify"],
    mcp_servers: [],
  });
  assert.deepEqual(parseClaudeTranscript(cleanInit, { id: "B-T1-r1", cond: "B" }).leaks, []);
});

test("mnemonic git diff prefixes (c/ w/) are parsed by probe and canonicalized by sanitizeCodePatch", () => {
  const mnemonicPatch = [
    "diff --git c/sketches/core-loop/tests/beacon_cue_test.gd w/sketches/core-loop/tests/beacon_cue_test.gd",
    "index 1111111..2222222 100644",
    "--- c/sketches/core-loop/tests/beacon_cue_test.gd",
    "+++ w/sketches/core-loop/tests/beacon_cue_test.gd",
    "@@ -0,0 +1,2 @@",
    "+# PLANT --plant-beacon -> [beacon check]",
    "+extends SceneTree",
  ].join("\n");
  assert.deepEqual(extractCandidateTests(mnemonicPatch), [
    "sketches/core-loop/tests/beacon_cue_test.gd",
  ]);
  assert.deepEqual(
    extractAddedPlantFlags(mnemonicPatch).get("sketches/core-loop/tests/beacon_cue_test.gd"),
    [{ flag: "--plant-beacon", check: "beacon check" }],
  );
  const cleaned = sanitizeCodePatch(mnemonicPatch, []);
  assert.match(
    cleaned,
    /^diff --git a\/sketches\/core-loop\/tests\/beacon_cue_test\.gd b\/sketches\/core-loop\/tests\/beacon_cue_test\.gd/m,
  );
  assert.match(cleaned, /^--- a\/sketches\/core-loop\/tests\/beacon_cue_test\.gd/m);
  assert.match(cleaned, /^\+\+\+ b\/sketches\/core-loop\/tests\/beacon_cue_test\.gd/m);
});

test("parseClaudeTranscript sums multiple result events, separates external host config docs, and tracks non-root repo docs", () => {
  const resumedJsonl = [
    JSON.stringify({ type: "system", subtype: "init", model: "claude-sonnet-5-5" }),
    JSON.stringify({
      type: "assistant",
      message: {
        content: [
          {
            type: "tool_use",
            name: "Bash",
            input: { command: "cat /home/alice/.config/agent-prefs/preferences.md README.md" },
          },
        ],
      },
    }),
    JSON.stringify({
      type: "result",
      num_turns: 20,
      usage: {
        input_tokens: 1000,
        cache_creation_input_tokens: 2000,
        cache_read_input_tokens: 5000,
        output_tokens: 400,
      },
    }),
    JSON.stringify({
      type: "result",
      num_turns: 7,
      usage: {
        input_tokens: 300,
        cache_creation_input_tokens: 400,
        cache_read_input_tokens: 1000,
        output_tokens: 150,
      },
    }),
  ].join("\n");

  const parsed = parseClaudeTranscript(resumedJsonl, { id: "C-T2-r2", cond: "C" });
  assert.equal(parsed.turns, 27);
  assert.equal(parsed.inputTokens, 9700);
  assert.equal(parsed.cachedInputTokens, 6000);
  assert.equal(parsed.outputTokens, 550);
  assert.deepEqual(parsed.toolOpenedDocs, ["README.md"]);
  assert.deepEqual(parsed.externalHostConfigDocs, [
    "/home/alice/.config/agent-prefs/preferences.md",
  ]);
  assert.equal(isExternalHostConfigDoc("/home/alice/.config/agent-prefs/preferences.md"), true);
  assert.equal(isExternalHostConfigDoc("scripts/gauntlet/README.md"), false);
  assert.equal(isTrackedNonRootAgentDoc("scripts/gauntlet/README.md"), true);
  assert.equal(isTrackedNonRootAgentDoc("AGENTS.md"), false);
  assert.equal(isTrackedNonRootAgentDoc("tests/fixtures/check-docs/base/README.md"), false);
  assert.equal(isTrackedNonRootAgentDoc(".agents/skills/demo/SKILL.md"), true);
  assert.equal(isTrackedNonRootAgentDoc(".agents/skills/demo/references/lessons.md"), false);
});

test("cli.mjs run rejects concurrency above 6", () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "scrapkeep-ablation-conc-"));
  try {
    fs.writeFileSync(
      path.join(tmp, "preregistration.json"),
      JSON.stringify(makeSamplePrereg({ replicatesPerCell: 1 })),
    );
    const res = spawnSync(process.execPath, [CLI_PATH, "run", "--dir", tmp, "--concurrency", "7"], {
      encoding: "utf8",
      timeout: 10000,
    });
    assert.equal(res.status, 1);
    assert.match(res.stderr, /1\.\.6/);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});
