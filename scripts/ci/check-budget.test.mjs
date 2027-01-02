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
  assert.deepEqual(parsed, { label: "lint", budgetS: 5, command: ["npm", "run", "sketch:lint"] });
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

test("runWithBudget handles over-budget, child exit code, spawn error and summary output", () => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "budget-test-"));
  const summary = path.join(tmp, "summary.md");
  try {
    const ticks = [1000, 7500, 8000, 14700];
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

test("a short check is too slow only when a second measurement is too; a long one runs once and only warns", () => {
  const go = (budget, seconds, status = [0, 0]) => {
    let clock = 0;
    let runs = 0;
    let warned = false;
    const { exit } = runWithBudget(["--label", "x", "--budget", String(budget), "--", "cmd"], {
      spawn: () => {
        clock += seconds[runs] * 1000;
        const code = status[runs++];
        return { status: code, signal: code === null ? "SIGKILL" : null };
      },
      now: () => clock,
      summaryPath: null,
      log: (line) => (warned ||= line.startsWith("::warning")),
      errLog: () => {},
    });
    return { exit, runs, warned };
  };
  assert.deepEqual(go(5, [5.2, 4.1]), { exit: 0, runs: 2, warned: false });
  assert.deepEqual(go(5, [5.2, 5.3]), { exit: 1, runs: 2, warned: false });
  assert.deepEqual(go(5, [5.2, 4.1], [0, 1]), { exit: 1, runs: 2, warned: false });
  assert.deepEqual(go(5, [4.0]), { exit: 0, runs: 1, warned: false });
  assert.deepEqual(go(5, [5.2], [1]), { exit: 1, runs: 1, warned: false });
  assert.deepEqual(go(900, [901]), { exit: 0, runs: 1, warned: true });
  assert.deepEqual(go(900, [901], [1]), { exit: 1, runs: 1, warned: false });
  assert.deepEqual(go(900, [901], [null]), { exit: 1, runs: 1, warned: false });
  assert.deepEqual(go(900, [899]), { exit: 0, runs: 1, warned: false });
});

test("on GitHub a failed or too slow step says so in an error line, a passing one does not", (t) => {
  const before = process.env.GITHUB_ACTIONS;
  t.after(() => {
    if (before === undefined) delete process.env.GITHUB_ACTIONS;
    else process.env.GITHUB_ACTIONS = before;
  });
  process.env.GITHUB_ACTIONS = "true";
  const said = (status, seconds) => {
    let clock = 0;
    const lines = [];
    runWithBudget(["--label", "x", "--budget", "5", "--", "cmd"], {
      spawn: () => {
        clock += seconds * 1000;
        return { status, signal: null };
      },
      now: () => clock,
      summaryPath: null,
      log: (line) => lines.push(line),
      errLog: () => {},
    });
    return lines.filter((line) => line.startsWith("::error"));
  };
  assert.deepEqual(said(1, 1), ["::error title=x::failed after 1.00 s"]);
  assert.deepEqual(said(0, 6), ["::error title=x::took 6.00 s, 5 s is the limit"]);
  assert.deepEqual(said(0, 1), []);
});
