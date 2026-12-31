import test from "node:test";
import assert from "node:assert/strict";
import { exitOf, judgeRuns, readRuns, saySha } from "./ci-state.mjs";

const job = (name, conclusion, status = "completed") => ({ name, status, conclusion });
const run = (id, event, jobs, status = "completed") => ({ id, event, status, jobs });
const gate = job("CI gate", "success");
const state = (...runs) => judgeRuns(runs).state;

test("green needs the finished gate of a pull request with nothing red or running beside it", () => {
  assert.equal(state(run(1, "pull_request", [gate, job("Model checks", "skipped")])), "green");
  assert.equal(state(run(1, "pull_request", [job("CI gate", "failure")])), "red");
  assert.equal(state(run(1, "pull_request", [gate, job("Godot (3/8)", "failure")])), "red");
  assert.equal(state(run(1, "pull_request", [gate, job("Godot (3/8)", "cancelled")])), "red");
  assert.equal(state(run(1, "pull_request", [gate, job("Node", null, "queued")])), "running");
  assert.equal(state(run(1, "pull_request", [], "queued")), "running");
  assert.equal(state(run(1, "pull_request", [job("CI gate for a draft", "success")])), "missing");
  assert.equal(state(run(1, "pull_request", [job("CI gate", "skipped")])), "missing");
  assert.equal(state(), "missing");
});

test("the gate of a bare push or a hand start proves no game test", () => {
  assert.equal(state(run(1, "push", [gate])), "missing");
  assert.equal(state(run(1, "workflow_dispatch", [gate])), "missing");
  assert.equal(
    state(run(1, "pull_request", [gate]), run(2, "push", [job("Ready", "failure")])),
    "red",
  );
});

test("a newer run replaces an older one of its kind, in any order", () => {
  const old = run(1, "pull_request", [job("Godot (1/4)", "cancelled")]);
  const next = run(2, "pull_request", [gate]);
  assert.equal(state(old, next), "green");
  assert.equal(state(next, old), "green");
});

test("a red job is named, and only green ends with 0", () => {
  const found = judgeRuns([run(1, "pull_request", [job("Node unit tests (1/4)", "failure")])]);
  assert.match(saySha("a".repeat(40), found), /RED \(Node unit tests \(1\/4\)\)$/);
  assert.match(saySha("a".repeat(40), { state: "running", names: [] }), /NOT DONE$/);
  assert.deepEqual(
    ["green", "red", "running", "missing"].map((it) => exitOf({ state: it })),
    [0, 1, 1, 1],
  );
});

test("all pages are read, and no answer is no green", () => {
  const spawn = (_cmd, [, route]) => {
    const page = Number(/[?&]page=(\d+)/.exec(route)[1]);
    const rows = route.includes("/jobs?")
      ? Array.from({ length: page === 1 ? 100 : 3 }, () => gate)
      : [{ id: 7, event: "pull_request", status: "completed" }];
    return { status: 0, stdout: JSON.stringify(rows) };
  };
  assert.equal(readRuns("a", { spawn })[0].jobs.length, 103);
  assert.throws(
    () => readRuns("a", { spawn: () => ({ status: 1, stderr: "403" }) }),
    /did not answer: 403/,
  );
  const gone = { status: 0, stdout: "[]", error: new Error("no gh") };
  assert.throws(() => readRuns("a", { spawn: () => gone }), /did not answer: no gh/);
});
