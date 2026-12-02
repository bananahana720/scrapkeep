#!/usr/bin/env node
import { readFileSync } from "node:fs";

import { isMain, parseCliArgs, writeReceiptOutput } from "../lib/cli.mjs";
import { root } from "./clean-head.mjs";
import {
  COMMIT,
  gradeBuildTxt,
  mismatchedCommit,
  produce as produceInstalled,
} from "./installed-build-receipt.mjs";
import { produce as produceReleaseGate } from "./release-gate-receipt.mjs";

export function combineReceipts(releaseGate, installedBuild, head) {
  if (typeof head !== "string" || !COMMIT.test(head)) {
    throw new Error(`--head requires 7 to 40 lowercase hex characters; got "${head ?? ""}"`);
  }
  const rgOk = Boolean(releaseGate?.pass) && releaseGate?.plant_caught === true;
  const ibOk = Boolean(installedBuild?.pass) && installedBuild?.plant_caught === true;
  const plantCaught = releaseGate?.plant_caught === true && installedBuild?.plant_caught === true;
  const pass = rgOk && ibOk;
  const parts = [
    releaseGate?.measured ?? "release gate missing",
    installedBuild?.measured ?? "installed build missing",
  ];
  return {
    head,
    pass,
    measured: parts.join("; "),
    plant_caught: plantCaught,
  };
}

export function produce({
  planPath,
  head,
  appImagePath = undefined,
  releaseReceiptPath = null,
  installedReceiptPath = null,
  cwd = root,
} = {}) {
  const releaseGate = releaseReceiptPath
    ? JSON.parse(readFileSync(releaseReceiptPath, "utf8"))
    : produceReleaseGate({ planPath, head, cwd });
  const installedBuild = installedReceiptPath
    ? JSON.parse(readFileSync(installedReceiptPath, "utf8"))
    : produceInstalled({ appImage: appImagePath, head });
  const mismatch = gradeBuildTxt(`commit: ${mismatchedCommit(head)}\ndirty: false\n`, head);
  if (mismatch.ok) {
    installedBuild.plant_caught = false;
  }
  return combineReceipts(releaseGate, installedBuild, head);
}

export function parseArgs(argv) {
  const { values } = parseCliArgs(argv, {
    values: ["plan", "head", "appimage", "release-receipt", "installed-receipt", "out"],
  });
  if (!values.head || !COMMIT.test(values.head)) {
    throw new Error(`--head requires 7 to 40 lowercase hex characters; got "${values.head ?? ""}"`);
  }
  if (!values["release-receipt"] && !values.plan) {
    throw new Error("--plan <gate-plan.md> or --release-receipt <file> is required");
  }
  return {
    planPath: values.plan ?? null,
    head: values.head,
    appImagePath: values.appimage ?? undefined,
    releaseReceiptPath: values["release-receipt"] ?? null,
    installedReceiptPath: values["installed-receipt"] ?? null,
    out: values.out ?? null,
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
