import assert from "node:assert/strict";
import { chmodSync, existsSync, mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs";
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
      '  parse-err) echo "Parse Error: bad token" >&2; exit 0 ;;',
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

    let parseErrDir = "";
    await withGodotRun(
      { label: "parse-err", repoRoot: tmp, godotBin: fakeBin, keep: false, cleanup: "on_clean" },
      async (ctx) => {
        parseErrDir = ctx.stateDir;
        await ctx.run(["parse-err"]);
      },
    );
    assert.equal(existsSync(parseErrDir), true);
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
    let keptOnFail = "";
    withGodotRunSync(
      { label: "sync-fail", repoRoot: tmp, godotBin: fakeBin, keep: false, cleanup: "on_clean" },
      (ctx) => {
        keptOnFail = ctx.stateDir;
        return ctx.runSync(["fail"]);
      },
    );
    assert.equal(existsSync(keptOnFail), true);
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

test("withGodotRun keeps dot/traversal labels inside artifacts/local and rejects app_userdata", async (): Promise<void> => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "godot-runner-guard-"));
  try {
    const fakeBin = makeFakeGodot(tmp);
    const localPrefix = `${path.join(tmp, "artifacts", "local")}${path.sep}`;
    for (const label of ["..", ".", "../escape", "..."]) {
      await withGodotRun(
        { label, repoRoot: tmp, godotBin: fakeBin, keep: false, cleanup: "always" },
        async (ctx) => {
          assert.ok(ctx.stateDir.startsWith(localPrefix), `${label} escaped: ${ctx.stateDir}`);
          assert.notEqual(path.dirname(ctx.stateDir), path.join(tmp, "artifacts", "local"));
        },
      );
    }
    const badStateDir = path.join(tmp, "app_userdata", "core-loop");
    assert.throws(
      () => withGodotRunSync({ label: "bad", stateDir: badStateDir, godotBin: fakeBin }, () => 1),
      /must not target app_userdata/,
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("withGodotRunSync cleans up stateDir if env preparation throws after claimState", (): void => {
  const tmp = mkdtempSync(path.join(os.tmpdir(), "godot-runner-setup-"));
  try {
    const fakeBin = makeFakeGodot(tmp);
    let leakedDir = "";
    assert.throws(
      () =>
        withGodotRunSync(
          {
            label: "setup-throw",
            repoRoot: tmp,
            godotBin: fakeBin,
            keep: false,
            cleanup: "on_clean",
            prepareEnv: (stateDir): Record<string, string | undefined> => {
              leakedDir = stateDir;
              assert.equal(existsSync(stateDir), true);
              throw new Error("template symlink failed");
            },
          },
          () => 1,
        ),
      /template symlink failed/,
    );
    assert.notEqual(leakedDir, "");
    assert.equal(existsSync(leakedDir), false);
    const parent = path.join(tmp, "artifacts", "local", "setup-throw");
    assert.deepEqual(existsSync(parent) ? readdirSync(parent) : [], []);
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

test("classifyGodotVerdict reports fail variants on FAIL output lines, exits, and spawn_error", (): void => {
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

  const spawnRes: ProcessResult = {
    ok: false,
    kind: "spawn_error",
    message: "ENOENT missing godot",
    durationMs: 2,
  };
  assert.deepEqual(classifyGodotVerdict("demo", spawnRes), {
    status: "fail",
    suite: "demo",
    failures: [{ line: "failed to start: ENOENT missing godot" }],
    durationMs: 2,
  });
});
