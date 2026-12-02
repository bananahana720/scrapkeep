#!/usr/bin/env node
import { isMain, parseCliArgs, writeReceiptOutput } from "../lib/cli.mjs";
import { cleanHead, root } from "./clean-head.mjs";
import { COMMIT, buildSuiteReceipt, readLogsDir, runSmokeTests } from "./test-suite-receipt.mjs";

export const TESTS = [
  "posture_bands_reactor_test",
  "posture_bands_flume_test",
  "posture_bands_swarm_test",
  "posture_bands_swarm_camper_test",
  "posture_bands_mind_test",
  "alpha_posture_bands_test",
  "alpha_posture_bands_w23_test",
  "bot_fairness_test",
];

export const PLANT_PREFIXES = {
  bot_fairness_test: [
    "[F1 drops below the line with the drain planted]",
    "[F2 falls below the line with the fast-ball tax]",
    "[F3 drops below the line with the ringless spawn]",
    "[F1's pooled share drops below the line with the scrap theft planted]",
  ],
};

export function buildReceipt(
  logsByTest,
  head,
  { runnerOkMap = {}, platform = process.platform } = {},
) {
  return buildSuiteReceipt({
    suiteName: "Stages 1-6 Wardens and boss posture bands",
    tests: TESTS,
    logsByTest,
    head,
    runnerOkMap,
    plantPrefixesByTest: PLANT_PREFIXES,
    platform,
  });
}

export function produce({
  cwd = root,
  head = null,
  logsDir = null,
  run = runSmokeTests,
  platform = process.platform,
} = {}) {
  if (logsDir) {
    if (typeof head !== "string" || !COMMIT.test(head)) {
      throw new Error("--head <7..40 hex sha> is required when using --logs");
    }
    return buildReceipt(readLogsDir(TESTS, logsDir), head, { platform });
  }
  const actualHead = cleanHead(cwd);
  if (head !== null && !actualHead.startsWith(head) && !head.startsWith(actualHead)) {
    throw new Error(`--head ${head} does not match clean checkout HEAD ${actualHead.slice(0, 12)}`);
  }
  const ran = run(cwd, TESTS, { prefix: "wardens-posture-" });
  return buildReceipt(ran.logsByTest, actualHead, { runnerOkMap: ran.runnerOkMap, platform });
}

export function parseArgs(argv) {
  const { values } = parseCliArgs(argv, { values: ["out", "head", "logs"] });
  if (values.head && !COMMIT.test(values.head)) {
    throw new Error(`--head requires 7 to 40 lowercase hex characters; got "${values.head}"`);
  }
  if (values.logs && !values.head) {
    throw new Error("--head <sha> is required when --logs is set");
  }
  return { out: values.out ?? null, head: values.head ?? null, logsDir: values.logs ?? null };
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
