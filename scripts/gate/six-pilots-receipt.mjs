#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";

import { isMain, parseCliArgs, writeReceiptOutput } from "../lib/cli.mjs";
import { withoutTeardownNoise } from "../lib/exit-noise.mjs";
import { cleanHead, root } from "./clean-head.mjs";
import { parseSmokeLog } from "./shard.mjs";
import {
  checkSubReceipt,
  gradeTestLog,
  injectFailingCheck,
  runModelReceipt,
  runSmokeTests,
} from "./test-suite-receipt.mjs";

export const TEST = "world1_run_test";
export const COMMIT = /^[0-9a-f]{7,40}$/;
export const PILOTS = [
  "pylon_engineer",
  "runner_gunner",
  "demolitions_caster",
  "tarn",
  "tally",
  "remembered_cannon",
];
export const REQUIRED_PILOT_CHECKS = [
  "the run reaches stage 3 and quits 0",
  "the dam's exit is taken",
  "the flume is entered",
  "Brindle's arena is entered",
  "Brindle goes down",
  "stage 3 opens",
  "no script error or ERROR line",
  "stages 1, 2 and 3 in order",
];

const PLANT_LINE = "SCRIPT ERROR: planted kit error in pylon_engineer";

export function injectPlantedScriptError(logText) {
  const text = String(logText ?? "");
  const lines = text.split("\n");
  const idx = lines.findIndex((l) => l.startsWith(`[${PILOTS[0]}: `));
  if (idx >= 0) {
    lines.splice(idx + 1, 0, PLANT_LINE);
    return lines.join("\n");
  }
  return `${PLANT_LINE}\n${text}`;
}

export function gradeWorld1Log(logText, { platform = process.platform } = {}) {
  const cleaned = withoutTeardownNoise(String(logText ?? ""), platform);
  const lines = cleaned.split("\n");
  const failedLines = lines.filter((l) => l.trimEnd().endsWith("-> FAIL"));
  const errorLines = lines.filter((l) => /^(?:\s*SCRIPT ERROR|ERROR)\b/.test(l));
  const verdictMatch = /^world1_run_test: PASS \((\d+) checks(?:, (\d+) skipped)?\)/m.exec(cleaned);
  const verdictPass = Boolean(verdictMatch);
  const checks = verdictMatch ? Number(verdictMatch[1]) : 0;
  const skipped = verdictMatch && verdictMatch[2] ? Number(verdictMatch[2]) : 0;

  const cleanPilots = [];
  const missingPilots = [];
  const failedPilots = [];
  for (const pilot of PILOTS) {
    const prefix = `[${pilot}: `;
    const pilotLines = lines.filter((l) => l.startsWith(prefix));
    const pilotFails = pilotLines.filter((l) => l.trimEnd().endsWith("-> FAIL"));
    const missingChecks = REQUIRED_PILOT_CHECKS.filter(
      (check) =>
        !pilotLines.some(
          (l) => l.startsWith(`[${pilot}: ${check}]`) && l.trimEnd().endsWith("-> PASS"),
        ),
    );
    if (pilotFails.length > 0) failedPilots.push(pilot);
    else if (missingChecks.length > 0) missingPilots.push(pilot);
    else cleanPilots.push(pilot);
  }

  const ok =
    verdictPass &&
    skipped === 0 &&
    failedLines.length === 0 &&
    errorLines.length === 0 &&
    cleanPilots.length === PILOTS.length;

  return {
    ok,
    verdictPass,
    checks,
    skipped,
    failedLines,
    errorLines,
    cleanPilots,
    missingPilots,
    failedPilots,
  };
}

export function buildReceipt(logText, head, { runnerOk = true, platform = process.platform } = {}) {
  const graded = gradeWorld1Log(logText, { platform });
  const planted = gradeWorld1Log(injectPlantedScriptError(logText), { platform });
  const plantCaught = !planted.ok && planted.errorLines.some((line) => line.includes(PLANT_LINE));
  const pass = Boolean(runnerOk) && graded.ok && plantCaught;
  const issues = [];
  if (!runnerOk) issues.push("runner exited non-zero");
  if (!graded.verdictPass) issues.push("no world1_run_test PASS verdict line");
  if (graded.skipped > 0) issues.push(`${graded.skipped} skipped check(s)`);
  if (graded.failedPilots.length) issues.push(`failed pilot(s): ${graded.failedPilots.join(", ")}`);
  if (graded.missingPilots.length)
    issues.push(`incomplete pilot(s): ${graded.missingPilots.join(", ")}`);
  if (graded.failedLines.length)
    issues.push(
      `${graded.failedLines.length} FAIL line(s): ${graded.failedLines[0].slice(0, 120)}`,
    );
  if (graded.errorLines.length)
    issues.push(`${graded.errorLines.length} error line(s): ${graded.errorLines[0].slice(0, 120)}`);
  const plantNote = plantCaught
    ? "plant: injected SCRIPT ERROR rejected"
    : "plant: injected SCRIPT ERROR was not rejected";
  const measured =
    issues.length === 0
      ? `all ${PILOTS.length} of ${PILOTS.length} pilots (${PILOTS.join(", ")}) cleared world1_run_test (${graded.checks} checks, 0 errors); ${plantNote}`
      : `${graded.cleanPilots.length} of ${PILOTS.length} pilots clean; ${issues.join("; ")}; ${plantNote}`;
  return { head, pass, measured, plant_caught: plantCaught };
}

export function runWorld1Test(cwd = root) {
  const logsDir = mkdtempSync(path.join(os.tmpdir(), "six-pilots-"));
  try {
    const res = spawnSync(
      process.execPath,
      [path.join(cwd, "scripts", "sketch-smoke.mjs"), "--sketch", "core-loop", "--test", TEST],
      {
        cwd,
        env: { ...process.env, SMOKE_LOG_DIR: logsDir },
        encoding: "utf8",
        maxBuffer: 1 << 26,
      },
    );
    const line = parseSmokeLog(String(res.stdout ?? "")).find((r) => r.test === TEST);
    const file = path.join(logsDir, `${TEST}.log`);
    const log = existsSync(file)
      ? readFileSync(file, "utf8")
      : `runner exit ${res.status}, no ${TEST}.log`;
    return { ok: res.status === 0 && (line ? line.ok : existsSync(file)), log };
  } finally {
    rmSync(logsDir, { recursive: true, force: true });
  }
}

export const PATCH_TEST = "slice1_patch_and_w1_craft_test";

export function buildAlphaReceipt(
  world1Log,
  patchLog,
  weaponCadenceReceipt,
  head,
  { runnerOk = true, patchRunnerOk = true, platform = process.platform } = {},
) {
  const pilots = buildReceipt(world1Log, head, { runnerOk, platform });
  const patch = gradeTestLog(PATCH_TEST, patchLog, { runnerOk: patchRunnerOk, platform });
  const plantedPatch = gradeTestLog(
    PATCH_TEST,
    injectFailingCheck(patchLog, "planted: patch kit fault"),
    { runnerOk: true, platform },
  );
  const cadence = checkSubReceipt(weaponCadenceReceipt, head, "WeaponCadence.tla");
  const plantCaught = pilots.plant_caught && !plantedPatch.ok && cadence.plantCaught;
  const pass = pilots.pass && patch.ok && cadence.ok && plantCaught;
  const problems = [];
  if (!pilots.pass) problems.push(pilots.measured);
  if (!patch.ok) problems.push(patch.reason);
  if (!cadence.ok) problems.push(cadence.reason);
  const measured =
    problems.length === 0
      ? `${pilots.measured}; Patch (${PATCH_TEST}, ${patch.checks} checks) PASS; WeaponCadence.tla PASS`
      : problems.join("; ");
  return { head, pass, measured, plant_caught: plantCaught };
}

export function produce({
  cwd = root,
  head = null,
  logPath = null,
  alpha = false,
  patchLogPath = null,
  weaponCadencePath = null,
  run = runWorld1Test,
  runExtra = runSmokeTests,
  runModel = runModelReceipt,
  platform = process.platform,
} = {}) {
  if (logPath) {
    if (typeof head !== "string" || !COMMIT.test(head)) {
      throw new Error("--head <7..40 hex sha> is required when using --log");
    }
    if (!existsSync(logPath)) {
      throw new Error(`log file not found: ${logPath}`);
    }
    const world1Log = readFileSync(logPath, "utf8");
    if (!alpha) return buildReceipt(world1Log, head, { runnerOk: true, platform });
    if (!patchLogPath || !weaponCadencePath) {
      throw new Error(
        "--patch-log and --weapon-cadence are required when using --alpha with --log",
      );
    }
    return buildAlphaReceipt(
      world1Log,
      readFileSync(patchLogPath, "utf8"),
      JSON.parse(readFileSync(weaponCadencePath, "utf8")),
      head,
      { runnerOk: true, patchRunnerOk: true, platform },
    );
  }
  const actualHead = cleanHead(cwd);
  if (head !== null) {
    if (!COMMIT.test(head)) {
      throw new Error(`--head requires 7 to 40 lowercase hex characters; got "${head}"`);
    }
    if (!actualHead.startsWith(head) && !head.startsWith(actualHead)) {
      throw new Error(
        `--head ${head} does not match clean checkout HEAD ${actualHead.slice(0, 12)}`,
      );
    }
  }
  const ran = run(cwd);
  if (!alpha) return buildReceipt(ran.log, actualHead, { runnerOk: ran.ok, platform });
  const patchRan = patchLogPath
    ? {
        logsByTest: { [PATCH_TEST]: readFileSync(patchLogPath, "utf8") },
        runnerOkMap: { [PATCH_TEST]: true },
      }
    : runExtra(cwd, [PATCH_TEST], { prefix: "alpha-patch-pilot-" });
  const weaponCadenceReceipt = weaponCadencePath
    ? JSON.parse(readFileSync(weaponCadencePath, "utf8"))
    : runModel(cwd, "weapon-cadence-safe");
  return buildAlphaReceipt(
    ran.log,
    patchRan.logsByTest[PATCH_TEST],
    weaponCadenceReceipt,
    actualHead,
    {
      runnerOk: ran.ok,
      patchRunnerOk: patchRan.runnerOkMap[PATCH_TEST] !== false,
      platform,
    },
  );
}

export function parseArgs(argv) {
  const { values } = parseCliArgs(argv, {
    flags: ["alpha"],
    values: ["head", "log", "out", "patch-log", "weapon-cadence"],
  });
  if (values.log && !values.head) {
    throw new Error(
      "usage: six-pilots-receipt.mjs [--alpha] --head <sha> --log <world1_run_test.log> [--patch-log <file> --weapon-cadence <file>] [--out <file>]",
    );
  }
  if (values.head && !COMMIT.test(values.head)) {
    throw new Error(`--head requires 7 to 40 lowercase hex characters; got "${values.head}"`);
  }
  return {
    alpha: values.alpha,
    head: values.head ?? null,
    logPath: values.log ?? null,
    out: values.out ?? null,
    patchLogPath: values["patch-log"] ?? null,
    weaponCadencePath: values["weapon-cadence"] ?? null,
  };
}

function main(argv) {
  let args;
  let receipt;
  try {
    args = parseArgs(argv);
    receipt = produce(args);
  } catch (e) {
    console.error(String(e?.message ?? e));
    return 2;
  }
  return writeReceiptOutput(receipt, args.out);
}

if (isMain(import.meta.url)) {
  process.exit(main(process.argv.slice(2)));
}
