#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { appendFileSync } from "node:fs";
import { isMain } from "../lib/cli.mjs";

const SHORT_MAX_S = 30;
const FAIL_FACTOR = 3;

// quirk: how long a check takes says as much about the machine as about the change, so over its budget it only warns.
// quirk: a short one still fails at three times its budget, twice in a row: no machine is that slow, but a check that
// quirk: reads far too much is. A long one has the job's own timeout-minutes.
const failsAboveMs = (budgetS) =>
  budgetS <= SHORT_MAX_S ? budgetS * FAIL_FACTOR * 1000 : Infinity;

export function parseBudgetArgs(argv) {
  let label = null;
  let budgetS = null;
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
    } else {
      throw new Error(`unknown argument: ${arg}`);
    }
  }
  if (!label) throw new Error("--label is required");
  if (!Number.isFinite(budgetS) || budgetS <= 0) {
    throw new Error("--budget must be a positive number of seconds");
  }
  return { label, budgetS, command };
}

export function evaluateBudget({ label, budgetS, elapsedMs, exitCode, signal }) {
  const exactS = elapsedMs / 1000;
  const childOk = exitCode === 0 && !signal;
  const overBudget = exactS > budgetS;
  const status = !childOk ? "FAIL" : overBudget ? "OVER_BUDGET" : "PASS";
  const ok = childOk && !overBudget;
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
  const icon = result.ok ? "PASS" : result.status;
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
  const { label, budgetS, command } = parseBudgetArgs(argv);
  const measure = () => {
    const started = now();
    const child = spawn(command[0], command.slice(1), { stdio: "inherit" });
    return { child, elapsedMs: Math.max(0, now() - started) };
  };
  let { child, elapsedMs } = measure();
  const isTooSlow = () => !child.error && child.status === 0 && elapsedMs > failsAboveMs(budgetS);
  if (isTooSlow()) {
    log(
      `budget[${label}]: ${(elapsedMs / 1000).toFixed(2)}s is far over ${budgetS}s, measuring again`,
    );
    const again = measure();
    child = again.child;
    elapsedMs = Math.min(elapsedMs, again.elapsedMs);
  }
  if (child.error) {
    errLog(`budget[${label}]: failed to spawn ${command[0]}: ${child.error.message}`);
    return { exit: 2, result: null };
  }
  const result = evaluateBudget({
    label,
    budgetS,
    elapsedMs,
    exitCode: child.status,
    signal: child.signal,
  });
  log(`budget[${result.label}]: ${result.elapsedDisplay}s / ${result.budgetS}s (${result.status})`);
  if (summaryPath) {
    try {
      appendFileSync(summaryPath, formatSummaryRow(result));
    } catch {}
  }
  if (!result.ok) {
    if (result.overBudget && result.exitCode === 0 && !result.signal) {
      if (!isTooSlow()) {
        log(
          `::warning title=${result.label} is slow::passed, but took ${result.elapsedDisplay}s of ${result.budgetS}s`,
        );
        return { exit: 0, result };
      }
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
