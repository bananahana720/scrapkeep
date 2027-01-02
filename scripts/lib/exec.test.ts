import assert from "node:assert/strict";
import test from "node:test";
import { execAsyncTyped, execSyncTyped, formatProcessFailure } from "./exec.ts";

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

test("execAsyncTyped covers ok, exit, timeout, and spawn_error variants", async (): Promise<void> => {
  const ok = await execAsyncTyped({
    command: process.execPath,
    args: ["-e", "process.stdout.write('async-ok')"],
  });
  assert.equal(ok.ok, true);
  if (ok.ok) assert.equal(ok.stdout, "async-ok");

  const exited = await execAsyncTyped({
    command: process.execPath,
    args: ["-e", "process.stderr.write('err'); process.exit(3)"],
  });
  assert.equal(exited.ok, false);
  if (!exited.ok && exited.kind === "exit") assert.equal(exited.code, 3);
  else assert.fail("expected exit variant");

  const timed = await execAsyncTyped({
    command: process.execPath,
    args: ["-e", "setTimeout(() => {}, 5000)"],
    timeoutMs: 50,
  });
  assert.equal(timed.ok, false);
  if (!timed.ok) assert.equal(timed.kind, "timeout");

  const missing = await execAsyncTyped({
    command: "/nonexistent/binary/scrapkeep-exec-async-test",
  });
  assert.equal(missing.ok, false);
  if (!missing.ok) assert.equal(missing.kind, "spawn_error");
});

test("execAsyncTyped supports onOutput kill (signal) and reset-timeout", async (): Promise<void> => {
  const killed = await execAsyncTyped({
    command: process.execPath,
    args: ["-e", "console.log('STOP_NOW'); setInterval(() => {}, 1000)"],
    killSignal: "SIGTERM",
    onOutput: (chunk) => (chunk.includes("STOP_NOW") ? "kill" : undefined),
  });
  assert.equal(killed.ok, false);
  if (!killed.ok) {
    assert.equal(killed.kind, "signal");
    if (killed.kind === "signal") assert.equal(killed.signal, "SIGTERM");
  }

  const keptAlive = await execAsyncTyped({
    command: "/bin/sh",
    args: ["-c", "for i in 1 2 3 4; do echo tick; sleep 0.25; done"],
    timeoutMs: 700,
    onOutput: (chunk, stream) =>
      stream === "stdout" && chunk.includes("tick") ? "reset-timeout" : undefined,
  });
  assert.equal(keptAlive.ok, true);

  const closedEarly = await execAsyncTyped({
    command: "/bin/sh",
    args: ["-c", "exit 0"],
    input: "x".repeat(256 * 1024),
  });
  assert.equal(closedEarly.ok, true);
});
