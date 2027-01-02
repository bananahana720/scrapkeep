import assert from "node:assert/strict";
import { chmodSync, existsSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  classifyGodotVerdict,
  withGodotRun,
  withGodotRunSync,
  type ProcessResult,
} from "./godot-runner.ts";
import { KEPT_MARK } from "./run-state.ts";

function makeFakeGodot(dir: string): string {
  const bin = path.join(dir, "fake-godot.sh");
  writeFileSync(
    bin,
    [
      "#!/bin/sh",
      'echo "DATA=$XDG_DATA_HOME"',
      'case "$1" in',
      '  fail) echo "bad" >&2; exit 2 ;;',
      '  script-err) echo "SCRIPT ERROR: boom" >&2; exit 0 ;;',
      '  *) echo "check -> PASS"; exit 0 ;;',
      "esac",
      "",
    ].join("\n"),
  );
  chmodSync(bin, 0o755);
  return bin;
}

test("withGodotRun isolates XDG_DATA_HOME under artifacts/local and cleans up on pass and throw", async (): Promise<void> => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "godot-runner-test-"));
  try {
    const fakeBin = makeFakeGodot(tmp);
    let seenState = "";
    const out = await withGodotRun(
      { label: "unit check", repoRoot: tmp, godotBin: fakeBin, keep: false, cleanup: "always" },
      async (ctx) => {
        seenState = ctx.stateDir;
        assert.ok(seenState.startsWith(path.join(tmp, "artifacts", "local", "unit-check")));
        assert.equal(existsSync(seenState), true);
        const res = await ctx.run(["ok"]);
        assert.equal(res.ok, true);
        if (res.ok) assert.match(res.stdout, new RegExp(`DATA=${seenState}/data`));
        return "done";
      },
    );
    assert.equal(out, "done");
    assert.equal(existsSync(seenState), false);

    let thrownState = "";
    await assert.rejects(
      withGodotRun(
        { label: "throw-case", repoRoot: tmp, godotBin: fakeBin, keep: false, cleanup: "always" },
        async (ctx) => {
          thrownState = ctx.stateDir;
          assert.equal(existsSync(thrownState), true);
          throw new Error("boom");
        },
      ),
      /boom/,
    );
    assert.equal(existsSync(thrownState), false);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("withGodotRun respects cleanup on_clean and keep true policies", async (): Promise<void> => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "godot-runner-policy-"));
  try {
    const fakeBin = makeFakeGodot(tmp);
    let keptDir = "";
    await withGodotRun(
      { label: "keep-me", repoRoot: tmp, godotBin: fakeBin, keep: true, cleanup: "always" },
      async (ctx) => {
        keptDir = ctx.stateDir;
        await ctx.run(["ok"]);
      },
    );
    assert.equal(existsSync(keptDir), true);
    assert.equal(existsSync(path.join(keptDir, KEPT_MARK)), true);

    let cleanDir = "";
    await withGodotRun(
      { label: "on-clean", repoRoot: tmp, godotBin: fakeBin, keep: false, cleanup: "on_clean" },
      async (ctx) => {
        cleanDir = ctx.stateDir;
        await ctx.run(["ok"]);
      },
    );
    assert.equal(existsSync(cleanDir), false);

    let errDir = "";
    await withGodotRun(
      { label: "on-clean-err", repoRoot: tmp, godotBin: fakeBin, keep: false, cleanup: "on_clean" },
      async (ctx) => {
        errDir = ctx.stateDir;
        await ctx.run(["script-err"]);
      },
    );
    assert.equal(existsSync(errDir), true);
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("withGodotRunSync executes synchronously and cleans up state directory", (): void => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "godot-runner-sync-"));
  try {
    const fakeBin = makeFakeGodot(tmp);
    let syncDir = "";
    const res = withGodotRunSync(
      { label: "sync-run", repoRoot: tmp, godotBin: fakeBin, keep: false, cleanup: "always" },
      (ctx) => {
        syncDir = ctx.stateDir;
        return ctx.runSync(["fail"]);
      },
    );
    assert.equal(res.ok, false);
    if (!res.ok && res.kind === "exit") assert.equal(res.code, 2);
    assert.equal(existsSync(syncDir), false);
    assert.throws(
      () =>
        withGodotRunSync(
          { label: "bad", stateDir: "relative/path", godotBin: fakeBin, keep: false },
          () => 1,
        ),
      /must be absolute/,
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("classifyGodotVerdict discriminates pass, timeout, and script_error with thresholds", (): void => {
  const passRes: ProcessResult = { ok: true, stdout: "a -> PASS\n", stderr: "", durationMs: 12 };
  assert.deepEqual(classifyGodotVerdict("demo", passRes), {
    status: "pass",
    suite: "demo",
    durationMs: 12,
  });

  const timeoutRes: ProcessResult = {
    ok: false,
    kind: "timeout",
    timeoutMs: 900,
    stdout: "",
    stderr: "",
    durationMs: 901,
  };
  assert.deepEqual(classifyGodotVerdict("demo", timeoutRes), {
    status: "timeout",
    suite: "demo",
    limitMs: 900,
  });

  const errRes: ProcessResult = {
    ok: true,
    stdout: "a -> PASS\n",
    stderr: "SCRIPT ERROR: Nil call\n",
    durationMs: 5,
  };
  assert.deepEqual(classifyGodotVerdict("demo", errRes), {
    status: "script_error",
    suite: "demo",
    lines: ["SCRIPT ERROR: Nil call"],
  });
  assert.equal(classifyGodotVerdict("demo", errRes, { allowedScriptErrors: 1 }).status, "pass");
});

test("classifyGodotVerdict reports fail variants on FAIL output lines and non-zero exits", (): void => {
  const failLineRes: ProcessResult = {
    ok: true,
    stdout: "check -> FAIL bad value\n",
    stderr: "",
    durationMs: 7,
  };
  assert.deepEqual(classifyGodotVerdict("demo", failLineRes), {
    status: "fail",
    suite: "demo",
    failures: [{ line: "check -> FAIL bad value" }],
    durationMs: 7,
  });

  const exitRes: ProcessResult = {
    ok: false,
    kind: "exit",
    code: 1,
    stdout: "",
    stderr: "crash",
    durationMs: 8,
  };
  const exitVerdict = classifyGodotVerdict("demo", exitRes);
  assert.equal(exitVerdict.status, "fail");
});
