#!/usr/bin/env node
import { readFileSync } from "node:fs";

import { isMain, parseCliArgs, writeReceiptOutput } from "../lib/cli.mjs";
import { cleanHead, root } from "./clean-head.mjs";
import { produce as produceMapStandard } from "./map-standard-receipt.mjs";
import {
  COMMIT,
  buildSuiteReceipt,
  checkSubReceipt,
  readLogsDir,
  runModelReceipt,
  runSmokeTests,
} from "./test-suite-receipt.mjs";

export const TESTS = [
  "park_table_test",
  "park_landmarks_test",
  "park_warden_wiring_test",
  "elite_affix_test",
  "dig_plated_elite_test",
  "living_map_director_elevation_test",
  "neutral_works_experience_test",
  "hazards_hit_everyone_test",
];

export function buildReceipt(
  logsByTest,
  head,
  { mapReceipt, hazardsReceipt, runnerOkMap = {}, platform = process.platform } = {},
) {
  const extraChecks = [
    checkSubReceipt(mapReceipt, head, "World 1 map-standard"),
    checkSubReceipt(hazardsReceipt, head, "HazardCycle.tla (hazards-hit-everyone)"),
  ];
  return buildSuiteReceipt({
    suiteName: "Stages 1-6 parks, Normal elites, haulers, and hazards",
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
  mapReceiptPath = null,
  hazardsPath = null,
  snagReceiptPath = null,
  run = runSmokeTests,
  runMap = produceMapStandard,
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
  const snagReceipt = snagReceiptPath
    ? JSON.parse(readFileSync(snagReceiptPath, "utf8"))
    : undefined;
  const mapReceipt = mapReceiptPath
    ? JSON.parse(readFileSync(mapReceiptPath, "utf8"))
    : runMap({ cwd, snagReceipt });
  const hazardsReceipt = hazardsPath
    ? JSON.parse(readFileSync(hazardsPath, "utf8"))
    : runModel(cwd, "hazards-hit-everyone");
  if (logsDir) {
    return buildReceipt(readLogsDir(TESTS, logsDir), resolvedHead, {
      mapReceipt,
      hazardsReceipt,
      platform,
    });
  }
  const ran = run(cwd, TESTS, { prefix: "stages-elites-haulers-" });
  return buildReceipt(ran.logsByTest, resolvedHead, {
    mapReceipt,
    hazardsReceipt,
    runnerOkMap: ran.runnerOkMap,
    platform,
  });
}

export function parseArgs(argv) {
  const { values } = parseCliArgs(argv, {
    values: ["out", "head", "logs", "map-receipt", "hazards", "snag-receipt"],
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
    mapReceiptPath: values["map-receipt"] ?? null,
    hazardsPath: values.hazards ?? null,
    snagReceiptPath: values["snag-receipt"] ?? null,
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
