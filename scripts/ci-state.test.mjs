import test from "node:test";
import assert from "node:assert/strict";
import { judgeRuns, readRuns, saySha } from "./ci-state.mjs";

const run = (name, conclusion, status = "completed") => ({ name, status, conclusion });

test("only a finished green gate with nothing red or running beside it is green", () => {
  const state = (...runs) => judgeRuns(runs).state;
  assert.equal(state(run("CI gate", "success"), run("Lint", "success")), "green");
  assert.equal(state(run("CI gate", "success"), run("Model checks", "skipped")), "green");
  assert.equal(state(run("CI gate", "failure")), "red");
  assert.equal(state(run("CI gate", "cancelled")), "red");
  assert.equal(state(run("CI gate", "success"), run("CI gate", "failure")), "red");
  assert.equal(
    state(run("CI gate", "success"), run("Godot affected tests (3/8)", "failure")),
    "red",
  );
  assert.equal(state(run("CI gate", "success"), run("Node", null, "in_progress")), "running");
  assert.equal(state(run("CI gate", null, "queued")), "running");
  assert.equal(state(), "missing");
  assert.equal(
    state(run("CI gate for a draft (mark it ready to run the affected Godot tests)", "success")),
    "missing",
  );
});

test("a red job is named", () => {
  const found = judgeRuns([run("Node unit tests (1/4)", "failure"), run("Lint", null, "queued")]);
  assert.match(saySha("a".repeat(40), found), /RED \(Node unit tests \(1\/4\)\)/);
});

test("all pages are read, and no answer is no green", () => {
  const rows = (count) =>
    JSON.stringify(
      Array.from({ length: count }, () => ({ ...run("x", "success"), app: "github-actions" })),
    );
  const pages = [rows(100), rows(3)];
  assert.equal(readRuns("a", { spawn: () => ({ status: 0, stdout: pages.shift() }) }).length, 103);
  assert.throws(
    () => readRuns("a", { spawn: () => ({ status: 1, stderr: "403" }) }),
    /did not answer: 403/,
  );
});
