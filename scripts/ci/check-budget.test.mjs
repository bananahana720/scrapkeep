import test from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  evaluateBudget,
  formatSummaryRow,
  parseBudgetArgs,
  runWithBudget,
} from "./check-budget.mjs";

test("parseBudgetArgs parses label, budget and command", () => {
  const parsed = parseBudgetArgs([
    "--label",
    "lint",
    "--budget",
    "5",
    "--",
    "npm",
    "run",
    "sketch:lint",
  ]);
  assert.deepEqual(parsed, {
    label: "lint",
    budgetS: 5,
    hardS: 5,
    command: ["npm", "run", "sketch:lint"],
  });
});

test("parseBudgetArgs rejects missing separator, empty/missing values or command", () => {
  assert.throws(() => parseBudgetArgs(["--label", "x", "--budget", "5"]), /usage:/);
  assert.throws(() => parseBudgetArgs(["--budget", "5", "--", "true"]), /--label/);
  assert.throws(() => parseBudgetArgs(["--label", "", "--budget", "5", "--", "true"]), /--label/);
  assert.throws(() => parseBudgetArgs(["--label", "x", "--budget", "0", "--", "true"]), /positive/);
  assert.throws(() => parseBudgetArgs(["--label", "x", "--budget", "5", "--"]), /missing command/);
});

test("evaluateBudget handles pass, over-budget millisecond boundary, signal and failure", () => {
  const pass = evaluateBudget({
    label: "lint",
    budgetS: 5,
    elapsedMs: 1234,
    exitCode: 0,
    signal: null,
  });
  assert.equal(pass.ok, true);
  assert.equal(pass.status, "PASS");
  assert.equal(pass.elapsedDisplay, "1.23");

  const boundary = evaluateBudget({
    label: "lint",
    budgetS: 5,
    elapsedMs: 5001,
    exitCode: 0,
    signal: null,
  });
  assert.equal(boundary.ok, false);
  assert.equal(boundary.overBudget, true);
  assert.equal(boundary.elapsedDisplay, "5.001");

  const killed = evaluateBudget({
    label: "lint",
    budgetS: 5,
    elapsedMs: 200,
    exitCode: null,
    signal: "SIGTERM",
  });
  assert.equal(killed.ok, false);
  assert.equal(killed.status, "FAIL");
  assert.equal(killed.signal, "SIGTERM");
});

test("between budget and hard limit a check is slow but green, past the hard limit it is red", () => {
  const at = (elapsedMs, exitCode = 0) =>
    evaluateBudget({ label: "lint", budgetS: 5, hardS: 20, elapsedMs, exitCode, signal: null });
  assert.deepEqual([at(6900).ok, at(6900).status], [true, "SLOW"]);
  assert.deepEqual([at(20_001).ok, at(20_001).status], [false, "OVER_BUDGET"]);
  assert.deepEqual([at(6900, 1).ok, at(6900, 1).status], [false, "FAIL"]);
  assert.match(formatSummaryRow(at(6900)), /SLOW/);
  assert.throws(
    () => parseBudgetArgs(["--label", "x", "--budget", "5", "--hard", "4", "--", "true"]),
    /--hard/,
  );
});

test("runWithBudget handles over-budget, child exit code, spawn error and summary output", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "budget-test-"));
  const summary = path.join(tmp, "summary.md");
  try {
    const ticks = [1000, 7500];
    let i = 0;
    const slow = runWithBudget(["--label", "lint", "--budget", "5", "--", "echo", "hi"], {
      spawn: () => ({ status: 0, signal: null }),
      now: () => ticks[i++],
      summaryPath: summary,
      log: () => {},
      errLog: () => {},
    });
    assert.equal(slow.exit, 1);
    assert.equal(slow.result.status, "OVER_BUDGET");
    assert.match(readFileSync(summary, "utf8"), /\| lint \| 6\.50s \| 5s \| OVER_BUDGET \|/);

    const failTicks = [1000, 1100];
    let j = 0;
    const fail = runWithBudget(["--label", "lint", "--budget", "5", "--", "false"], {
      spawn: () => ({ status: 3, signal: null }),
      now: () => failTicks[j++],
      summaryPath: "",
      log: () => {},
      errLog: () => {},
    });
    assert.equal(fail.exit, 3);
    assert.match(formatSummaryRow(fail.result), /\| lint \| 0\.10s \| 5s \| FAIL \|/);

    const err = runWithBudget(["--label", "lint", "--budget", "5", "--", "missing-bin"], {
      spawn: () => ({ status: null, signal: null, error: new Error("ENOENT") }),
      now: () => 0,
      summaryPath: "",
      log: () => {},
      errLog: () => {},
    });
    assert.equal(err.exit, 2);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("a row starts its own table when the summary does not end in one", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "check-budget-head-"));
  try {
    const summaryPath = path.join(dir, "summary.md");
    const run = () =>
      runWithBudget(["--label", "x", "--budget", "5", "--", process.execPath, "-e", "0"], {
        summaryPath,
        log: () => {},
      });
    run();
    run();
    const text = readFileSync(summaryPath, "utf8");
    assert.equal(text.match(/\| Check \|/g).length, 1);
    assert.equal(text.match(/\| x \|/g).length, 2);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
