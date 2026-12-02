#!/usr/bin/env node
import { readFileSync } from "node:fs";

import { isMain, parseCliArgs, writeReceiptOutput } from "../lib/cli.mjs";
import { cleanHead, root } from "./clean-head.mjs";
import { produce as produceStandIns } from "./stand-ins-receipt.mjs";
import {
  COMMIT,
  buildSuiteReceipt,
  checkSubReceipt,
  readLogsDir,
  runSmokeTests,
} from "./test-suite-receipt.mjs";

export const TESTS = ["colour_cvd_test", "ui_text_floor_test", "reticle_over_pilot_test"];

export const PLANT_PREFIXES = {
  colour_cvd_test: [
    "[planted: the judge names four faults]",
    "[planted: red and blue are not close]",
  ],
};

export function buildReceipt(
  logsByTest,
  head,
  { standInsReceipt, runnerOkMap = {}, platform = process.platform } = {},
) {
  const extraChecks = [checkSubReceipt(standInsReceipt, head, "stand-ins census (PRIM_PLANT)")];
  return buildSuiteReceipt({
    suiteName: "Cutaway look, CVD palette separation, text floor, and zero stand-ins",
    tests: TESTS,
    logsByTest,
    head,
    runnerOkMap,
    plantPrefixesByTest: PLANT_PREFIXES,
    extraChecks,
    platform,
  });
}

export function produce({
  cwd = root,
  head = null,
  logsDir = null,
  standInsPath = null,
  run = runSmokeTests,
  runStandIns = produceStandIns,
  platform = process.platform,
} = {}) {
  const resolvedHead = logsDir ? head : cleanHead(cwd);
  if (typeof resolvedHead !== "string" || !COMMIT.test(resolvedHead)) {
    throw new Error("--head <7..40 hex sha> is required");
  }
  if (
    !logsDir &&
    head !== null &&
    !resolvedHead.startsWith(head) &&
    !head.startsWith(resolvedHead)
  ) {
    throw new Error(
      `--head ${head} does not match clean checkout HEAD ${resolvedHead.slice(0, 12)}`,
    );
  }
  const standInsReceipt = standInsPath
    ? JSON.parse(readFileSync(standInsPath, "utf8"))
    : runStandIns({ cwd });
  if (logsDir) {
    return buildReceipt(readLogsDir(TESTS, logsDir), resolvedHead, { standInsReceipt, platform });
  }
  const ran = run(cwd, TESTS, { prefix: "look-cutaway-cvd-" });
  return buildReceipt(ran.logsByTest, resolvedHead, {
    standInsReceipt,
    runnerOkMap: ran.runnerOkMap,
    platform,
  });
}

export function parseArgs(argv) {
  const { values } = parseCliArgs(argv, { values: ["out", "head", "logs", "stand-ins"] });
  if (values.head && !COMMIT.test(values.head)) {
    throw new Error(`--head requires 7 to 40 lowercase hex characters; got "${values.head}"`);
  }
  if (values.logs && !values.head) {
    throw new Error("--head <sha> is required when --logs is set");
  }
  return {
    out: values.out ?? null,
    head: values.head ?? null,
    logsDir: values.logs ?? null,
    standInsPath: values["stand-ins"] ?? null,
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

if (isMain(import.meta.url)) process.exit(main(process.argv.slice(2)));
