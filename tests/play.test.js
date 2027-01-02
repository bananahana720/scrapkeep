import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { chmod, cp, mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { spawnSync } from "node:child_process";
import path from "node:path";
import os from "node:os";
import { fileURLToPath } from "node:url";
import { godotIdentity, stampPath, writeImportStamp } from "../scripts/import-stamp.mjs";

import {
  aggregateOutcomes,
  buildShotDevConsoleArgs,
  DEFAULT_SHOT_SCRIPT,
  findOnPath,
  jobLimit,
  parseShotInvocation,
  pickPrimary,
  playScratchEnv,
  testEntry,
  repeatCount,
  resolve,
  runTestSuite,
  SHOT_TIMEOUT_MS,
  shotLaunchFailure,
  shotOutputPath,
  shotSpawnOptions,
  slugLabel,
  waitForShot,
  waitUntil,
} from "../scripts/play.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

test("jobLimit reads --jobs= and falls back to a core-based default", () => {
  assert.equal(jobLimit(["test", "--jobs=3"]), 3);
  assert.equal(jobLimit(["test", "--jobs=0"]), 1);
  assert.equal(jobLimit(["test", "--jobs=not-a-number"]), 1);
  const fallback = jobLimit(["test"]);
  assert.ok(fallback >= 2 && fallback <= 8);
});

test("repeatCount reads --repeat= and defaults to a single run", () => {
  assert.equal(repeatCount(["test"]), 1);
  assert.equal(repeatCount(["test", "--repeat=20"]), 20);
  assert.equal(repeatCount(["test", "--repeat=0"]), 1);
  assert.equal(repeatCount(["test", "--repeat=nope"]), 1);
});

test("slugLabel makes a safe slug from arbitrary text", () => {
  assert.equal(slugLabel("core-loop"), "core-loop");
  assert.equal(slugLabel("Core Loop!!"), "core-loop");
  assert.equal(slugLabel("alpha/core-loop"), "alpha-core-loop");
  assert.equal(slugLabel(""), "run");
  assert.equal(slugLabel("---"), "run");
});

test("aggregateOutcomes rows one check by label, tolerating a shorter repeat", () => {
  const repeatResults = [
    [
      { label: "a import", ok: true },
      { label: "a boot", ok: true },
    ],
    [{ label: "a import", ok: false }],
    [
      { label: "a import", ok: true },
      { label: "a boot", ok: false },
    ],
  ];
  const byLabel = aggregateOutcomes(repeatResults);
  assert.deepEqual(byLabel.get("a import"), ["pass", "fail", "pass"]);
  assert.deepEqual(byLabel.get("a boot"), ["pass", "fail"]);
});

test("findOnPath resolves an executable from an injected PATH and returns null when absent", async (t) => {
  const temporary = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-path-"));
  t.after(() => rm(temporary, { recursive: true, force: true }));
  const executable = path.join(temporary, "claude-open");
  await writeFile(executable, "#!/bin/sh\nexit 0\n");
  await chmod(executable, 0o755);

  assert.equal(findOnPath("claude-open", { PATH: temporary }), executable);
  assert.equal(findOnPath("claude-open", { PATH: "/does/not/exist" }), null);
  assert.equal(findOnPath("claude-open", {}), null);

  const empty = path.join(temporary, "empty-dir");
  await mkdir(empty);
  assert.equal(
    findOnPath("claude-open", {
      PATH: `${empty}${path.delimiter}${temporary}`,
    }),
    executable,
  );

  const inert = path.join(temporary, "not-executable");
  await writeFile(inert, "not a script\n");
  assert.equal(findOnPath("not-executable", { PATH: temporary }), null);
});

test("shotOutputPath defaults under artifacts/local/shots/, never /tmp (audit A8)", () => {
  const entry = { sketch: "core-loop" };
  const noArg = shotOutputPath(root, entry, undefined);
  assert.equal(noArg.shotsDir, path.join(root, "artifacts", "local", "shots"));
  assert.equal(noArg.out, path.join(noArg.shotsDir, "core-loop-spawn.png"));
  assert.ok(!noArg.out.startsWith("/tmp"));

  const named = shotOutputPath(root, entry, "custom.png");
  assert.equal(named.out, path.join(named.shotsDir, "custom.png"));

  const absolute = shotOutputPath(root, entry, "/home/someone/shots/explicit.png");
  assert.equal(absolute.out, "/home/someone/shots/explicit.png");
});

test("shotOutputPath refuses an explicit output path under /tmp (N6)", () => {
  const entry = { sketch: "core-loop" };
  assert.throws(() => shotOutputPath(root, entry, "/tmp/explicit.png"), /\/tmp/);
  assert.throws(() => shotOutputPath(root, entry, "/tmp"), /\/tmp/);
  assert.throws(() => shotOutputPath(root, entry, "/tmp/nested/dir/explicit.png"), /\/tmp/);
});

test("shotOutputPath resolves the path before refusing /tmp, so .. and //tmp cannot slip in (NB3)", () => {
  const entry = { sketch: "core-loop" };
  const climbs = "../".repeat(root.split("/").length + 4);
  for (const hostile of [
    `${climbs}tmp/x.png`,
    "//tmp/x.png",
    "/tmp/../tmp/x.png",
    "/home/../tmp/x.png",
  ]) {
    assert.throws(() => shotOutputPath(root, entry, hostile), /may not be under/, hostile);
  }
  assert.throws(
    () =>
      shotOutputPath(root, entry, "/scratch/tmpdir/x.png", {
        tmpRoots: ["/tmp", "/scratch/tmpdir"],
      }),
    /scratch\/tmpdir/,
    "os.tmpdir() is refused as well as /tmp",
  );
  assert.equal(
    shotOutputPath(root, entry, "/tmpfoo/x.png").out,
    "/tmpfoo/x.png",
    "a sibling that merely starts with tmp is allowed",
  );
  const nested = shotOutputPath(root, entry, "a/../b.png");
  assert.equal(nested.out, path.join(nested.shotsDir, "b.png"));
});

test("shotOutputPath refuses os.tmpdir() by default", () => {
  const entry = { sketch: "core-loop" };
  assert.throws(
    () => shotOutputPath(root, entry, path.join(os.tmpdir(), "shot.png")),
    /may not be under/,
  );
});

test("the shot spawn carries a process timeout, and a hung child is killed (NB1)", () => {
  const options = shotSpawnOptions();
  assert.equal(options.timeout, SHOT_TIMEOUT_MS);
  assert.ok(Number.isFinite(SHOT_TIMEOUT_MS) && SHOT_TIMEOUT_MS > 0);
  assert.equal(options.killSignal, "SIGKILL");
  assert.equal(options.stdio, "inherit");

  const started = Date.now();
  const hung = spawnSync(process.execPath, ["-e", "setTimeout(() => {}, 30000)"], {
    ...shotSpawnOptions({ timeoutMs: 300 }),
    stdio: "ignore",
  });
  assert.ok(Date.now() - started < 10_000, "killed well before it would exit");
  const failure = shotLaunchFailure(hung, 300);
  assert.equal(failure.code, 1);
  assert.match(failure.message, /did not exit within 0\.3 s/);

  assert.equal(shotLaunchFailure({ status: 0, signal: null }), null);
  assert.deepEqual(shotLaunchFailure({ status: 5, signal: null }), {
    code: 5,
    message: "the shot process exited with status 5",
  });
  const missing = shotLaunchFailure({
    status: null,
    signal: null,
    error: Object.assign(new Error("spawn nope ENOENT"), { code: "ENOENT" }),
  });
  assert.equal(missing.code, 1);
  assert.match(missing.message, /could not start: spawn nope ENOENT/);
});

test("a worktree's primary sketch is the one its name contains, longest first, else core-loop", () => {
  const sketches = ["arena", "core-loop", "sandbox-v2"].map((name) =>
    path.join("/wt", "sketches", name),
  );
  assert.equal(path.basename(pickPrimary(sketches, "sandbox-v2-exp")), "sandbox-v2");
  assert.equal(path.basename(pickPrimary(sketches, "arena")), "arena");
  assert.equal(path.basename(pickPrimary(sketches, "other-branch")), "core-loop");
  assert.equal(
    path.basename(pickPrimary([path.join("/wt", "sketches", "arena")], "other-branch")),
    "arena",
  );
});

test("resolve still prefers an exact id, then a primary among prefix or substring hits", () => {
  const entries = [
    { id: "core-loop", sketch: "core-loop", primary: true },
    { id: "wt/core-loop", sketch: "core-loop", primary: false },
    { id: "arena", sketch: "arena", primary: true },
  ];
  assert.equal(resolve(entries, "core-loop").entry.id, "core-loop");
  assert.equal(resolve(entries, "aren").entry.id, "arena");
  assert.deepEqual(resolve(entries, "nope"), { ambiguous: [] });
});

test("waitUntil resolves true as soon as check() reports done, without waiting out the timeout", async () => {
  let calls = 0;
  let clock = 0;
  const ok = await waitUntil(
    () => {
      calls += 1;
      return calls >= 3;
    },
    {
      timeoutMs: 10_000,
      intervalMs: 5,
      now: () => (clock += 1),
      sleep: async () => {},
    },
  );
  assert.equal(ok, true);
  assert.equal(calls, 3);
});

test("waitUntil returns false once the deadline passes and check() never succeeds", async () => {
  let calls = 0;
  let clock = 0;
  const ok = await waitUntil(
    () => {
      calls += 1;
      return false;
    },
    {
      timeoutMs: 10,
      intervalMs: 5,
      now: () => (clock += 4),
      sleep: async () => {},
    },
  );
  assert.equal(ok, false);
  assert.ok(calls >= 1);
});

test("waitForShot polls an injected exists() check rather than trusting an exit code (B2)", async () => {
  let checks = 0;
  let clock = 0;
  const ok = await waitForShot("/fake/out.png", {
    exists: () => {
      checks += 1;
      return checks >= 2;
    },
    timeoutMs: 10_000,
    intervalMs: 5,
    now: () => (clock += 1),
    sleep: async () => {},
  });
  assert.equal(ok, true);
  assert.equal(checks, 2);
});

test("waitForShot times out when the file never appears", async () => {
  let clock = 0;
  const ok = await waitForShot("/fake/out.png", {
    exists: () => false,
    timeoutMs: 10,
    intervalMs: 5,
    now: () => (clock += 4),
    sleep: async () => {},
  });
  assert.equal(ok, false);
});

test("runTestSuite aggregates per-check outcomes across repeats", async () => {
  const runOnce = async () => ({
    ok: true,
    results: [
      { label: "fixture import", ok: true, crashed: false },
      { label: "fixture boot", ok: true, crashed: false },
    ],
  });

  const { overallOk, checks, repeatSeconds } = await runTestSuite({
    targets: [],
    limit: 1,
    repeats: 2,
    runOnce,
  });

  assert.equal(overallOk, true);
  assert.equal(repeatSeconds.length, 2);
  assert.deepEqual(checks.map((c) => c.label).sort(), ["fixture boot", "fixture import"]);
});

async function fakeSketch() {
  const dir = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-play-stream-"));
  await mkdir(path.join(dir, "tests"), { recursive: true });
  await writeFile(path.join(dir, "tests", "a_test.gd"), "extends SceneTree\n");
  await writeFile(path.join(dir, "tests", "b_test.gd"), "extends SceneTree\n");
  return {
    entry: { id: "fake", directory: dir },
    done: () => rm(dir, { recursive: true, force: true }),
  };
}

function scriptedRun(plan, events) {
  return (label) =>
    new Promise((resolveRun) => {
      const { ms, ok } = plan[label.replace(/^fake /, "")];
      events.push(`start ${label}`);
      setTimeout(() => {
        events.push(`end ${label}`);
        resolveRun({ label, ok, status: ok ? 0 : 1, crashed: false, output: "" });
      }, ms);
    });
}

test("the test verb still reports every check in list order after the pool", async () => {
  const sketch = await fakeSketch();
  try {
    const events = [];
    const plan = {
      import: { ms: 1, ok: true },
      boot: { ms: 60, ok: true },
      "a_test.gd": { ms: 5, ok: false },
      "b_test.gd": { ms: 20, ok: true },
    };
    const reported = [];
    const logged = [];
    const result = await testEntry(sketch.entry, 3, {
      run: scriptedRun(plan, events),
      report: (r) => {
        reported.push(`${r.label} ${events.includes("end fake boot")}`);
        return r.ok;
      },
      log: (line) => logged.push(line),
    });
    assert.deepEqual(reported, [
      "fake import false",
      "fake boot true",
      "fake a_test.gd true",
      "fake b_test.gd true",
    ]);
    assert.deepEqual(logged, []);
    assert.equal(result.ok, false);
    assert.equal(result.first_fail_s, undefined);
  } finally {
    await sketch.done();
  }
});

test("watch streams each check as it finishes and prints one RED line at the first failure", async () => {
  const sketch = await fakeSketch();
  try {
    const events = [];
    const plan = {
      import: { ms: 1, ok: true },
      boot: { ms: 80, ok: true },
      "a_test.gd": { ms: 10, ok: false },
      "b_test.gd": { ms: 30, ok: false },
    };
    const reported = [];
    const logged = [];
    const started = Date.now();
    const result = await testEntry(sketch.entry, 3, {
      stream: true,
      started,
      run: scriptedRun(plan, events),
      report: (r) => {
        reported.push(`${r.label} ${events.includes("end fake boot")}`);
        return r.ok;
      },
      log: (line) => logged.push({ line, bootDone: events.includes("end fake boot") }),
    });
    assert.deepEqual(reported, [
      "fake import false",
      "fake a_test.gd false",
      "fake b_test.gd false",
      "fake boot true",
    ]);
    assert.equal(logged.length, 1, "one RED line, at the first failure only");
    assert.match(logged[0].line, /RED.* fake a_test\.gd after \d+\.\d s/);
    assert.equal(logged[0].bootDone, false, "printed while other checks still run");
    assert.ok(events.includes("end fake boot"), "no check is killed early");
    assert.equal(result.results.length, 4);
    assert.ok(result.first_fail_s >= 0 && result.first_fail_s < 1);
  } finally {
    await sketch.done();
  }
});

test("a throwing reporter cannot stop the pool; every check still runs and returns", async () => {
  const sketch = await fakeSketch();
  try {
    const events = [];
    const plan = {
      import: { ms: 1, ok: true },
      boot: { ms: 30, ok: true },
      "a_test.gd": { ms: 5, ok: false },
      "b_test.gd": { ms: 10, ok: true },
    };
    const result = await testEntry(sketch.entry, 3, {
      stream: true,
      run: scriptedRun(plan, events),
      report: (r) => {
        if (r.label !== "fake import") throw new Error("reporter broke");
        return r.ok;
      },
      log: () => {
        throw new Error("log broke");
      },
    });
    assert.equal(result.results.length, 4);
    assert.deepEqual(events.filter((e) => e.startsWith("end")).length, 4, "no child left running");
  } finally {
    await sketch.done();
  }
});

test("playScratchEnv isolates XDG directories on Linux and moves HOME with data on macOS", async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-play-env-"));
  try {
    const linuxEnv = playScratchEnv(path.join(dir, "linux"), "linux");
    assert.equal(linuxEnv.XDG_DATA_HOME, path.join(dir, "linux", "data"));
    assert.equal(linuxEnv.XDG_CONFIG_HOME, path.join(dir, "linux", "config"));
    assert.equal(linuxEnv.XDG_CACHE_HOME, path.join(dir, "linux", "cache"));
    assert.equal(linuxEnv.HOME, undefined);

    const macEnv = playScratchEnv(path.join(dir, "mac"), "darwin");
    assert.equal(macEnv.XDG_DATA_HOME, path.join(dir, "mac", "data"));
    assert.equal(macEnv.HOME, path.join(dir, "mac", "data"));
    assert.equal(macEnv.XDG_CONFIG_HOME, path.join(dir, "mac", "config"));
    assert.equal(macEnv.XDG_CACHE_HOME, path.join(dir, "mac", "cache"));
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

test("parseShotInvocation and buildShotDevConsoleArgs rewire play shot to dev-console drawn capture", () => {
  const bare = parseShotInvocation([]);
  assert.equal(bare.sketchName, null);
  assert.equal(bare.requestedOut, undefined);
  assert.equal(bare.script, DEFAULT_SHOT_SCRIPT);
  assert.deepEqual(bare.devFlags, ["--drawn", "--size", "1280x720", "--table", "park"]);

  const pngOnly = parseShotInvocation(["custom.png"]);
  assert.equal(pngOnly.sketchName, null);
  assert.equal(pngOnly.requestedOut, "custom.png");

  const named = parseShotInvocation([
    "core-loop",
    "shot.png",
    "--size",
    "1600x900",
    "--ball-look=cutaway",
  ]);
  assert.equal(named.sketchName, "core-loop");
  assert.equal(named.requestedOut, "shot.png");
  assert.deepEqual(named.devFlags, [
    "--size",
    "1600x900",
    "--ball-look",
    "cutaway",
    "--drawn",
    "--table",
    "park",
  ]);

  const argv = buildShotDevConsoleArgs({
    devConsolePath: "/repo/scripts/dev-console.mjs",
    script: named.script,
    devFlags: named.devFlags,
    runDir: "/repo/artifacts/local/dev-console/play-shot-1",
  });
  assert.equal(argv[0], "/repo/scripts/dev-console.mjs");
  assert.equal(argv[1], "run");
  assert.ok(argv.includes("--drawn"));
  assert.ok(argv.includes("--out"));
});

async function fakeWorktreeSketch() {
  const treePath = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-play-wt-"));
  const dir = path.join(treePath, "sketches", "demo");
  await mkdir(path.join(dir, "tests"), { recursive: true });
  await writeFile(path.join(dir, "tests", "a_test.gd"), "extends SceneTree\n");
  return {
    treePath,
    entry: { id: "demo", directory: dir, treePath },
    done: () => rm(treePath, { recursive: true, force: true }),
  };
}

test("testEntry skips --import on stamp hit, emits cached import result, and uses entry.treePath", async () => {
  const sketch = await fakeWorktreeSketch();
  try {
    const checked = [];
    const written = [];
    const ran = [];
    const reported = [];
    const result = await testEntry(sketch.entry, 2, {
      run: async (label, args) => {
        ran.push({ label, args });
        return { label, ok: true, status: 0, crashed: false, output: "" };
      },
      report: (r) => {
        reported.push(r);
        return r.ok;
      },
      checkStamp: (entryRoot, sketchRel) => {
        checked.push({ entryRoot, sketchRel });
        return { ok: true, reason: "" };
      },
      writeStamp: (entryRoot, sketchRel) => {
        written.push({ entryRoot, sketchRel });
      },
      env: {},
    });
    assert.equal(result.ok, true);
    assert.deepEqual(checked, [{ entryRoot: sketch.treePath, sketchRel: "sketches/demo" }]);
    assert.deepEqual(written, []);
    assert.deepEqual(
      ran.map((r) => r.label),
      ["demo boot", "demo a_test.gd"],
    );
    assert.deepEqual(result.results[0], {
      label: "demo import",
      ok: true,
      reason: "cached",
      status: 0,
      crashed: false,
      output: "",
    });
    assert.deepEqual(reported[0], result.results[0]);
    assert.equal(result.results.length, 3);
    const agg = aggregateOutcomes([result.results]);
    assert.deepEqual(agg.get("demo import"), ["pass"]);
  } finally {
    await sketch.done();
  }
});

test("testEntry runs --import on stamp miss and writes stamp only on success", async () => {
  const sketch = await fakeWorktreeSketch();
  try {
    const written = [];
    const ran = [];
    const okRun = await testEntry(sketch.entry, 2, {
      run: async (label, args) => {
        ran.push({ label, args });
        return { label, ok: true, status: 0, crashed: false, output: "" };
      },
      report: (r) => r.ok,
      checkStamp: () => ({ ok: false, reason: "stale" }),
      writeStamp: (entryRoot, sketchRel) => written.push({ entryRoot, sketchRel }),
      env: {},
    });
    assert.equal(okRun.ok, true);
    assert.equal(ran[0].label, "demo import");
    assert.ok(ran[0].args.includes("--import"));
    assert.deepEqual(written, [{ entryRoot: sketch.treePath, sketchRel: "sketches/demo" }]);

    const writtenOnFail = [];
    const ranOnFail = [];
    const failRun = await testEntry(sketch.entry, 2, {
      run: async (label) => {
        ranOnFail.push(label);
        return { label, ok: false, status: 1, crashed: false, output: "ERROR: bad" };
      },
      report: (r) => r.ok,
      checkStamp: () => ({ ok: false, reason: "stale" }),
      writeStamp: (entryRoot, sketchRel) => writtenOnFail.push({ entryRoot, sketchRel }),
      env: {},
    });
    assert.equal(failRun.ok, false);
    assert.deepEqual(ranOnFail, ["demo import"]);
    assert.deepEqual(writtenOnFail, []);
  } finally {
    await sketch.done();
  }
});

test("testEntry bypasses stamp hit when SMOKE_FORCE_IMPORT=1", async () => {
  const sketch = await fakeWorktreeSketch();
  try {
    let checkCalls = 0;
    const written = [];
    const ran = [];
    const result = await testEntry(sketch.entry, 2, {
      run: async (label) => {
        ran.push(label);
        return { label, ok: true, status: 0, crashed: false, output: "" };
      },
      report: (r) => r.ok,
      checkStamp: () => {
        checkCalls += 1;
        return { ok: true, reason: "" };
      },
      writeStamp: (entryRoot, sketchRel) => written.push({ entryRoot, sketchRel }),
      env: { SMOKE_FORCE_IMPORT: "1" },
    });
    assert.equal(result.ok, true);
    assert.equal(checkCalls, 0);
    assert.deepEqual(ran, ["demo import", "demo boot", "demo a_test.gd"]);
    assert.deepEqual(written, [{ entryRoot: sketch.treePath, sketchRel: "sketches/demo" }]);
  } finally {
    await sketch.done();
  }
});

test("testEntry fails closed and runs --import for non-worktree or escaping relative paths", async () => {
  const sketch = await fakeWorktreeSketch();
  const outside = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-play-outside-"));
  try {
    for (const entry of [
      { id: "no-tree", directory: sketch.entry.directory },
      { id: "escape", directory: sketch.entry.directory, treePath: outside },
      { id: "same-root", directory: sketch.entry.directory, treePath: sketch.entry.directory },
    ]) {
      let checkCalls = 0;
      let writeCalls = 0;
      const ran = [];
      const result = await testEntry(entry, 2, {
        run: async (label) => {
          ran.push(label);
          return { label, ok: true, status: 0, crashed: false, output: "" };
        },
        report: (r) => r.ok,
        checkStamp: () => {
          checkCalls += 1;
          return { ok: true, reason: "" };
        },
        writeStamp: () => {
          writeCalls += 1;
        },
        env: {},
      });
      assert.equal(result.ok, true, entry.id);
      assert.equal(checkCalls, 0, entry.id);
      assert.equal(writeCalls, 0, entry.id);
      assert.equal(ran[0], `${entry.id} import`, entry.id);
    }
  } finally {
    await sketch.done();
    await rm(outside, { recursive: true, force: true });
  }
});

test("testEntry with custom run and no stamp callbacks never touches real import stamps", async () => {
  const sketch = await fakeWorktreeSketch();
  try {
    const ran = [];
    const result = await testEntry(sketch.entry, 2, {
      run: async (label) => {
        ran.push(label);
        return { label, ok: true, status: 0, crashed: false, output: "" };
      },
      report: (r) => r.ok,
      env: {},
    });
    assert.equal(result.ok, true);
    assert.deepEqual(ran, ["demo import", "demo boot", "demo a_test.gd"]);
  } finally {
    await sketch.done();
  }
});

test("play.mjs test uses each worktree's own root for import stamps across repeats", async () => {
  const scratch = await mkdtemp(path.join(os.tmpdir(), "scrapkeep-play-wt-e2e-"));
  const cleanEnv = { ...process.env };
  for (const key of Object.keys(cleanEnv)) {
    if (key.startsWith("GIT_")) delete cleanEnv[key];
  }
  delete cleanEnv.SMOKE_FORCE_IMPORT;
  const git = (cwd, ...args) => {
    const res = spawnSync(
      "git",
      ["-c", "user.name=t", "-c", "user.email=t@example.com", "-C", cwd, ...args],
      { encoding: "utf8", env: cleanEnv },
    );
    assert.equal(res.status, 0, res.stderr);
  };
  try {
    const main = path.join(scratch, "main");
    const wt2 = path.join(scratch, "wt2");
    await mkdir(path.join(main, "sketches/core-loop/tests"), { recursive: true });
    await writeFile(path.join(main, "sketches/core-loop/project.godot"), "config_version=5\n");
    await writeFile(
      path.join(main, "sketches/core-loop/tests/ok_test.gd"),
      'extends SceneTree\nfunc _init():\n\tprint("ok_test: PASS (1 checks)")\n\tquit(0)\n',
    );
    await writeFile(path.join(main, ".gitignore"), ".godot/\nartifacts/\n");
    await cp(path.join(root, "scripts"), path.join(main, "scripts"), { recursive: true });

    git(main, "init", "-q", "-b", "trunk");
    git(main, "add", "-A");
    git(main, "commit", "-q", "-m", "fixture");
    git(main, "worktree", "add", "-q", "-b", "wt2", wt2);

    const logFile = path.join(scratch, "imports.log");
    const fakeGodot = path.join(scratch, "fake-godot");
    await writeFile(
      fakeGodot,
      `#!/bin/sh
is_import=0
project=""
prev=""
for arg in "$@"; do
  if [ "$arg" = "--import" ]; then is_import=1; fi
  if [ "$prev" = "--path" ]; then project="$arg"; fi
  prev="$arg"
done
if [ "$is_import" = "1" ]; then
  echo "IMPORT:$project" >> "${logFile}"
  mkdir -p "$project/.godot"
  printf 'uid' > "$project/.godot/uid_cache.bin"
  exit 0
fi
case "$*" in
  *ok_test.gd*)
    echo "ok_test: PASS (1 checks)"
    exit 0
    ;;
esac
exit 0
`,
    );
    await chmod(fakeGodot, 0o755);

    await mkdir(path.join(main, "sketches/core-loop/.godot"), { recursive: true });
    await writeFile(path.join(main, "sketches/core-loop/.godot/uid_cache.bin"), "uid");
    writeImportStamp(main, "sketches/core-loop", { godot: godotIdentity(fakeGodot) });
    assert.equal(existsSync(stampPath(wt2, "sketches/core-loop")), false);

    const ran = spawnSync(
      process.execPath,
      [path.join(main, "scripts/play.mjs"), "test", "wt2", "--repeat=2", "--jobs=1"],
      { cwd: main, encoding: "utf8", env: { ...cleanEnv, GODOT_BIN: fakeGodot } },
    );
    assert.equal(ran.status, 0, ran.stdout + "\n" + ran.stderr);
    const importLines = readFileSync(logFile, "utf8")
      .split("\n")
      .filter((l) => l.startsWith("IMPORT:"));
    assert.deepEqual(importLines, [`IMPORT:${path.join(wt2, "sketches/core-loop")}`]);
    assert.equal(existsSync(stampPath(wt2, "sketches/core-loop")), true);
  } finally {
    await rm(scratch, { recursive: true, force: true });
  }
});
