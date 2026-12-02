#!/usr/bin/env node
import { readFileSync } from "node:fs";
import path from "node:path";

import { isMain, parseCliArgs, writeReceiptOutput } from "../lib/cli.mjs";
import { cleanHead, root } from "./clean-head.mjs";
import { measureAsync as measureSoundLevels } from "./sound-levels-receipt.mjs";
import {
  COMMIT,
  buildSuiteReceipt,
  checkSubReceipt,
  readLogsDir,
  runModelReceipt,
  runSmokeTests,
} from "./test-suite-receipt.mjs";

export const TESTS = ["sound_musical_test", "set_director_test"];

export function buildReceipt(
  logsByTest,
  head,
  { soundLevelsReceipt, soundArbiterReceipt, runnerOkMap = {}, platform = process.platform } = {},
) {
  const extraChecks = [
    checkSubReceipt(soundLevelsReceipt, head, "sound-levels (LUFS, peak, seam)"),
    checkSubReceipt(soundArbiterReceipt, head, "SoundArbiter.tla (sound-arbiter-safe)"),
  ];
  return buildSuiteReceipt({
    suiteName: "3-stem AceSequencer, Sound V4 arbiter, set-director, and audio levels",
    tests: TESTS,
    logsByTest,
    head,
    runnerOkMap,
    extraChecks,
    platform,
  });
}

export async function produce({
  cwd = root,
  head = null,
  logsDir = null,
  soundLevelsPath = null,
  soundArbiterPath = null,
  run = runSmokeTests,
  runLevels = async (dir, resolvedHead) => ({
    ...(await measureSoundLevels(path.join(dir, "sketches/core-loop"))),
    head: resolvedHead,
  }),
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
  const soundLevelsReceipt = soundLevelsPath
    ? JSON.parse(readFileSync(soundLevelsPath, "utf8"))
    : await runLevels(cwd, resolvedHead);
  const soundArbiterReceipt = soundArbiterPath
    ? JSON.parse(readFileSync(soundArbiterPath, "utf8"))
    : runModel(cwd, "sound-arbiter-safe");
  if (logsDir) {
    return buildReceipt(readLogsDir(TESTS, logsDir), resolvedHead, {
      soundLevelsReceipt,
      soundArbiterReceipt,
      platform,
    });
  }
  const ran = run(cwd, TESTS, { prefix: "audio-3stem-dj-" });
  return buildReceipt(ran.logsByTest, resolvedHead, {
    soundLevelsReceipt,
    soundArbiterReceipt,
    runnerOkMap: ran.runnerOkMap,
    platform,
  });
}

export function parseArgs(argv) {
  const { values } = parseCliArgs(argv, {
    values: ["out", "head", "logs", "sound-levels", "sound-arbiter"],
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
    soundLevelsPath: values["sound-levels"] ?? null,
    soundArbiterPath: values["sound-arbiter"] ?? null,
  };
}

async function main(argv) {
  let args;
  let receipt;
  try {
    args = parseArgs(argv);
    receipt = await produce(args);
  } catch (e) {
    console.error(String(e?.message ?? e));
    return 2;
  }
  return writeReceiptOutput(receipt, args.out);
}

if (isMain(import.meta.url)) process.exit(await main(process.argv.slice(2)));
