#!/usr/bin/env node
import { readFileSync } from "node:fs";

import { isMain, parseCliArgs, writeReceiptOutput } from "../lib/cli.mjs";
import { cleanHead, root } from "./clean-head.mjs";
import {
  COMMIT,
  buildSuiteReceipt,
  checkSubReceipt,
  readLogsDir,
  runModelReceipt,
  runSmokeTests,
} from "./test-suite-receipt.mjs";

export const TESTS = [
  "pilot_locks_test",
  "slice1_patch_and_w1_craft_test",
  "w50_ui_stage_d_test",
  "w50_player_systems_test",
  "w50_3d_assets_test",
];

export function buildReceipt(
  logsByTest,
  head,
  { rewardsReceipt, earnedReceipt, runnerOkMap = {}, platform = process.platform } = {},
) {
  const extraChecks = [
    checkSubReceipt(rewardsReceipt, head, "Rewards.tla (rewards-banked-once)"),
    checkSubReceipt(earnedReceipt, head, "EarnedSave.tla (earned-save-safe)"),
  ];
  return buildSuiteReceipt({
    suiteName: "Progression and Patch unlock trail",
    tests: TESTS,
    logsByTest,
    head,
    runnerOkMap,
    extraChecks,
    platform,
  });
}

export function produce({
  cwd = root,
  head = null,
  logsDir = null,
  rewardsPath = null,
  earnedPath = null,
  run = runSmokeTests,
  runModel = runModelReceipt,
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
  const rewardsReceipt = rewardsPath
    ? JSON.parse(readFileSync(rewardsPath, "utf8"))
    : runModel(cwd, "rewards-banked-once");
  const earnedReceipt = earnedPath
    ? JSON.parse(readFileSync(earnedPath, "utf8"))
    : runModel(cwd, "earned-save-safe");
  if (logsDir) {
    return buildReceipt(readLogsDir(TESTS, logsDir), resolvedHead, {
      rewardsReceipt,
      earnedReceipt,
      platform,
    });
  }
  const ran = run(cwd, TESTS, { prefix: "progression-patch-" });
  return buildReceipt(ran.logsByTest, resolvedHead, {
    rewardsReceipt,
    earnedReceipt,
    runnerOkMap: ran.runnerOkMap,
    platform,
  });
}

export function parseArgs(argv) {
  const { values } = parseCliArgs(argv, {
    values: ["out", "head", "logs", "rewards", "earned"],
  });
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
    rewardsPath: values.rewards ?? null,
    earnedPath: values.earned ?? null,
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
