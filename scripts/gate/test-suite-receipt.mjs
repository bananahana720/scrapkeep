import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";

import { withoutTeardownNoise } from "../lib/exit-noise.mjs";
import { parseSmokeLog } from "./shard.mjs";

export const COMMIT = /^[0-9a-f]{7,40}$/;

export function commitsMatch(a, b) {
  return (
    typeof a === "string" &&
    typeof b === "string" &&
    COMMIT.test(a) &&
    COMMIT.test(b) &&
    (a.startsWith(b) || b.startsWith(a))
  );
}

export function gradeTestLog(
  test,
  logText,
  { runnerOk = true, platform = process.platform, plantPrefixes = [] } = {},
) {
  const cleaned = withoutTeardownNoise(String(logText ?? ""), platform);
  const lines = cleaned.split("\n");
  const failedLines = lines.filter((l) => l.trimEnd().endsWith("-> FAIL"));
  const errorLines = lines.filter((l) => /^(?:\s*SCRIPT ERROR|ERROR)\b/.test(l));
  const verdictLine = lines.find((l) => new RegExp(`^${test}: PASS\\b`).test(l)) ?? null;
  const verdictPass = Boolean(verdictLine);
  const verdictSkipped = verdictLine ? /\bskipped\b/i.test(verdictLine) : false;
  const checksMatch = verdictLine ? /^.*?: PASS \((\d+) checks/.exec(verdictLine) : null;
  const checks = checksMatch
    ? Number(checksMatch[1])
    : lines.filter((l) => l.trimEnd().endsWith("-> PASS")).length;
  const missingPlants = plantPrefixes.filter(
    (prefix) => !lines.some((l) => l.includes(prefix) && l.trimEnd().endsWith("-> PASS")),
  );
  const ok =
    Boolean(runnerOk) &&
    verdictPass &&
    !verdictSkipped &&
    failedLines.length === 0 &&
    errorLines.length === 0 &&
    missingPlants.length === 0;
  let reason = null;
  if (!ok) {
    if (errorLines.length) reason = `${test}: ${errorLines[0].trim().slice(0, 120)}`;
    else if (failedLines.length) reason = `${test}: ${failedLines[0].slice(0, 120)}`;
    else if (missingPlants.length)
      reason = `${test}: missing planted check(s): ${missingPlants.join(", ")}`;
    else if (!verdictPass) reason = `${test}: no PASS verdict line`;
    else if (verdictSkipped) reason = `${test}: verdict reports skipped checks`;
    else reason = `${test}: runner reported failure`;
  }
  return { ok, test, checks, failedLines, errorLines, missingPlants, reason };
}

export function injectFailingCheck(logText, label = "planted: injected check failure") {
  const text = String(logText ?? "");
  return `[${label}] planted failure -> FAIL\n${text}`;
}

export function gradeSuiteLogs(
  tests,
  logsByTest,
  { runnerOkMap = {}, platform = process.platform, plantPrefixesByTest = {} } = {},
) {
  const grades = tests.map((test) =>
    gradeTestLog(test, logsByTest?.[test] ?? "", {
      runnerOk: runnerOkMap[test] !== false,
      platform,
      plantPrefixes: plantPrefixesByTest[test] ?? [],
    }),
  );
  const ok = grades.every((g) => g.ok);
  const totalChecks = grades.reduce((s, g) => s + g.checks, 0);
  const failures = grades.filter((g) => !g.ok).map((g) => g.reason);
  return { ok, grades, totalChecks, failures };
}

export function buildSuiteReceipt({
  suiteName,
  tests,
  logsByTest,
  head,
  runnerOkMap = {},
  plantPrefixesByTest = {},
  extraChecks = [],
  platform = process.platform,
}) {
  const main = gradeSuiteLogs(tests, logsByTest, {
    runnerOkMap,
    platform,
    plantPrefixesByTest,
  });
  const plantTarget = tests[0];
  const plantedLogs = {
    ...logsByTest,
    [plantTarget]: injectFailingCheck(
      logsByTest?.[plantTarget] ?? "",
      `planted: ${suiteName} fault`,
    ),
  };
  const planted = gradeSuiteLogs(tests, plantedLogs, {
    runnerOkMap,
    platform,
    plantPrefixesByTest,
  });
  const syntheticCaught =
    !planted.ok && planted.failures.some((r) => String(r).includes("planted failure -> FAIL"));
  const extraPassed = extraChecks.every((c) => Boolean(c.ok));
  const extraPlantOk = extraChecks.every((c) => c.plantCaught !== false);
  const plantCaught = syntheticCaught && extraPlantOk;
  const pass = main.ok && extraPassed && plantCaught;
  const problems = [
    ...main.failures,
    ...extraChecks.filter((c) => !c.ok).map((c) => c.reason),
    ...extraChecks.filter((c) => c.plantCaught === false).map((c) => c.plantReason ?? c.reason),
  ];
  const notes = extraChecks.filter((c) => c.ok && c.note).map((c) => c.note);
  const tail = plantCaught
    ? `plant: injected fault caught on ${plantTarget}`
    : "plant: fault was not caught";
  const summary =
    problems.length === 0
      ? `${suiteName}: ${tests.length} of ${tests.length} tests passed (${main.totalChecks} checks${notes.length ? `; ${notes.join("; ")}` : ""}); ${tail}`
      : `${suiteName}: ${problems.join("; ")}; ${tail}`;
  return { head, pass, measured: summary, plant_caught: plantCaught };
}

export function readLogsDir(tests, logsDir) {
  const logsByTest = {};
  for (const test of tests) {
    const file = path.join(logsDir, `${test}.log`);
    logsByTest[test] = existsSync(file) ? readFileSync(file, "utf8") : "";
  }
  return logsByTest;
}

export function runSmokeTests(cwd, tests, { prefix = "alpha-suite-" } = {}) {
  const logsDir = mkdtempSync(path.join(os.tmpdir(), prefix));
  try {
    const args = [path.join(cwd, "scripts", "sketch-smoke.mjs"), "--sketch", "core-loop"];
    for (const test of tests) args.push("--test", test);
    const res = spawnSync(process.execPath, args, {
      cwd,
      env: { ...process.env, SMOKE_LOG_DIR: logsDir },
      encoding: "utf8",
      maxBuffer: 1 << 26,
    });
    const parsed = parseSmokeLog(String(res.stdout ?? ""));
    const byTest = new Map(parsed.map((r) => [r.test, r]));
    const logsByTest = {};
    const runnerOkMap = {};
    for (const test of tests) {
      const file = path.join(logsDir, `${test}.log`);
      logsByTest[test] = existsSync(file)
        ? readFileSync(file, "utf8")
        : `runner exit ${res.status}, no ${test}.log`;
      const row = byTest.get(test);
      runnerOkMap[test] = res.status === 0 && (row ? row.ok : existsSync(file));
    }
    return { status: res.status ?? 1, logsByTest, runnerOkMap };
  } finally {
    rmSync(logsDir, { recursive: true, force: true });
  }
}

export function checkSubReceipt(receipt, head, label) {
  if (!receipt || typeof receipt !== "object" || Array.isArray(receipt)) {
    return {
      ok: false,
      plantCaught: false,
      reason: `${label}: receipt is missing or not a JSON object`,
    };
  }
  if (!commitsMatch(receipt.head, head)) {
    return {
      ok: false,
      plantCaught: receipt.plant_caught === true,
      reason: `${label}: receipt head ${String(receipt.head ?? "none").slice(0, 12)} does not match ${String(head ?? "none").slice(0, 12)}`,
    };
  }
  if (receipt.plant_caught !== true) {
    return {
      ok: false,
      plantCaught: false,
      reason: `${label}: planted fault was not shown caught`,
      plantReason: `${label}: planted fault was not shown caught`,
    };
  }
  if (receipt.pass !== true) {
    return {
      ok: false,
      plantCaught: true,
      reason: `${label}: failed (${String(receipt.measured ?? "no detail").slice(0, 120)})`,
    };
  }
  return {
    ok: true,
    plantCaught: true,
    note: `${label} PASS`,
  };
}

export function runModelReceipt(cwd, rowId) {
  const tmpDir = mkdtempSync(path.join(os.tmpdir(), `model-${rowId}-`));
  try {
    const res = spawnSync(
      process.execPath,
      [path.join(cwd, "scripts", "gate", "model-receipts.mjs"), "--row", rowId, "--out", tmpDir],
      { cwd, encoding: "utf8", maxBuffer: 1 << 24 },
    );
    const outFile = path.join(tmpDir, `${rowId}.json`);
    if (!existsSync(outFile)) {
      return {
        head: null,
        pass: false,
        plant_caught: false,
        measured: `model-receipts --row ${rowId} exited ${res.status}: ${String(res.stderr ?? "")
          .trim()
          .slice(0, 160)}`,
      };
    }
    return JSON.parse(readFileSync(outFile, "utf8"));
  } finally {
    rmSync(tmpDir, { recursive: true, force: true });
  }
}
