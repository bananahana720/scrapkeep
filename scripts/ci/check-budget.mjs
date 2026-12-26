#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { appendFileSync, existsSync, readFileSync } from "node:fs";
import { isMain } from "../lib/cli.mjs";

const TABLE_HEAD =
  "\n| Check | Elapsed | Budget | Status |\n| --- | ---: | ---: | --- |\n";

export function parseBudgetArgs(argv) {
  let label = null;
  let budgetS = null;
  let hardS = null;
  const sep = argv.indexOf("--");
  if (sep < 0) {
    throw new Error("usage: check-budget.mjs --label <name> --budget <seconds> -- <cmd> [args...]");
  }
  const head = argv.slice(0, sep);
  const command = argv.slice(sep + 1);
  if (command.length === 0) throw new Error("missing command after --");
  for (let i = 0; i < head.length; i++) {
    const arg = head[i];
    if (arg === "--label") {
      if (i + 1 >= head.length) throw new Error("--label requires a value");
      label = head[++i];
    } else if (arg === "--budget") {
      if (i + 1 >= head.length) throw new Error("--budget requires a value");
      budgetS = Number(head[++i]);
    } else if (arg === "--hard") {
      if (i + 1 >= head.length) throw new Error("--hard requires a value");
      hardS = Number(head[++i]);
    } else {
      throw new Error(`unknown argument: ${arg}`);
    }
  }
  if (!label) throw new Error("--label is required");
  if (!Number.isFinite(budgetS) || budgetS <= 0) {
    throw new Error("--budget must be a positive number of seconds");
  }
  hardS ??= budgetS;
  if (!Number.isFinite(hardS) || hardS < budgetS) {
    throw new Error("--hard must be a number of seconds at or above --budget");
  }
  return { label, budgetS, hardS, command };
}

export function evaluateBudget({ label, budgetS, hardS = budgetS, elapsedMs, exitCode, signal }) {
  const exactS = elapsedMs / 1000;
  const childOk = exitCode === 0 && !signal;
  const overBudget = exactS > budgetS;
  // Between budget and hard limit the check is reported as slow and stays green: GitHub's machines differ by half in speed.
  const overHard = exactS > hardS;
  const status = !childOk ? "FAIL" : overHard ? "OVER_BUDGET" : overBudget ? "SLOW" : "PASS";
  const ok = childOk && !overHard;
  const elapsedDisplay =
    overBudget && exactS.toFixed(2) === budgetS.toFixed(2) ? exactS.toFixed(3) : exactS.toFixed(2);
  return {
    label,
    budgetS,
    elapsedS: Number(exactS.toFixed(3)),
    elapsedDisplay,
    exitCode: exitCode ?? 1,
    signal: signal ?? null,
    overBudget,
    status,
    ok,
  };
}

export function formatSummaryRow(result) {
  const icon = result.status;
  return `| ${result.label} | ${result.elapsedDisplay}s | ${result.budgetS}s | ${icon} |\n`;
}

export function runWithBudget(
  argv,
  {
    spawn = spawnSync,
    now = () => performance.now(),
    summaryPath = process.env.GITHUB_STEP_SUMMARY,
    log = console.log,
    errLog = console.error,
  } = {},
) {
  const { label, budgetS, hardS, command } = parseBudgetArgs(argv);
  const started = now();
  const child = spawn(command[0], command.slice(1), { stdio: "inherit" });
  const elapsedMs = Math.max(0, now() - started);
  if (child.error) {
    errLog(`budget[${label}]: failed to spawn ${command[0]}: ${child.error.message}`);
    return { exit: 2, result: null };
  }
  const result = evaluateBudget({
    label,
    budgetS,
    hardS,
    elapsedMs,
    exitCode: child.status,
    signal: child.signal,
  });
  log(`budget[${result.label}]: ${result.elapsedDisplay}s / ${result.budgetS}s (${result.status})`);
  if (summaryPath) {
    try {
      const written = existsSync(summaryPath) ? readFileSync(summaryPath, "utf8") : "";
      const inTable = /^\|.*\|\s*$/.test(written.trimEnd().split("\n").at(-1));
      appendFileSync(summaryPath, (inTable ? "" : TABLE_HEAD) + formatSummaryRow(result));
    } catch {}
  }
  if (!result.ok) {
    if (result.overBudget && result.exitCode === 0 && !result.signal) {
      errLog(
        `budget[${result.label}]: exceeded budget (${result.elapsedDisplay}s > ${result.budgetS}s)`,
      );
      return { exit: 1, result };
    }
    return { exit: result.exitCode || 1, result };
  }
  return { exit: 0, result };
}

if (isMain(import.meta.url)) {
  try {
    const { exit } = runWithBudget(process.argv.slice(2));
    process.exitCode = exit;
  } catch (error) {
    console.error(`check-budget: ${error.message}`);
    process.exitCode = 2;
  }
}
