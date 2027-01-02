import assert from "node:assert/strict";
import test from "node:test";
import { execSyncTyped, formatProcessFailure } from "./exec.ts";

test("execSyncTyped returns ok variant on exit 0", (): void => {
  const result = execSyncTyped({
    command: process.execPath,
    args: ["-e", "process.stdout.write('hello')"],
  });
  assert.equal(result.ok, true);
  if (result.ok) {
    assert.equal(result.stdout, "hello");
  }
});

test("execSyncTyped returns exit variant on non-zero status", (): void => {
  const result = execSyncTyped({
    command: process.execPath,
    args: ["-e", "process.stderr.write('boom'); process.exit(7)"],
  });
  assert.equal(result.ok, false);
  if (!result.ok) {
    assert.equal(result.kind, "exit");
    if (result.kind === "exit") {
      assert.equal(result.code, 7);
    }
    assert.match(formatProcessFailure(result), /exited 7: boom/);
  }
});

test("execSyncTyped returns timeout variant when process exceeds timeoutMs", (): void => {
  const result = execSyncTyped({
    command: process.execPath,
    args: ["-e", "setTimeout(() => {}, 5000)"],
    timeoutMs: 50,
  });
  assert.equal(result.ok, false);
  if (!result.ok) {
    assert.equal(result.kind, "timeout");
    assert.match(formatProcessFailure(result), /timed out after 50ms/);
  }
});

test("execSyncTyped returns spawn_error variant for missing binary", (): void => {
  const result = execSyncTyped({
    command: "/nonexistent/binary/scrapkeep-exec-test",
  });
  assert.equal(result.ok, false);
  if (!result.ok) {
    assert.equal(result.kind, "spawn_error");
    assert.match(formatProcessFailure(result), /failed to start:/);
  }
});
