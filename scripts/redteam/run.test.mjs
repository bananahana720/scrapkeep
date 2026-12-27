import assert from "node:assert/strict";
import test from "node:test";
import { parsePlaceholderGateResult, runPlaceholderGate } from "./run.mjs";

test("parsePlaceholderGateResult counts clean and finding-bearing placeholder-gate runs", () => {
  assert.deepEqual(parsePlaceholderGateResult({ status: 0, stdout: "[]\n", stderr: "" }), {
    total: 0,
    byKind: {},
  });
  assert.deepEqual(
    parsePlaceholderGateResult({
      status: 1,
      stdout: JSON.stringify([{ kind: "text", count: 2 }, { kind: "icon" }, { kind: "text" }]),
      stderr: "",
    }),
    { total: 4, byKind: { text: 3, icon: 1 } },
  );
});

test("parsePlaceholderGateResult fails loudly on subprocess errors, non-zero exit, or invalid JSON", () => {
  assert.throws(
    () => parsePlaceholderGateResult({ error: new Error("ENOENT"), status: null, stdout: "" }),
    /spawn failed: ENOENT/,
  );
  assert.throws(
    () => parsePlaceholderGateResult({ signal: "SIGKILL", status: null, stdout: "[]" }),
    /killed by signal SIGKILL/,
  );
  assert.throws(
    () => parsePlaceholderGateResult({ status: 1, stdout: "", stderr: "SyntaxError: boom" }),
    /exited 1 with invalid JSON.*SyntaxError: boom/,
  );
  assert.throws(
    () => parsePlaceholderGateResult({ status: 0, stdout: "not json", stderr: "" }),
    /exited 0 with invalid JSON/,
  );
  assert.throws(
    () => parsePlaceholderGateResult({ status: 0, stdout: "{}", stderr: "" }),
    /non-array JSON/,
  );
  assert.throws(
    () => parsePlaceholderGateResult({ status: 1, stdout: "[]", stderr: "unexpected error" }),
    /failed with exit 1: unexpected error/,
  );
  assert.throws(
    () =>
      parsePlaceholderGateResult({
        status: 2,
        stdout: '[{"kind":"text"}]',
        stderr: "bad flag",
      }),
    /failed with exit 2: bad flag/,
  );
});

test("runPlaceholderGate forwards execPath and fails loudly when injected spawn fails", () => {
  const seen = [];
  assert.throws(
    () =>
      runPlaceholderGate({
        scriptPath: "/fake/placeholder-gate.mjs",
        execPath: "/fake/node",
        spawnFn: (cmd, args) => {
          seen.push([cmd, args]);
          return { status: 1, stdout: "", stderr: "crash" };
        },
      }),
    /exited 1 with invalid JSON/,
  );
  assert.deepEqual(seen, [
    ["/fake/node", ["/fake/placeholder-gate.mjs", "--json", "--limit", "1000"]],
  ]);
});
