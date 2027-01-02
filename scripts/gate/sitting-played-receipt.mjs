#!/usr/bin/env node
import { readFileSync } from "node:fs";
import { isMain, parseCliArgs, writeReceiptOutput } from "../lib/cli.mjs";
import { cleanHead, root } from "./clean-head.mjs";
import {
  COMMIT,
  gradeTestLog,
  injectFailingCheck,
  runSmokeTests,
} from "./test-suite-receipt.mjs";

export const LOOPS = ["heat", "overtime", "called_shot", "marked_hull"];
export const RIDDEN = ["heat", "overtime"];
export const MIN_CHECKS = 20;
export const ELEVATION_TEST = "archetype_synergies_elevation_test";
export const ELEVATION_PLANTS = [
  "[planted negative control: duplicate evolution ingredient caught]",
  "[planted control: single part wakes neither W52 synergy]",
  "[planted control: single part readies no evolution]",
];

const jsonLines = (text, tag) =>
  text
    .split("\n")
    .filter((l) => l.startsWith(`${tag} {`))
    .map((line) => {
      try {
        return JSON.parse(line.slice(tag.length + 1));
      } catch {
        return null;
      }
    });
const jsonAfter = (text, tag) => jsonLines(text, tag)[0] ?? null;
export const MIN_CONTROLS = 2;

export function buildReceipt(text, head) {
  const lines = text.split("\n");
  const failed = lines.filter((l) => l.endsWith("-> FAIL"));
  const passed = lines.filter((l) => l.endsWith("-> PASS"));
  const run = jsonAfter(text, "RECEIPT");
  const controls = jsonLines(text, "CONTROL");
  const fired = run?.fired ?? {};
  const missing = LOOPS.filter((l) => fired[l] !== true);
  const offs = controls.map((c) => c?.off);
  const caughtOne = (control) =>
    Boolean(
      run &&
      control &&
      LOOPS.includes(control.off) &&
      fired[control.off] === true &&
      control.fired?.[control.off] === false &&
      LOOPS.filter((l) => l !== control.off && !RIDDEN.includes(l)).every(
        (l) => control.fired?.[l] === fired[l],
      ),
    );
  const caught =
    controls.length >= MIN_CONTROLS &&
    new Set(offs).size === controls.length &&
    controls.every(caughtOne);
  const checks = passed.length + failed.length;
  const pass =
    Boolean(run) &&
    failed.length === 0 &&
    checks >= MIN_CHECKS &&
    missing.length === 0 &&
    caught;
  let measured;
  if (!run) measured = "no RECEIPT line: the played run did not finish";
  else if (failed.length)
    measured = `${failed.length} check(s) failed: ${failed[0].slice(0, 120)}`;
  else if (checks < MIN_CHECKS)
    measured = `only ${checks} check lines, the test stopped early`;
  else if (missing.length)
    measured = `${LOOPS.length - missing.length} of ${LOOPS.length} loops fired; not fired: ${missing.join(", ")} (${run.seconds} s)`;
  else
    measured = `${LOOPS.length} of ${LOOPS.length} loops fired in a played run to Brindle (${run.seconds} s); with ${offs.join(" off, and with ")} off each read as not fired`;
  return { head, pass, measured, plant_caught: caught };
}

export function buildAlphaReceipt(
  sittingText,
  elevationText,
  head,
  {
    sittingRunnerOk = true,
    elevationRunnerOk = true,
    platform = process.platform,
  } = {},
) {
  const base = buildReceipt(sittingText, head);
  const elev = gradeTestLog(ELEVATION_TEST, elevationText, {
    runnerOk: elevationRunnerOk,
    platform,
    plantPrefixes: ELEVATION_PLANTS,
  });
  const plantedElev = gradeTestLog(
    ELEVATION_TEST,
    injectFailingCheck(elevationText, "planted: synergy check"),
    { runnerOk: true, platform, plantPrefixes: ELEVATION_PLANTS },
  );
  const synthCaught = !plantedElev.ok;
  const plantCaught =
    base.plant_caught && elev.missingPlants.length === 0 && synthCaught;
  const pass = base.pass && sittingRunnerOk && elev.ok && plantCaught;
  const measured = !sittingRunnerOk
    ? `${base.measured}; sitting_played_run_test runner failed`
    : elev.ok
      ? `${base.measured}; ${ELEVATION_TEST} PASS (${elev.checks} checks, 3 archetypes >= 1.5x, planted controls caught)`
      : `${base.measured}; ${elev.reason}`;
  return { head, pass, measured, plant_caught: plantCaught };
}

export function produce({
  cwd = root,
  head = null,
  logPath = null,
  elevationLogPath = null,
  runAll = false,
  run = runSmokeTests,
  platform = process.platform,
} = {}) {
  if (!runAll && logPath) {
    if (typeof head !== "string" || !COMMIT.test(head)) {
      throw new Error("--head <7..40 hex sha> is required");
    }
    const sittingText = readFileSync(logPath, "utf8");
    if (!elevationLogPath) return buildReceipt(sittingText, head);
    return buildAlphaReceipt(
      sittingText,
      readFileSync(elevationLogPath, "utf8"),
      head,
      {
        platform,
      },
    );
  }
  const actualHead = cleanHead(cwd);
  if (
    head !== null &&
    !actualHead.startsWith(head) &&
    !head.startsWith(actualHead)
  ) {
    throw new Error(
      `--head ${head} does not match clean checkout HEAD ${actualHead.slice(0, 12)}`,
    );
  }
  const ran = run(cwd, ["sitting_played_run_test", ELEVATION_TEST], {
    prefix: "alpha-synergies-",
  });
  return buildAlphaReceipt(
    ran.logsByTest.sitting_played_run_test,
    ran.logsByTest[ELEVATION_TEST],
    actualHead,
    {
      sittingRunnerOk: ran.runnerOkMap.sitting_played_run_test !== false,
      elevationRunnerOk: ran.runnerOkMap[ELEVATION_TEST] !== false,
      platform,
    },
  );
}

export function parseArgs(argv) {
  const { values } = parseCliArgs(argv, {
    flags: ["run"],
    values: ["log", "elevation-log", "head", "out"],
  });
  if (values.head && !COMMIT.test(values.head)) {
    throw new Error(
      `--head requires 7 to 40 lowercase hex characters; got "${values.head}"`,
    );
  }
  if (!values.run && (!values.log || !values.head)) {
    throw new Error(
      "usage: sitting-played-receipt.mjs --log <test output> [--elevation-log <elevation output>] --head <commit> [--out <file>] (or --run on clean checkout)",
    );
  }
  return {
    runAll: values.run,
    logPath: values.log ?? null,
    elevationLogPath: values["elevation-log"] ?? null,
    head: values.head ?? null,
    out: values.out ?? null,
  };
}

function main(argv) {
  let args;
  let receipt;
  try {
    args = parseArgs(argv);
    receipt = produce(args);
  } catch (error) {
    console.error(`sitting-played-receipt: ${error.message}`);
    return 2;
  }
  return writeReceiptOutput(receipt, args.out);
}

if (isMain(import.meta.url)) process.exit(main(process.argv.slice(2)));
