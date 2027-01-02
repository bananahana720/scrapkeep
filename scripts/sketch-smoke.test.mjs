import assert from "node:assert/strict";
import { userDataEnv } from "./godot-home.mjs";
import { spawn, spawnSync } from "node:child_process";
import { once } from "node:events";
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  statSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import * as smoke from "./sketch-smoke.mjs";

process.env.SCRAPKEEP_QUIET_DIR = mkdtempSync(path.join(os.tmpdir(), "smoke-no-quiet-"));
test.after(() => rmSync(process.env.SCRAPKEEP_QUIET_DIR, { recursive: true, force: true }));
import {
  HEARTBEAT_MS,
  STALE_CLAIM_MS,
  MISSING_VERDICT,
  acquireSlot,
  binary,
  buildReceipt,
  countChecks,
  emitReceipt,
  gateFlagsError,
  globToRegExp,
  hasVerdictLine,
  judge,
  matchesGlob,
  machineSlotCount,
  namedRunMustWait,
  noMatchMessage,
  parseArgs,
  expiredLine,
  failingLines,
  logFileName,
  timeScale,
  expiredQuarantine,
  parseQuarantine,
  quarantineLines,
  quarantineRecords,
  quarantineNote,
  readQuarantine,
  readQuarantineEntries,
  quarantinedNames,
  quarantineVerdict,
  runPasses,
  receiptFileName,
  selectTests,
  splitFlags,
  validateRun,
  waitForMachine,
  isSolo,
  isSoloScript,
  testTimeoutMs,
} from "./sketch-smoke.mjs";

test("a bot head marker has its own timeout bounded at 2400 s", () => {
  assert.equal(testTimeoutMs("# smoke: bots timeout=1500s\nextends SceneTree\n"), 1_500_000);
  assert.equal(testTimeoutMs("# smoke: bots timeout=2400s\n"), 2_400_000);
  assert.equal(testTimeoutMs("# smoke: bots timeout=9999s\n"), 2_400_000);
  assert.equal(testTimeoutMs("# smoke: bots timeout=600s\n"), 600_000);
});

test("a bot head marker without a timeout gets 1200 s", () => {
  assert.equal(testTimeoutMs("# smoke: bots\nextends SceneTree\n"), 1_200_000);
  assert.equal(testTimeoutMs("# smoke: bots\r\n"), 1_200_000);
});

test("bot markers are recognized only in the first five lines", () => {
  assert.equal(smoke.isBot("#smoke:bots\r\n"), true);
  assert.equal(isSolo("# smoke: bots timeout=1500s\n"), true);
  assert.equal(smoke.isBot("# comment\n".repeat(4) + "# smoke: bots timeout=1500s\n"), true);
  const late = "# comment\n".repeat(5) + "# smoke: bots timeout=1500s\n";
  assert.equal(smoke.isBot(late), false);
  assert.equal(testTimeoutMs(late), 180_000);
  assert.equal(smoke.isBot('var s := "# smoke: bots"\n'), false);
  assert.equal(smoke.isBot("# smoke: botswain\n"), false);
});

test("parseArgs selects the bot tier with its own receipt label", () => {
  assert.equal(parseArgs(["--bots"]).bots, true);
  assert.equal(parseArgs(["--bots"]).receipt, "bots");
  assert.equal(parseArgs([]).bots, false);
  assert.equal(parseArgs(["--bots", "--receipt", "gate-bots"]).receipt, "gate-bots");
  assert.equal(validateRun(parseArgs(["--receipt", "gate-bots"]), ["core-loop"]), null);
  assert.match(
    validateRun(parseArgs(["--receipt", "/tmp/full-smoke-receipt.json"]), ["core-loop"]),
    /bare label/,
  );
  assert.match(
    gateFlagsError(parseArgs(["--bots", "--receipt", "gate-bots", "--flags", "--scrap=armor"])),
    /refuses launch flags/,
  );
});

function copySmokeScripts(dir) {
  mkdirSync(path.join(dir, "scripts"), { recursive: true });
  for (const module of [
    "sketch-smoke.mjs",
    "import-stamp.mjs",
    "import-store.mjs",
    "godot-home.mjs",
  ]) {
    writeFileSync(
      path.join(dir, "scripts", module),
      readFileSync(new URL(`./${module}`, import.meta.url)),
    );
  }
  cpSync(new URL("./lib", import.meta.url), path.join(dir, "scripts", "lib"), {
    recursive: true,
    filter: (src) => !src.endsWith(".test.mjs"),
  });
}

function botTierFixture(args, check) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "smoke-bot-tier-"));
  try {
    copySmokeScripts(dir);
    const tests = path.join(dir, "sketches/core-loop/tests");
    mkdirSync(tests, { recursive: true });
    writeFileSync(path.join(dir, "sketches/core-loop/project.godot"), "config_version=5\n");
    writeFileSync(path.join(tests, "ordinary_test.gd"), "extends SceneTree\n");
    writeFileSync(path.join(tests, "solo_test.gd"), "# smoke: solo timeout=360s\n");
    writeFileSync(path.join(tests, "bot_a_test.gd"), "# smoke: bots timeout=1500s\n");
    writeFileSync(path.join(tests, "bot_b_test.gd"), "# smoke: bots\n");
    const fake = path.join(dir, "godot");
    writeFileSync(
      fake,
      `#!${process.execPath}
import { appendFileSync } from "node:fs";
const args = process.argv.slice(2);
if (args.includes("--version")) { console.log("fake"); process.exit(0); }
const script = args[args.indexOf("--script") + 1];
const name = args.includes("--script") ? script.split("/").pop().replace(/\\.gd$/, "") : args.includes("--import") ? "import" : "boot";
appendFileSync(process.env.FIXTURE_LOG, "start " + name + "\\n");
setTimeout(() => {
  appendFileSync(process.env.FIXTURE_LOG, "end " + name + "\\n");
  if (args.includes("--script")) console.log(name + ": PASS (1 checks)");
}, 40);
`,
      { mode: 0o755 },
    );
    const log = path.join(dir, "jobs.log");
    const run = spawnSync(
      process.execPath,
      [path.join(dir, "scripts/sketch-smoke.mjs"), "--sketch", "core-loop", ...args],
      {
        encoding: "utf8",
        timeout: 20_000,
        env: {
          ...process.env,
          GODOT_BIN: fake,
          SMOKE_JOBS: "4",
          SMOKE_SLOTS: "6",
          SCRAPKEEP_LOCK_DIR: dir,
          SMOKE_FLAGS: "",
          FIXTURE_LOG: log,
        },
      },
    );
    assert.equal(run.status, 0, run.stdout + run.stderr);
    const receipts = path.join(dir, "artifacts/local/receipts");
    const receipt = JSON.parse(readFileSync(path.join(receipts, readdirSync(receipts)[0]), "utf8"));
    check(run.stdout, receipt, readFileSync(log, "utf8"));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("default smoke excludes and names bot tests without failures or missing verdicts", () => {
  botTierFixture([], (output, receipt, log) => {
    assert.match(output, /bot tier: 2 not run \(npm run sketch:bots\)/);
    assert.match(output, /  bot_a_test\.gd\n  bot_b_test\.gd/);
    assert.deepEqual(receipt.bot_tier_not_run, ["bot_a_test.gd", "bot_b_test.gd"]);
    assert.equal(receipt.totals.failed, 0);
    assert.equal(receipt.totals.missing_verdict, 0);
    assert.equal(receipt.totals.runs, 4);
    assert.doesNotMatch(log, /bot_[ab]_test/);
  });
});

test("--bots runs only bot tests one at a time", () => {
  botTierFixture(["--bots"], (output, receipt, log) => {
    assert.deepEqual(log.trim().split("\n"), [
      "start import",
      "end import",
      "start bot_a_test",
      "end bot_a_test",
      "start bot_b_test",
      "end bot_b_test",
    ]);
    assert.equal(receipt.width, 1);
    assert.equal(receipt.label, "bots");
    assert.deepEqual(receipt.bot_tier_not_run, []);
    assert.equal(receipt.results.filter((row) => row.solo).length, 2);
  });
});

test("a named glob runs matching bot tests solo and keeps their timeouts", () => {
  botTierFixture(["--test", "bot_*"], (output, receipt, log) => {
    assert.deepEqual(log.trim().split("\n"), [
      "start import",
      "end import",
      "start bot_a_test",
      "end bot_a_test",
      "start bot_b_test",
      "end bot_b_test",
    ]);
    assert.equal(receipt.results.filter((row) => row.solo).length, 2);
    assert.deepEqual(receipt.bot_tier_not_run, []);
    assert.equal(testTimeoutMs("# smoke: bots timeout=1500s\n"), 1_500_000);
  });
});

test("old receipt callers get an empty bot-tier exclusion array", () => {
  const receipt = buildReceipt({
    label: "old",
    argv: [],
    root: "/r",
    git: null,
    godot: {},
    sketches: [],
    flags: [],
    width: 1,
    lockWaitMs: 0,
    startedAt: "t",
    wallMs: 0,
    stems: {},
    results: [],
  });
  assert.deepEqual(receipt.bot_tier_not_run, []);
  assert.equal(receipt.ok, true);
});

test("a head marker can raise one test's cap, bounded at an hour", () => {
  assert.equal(testTimeoutMs("extends SceneTree\n"), 180_000);
  assert.equal(testTimeoutMs("# smoke: solo timeout=300s\nextends SceneTree\n"), 300_000);
  assert.equal(testTimeoutMs("# smoke: solo timeout=900s\nextends SceneTree\n"), 900_000);
  assert.equal(testTimeoutMs("# smoke: solo timeout=9999s\nextends SceneTree\n"), 3_600_000);
  assert.equal(testTimeoutMs("# smoke: solo timeout=60s\nextends SceneTree\n"), 180_000);
  assert.equal(testTimeoutMs("extends SceneTree\n\n\n\n\n# smoke: solo timeout=300s\n"), 180_000);
  assert.equal(isSolo("# smoke: solo timeout=300s\nextends SceneTree\n"), true);
});

const shortOfTime = (rows) =>
  rows.filter(
    ([, source]) => smoke.askedTimeoutMs(source) > testTimeoutMs(source, 1, undefined, {}),
  );

test("no test asks for more time than it can get", () => {
  assert.equal(shortOfTime([["planted", "# smoke: solo timeout=3601s\n"]]).length, 1);
  assert.equal(shortOfTime([["planted", "# smoke: bots timeout=2401s\n"]]).length, 1);
  const sketch = path.join(REPO_ROOT, "sketches/core-loop");
  const rows = smoke
    .testScripts(sketch)
    .map((script) => [script, readFileSync(path.join(sketch, script.slice(6)), "utf8")]);
  assert.ok(rows.length > 2_000);
  assert.deepEqual(
    shortOfTime(rows).map(([script]) => script),
    [],
    "split the test, or make it faster",
  );
});

test("a first-line marker opts a file into the solo phase", () => {
  assert.equal(isSolo("# smoke: solo\nextends SceneTree\n"), true);
  assert.equal(isSolo("#smoke:solo\nextends SceneTree\n"), true);
  assert.equal(isSolo("# smoke: solo - wall-time cap\r\nextends SceneTree\n"), true);
});

test("an unmarked file stays in the parallel batch", () => {
  assert.equal(isSolo("extends SceneTree\n# smoke: parallel\n"), false);
  assert.equal(isSolo("# smoke: soloist\nextends SceneTree\n"), false);
  assert.equal(isSolo(""), false);
});

test("the marker is read only from the first lines", () => {
  const body = "extends SceneTree\n".repeat(5);
  assert.equal(isSolo(body + "# smoke: solo\n"), false);
  assert.equal(isSolo('extends SceneTree\nvar s := "# smoke: solo"\n'), false);
  assert.equal(isSolo("extends SceneTree\n# smoke: solo\n"), true);
});

test("the runner reads the res:// script from the sketch directory", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "smoke-marker-"));
  try {
    mkdirSync(path.join(dir, "tests"));
    writeFileSync(path.join(dir, "tests", "a_test.gd"), "# smoke: solo\nextends SceneTree\n");
    writeFileSync(path.join(dir, "tests", "b_test.gd"), "extends SceneTree\n");
    assert.equal(isSoloScript(dir, "res://tests/a_test.gd"), true);
    assert.equal(isSoloScript(dir, "res://tests/b_test.gd"), false);
    assert.equal(isSoloScript(dir, "res://tests/missing.gd"), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a test's data home also moves HOME on macOS, where Godot ignores XDG_DATA_HOME", () => {
  assert.deepEqual(userDataEnv("/t/a", "darwin"), { XDG_DATA_HOME: "/t/a", HOME: "/t/a" });
  assert.deepEqual(userDataEnv("/t/a", "linux"), { XDG_DATA_HOME: "/t/a", MALLOC_ARENA_MAX: "4" });
  assert.deepEqual(userDataEnv("/t/a", "win32"), { XDG_DATA_HOME: "/t/a" });
});

test("the engine's shutdown report is skipped on macOS only; on Linux it still fails the run", () => {
  const x = "res://tests/x_test.gd";
  const leak =
    "x_test: PASS (1 checks)\nERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.\n";
  const inUse =
    "x_test: PASS\nERROR: 2 resources still in use at exit (run with --verbose for details).\n";
  for (const output of [leak, inUse]) {
    assert.equal(smoke.judge({ test: x, status: 0, output, platform: "darwin" }).ok, true);
    assert.equal(smoke.judge({ test: x, status: 0, output, platform: "linux" }).ok, false);
  }
  assert.equal(
    smoke.judge({
      test: x,
      status: 0,
      output: leak + "ERROR: 1 RID allocations of type 'P12GodotShape3D' were leaked at exit.\n",
      platform: "darwin",
    }).ok,
    false,
  );
  assert.deepEqual(smoke.failingLines(leak, 60, "darwin"), []);
  assert.equal(smoke.failingLines(leak, 60, "linux").length, 1);
});

test("a glob matches a base name with or without .gd and * as the only wildcard", () => {
  assert.equal(matchesGlob("tuning_*", "tuning_basic_test.gd"), true);
  assert.equal(matchesGlob("tuning_*", "enemy_tuning_test.gd"), false);
  assert.equal(matchesGlob("boss_flow_test.gd", "boss_flow_test.gd"), true);
  assert.equal(matchesGlob("boss_flow_test", "boss_flow_test.gd"), true);
  assert.equal(matchesGlob("boss_flow_test", "boss_flow_test_2.gd"), false);
  assert.equal(matchesGlob("a.b", "axb.gd"), false);
  assert.equal(globToRegExp("*").test("anything"), true);
});

test("selectTests keeps scripts that match any glob", () => {
  const scripts = [
    "res://tests/tuning_a.gd",
    "res://tests/tuning_b.gd",
    "res://tests/enemy_director_test.gd",
    "res://tests/other.gd",
  ];
  assert.deepEqual(selectTests(scripts, ["tuning_*", "enemy_director_test"]), scripts.slice(0, 3));
  assert.deepEqual(selectTests(scripts, ["nope_*"]), []);
});

test("flags split on spaces, and --flags wins over SMOKE_FLAGS", () => {
  assert.deepEqual(splitFlags("--scrap=armor  --music=ace"), ["--scrap=armor", "--music=ace"]);
  assert.deepEqual(splitFlags(""), []);
  assert.deepEqual(splitFlags(undefined), []);
  assert.deepEqual(parseArgs(["--flags", "--scrap=armor"], { SMOKE_FLAGS: "--music=ace" }).flags, [
    "--scrap=armor",
  ]);
  assert.deepEqual(parseArgs([], { SMOKE_FLAGS: "--music=ace --c" }).flags, ["--music=ace", "--c"]);
});

test("parseArgs reads tests, receipt label and the strict switch", () => {
  const named = parseArgs(["--sketch", "core-loop", "--test", "a_*", "--test", "b"]);
  assert.deepEqual(named.tests, ["a_*", "b"]);
  assert.equal(named.named, true);
  assert.equal(named.receipt, "named");
  assert.equal(parseArgs(["--sketch", "x"]).receipt, "smoke");
  assert.equal(parseArgs(["--receipt", "gate"]).receipt, "gate");
  assert.equal(parseArgs(["--strict-verdict"]).strict, true);
  assert.equal(parseArgs([]).strict, false);
});

test("a call in the wrong form ends at once with one line that names the right one", () => {
  const script = path.join(import.meta.dirname, "sketch-smoke.mjs");
  const named = ["--sketch", "core-loop", "--test", "x_test"];
  const home = mkdtempSync(path.join(os.tmpdir(), "smoke-home-"));
  mkdirSync(path.join(home, ".local", "bin"), { recursive: true });
  writeFileSync(path.join(home, ".local", "bin", "cpuq"), "#!/bin/sh\nexit 99\n", { mode: 0o755 });
  const env = { ...process.env, HOME: home, GODOT_BIN: path.join(home, "no-godot-here") };
  for (const name of ["NODE_TEST_CONTEXT", "CPUQ_HELD", "CI", "GITHUB_ACTIONS"]) delete env[name];
  for (const [argv, wanted] of [
    [[...named, "--", "part1", "part2"], /with --flags "part1 part2"$/],
    [["--help"], /does not know --help; use: npm run sketch:smoke -- /],
    [[...named, "part1"], /does not know part1; use: /],
    [["--test=x_test"], /does not know --test=x_test; use: /],
    [["--sketch", "core-loop", "--test"], /--test needs a value; use: /],
  ]) {
    const run = spawnSync(process.execPath, [script, ...argv], {
      encoding: "utf8",
      timeout: 20_000,
      env,
    });
    assert.equal(run.status, 2, argv.join(" "));
    assert.equal(run.stdout, "");
    assert.equal(run.stderr.trim().split("\n").length, 1, run.stderr);
    assert.match(run.stderr.trim(), wanted);
  }
  assert.equal(parseArgs([...named, "--flags", "part1 part2", "--bots"]).problem, null);
  assert.equal(parseArgs(["--flags", ""]).problem, null);
  rmSync(home, { recursive: true, force: true });
});

test("a named run needs exactly one known sketch and at least one match", () => {
  const available = ["core-loop", "other"];
  assert.match(validateRun(parseArgs(["--test", "x"]), available), /exactly one --sketch/);
  assert.match(
    validateRun(
      parseArgs(["--test", "x", "--sketch", "core-loop", "--sketch", "other"]),
      available,
    ),
    /exactly one --sketch/,
  );
  assert.match(validateRun(parseArgs(["--sketch", "nope"]), available), /no sketch named nope/);
  assert.equal(validateRun(parseArgs(["--sketch", "core-loop", "--test", "x"]), available), null);
  assert.equal(validateRun(parseArgs([]), available), null);
  assert.match(noMatchMessage("core-loop", ["zzz_*"]), /no test in core-loop matching zzz_\*/);
});

test("verdict lines and check counts are detected tolerantly", () => {
  assert.equal(hasVerdictLine("a -> PASS\nboss_flow_test: PASS\n"), true);
  assert.equal(hasVerdictLine("boss_flow_test: FAIL (2 checks)\r\n"), true);
  assert.equal(hasVerdictLine("a -> PASS\nall good\n"), false);
  assert.equal(hasVerdictLine("  indented: PASS\n"), false);
  assert.deepEqual(countChecks("a -> PASS\nb -> PASS\nc -> FAIL\nx: PASS\n"), {
    passes: 2,
    fails: 1,
  });
  assert.deepEqual(countChecks("x: PASS\n"), { passes: 0, fails: 0 });
});

test("a child's other_test PASS does not satisfy the parent", () => {
  const child = spawnSync(process.execPath, ["-e", 'console.log("other_test: PASS")'], {
    encoding: "utf8",
  });
  assert.equal(child.status, 0);
  const parent = judge({
    test: "res://tests/parent_test.gd",
    status: child.status,
    output: child.stdout,
  });
  assert.equal(parent.ok, false);
  assert.equal(parent.verdict, false);
  assert.equal(parent.reason, MISSING_VERDICT);
  assert.equal(
    judge({
      test: "res://tests/parent_test.gd",
      status: 0,
      output: "other_test: PASS\nparent_test: PASS (2 checks)\r\n",
    }).ok,
    true,
  );
  assert.equal(
    judge({
      test: "res://tests/parent_test.gd",
      status: 0,
      output: "parent_test_extra: PASS\n",
    }).ok,
    false,
  );
  assert.equal(hasVerdictLine("parent.test: PASS\n", "res://tests/parent.test.gd"), true);
  assert.equal(hasVerdictLine("parentXtest: PASS\n", "res://tests/parent.test.gd"), false);
});

test("the machine pool grows with hardware threads, never below two, and validates SMOKE_SLOTS", () => {
  assert.equal(machineSlotCount({}, 4), 2);
  assert.equal(machineSlotCount({}, 18), 2);
  assert.equal(machineSlotCount({}, 32), 4);
  assert.equal(machineSlotCount({ SMOKE_SLOTS: "3" }, 32), 3);
  for (const value of ["0", "-1", "1.5", "nope", "", "Infinity"]) {
    assert.throws(() => machineSlotCount({ SMOKE_SLOTS: value }), /positive integer/);
  }
});

test("two runs acquire two slots and a third waits", async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-slots-"));
  const leases = [];
  const options = {
    directory,
    slots: 2,
    log: () => {},
    sleep: async () => assert.fail("unexpected wait"),
  };
  try {
    leases.push(await acquireSlot(options));
    assert.equal(namedRunMustWait(options), false);
    leases.push(await acquireSlot(options));
    assert.notEqual(leases[0].slot, leases[1].slot);
    assert.equal(namedRunMustWait(options), true);
    let sleeps = 0;
    leases.push(
      await acquireSlot({
        ...options,
        pollMs: 7,
        sleep: async (ms) => {
          assert.equal(ms, 7);
          assert.equal(++sleeps, 1);
          assert.equal(namedRunMustWait(options), true);
          leases[0].release();
        },
      }),
    );
    assert.equal(sleeps, 1);
    assert.equal(leases[2].slot, leases[0].slot);
    assert.equal(typeof leases[2].waitMs, "number");
    leases[0].release();
    assert.equal(namedRunMustWait(options), true, "an old release cannot delete the new claim");
  } finally {
    for (const lease of leases) lease.release();
    rmSync(directory, { recursive: true, force: true });
  }
});

test("a dead pid slot is reclaimed without waiting", async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-dead-slot-"));
  let lease;
  try {
    const dead = spawnSync(process.execPath, ["-e", ""], { encoding: "utf8" });
    assert.equal(dead.status, 0);
    assert.throws(() => process.kill(dead.pid, 0), { code: "ESRCH" });
    const slot = path.join(directory, "slot-0");
    mkdirSync(slot);
    writeFileSync(path.join(slot, "claim-dead"), String(dead.pid));
    lease = await acquireSlot({
      directory,
      slots: 1,
      sleep: async () => assert.fail("dead pid made us wait"),
    });
    assert.equal(lease.slot, slot);
    assert.equal(existsSync(path.join(slot, "claim-dead")), false);
    assert.equal(namedRunMustWait({ directory, slots: 1 }), true);
    lease.release();
    assert.equal(namedRunMustWait({ directory, slots: 1 }), false);
    assert.deepEqual(readdirSync(directory), []);
  } finally {
    lease?.release();
    rmSync(directory, { recursive: true, force: true });
  }
});

test("a fresh unkillable-pid claim holds its slot", async (t) => {
  const kill = process.kill.bind(process);
  t.mock.method(process, "kill", (pid, signal) => {
    if (pid === 1 && signal === 0)
      throw Object.assign(new Error("fixture EPERM"), { code: "EPERM" });
    return kill(pid, signal);
  });
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-foreign-young-"));
  try {
    assert.throws(() => process.kill(1, 0), { code: "EPERM" });
    const slot = path.join(directory, "slot-0");
    mkdirSync(slot);
    writeFileSync(path.join(slot, "claim-foreign"), "1");
    assert.equal(namedRunMustWait({ directory, slots: 1 }), true);
    await assert.rejects(
      acquireSlot({
        directory,
        slots: 1,
        sleep: async () => {
          throw new Error("waited");
        },
      }),
      /waited/,
    );
    assert.equal(existsSync(path.join(slot, "claim-foreign")), true);
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
});

test("a stale unkillable-pid claim is reclaimed at once", async (t) => {
  const kill = process.kill.bind(process);
  t.mock.method(process, "kill", (pid, signal) => {
    if (pid === 1 && signal === 0)
      throw Object.assign(new Error("fixture EPERM"), { code: "EPERM" });
    return kill(pid, signal);
  });
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-foreign-slot-"));
  let lease;
  try {
    assert.throws(() => process.kill(1, 0), { code: "EPERM" });
    const slot = path.join(directory, "slot-0");
    mkdirSync(slot);
    writeFileSync(path.join(slot, "claim-foreign"), "1");
    const old = (Date.now() - STALE_CLAIM_MS - 60_000) / 1000;
    utimesSync(path.join(slot, "claim-foreign"), old, old);
    assert.equal(namedRunMustWait({ directory, slots: 1 }), false);
    lease = await acquireSlot({
      directory,
      slots: 1,
      sleep: async () => assert.fail("stale claim made us wait"),
    });
    assert.equal(lease.slot, slot);
    assert.equal(existsSync(path.join(slot, "claim-foreign")), false);
  } finally {
    lease?.release();
    rmSync(directory, { recursive: true, force: true });
  }
});

test("a lease heartbeat refreshes its claim mtime", async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-heartbeat-"));
  let lease;
  try {
    assert.ok(HEARTBEAT_MS < STALE_CLAIM_MS);
    lease = await acquireSlot({ directory, slots: 1, heartbeatMs: 20 });
    const claimFile = path.join(lease.slot, readdirSync(lease.slot)[0]);
    const old = (Date.now() - 600_000) / 1000;
    utimesSync(claimFile, old, old);
    await new Promise((r) => setTimeout(r, 200));
    assert.ok(Date.now() - statSync(claimFile).mtimeMs < STALE_CLAIM_MS);
    assert.equal(namedRunMustWait({ directory, slots: 1 }), true);
  } finally {
    lease?.release();
    rmSync(directory, { recursive: true, force: true });
  }
});

test("a slot published after a long wait is never born stale", async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-born-stale-"));
  let lease;
  try {
    const backdate = () => {
      const claim = readdirSync(directory).find((name) => name.startsWith("claim-"));
      const file = path.join(directory, claim, claim);
      const old = (Date.now() - STALE_CLAIM_MS - 60_000) / 1000;
      utimesSync(file, old, old);
    };
    lease = await acquireSlot({
      directory,
      slots: 1,
      heartbeatMs: 3_600_000,
      beforePublish: backdate,
    });
    assert.equal(namedRunMustWait({ directory, slots: 1 }), true);
    let slept = false;
    const second = acquireSlot({
      directory,
      slots: 1,
      pollMs: 1,
      log: () => {},
      sleep: async () => {
        slept = true;
        throw new Error("second runner waited, as it should");
      },
    });
    await assert.rejects(second, /second runner waited/);
    assert.equal(slept, true);
    assert.equal(existsSync(lease.slot), true);
  } finally {
    lease?.release();
    rmSync(directory, { recursive: true, force: true });
  }
});

test("a stale waiter directory is swept and a fresh one is kept", async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-waiters-"));
  let lease;
  try {
    const waiter = (name, ageMs) => {
      const dir = path.join(directory, name);
      mkdirSync(dir);
      writeFileSync(path.join(dir, name), "99999999");
      const t = (Date.now() - ageMs) / 1000;
      utimesSync(dir, t, t);
      return dir;
    };
    const stale = waiter("claim-1-stale", STALE_CLAIM_MS + 60_000);
    const fresh = waiter("claim-2-fresh", 1000);
    lease = await acquireSlot({
      directory,
      slots: 1,
      sleep: async () => assert.fail("unexpected wait"),
    });
    assert.equal(existsSync(stale), false);
    assert.equal(existsSync(fresh), true);
  } finally {
    lease?.release();
    rmSync(directory, { recursive: true, force: true });
  }
});

test("waiters take free slots in arrival order", async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-queue-"));
  const leases = [];
  const waiter = (name, pid) => {
    const dir = path.join(directory, name);
    mkdirSync(dir);
    writeFileSync(path.join(dir, name), String(pid));
    return dir;
  };
  try {
    const older = waiter(`claim-${process.pid}-t1-older`, process.pid);
    waiter("claim-99999999-t2-gone", 99999999);
    let sleeps = 0;
    leases.push(
      await acquireSlot({
        directory,
        slots: 1,
        pollMs: 5,
        log: () => {},
        sleep: async () => {
          sleeps++;
          assert.equal(
            existsSync(path.join(directory, "slot-0")),
            false,
            "a newer run jumped the queue",
          );
          rmSync(older, { recursive: true, force: true });
        },
      }),
    );
    assert.equal(sleeps, 1, "the newer run waits only while the older live waiter is ahead");
    leases[0].release();
    const untimed = waiter(`claim-${process.pid}-untimed`, process.pid);
    leases.push(
      await acquireSlot({
        directory,
        slots: 1,
        pollMs: 5,
        log: () => {},
        sleep: async () => rmSync(untimed, { recursive: true, force: true }),
      }),
    );
    assert.equal(existsSync(untimed), false, "a runner from before arrival times queues first");
    leases[1].release();
    waiter(`claim-${process.pid}-t3-ahead`, process.pid);
    leases.push(
      await acquireSlot({
        directory,
        slots: 2,
        log: () => {},
        sleep: async () => assert.fail("a spare slot is left for the run behind"),
      }),
    );
  } finally {
    for (const lease of leases) lease.release();
    rmSync(directory, { recursive: true, force: true });
  }
});

test("waitForMachine claims a slot and records wait duration", async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-named-slot-"));
  const exitsBefore = new Set(process.listeners("exit"));
  try {
    const waited = await waitForMachine({
      directory,
      slots: 1,
      sleep: async () => assert.fail("unexpected wait"),
    });
    assert.equal(typeof waited, "number");
    assert.equal(namedRunMustWait({ directory, slots: 1 }), true);
  } finally {
    for (const listener of process.listeners("exit")) {
      if (!exitsBefore.has(listener)) {
        listener();
        process.removeListener("exit", listener);
      }
    }
    rmSync(directory, { recursive: true, force: true });
  }
});

test("independent runs share slots and reclaim a killed holder", { timeout: 10_000 }, async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-process-slots-"));
  const children = [];
  const source = `
    import { acquireMachine } from ${JSON.stringify(new URL("./sketch-smoke.mjs", import.meta.url).href)};
    console.log = () => process.send({ kind: "waiting" });
    process.on("message", () => process.exit(0));
    const waitMs = await acquireMachine(5);
    process.send({ kind: "acquired", waitMs });
  `;
  const start = () => {
    const child = spawn(process.execPath, ["--input-type", "module", "-e", source], {
      env: {
        ...process.env,
        SCRAPKEEP_LOCK_DIR: directory,
        SMOKE_SLOTS: "2",
      },
      stdio: ["ignore", "pipe", "pipe", "ipc"],
    });
    const closed = once(child, "close");
    children.push({ child, closed });
    return child;
  };
  try {
    const first = start();
    assert.equal((await once(first, "message"))[0].kind, "acquired");
    const second = start();
    assert.equal((await once(second, "message"))[0].kind, "acquired");
    const third = start();
    assert.equal((await once(third, "message"))[0].kind, "waiting");
    const acquired = once(third, "message");
    first.kill("SIGKILL");
    assert.equal((await acquired)[0].kind, "acquired");
    assert.equal(
      readdirSync(path.join(directory, "scrapkeep-sketch-smoke.slots")).filter((name) =>
        name.startsWith("slot-"),
      ).length,
      2,
    );
    second.send("release");
    third.send("release");
    await Promise.all(children.map(({ closed }) => closed));
    assert.deepEqual(readdirSync(path.join(directory, "scrapkeep-sketch-smoke.slots")), []);
  } finally {
    for (const { child } of children) {
      if (child.exitCode === null && child.signalCode === null) child.kill("SIGKILL");
    }
    await Promise.all(children.map(({ closed }) => closed));
    rmSync(directory, { recursive: true, force: true });
  }
});

test("the receipt keeps a nonzero lock wait", () => {
  const receipt = buildReceipt({
    label: "gate",
    argv: [],
    root: "/r",
    git: null,
    godot: {},
    sketches: [],
    flags: [],
    width: 2,
    lockWaitMs: 17,
    startedAt: "t",
    wallMs: 0,
    stems: {},
    results: [],
  });
  assert.equal(receipt.lock_wait_ms, 17);
});

test("the receipt carries every field and its totals", () => {
  const results = [
    {
      label: "s import",
      ok: true,
      exit: 0,
      ms: 5,
      solo: false,
      passes: 0,
      fails: 0,
      verdict_line: null,
      skips: [],
    },
    {
      label: "s res://tests/a.gd",
      ok: true,
      exit: 0,
      ms: 9,
      solo: false,
      passes: 3,
      fails: 0,
      verdict_line: true,
      skips: ["SKIP x"],
    },
    {
      label: "s res://tests/b.gd",
      ok: false,
      exit: 1,
      ms: 7,
      solo: true,
      passes: 1,
      fails: 1,
      verdict_line: false,
      skips: [],
    },
  ];
  const receipt = buildReceipt({
    label: "named",
    argv: ["--test", "a"],
    root: "/r",
    git: { head: "h", tree: "t".repeat(40), clean: false, dirty_paths: ["x"] },
    godot: { binary: "/g", version: "4.7.2" },
    sketches: ["sketches/s"],
    flags: ["--scrap=armor"],
    width: 2,
    lockWaitMs: 0,
    startedAt: "2026-10-01T00:00:00.000Z",
    wallMs: 21,
    stems: { "sketches/s": 4 },
    results,
  });
  assert.equal(receipt.schema, "scrapkeep-smoke-receipt/1");
  assert.deepEqual(receipt.totals, {
    runs: 3,
    failed: 1,
    skipped: 1,
    missing_verdict: 1,
    quarantined_red: [],
    quarantine_stale: [],
  });
  assert.equal(receipt.ok, false);
  for (const key of [
    "label",
    "argv",
    "root",
    "head",
    "tree",
    "clean",
    "dirty_paths",
    "godot",
    "sketches",
    "flags",
    "width",
    "lock_wait_ms",
    "started_at",
    "wall_ms",
    "stems",
    "results",
    "totals",
    "ok",
  ]) {
    assert.ok(key in receipt, key);
  }
  assert.deepEqual(Object.keys(receipt.results[1]), [
    "label",
    "ok",
    "exit",
    "ms",
    "solo",
    "passes",
    "fails",
    "verdict_line",
    "skips",
  ]);
  assert.equal(
    receiptFileName("named", receipt.tree, receipt.started_at),
    "named-tttttttttttt-2026-10-01T00-00-00-000Z.json",
  );
});

test("without git the receipt's git fields are null", () => {
  const receipt = buildReceipt({
    label: "x",
    argv: [],
    root: "/r",
    git: null,
    godot: { binary: "/g", version: null },
    sketches: [],
    flags: [],
    width: 1,
    lockWaitMs: 0,
    startedAt: "t",
    wallMs: 0,
    stems: {},
    results: [],
  });
  assert.equal(receipt.head, null);
  assert.equal(receipt.tree, null);
  assert.equal(receipt.clean, null);
  assert.equal(receipt.ok, true);
  assert.equal(
    receiptFileName("x", null, "2026-10-01T00:00:00.000Z"),
    "x-nogit-2026-10-01T00-00-00-000Z.json",
  );
});

const result = (label, ok, extra = {}) => ({
  label,
  ok,
  exit: ok ? 0 : 1,
  ms: 1,
  solo: false,
  passes: 0,
  fails: 0,
  verdict_line: true,
  skips: [],
  ...extra,
});
const testLabel = (name) => `sketches/core-loop res://tests/${name}.gd`;

test("the quarantine file parses into entries and names", () => {
  const text =
    "test\towner\treason\tadded\tdeadline\na_test\tO1\twhy\t2026-10-01\twave 3\r\n\nb_test\tB0\tbecause\t2026-10-01\twave 3\n";
  assert.deepEqual(parseQuarantine(text)[0], {
    test: "a_test",
    owner: "O1",
    reason: "why",
    added: "2026-10-01",
    deadline: "wave 3",
  });
  assert.deepEqual([...quarantinedNames(text)], ["a_test", "b_test"]);
  assert.deepEqual(parseQuarantine(""), []);
});

test("a quarantined failure names its owner and reason, and the readers agree", () => {
  const entry = parseQuarantine(
    "test\towner\treason\tadded\tdeadline\na_test\tO1\twhy; #1\t2026-10-01\twave 3\n",
  )[0];
  assert.equal(quarantineNote(entry), "quarantined: a_test (O1: why; #1)");
  const dir = mkdtempSync(path.join(os.tmpdir(), "quarantine-"));
  try {
    mkdirSync(path.join(dir, "tests"));
    writeFileSync(
      path.join(dir, "tests", "QUARANTINE.tsv"),
      "test\towner\treason\tadded\tdeadline\nfixture_test\tSystems\texit abort after 12 passing checks; #241 1\t2026-10-22\t2026-10-29\n",
    );
    const rows = readQuarantineEntries(dir);
    const fixture = rows.find((row) => row.test === "fixture_test");
    assert.equal(fixture.owner, "Systems");
    assert.match(
      quarantineNote(fixture),
      /^quarantined: fixture_test \(Systems: exit abort .*#241 1\)$/,
    );
    assert.deepEqual(
      [...readQuarantine(dir)],
      rows.map((row) => row.test),
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("an expired quarantine row is reported and an unexpired or free-text one is not", () => {
  const rows = parseQuarantine(
    "test\towner\treason\tadded\tdeadline\na_test\tO1\twhy\t2026-10-01\t2026-10-29\nb_test\tO2\twhy\t2026-10-01\twave 3\n",
  );
  assert.deepEqual(expiredQuarantine(rows, "2026-10-29"), []);
  const late = expiredQuarantine(rows, "2026-10-30");
  assert.deepEqual(
    late.map((row) => row.test),
    ["a_test"],
  );
  assert.equal(
    expiredLine(late[0]).startsWith("quarantine expired: a_test (O1) deadline 2026-10-29"),
    true,
  );
});

test("quarantine rows reach the human output and the receipt with that run's result", () => {
  const entry = {
    test: "a_test",
    owner: "Systems",
    reason: "why; #1",
    added: "2026-10-22",
    deadline: "2026-10-29",
  };
  const stale = { ...entry, test: "b_test" };
  const results = [
    result(testLabel("a_test"), false, {
      quarantined: true,
      quarantine: entry,
      exit: null,
      signal: "SIGABRT",
      fails: 0,
    }),
    result(testLabel("b_test"), true, { quarantined: true, quarantine: stale, exit: 0, fails: 0 }),
    result(testLabel("c_test"), true),
  ];
  const records = quarantineRecords(results);
  assert.deepEqual(
    records.map((row) => [row.test, row.result, row.signal, row.failing_checks]),
    [
      ["a_test", "red", "SIGABRT", 0],
      ["b_test", "green", null, 0],
    ],
  );
  const lines = quarantineLines(records);
  assert.ok(
    lines.some((line) =>
      line.includes(
        "a_test: 0 failing checks, signal SIGABRT (Systems: why; #1; deadline 2026-10-29)",
      ),
    ),
  );
  assert.ok(
    lines.some((line) => line.startsWith("quarantined but green")) &&
      lines.some((line) => line.includes("b_test")),
  );
  const receipt = buildReceipt({
    label: "t",
    argv: [],
    root: "/r",
    git: null,
    godot: "g",
    sketches: [],
    flags: [],
    width: 1,
    lockWaitMs: 0,
    startedAt: "x",
    wallMs: 1,
    stems: {},
    results,
    expired: [],
  });
  assert.equal(receipt.quarantined.length, 2);
  assert.deepEqual(Object.keys(receipt.quarantined[0]).sort(), [
    "deadline",
    "exit",
    "failing_checks",
    "owner",
    "reason",
    "result",
    "signal",
    "test",
  ]);
});

test("a red quarantined test does not fail the run, a green one is stale, any other failure fails", () => {
  const red = [
    result("sketches/core-loop import", true),
    result(testLabel("a_test"), false, { quarantined: true }),
    result(testLabel("c_test"), true),
  ];
  assert.equal(runPasses(red), true);
  assert.deepEqual(quarantineVerdict(red).quarantined_red, ["a_test"]);
  assert.deepEqual(quarantineVerdict(red).quarantine_stale, []);
  const green = [result(testLabel("a_test"), true, { quarantined: true })];
  assert.equal(runPasses(green), true);
  assert.deepEqual(quarantineVerdict(green).quarantine_stale, ["a_test"]);
  assert.equal(runPasses([...red, result(testLabel("d_test"), false)]), false);
});

test("the receipt lists quarantine outcomes and never counts them as failed", () => {
  const receipt = buildReceipt({
    label: "named",
    argv: [],
    root: "/r",
    git: null,
    godot: { binary: "/g", version: null },
    sketches: [],
    flags: [],
    width: 1,
    lockWaitMs: 0,
    startedAt: "t",
    wallMs: 0,
    stems: {},
    results: [
      result(testLabel("a_test"), false, { quarantined: true }),
      result(testLabel("b_test"), true, { quarantined: true }),
      result(testLabel("c_test"), true),
    ],
  });
  assert.equal(receipt.totals.failed, 0);
  assert.deepEqual(receipt.totals.quarantined_red, ["a_test"]);
  assert.deepEqual(receipt.totals.quarantine_stale, ["b_test"]);
  assert.equal(receipt.results[0].quarantined, true);
  assert.equal("quarantined" in receipt.results[2], false);
  assert.equal(receipt.ok, true);
});

test("a gate run refuses launch flags from --flags or the environment", () => {
  assert.match(
    gateFlagsError(parseArgs(["--receipt", "gate", "--flags", "--scrap=armor"])),
    /refuses launch flags/,
  );
  assert.match(
    gateFlagsError(parseArgs(["--receipt", "gate"], { SMOKE_FLAGS: "--music=ace" })),
    /SMOKE_FLAGS/,
  );
  assert.equal(gateFlagsError(parseArgs(["--receipt", "gate"], {})), null);
  assert.equal(gateFlagsError(parseArgs(["--flags", "--scrap=armor"])), null);
});

test("a receipt that cannot be written is exit 3 and one clear line", () => {
  const lines = [];
  const code = emitReceipt(
    { label: "x" },
    () => {
      throw new Error("ENOSPC: no space left");
    },
    (line) => lines.push(line),
  );
  assert.equal(code, 3);
  assert.equal(lines.length, 1);
  assert.match(lines[0], /could not write the receipt under .*receipts: ENOSPC/);
  const ok = [];
  assert.equal(
    emitReceipt(
      { label: "x" },
      () => "/p/x.json",
      (line) => ok.push(line),
    ),
    null,
  );
  assert.deepEqual(ok, ["receipt /p/x.json"]);
});

test("every export the runner had before the quarantine unit still exists", async () => {
  const module = await import("./sketch-smoke.mjs");
  for (const name of [
    "binary",
    "sketchDirectories",
    "testScripts",
    "isSolo",
    "isSoloScript",
    "jobCount",
    "skipLines",
    "hasVerdictLine",
    "countChecks",
    "globToRegExp",
    "matchesGlob",
    "selectTests",
    "splitFlags",
    "parseArgs",
    "validateRun",
    "noMatchMessage",
    "acquireMachine",
    "namedRunMustWait",
    "waitForMachine",
    "receiptFileName",
    "buildReceipt",
  ]) {
    assert.ok(name in module, name);
  }
});

test("a test that exits 0 with no verdict line fails and says why", () => {
  const ended = judge({ test: true, status: 0, output: "[a] x -> PASS\n[b] y -> PASS\n" });
  assert.equal(ended.ok, false);
  assert.equal(ended.missing, true);
  assert.equal(ended.reason, MISSING_VERDICT);
  assert.equal(MISSING_VERDICT, "no verdict line: the test ended early");
  const done = judge({
    test: true,
    status: 0,
    output: "[a] x -> PASS\nsuite_test: PASS (1 checks)\n",
  });
  assert.equal(done.ok, true);
  assert.equal(done.missing, false);
  const skipped = judge({ test: true, status: 0, output: "[ace] stems missing -> SKIP\n" });
  assert.equal(skipped.ok, true);
  assert.equal(skipped.missing, false);
  assert.equal(skipped.skips.length, 1);
  assert.equal(judge({ test: false, status: 0, output: "booted\n" }).ok, true);
  assert.equal(
    judge({ test: true, status: 1, output: "suite_test: FAIL (1 of 2 checks)\n" }).ok,
    false,
  );
  assert.equal(done.reason, null);
  assert.equal(skipped.reason, null);
});

test("a nonzero exit and a kill give their own reason, not the missing-verdict one", () => {
  const crashed = judge({ test: true, status: 1, output: "[a] x -> PASS\n" });
  assert.equal(crashed.ok, false);
  assert.equal(crashed.reason, "the test exited with code 1");
  assert.notEqual(crashed.reason, MISSING_VERDICT);
  const killed = judge({ test: true, status: null, output: "[a] x -> PASS\n" });
  assert.equal(killed.ok, false);
  assert.equal(killed.reason, "the test was killed at the time limit or by a signal");
  const failed = judge({ test: true, status: 0, output: "suite_test: FAIL (1 of 2 checks)\n" });
  assert.equal(failed.reason, "the test printed a FAIL verdict");
});

test("a skip line exempts a test only when no check ran", () => {
  const mixed = judge({
    test: true,
    status: 0,
    output: "[a] x -> PASS\n[b] stems missing -> SKIP\n",
  });
  assert.equal(mixed.ok, false);
  assert.equal(mixed.missing, true);
  assert.equal(mixed.reason, MISSING_VERDICT);
  const withVerdict = judge({
    test: true,
    status: 0,
    output: "[a] x -> PASS\n[b] stems missing -> SKIP\nsuite_test: PASS (1 checks)\n",
  });
  assert.equal(withVerdict.ok, true);
});

test("a FAIL verdict fails the test whatever the exit code and wherever the line sits", () => {
  const early = judge({
    test: true,
    status: 0,
    output: "suite_test: FAIL (1 of 2 checks)\ntrailing line\n",
  });
  assert.equal(early.ok, false);
  assert.equal(early.missing, false);
  assert.equal(early.reason, "the test printed a FAIL verdict");
  const both = judge({
    test: true,
    status: 0,
    output: "suite_test: PASS (2 checks)\nsuite_test: FAIL (1 of 2 checks)\n",
  });
  assert.equal(both.ok, false);
});

test("a skipped test is not counted as missing a verdict in the receipt", () => {
  const rows = [
    {
      label: "s res://tests/a.gd",
      ok: true,
      exit: 0,
      ms: 1,
      passes: 0,
      fails: 0,
      verdict_line: false,
      skips: ["SKIP stems"],
    },
    {
      label: "s res://tests/b.gd",
      ok: false,
      exit: 0,
      ms: 1,
      passes: 2,
      fails: 0,
      verdict_line: false,
      skips: [],
    },
  ];
  const receipt = buildReceipt({
    label: "x",
    argv: [],
    root: "/r",
    git: null,
    godot: { binary: "/g", version: null },
    sketches: [],
    flags: [],
    width: 1,
    lockWaitMs: 0,
    startedAt: "t",
    wallMs: 0,
    stems: {},
    results: rows,
  });
  assert.equal(receipt.totals.missing_verdict, 1);
  assert.equal(receipt.totals.skipped, 1);
});

test("the receipt counts a skip line with checks and no verdict as missing, as judge does", () => {
  const rows = [
    {
      label: "s res://tests/a.gd",
      ok: true,
      exit: 0,
      ms: 1,
      passes: 0,
      fails: 0,
      verdict_line: false,
      skips: ["SKIP stems"],
    },
    {
      label: "s res://tests/c.gd",
      ok: false,
      exit: 0,
      ms: 1,
      passes: 1,
      fails: 0,
      verdict_line: false,
      skips: ["SKIP stems"],
    },
  ];
  const receipt = buildReceipt({
    label: "x",
    argv: [],
    root: "/r",
    git: null,
    godot: { binary: "/g", version: null },
    sketches: [],
    flags: [],
    width: 1,
    lockWaitMs: 0,
    startedAt: "t",
    wallMs: 0,
    stems: {},
    results: rows,
  });
  assert.equal(receipt.totals.missing_verdict, 1);
  assert.equal(receipt.totals.skipped, 2);
});

test("an error line under a PASS verdict fails with its own reason", () => {
  const errored = judge({
    test: true,
    status: 0,
    output: "SCRIPT ERROR: bad call\nsuite_test: PASS (2 checks)\n",
  });
  assert.equal(errored.ok, false);
  assert.equal(errored.reason, "the test printed an error line");
});

test(
  "a script error inside an awaited part of a test cannot pass",
  { skip: !existsSync(binary) },
  () => {
    const project = mkdtempSync(path.join(os.tmpdir(), "verdict-fixture-"));
    try {
      writeFileSync(
        path.join(project, "project.godot"),
        'config_version=5\n[application]\nconfig/name="fixture"\n',
      );
      writeFileSync(
        path.join(project, "hazard.gd"),
        [
          "extends SceneTree",
          "func _initialize() -> void:",
          "\t_run.call_deferred()",
          "func _part() -> void:",
          '\tprint("[one] first -> PASS")',
          "\tawait process_frame",
          "\tvar empty: Dictionary = {}",
          '\tvar broken = empty["absent"].call()',
          '\tprint("[two] second -> PASS")',
          "func _run() -> void:",
          "\tawait _part()",
          "\tquit(0)",
          "",
        ].join("\n"),
      );
      const run = spawnSync(binary, ["--headless", "--path", project, "--script", "hazard.gd"], {
        encoding: "utf8",
        timeout: 60_000,
        env: { ...process.env, ...userDataEnv(path.join(project, "data")) },
      });
      const output = (run.stdout || "") + (run.stderr || "");
      assert.equal(run.status, 0);
      assert.match(output, /^SCRIPT ERROR/m);
      assert.match(output, /\[one\] first -> PASS/);
      assert.doesNotMatch(output, /\[two\]/);
      assert.equal(hasVerdictLine(output), false);
      const judged = judge({ test: true, status: run.status, output });
      assert.equal(judged.ok, false);
      assert.equal(judged.missing, true);
      const withoutErrorLines = output
        .split("\n")
        .filter((line) => !/^SCRIPT ERROR/.test(line))
        .join("\n");
      const quiet = judge({ test: true, status: 0, output: withoutErrorLines });
      assert.equal(quiet.ok, false);
      assert.equal(quiet.missing, true);
    } finally {
      rmSync(project, { recursive: true, force: true });
    }
  },
);

test("the time scale stretches a limit past the ceilings and refuses a value out of range", () => {
  assert.equal(timeScale({}), 1);
  assert.equal(timeScale({ SMOKE_TIME_SCALE: "1.5" }), 1.5);
  assert.throws(() => timeScale({ SMOKE_TIME_SCALE: "0.5" }), /from 1 to 4/);
  assert.throws(() => timeScale({ SMOKE_TIME_SCALE: "9" }), /from 1 to 4/);
  assert.throws(() => timeScale({ SMOKE_TIME_SCALE: "fast" }), /from 1 to 4/);
  assert.equal(testTimeoutMs("# smoke: solo timeout=360s\n"), 360_000);
  assert.equal(testTimeoutMs("# smoke: solo timeout=360s\n", 1.5), 540_000);
  assert.equal(
    testTimeoutMs("# smoke: solo timeout=9999s\n", 1.5),
    5_400_000,
    "the marker still stops at its ceiling before the scale",
  );
  assert.equal(testTimeoutMs("# smoke: bots timeout=1800s\n", 1.5), 2_700_000);
  assert.equal(testTimeoutMs("extends SceneTree\n", 2), 360_000);
});

test("a receipt names the time scale only when one was used", () => {
  const base = {
    label: "t",
    argv: [],
    root: "/r",
    git: null,
    godot: "g",
    sketches: [],
    flags: [],
    width: 1,
    lockWaitMs: 0,
    startedAt: "x",
    wallMs: 1,
    stems: {},
    results: [],
  };
  assert.equal("time_scale" in buildReceipt(base), false);
  assert.equal(buildReceipt({ ...base, timeScale: 1.5 }).time_scale, 1.5);
});

test("a failure lists its failed checks, engine errors and time-outs, and caps the list", () => {
  const output = [
    "  [a check] 3 -> PASS",
    "  [small median] 119.1 s against 103.8 s -> FAIL",
    "ERROR: res://src/world/ambient_life.gd:85 - Invalid call",
    "SCRIPT ERROR: Invalid call. Nonexistent function 'run' in base 'CtxDouble'.",
    "child class 5 timed out after 100 s",
    "an ordinary line that mentions errors in passing",
  ].join("\n");
  assert.deepEqual(
    failingLines(output).map((line) => line.trim().slice(0, 14)),
    ["[small median]", "ERROR: res://s", "SCRIPT ERROR: ", "child class 5 "],
  );
  assert.deepEqual(failingLines("SCRIPT ERROR: no 'run'\nok\nSCRIPT ERROR: no 'run'\n"), [
    "SCRIPT ERROR: no 'run' (x2)",
  ]);
  assert.deepEqual(
    failingLines(
      "[child] exit 0, timed out false -> PASS\nFAIL boss_weak_crew child 3\n[child] timed out true -> FAIL\n",
    ),
    ["FAIL boss_weak_crew child 3", "[child] timed out true -> FAIL"],
  );
  const many = Array.from({ length: 70 }, (_, index) => `[check ${index}] -> FAIL`).join("\n");
  const capped = failingLines(many, 60);
  assert.equal(capped.length, 61);
  assert.match(capped[60], /10 more failing lines/);
});

test("a test's kept log is named after the test, whatever its sketch", () => {
  assert.equal(
    logFileName("sketches/core-loop res://tests/kest_set_piece_test.gd"),
    "kest_set_piece_test.log",
  );
  assert.equal(logFileName("sketches/core-loop import"), "sketches_core-loop_import.log");
});

const quietDir = () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-quiet-"));
  return { directory, quietDirectory: directory, log: () => {} };
};
const slotNames = (directory) => readdirSync(directory).filter((name) => name.startsWith("slot-"));

test("a runner waits while a frame reading holds the machine quiet", async () => {
  const at = quietDir();
  try {
    const hold = smoke.holdQuietSync({
      ...at,
      sleepSync: () => assert.fail("nothing to wait for"),
    });
    assert.equal(smoke.quietHolder(at.directory), process.pid);
    let sleeps = 0;
    const lines = [];
    const lease = await acquireSlot({
      ...at,
      slots: 2,
      pollMs: 5,
      log: (line) => lines.push(line),
      sleep: async () => {
        sleeps += 1;
        assert.deepEqual(slotNames(at.directory), []);
        if (sleeps === 3) hold.release();
      },
    });
    assert.equal(sleeps, 3);
    assert.equal(lines.length, 1);
    assert.match(
      lines[0],
      new RegExp(`frame reading \\(pid ${process.pid}\\).*${smoke.QUIET_HOLD}`),
    );
    assert.equal(smoke.quietHolder(at.directory), null);
    lease.release();
  } finally {
    rmSync(at.directory, { recursive: true, force: true });
  }
});

test("a runner on another slot pool waits for the hold", async () => {
  const quietDirectory = process.env.SCRAPKEEP_QUIET_DIR;
  const reading = mkdtempSync(path.join(os.tmpdir(), "smoke-pool-"));
  const pool = mkdtempSync(path.join(os.tmpdir(), "smoke-pool-"));
  const hold = smoke.holdQuietSync({
    directory: reading,
    quietDirectory,
    log: () => {},
    sleepSync: () => assert.fail("nothing to wait for"),
  });
  try {
    let sleeps = 0;
    const lease = await acquireSlot({
      directory: pool,
      slots: 1,
      log: () => {},
      sleep: async () => {
        sleeps += 1;
        hold.release();
      },
    });
    assert.equal(sleeps, 1);
    lease.release();
  } finally {
    hold.release();
    rmSync(reading, { recursive: true, force: true });
    rmSync(pool, { recursive: true, force: true });
  }
});

test("a runner that published its slot just after the reading took the hold gives it back", async () => {
  const at = quietDir();
  try {
    let hold;
    let reads = 0;
    let sleeps = 0;
    const real = smoke.quietHolder;
    const lease = await acquireSlot({
      ...at,
      slots: 1,
      sleep: async () => {
        sleeps += 1;
        assert.deepEqual(slotNames(at.directory), [], "the slot was given back");
        hold.release();
      },
      log: (line) => {
        reads += 1;
        assert.match(line, /frame reading/);
      },
      pollMs: 1,
      heartbeatMs: 1000,
      beforePublish: () => {
        if (!hold)
          hold = smoke.holdQuietSync({
            ...at,
            pid: process.ppid,
            sleepSync: () => assert.fail("no slot is published yet"),
          });
      },
    });
    assert.ok(real(at.directory) === null);
    assert.equal(sleeps, 1);
    assert.equal(reads, 1);
    assert.deepEqual(slotNames(at.directory), ["slot-0"]);
    lease.release();
  } finally {
    rmSync(at.directory, { recursive: true, force: true });
  }
});

test("a frame reading waits for running tests to finish, and gives up without holding the machine", async () => {
  const at = quietDir();
  try {
    const lease = await acquireSlot({ ...at, slots: 2 });
    let sleeps = 0;
    const lines = [];
    const hold = smoke.holdQuietSync({
      ...at,
      log: (line) => lines.push(line),
      sleepSync: () => {
        sleeps += 1;
        assert.equal(
          smoke.quietHolder(at.directory),
          process.pid,
          "the hold stands while it waits, so no new runner starts",
        );
        if (sleeps === 2) lease.release();
      },
    });
    assert.equal(sleeps, 2);
    assert.match(lines[0], /1 test runner/);
    hold.release();

    const busy = await acquireSlot({ ...at, slots: 2 });
    assert.throws(
      () => smoke.holdQuietSync({ ...at, timeoutMs: -1, sleepSync: () => {} }),
      /no frame reading taken/,
    );
    assert.equal(
      smoke.quietHolder(at.directory),
      null,
      "a reading that gave up leaves no hold behind",
    );
    busy.release();
  } finally {
    rmSync(at.directory, { recursive: true, force: true });
  }
});

test("a frame reading does not wait for a crashed runner's slot", () => {
  const at = quietDir();
  try {
    const slot = path.join(at.directory, "slot-0");
    mkdirSync(slot);
    writeFileSync(
      path.join(slot, "claim-dead"),
      String(spawnSync(process.execPath, ["-e", ""]).pid),
    );
    const hold = smoke.holdQuietSync({
      ...at,
      sleepSync: () => assert.fail("a dead slot is not busy"),
    });
    hold.release();
  } finally {
    rmSync(at.directory, { recursive: true, force: true });
  }
});

test("a dead or stale quiet hold blocks nobody and is replaced", () => {
  const at = quietDir();
  const file = path.join(at.directory, smoke.QUIET_HOLD);
  try {
    writeFileSync(file, String(spawnSync(process.execPath, ["-e", ""]).pid));
    assert.equal(smoke.quietHolder(at.directory), null);
    writeFileSync(file, "not a pid");
    assert.equal(smoke.quietHolder(at.directory), null);
    writeFileSync(file, String(process.pid));
    const old = new Date(Date.now() - smoke.QUIET_MAX_MS - 1000);
    utimesSync(file, old, old);
    assert.equal(smoke.quietHolder(at.directory), null);
    const hold = smoke.holdQuietSync({
      ...at,
      pid: process.ppid,
      sleepSync: () => assert.fail("unexpected wait"),
    });
    assert.equal(readFileSync(file, "utf8"), String(process.ppid));
    hold.release();
    assert.equal(existsSync(file), false);
    writeFileSync(file, String(process.pid));
    hold.release();
    assert.equal(existsSync(file), true);
  } finally {
    rmSync(at.directory, { recursive: true, force: true });
  }
});

test("a second frame reading waits for the first and never replaces a live hold", () => {
  const at = quietDir();
  const file = path.join(at.directory, smoke.QUIET_HOLD);
  try {
    const first = smoke.holdQuietSync({
      ...at,
      pid: process.ppid,
      sleepSync: () => assert.fail("unexpected wait"),
    });
    let sleeps = 0;
    const second = smoke.holdQuietSync({
      ...at,
      sleepSync: () => {
        sleeps += 1;
        assert.equal(
          readFileSync(file, "utf8"),
          String(process.ppid),
          "the live hold is untouched",
        );
        if (sleeps === 2) first.release();
      },
    });
    assert.equal(sleeps, 2);
    assert.equal(smoke.quietHolder(at.directory), process.pid);
    smoke.holdQuietSync({ ...at, sleepSync: () => assert.fail("already ours") });
    second.release();
    assert.throws(() => {
      smoke.holdQuietSync({ ...at, pid: process.ppid, sleepSync: () => {} });
      smoke.holdQuietSync({ ...at, timeoutMs: -1, sleepSync: () => {} });
    }, /another frame reading .* no frame reading taken/);
  } finally {
    rmSync(at.directory, { recursive: true, force: true });
  }
});

test("readings that start together never hold the machine at the same time", async () => {
  const at = quietDir();
  const script = `
    import { holdQuietSync } from ${JSON.stringify(new URL("./sketch-smoke.mjs", import.meta.url).href)};
    import { appendFileSync } from "node:fs";
    const hold = holdQuietSync({ directory: process.argv[2], quietDirectory: process.argv[2], pollMs: 5, log: () => {} });
    appendFileSync(process.argv[3], "in " + process.pid + "\\n");
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 40);
    appendFileSync(process.argv[3], "out " + process.pid + "\\n");
    hold.release();
  `;
  const journal = path.join(at.directory, "journal");
  const child = path.join(at.directory, "reading.mjs");
  writeFileSync(child, script);
  try {
    const exits = Array.from({ length: 6 }, () =>
      once(spawn(process.execPath, [child, at.directory, journal], { stdio: "inherit" }), "exit"),
    );
    for (const exit of await Promise.all(exits)) assert.deepEqual(exit, [0, null]);
    const lines = readFileSync(journal, "utf8").trim().split("\n");
    assert.equal(lines.length, 12);
    for (let index = 0; index < lines.length; index += 2) {
      const [, pid] = lines[index].split(" ");
      assert.equal(lines[index], "in " + pid);
      assert.equal(lines[index + 1], "out " + pid, "another reading entered before this one left");
    }
  } finally {
    rmSync(at.directory, { recursive: true, force: true });
  }
});

test("a long import leaves the event loop free, so a held slot keeps its heartbeat", async () => {
  let ticks = 0;
  const timer = setInterval(() => ticks++, 20);
  const collected = await smoke.spawnCollect(process.execPath, [
    "-e",
    "setTimeout(() => { console.log('done'); process.exit(3); }, 300)",
  ]);
  clearInterval(timer);
  assert.equal(collected.status, 3);
  assert.match(collected.output, /done/);
  assert.ok(ticks >= 5, `the loop ran ${ticks} timer ticks while the child ran`);
  const slow = await smoke.spawnCollect(process.execPath, ["-e", "setTimeout(() => {}, 5000)"], {
    timeoutMs: 100,
  });
  assert.equal(slow.signal, "SIGTERM", "the time limit still stops a child");
});

test("jobCount, soloWidth, and smokeWidth scale cleanly on wide machines and never clamp explicit SMOKE_JOBS", () => {
  assert.equal(smoke.jobCount({}, 32, 1), 16);
  assert.equal(smoke.jobCount({}, 16, 0), 12);
  assert.equal(smoke.jobCount({}, 8, 0), 6);
  assert.equal(smoke.jobCount({}, 4, 0), 3);
  assert.equal(smoke.jobCount({}, 4, 2), 2);
  assert.equal(smoke.jobCount({ SMOKE_JOBS: "12" }, 4, 3), 12);
  assert.equal(smoke.soloWidth({}, 16), 1);
  assert.equal(smoke.soloWidth({ SMOKE_SOLO_JOBS: "2" }, 16), 2);
  assert.equal(smoke.soloWidth({ SMOKE_SOLO_JOBS: "10" }, 4), 4);
  assert.equal(smoke.smokeBatchSize({}), 24);
  assert.equal(smoke.smokeBatchSize({ SMOKE_BATCH_SIZE: "30" }), 30);
  assert.throws(() => smoke.smokeBatchSize({ SMOKE_BATCH_SIZE: "0" }), /positive integer/);
  assert.equal(
    smoke.smokeWidth({ bots: true, named: true, testCount: 60, env: { SMOKE_JOBS: "12" } }),
    1,
  );
  assert.equal(smoke.smokeWidth({ named: true, testCount: 2, env: {}, jobs: 16 }), 2);
  assert.equal(smoke.smokeWidth({ named: true, testCount: 60, env: {}, jobs: 16 }), 16);
  assert.equal(
    smoke.smokeWidth({ named: true, testCount: 1, env: { SMOKE_JOBS: "6" }, jobs: 6 }),
    6,
  );
});

test("testFixedFps parses opt-in fixed-fps markers from the first five lines and batchable accepts leading comments", () => {
  assert.equal(smoke.testFixedFps("# smoke: fixed-fps=90\nextends SceneTree\n"), 90);
  assert.equal(
    smoke.testFixedFps("# smoke: solo timeout=360s fixed-fps=90\nextends SceneTree\n"),
    90,
  );
  assert.equal(smoke.testFixedFps("extends SceneTree\n"), null);
  assert.equal(
    smoke.testFixedFps("# c\n".repeat(5) + "# smoke: fixed-fps=90\nextends SceneTree\n"),
    null,
  );
  assert.equal(smoke.testFixedFps("# smoke: fixed-fps=0\nextends SceneTree\n"), null);
  assert.equal(smoke.testFixedFps("# smoke: fixed-fps=9999\nextends SceneTree\n"), null);
  assert.equal(smoke.batchable("# smoke: fixed-fps=90\nextends SceneTree\n"), true);
  assert.equal(smoke.batchable("# header\n\nextends SceneTree\n"), true);
  assert.equal(smoke.batchable("# smoke: solo fixed-fps=90\nextends SceneTree\n"), true);
  assert.equal(
    smoke.batchable('extends SceneTree\nfunc f():\n\tmesh.take_over_path("res://a.tres")\n'),
    false,
  );
});

test("script error stops a stalled child and fails only the active batch row", async () => {
  const child = spawn(process.execPath, [
    "-e",
    `
    console.log("note: SCRIPT ERROR: quoted text");
    process.stderr.write("SCRIPT ER");
    setImmediate(() => process.stderr.write("ROR: Invalid access to property 'at'\\n"));
    setTimeout(() => process.exit(0), 10000);
  `,
  ]);
  const failed = smoke.stopOnScriptError(child);
  const [code, signal] = await once(child, "close");
  assert.equal(failed(), true);
  assert.equal(code, null);
  assert.equal(signal, "SIGKILL");

  const tests = ["tests/a.gd", "tests/b.gd", "tests/c.gd"];
  const log = [
    "BATCH START tests/a.gd",
    "a: PASS",
    "BATCH END tests/a.gd exit=0 ms=5",
    "BATCH START tests/b.gd",
    "SCRIPT ERROR: Invalid access to property 'at'",
  ].join("\n");
  const { createBatchCollector } = await import("./sketch-fast.mjs");
  const collector = createBatchCollector(tests);
  collector.pushStdout(log.slice(0, log.indexOf("ERROR:")));
  collector.pushStdout(log.slice(log.indexOf("ERROR:")));
  for (const batch of [smoke.splitBatch(log, tests), collector.finish()]) {
    assert.deepEqual(
      batch.done.map((row) => [row.test, row.exit]),
      [
        [tests[0], 0],
        [tests[1], 1],
      ],
    );
    assert.match(batch.done[1].output, /Invalid access/);
    assert.equal(batch.cut, null);
    assert.deepEqual(batch.rest, [tests[2]]);
  }
});

test("splitBatch captures outside lines and batchHasOutsideError catches exit leaks", () => {
  const out = [
    "Godot Engine v4.7.2",
    "BATCH START tests/a_test.gd",
    "a_test: PASS",
    "BATCH END tests/a_test.gd exit=0 ms=40",
    "BATCH DONE 1 tests",
    "ERROR: 1 RID allocations of type 'P12GodotShape3D' were leaked at exit.",
  ].join("\n");
  const split = smoke.splitBatch(out, ["tests/a_test.gd"]);
  assert.equal(split.done.length, 1);
  assert.match(split.outside, /GodotShape3D/);
  assert.equal(smoke.batchHasOutsideError(split.outside, "linux"), true);
  assert.equal(smoke.batchHasOutsideError(split.outside, "darwin"), true);
  const macNoise =
    "ERROR: 2 RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit.\n";
  assert.equal(smoke.batchHasOutsideError(macNoise, "darwin"), false);
  assert.equal(smoke.batchHasOutsideError(macNoise, "linux"), true);
  const exitWarning =
    "WARNING: 150 ObjectDB instances were leaked at exit (run with `--verbose` for details).\n";
  assert.equal(smoke.batchHasOutsideError(exitWarning, "linux"), false);
  assert.equal(smoke.batchHasOutsideError(exitWarning, "darwin"), false);
});

test("warm batching in sketch-smoke emits per-test logs and reruns failures or exit leaks solo", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "smoke-warm-batch-"));
  try {
    copySmokeScripts(dir);
    writeFileSync(
      path.join(dir, "scripts/sketch-fast.timings.json"),
      JSON.stringify({
        tests: {
          "tests/alpha_test.gd": 1000,
          "tests/beta_test.gd": 1000,
          "tests/gamma_test.gd": 1000,
          "tests/leak_a_test.gd": 1000,
          "tests/leak_b_test.gd": 1000,
        },
      }),
    );
    const sketch = path.join(dir, "sketches/core-loop");
    mkdirSync(path.join(sketch, "tests"), { recursive: true });
    mkdirSync(path.join(sketch, "tools"), { recursive: true });
    writeFileSync(path.join(sketch, "project.godot"), "config_version=5\n");
    writeFileSync(path.join(sketch, "tools/test_batch.gd"), "extends SceneTree\n");
    for (const name of ["alpha_test", "beta_test", "gamma_test", "leak_a_test", "leak_b_test"])
      writeFileSync(path.join(sketch, "tests", `${name}.gd`), "extends SceneTree\n");

    const fake = path.join(dir, "godot");
    writeFileSync(
      fake,
      `#!${process.execPath}
import { appendFileSync } from "node:fs";
const args = process.argv.slice(2);
if (args.includes("--version")) { console.log("fake"); process.exit(0); }
if (args.includes("--import")) { process.exit(0); }
const script = args[args.indexOf("--script") + 1];
if (script === "res://tools/test_batch.gd") {
  const list = process.env.SCRAPKEEP_TEST_BATCH.split(",");
  appendFileSync(process.env.FIXTURE_LOG, "batch " + list.join(",") + "\\n");
  for (const rel of list) {
    const stem = rel.split("/").pop().replace(/\\.gd$/, "");
    console.log("BATCH START " + rel);
    if (stem === "beta_test") {
      console.log("[check] fail in batch -> FAIL");
      console.log(stem + ": FAIL (1 checks)");
      console.log("BATCH END " + rel + " exit=1 ms=25");
    } else {
      console.log("[check] ok -> PASS");
      console.log(stem + ": PASS (1 checks)");
      console.log("BATCH END " + rel + " exit=0 ms=20");
    }
  }
  console.log("BATCH DONE " + list.length + " tests");
  if (list.some((r) => r.includes("leak_"))) {
    console.log("ERROR: 1 RID allocations of type 'P12GodotShape3D' were leaked at exit.");
  }
  process.exit(0);
}
const stem = script.split("/").pop().replace(/\\.gd$/, "");
appendFileSync(process.env.FIXTURE_LOG, "solo " + stem + "\\n");
console.log("[check] solo ok -> PASS");
console.log(stem + ": PASS (1 checks)");
`,
      { mode: 0o755 },
    );

    const runFixture = (tests, logDirName) => {
      const logFile = path.join(dir, `${logDirName}.events`);
      const outLogs = path.join(dir, logDirName);
      const ran = spawnSync(
        process.execPath,
        [
          path.join(dir, "scripts/sketch-smoke.mjs"),
          "--sketch",
          "core-loop",
          ...tests.flatMap((t) => ["--test", t]),
        ],
        {
          encoding: "utf8",
          timeout: 20_000,
          env: {
            ...process.env,
            GODOT_BIN: fake,
            SMOKE_JOBS: "1",
            SMOKE_SLOTS: "6",
            SCRAPKEEP_LOCK_DIR: dir,
            SMOKE_LOG_DIR: outLogs,
            SMOKE_FLAGS: "",
            FIXTURE_LOG: logFile,
          },
        },
      );
      return { ran, events: readFileSync(logFile, "utf8").trim().split("\n"), outLogs };
    };

    const r1 = runFixture(["alpha_test", "beta_test", "gamma_test"], "logs1");
    assert.equal(r1.ran.status, 0, r1.ran.stdout + r1.ran.stderr);
    assert.deepEqual(r1.events, [
      "batch tests/alpha_test.gd,tests/beta_test.gd,tests/gamma_test.gd",
      "solo beta_test",
    ]);
    for (const name of ["alpha_test", "beta_test", "gamma_test"]) {
      assert.match(
        r1.ran.stdout,
        new RegExp(`^PASS sketches/core-loop res://tests/${name}\\.gd exit=0`, "m"),
      );
      assert.equal(existsSync(path.join(r1.outLogs, `${name}.log`)), true);
      assert.match(readFileSync(path.join(r1.outLogs, `${name}.log`), "utf8"), /PASS/);
    }
    assert.match(readFileSync(path.join(r1.outLogs, "beta_test.log"), "utf8"), /solo ok/);

    const r2 = runFixture(["leak_a_test", "leak_b_test"], "logs2");
    assert.equal(r2.ran.status, 0, r2.ran.stdout + r2.ran.stderr);
    assert.deepEqual(r2.events, [
      "batch tests/leak_a_test.gd,tests/leak_b_test.gd",
      "solo leak_a_test",
      "solo leak_b_test",
    ]);
    for (const name of ["leak_a_test", "leak_b_test"]) {
      assert.match(readFileSync(path.join(r2.outLogs, `${name}.log`), "utf8"), /solo ok/);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("sketch-smoke forwards --fixed-fps and honors SMOKE_BATCH_SIZE in warm batches", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "smoke-fps-batch-"));
  try {
    copySmokeScripts(dir);
    writeFileSync(
      path.join(dir, "scripts/sketch-fast.timings.json"),
      JSON.stringify({
        tests: {
          "tests/fps_a_test.gd": 1000,
          "tests/fps_b_test.gd": 1000,
          "tests/fps_solo_test.gd": 1000,
          "tests/plain_a_test.gd": 1000,
          "tests/plain_b_test.gd": 1000,
          "tests/plain_c_test.gd": 1000,
        },
      }),
    );
    const sketch = path.join(dir, "sketches/core-loop");
    mkdirSync(path.join(sketch, "tests"), { recursive: true });
    mkdirSync(path.join(sketch, "tools"), { recursive: true });
    writeFileSync(path.join(sketch, "project.godot"), "config_version=5\n");
    writeFileSync(path.join(sketch, "tools/test_batch.gd"), "extends SceneTree\n");
    writeFileSync(
      path.join(sketch, "tests/fps_a_test.gd"),
      "# smoke: fixed-fps=90\nextends SceneTree\n",
    );
    writeFileSync(
      path.join(sketch, "tests/fps_b_test.gd"),
      "# smoke: fixed-fps=90\nextends SceneTree\n",
    );
    writeFileSync(
      path.join(sketch, "tests/fps_solo_test.gd"),
      "# smoke: solo fixed-fps=90\nextends SceneTree\n",
    );
    for (const name of ["plain_a_test", "plain_b_test", "plain_c_test"])
      writeFileSync(path.join(sketch, "tests", `${name}.gd`), "extends SceneTree\n");

    const fake = path.join(dir, "godot");
    writeFileSync(
      fake,
      `#!${process.execPath}
import { appendFileSync } from "node:fs";
const args = process.argv.slice(2);
if (args.includes("--version")) { console.log("fake"); process.exit(0); }
if (args.includes("--import")) { process.exit(0); }
const fpsIdx = args.indexOf("--fixed-fps");
const fps = fpsIdx >= 0 ? args[fpsIdx + 1] : "none";
const script = args[args.indexOf("--script") + 1];
if (script === "res://tools/test_batch.gd") {
  const list = process.env.SCRAPKEEP_TEST_BATCH.split(",");
  appendFileSync(process.env.FIXTURE_LOG, "batch fps=" + fps + " " + list.join(",") + "\\n");
  for (const rel of list) {
    const stem = rel.split("/").pop().replace(/\\.gd$/, "");
    console.log("BATCH START " + rel);
    console.log(stem + ": PASS (1 checks)");
    console.log("BATCH END " + rel + " exit=0 ms=10");
  }
  console.log("BATCH DONE " + list.length + " tests");
  process.exit(0);
}
const stem = script.split("/").pop().replace(/\\.gd$/, "");
appendFileSync(process.env.FIXTURE_LOG, "solo fps=" + fps + " " + stem + "\\n");
console.log(stem + ": PASS (1 checks)");
`,
      { mode: 0o755 },
    );

    const logFile = path.join(dir, "events.log");
    const ran = spawnSync(
      process.execPath,
      [
        path.join(dir, "scripts/sketch-smoke.mjs"),
        "--sketch",
        "core-loop",
        "--test",
        "fps_*",
        "--test",
        "plain_*",
      ],
      {
        encoding: "utf8",
        timeout: 20_000,
        env: {
          ...process.env,
          GODOT_BIN: fake,
          SMOKE_JOBS: "1",
          SMOKE_BATCH_SIZE: "2",
          SMOKE_SLOTS: "6",
          SCRAPKEEP_LOCK_DIR: dir,
          SMOKE_FLAGS: "",
          FIXTURE_LOG: logFile,
        },
      },
    );
    assert.equal(ran.status, 0, ran.stdout + ran.stderr);
    const events = readFileSync(logFile, "utf8").trim().split("\n");
    assert.ok(
      events.includes("batch fps=90 tests/fps_a_test.gd,tests/fps_b_test.gd"),
      events.join("\n"),
    );
    assert.ok(events.includes("solo fps=90 fps_solo_test"), events.join("\n"));
    assert.ok(
      events.includes("batch fps=none tests/plain_a_test.gd,tests/plain_b_test.gd"),
      events.join("\n"),
    );
    assert.ok(events.includes("solo fps=none plain_c_test"), events.join("\n"));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a pass that checked nothing is a failure, unless it says what it skipped", () => {
  const run = (output) => smoke.judge({ test: "res://tests/x_test.gd", status: 0, output });
  const empty = run("x_test: PASS (0 checks)\n");
  assert.equal(empty.ok, false);
  assert.equal(empty.reason, smoke.NOTHING_CHECKED);
  assert.equal(run("SKIP control x: no Oggs here\nx_test: PASS (0 checks)\n").ok, true);
  assert.equal(run("x_test: PASS (0 checks, 1 xfail)\n").ok, true);
  assert.equal(run("x_test: PASS (10 checks)\n").ok, true);
});

test("a relative game folder is refused, because the game would fall back to the real saves", () => {
  assert.throws(() => userDataEnv("tmp/a", "linux", {}), /XDG_DATA_HOME=tmp\/a is not a full path/);
  assert.throws(
    () => userDataEnv("/t/a", "linux", { XDG_CONFIG_HOME: "config" }),
    /XDG_CONFIG_HOME/,
  );
  assert.throws(() => userDataEnv("/t/a", "linux", { XDG_CACHE_HOME: "./c" }), /XDG_CACHE_HOME/);
  assert.equal(userDataEnv("/t/a", "linux", { XDG_CONFIG_HOME: "/c" }).XDG_DATA_HOME, "/t/a");
});

test("a test stopped at its time limit is neither a pass nor a fail", async () => {
  const hung = await smoke.spawnCollect(
    process.execPath,
    ["-e", 'console.log("[early check] -> PASS"); setTimeout(() => {}, 60_000)'],
    { timeoutMs: 450 },
  );
  assert.equal(hung.timedOut, true);
  const job = { label: "core-loop res://tests/hung_test.gd", test: "res://tests/hung_test.gd" };
  const judged = smoke.resultLines(job, hung.status, hung.output, 1500, hung.timedOut);
  assert.match(judged.head, /^NO VERDICT core-loop res:\S+, stopped after 2 s, load \d+$/);
  assert.equal(judged.ok, false);
  assert.equal(judged.stopped, true);
  const failedFirst = smoke.resultLines(job, null, "[a] -> FAIL\n", 1000, true);
  assert.match(failedFirst.head, /^NO VERDICT .* \(1 checks had failed before the stop\)$/);
  const broken = smoke.resultLines(job, null, "SCRIPT ERROR: bad call\n", 1000, true);
  assert.match(broken.head, /^FAIL /);
  assert.deepEqual(smoke.runOutcome({ ok: false, red: 0 }), { word: "NO VERDICT", exit: 124 });
  assert.deepEqual(smoke.runOutcome({ ok: false, red: 1 }), { word: "fail", exit: 1 });
  assert.deepEqual(smoke.runOutcome({ ok: true, red: 0 }), { word: "pass", exit: 0 });
  const verdict = smoke.quarantineVerdict([{ ...job, ok: false, stopped: true }]);
  assert.deepEqual(verdict.stopped, ["hung_test"]);
  assert.equal(verdict.failed.length, 1);
});

test("a long-limit run gives a test four times its measured time, never under ten minutes", () => {
  const long = { SMOKE_LONG_LIMITS: "1" };
  assert.equal(testTimeoutMs("extends SceneTree\n", 1, 5_000, long), 600_000);
  assert.equal(testTimeoutMs("extends SceneTree\n", 1, 359_000, long), 1_436_000);
  assert.equal(testTimeoutMs("extends SceneTree\n", 1, undefined, long), 1_200_000);
  assert.equal(testTimeoutMs("# smoke: bots timeout=2400s\n", 1, 5_000, long), 2_400_000);
  assert.equal(testTimeoutMs("extends SceneTree\n", 1, 359_000, {}), 180_000);
});

test("a batch limit is four times its measured time, not the sum of its single limits", () => {
  const rows = (count, timeoutMs, timedMs) =>
    Array.from({ length: count }, () => ({ timeoutMs, timedMs }));
  assert.equal(smoke.batchTimeoutMs(rows(24, 600_000, 2_000)), 600_000);
  assert.equal(smoke.batchTimeoutMs(rows(24, 180_000, 20_000)), 1_920_000);
  assert.equal(smoke.batchTimeoutMs(rows(2, 180_000, 100_000)), 360_000);
  assert.equal(smoke.batchTimeoutMs(rows(24, 180_000, undefined)), 960_000);
});

test("a test that says it plants N script errors is green only when exactly N come", async () => {
  assert.equal(smoke.plantedScriptErrors("extends SceneTree\n# smoke: script-errors=2 boom\n"), 2);
  assert.equal(smoke.plantedScriptErrors("a\nb\nc\nd\ne\n# smoke: script-errors=2\n"), 0);
  assert.equal(smoke.batchable("# smoke: script-errors=1\nextends SceneTree\n"), false);
  const one = "SCRIPT ERROR: boom\n";
  assert.equal(smoke.scriptErrorCount(smoke.settleScriptErrors(one, 1)), 0);
  assert.equal(smoke.scriptErrorCount(smoke.settleScriptErrors(one, 2, true)), 0);
  assert.match(
    smoke.settleScriptErrors(one, 2),
    /^FAIL: says it plants 2 script errors and 1 came/m,
  );

  const dir = mkdtempSync(path.join(os.tmpdir(), "smoke-planted-"));
  try {
    copySmokeScripts(dir);
    const sketch = path.join(dir, "sketches/core-loop");
    mkdirSync(path.join(sketch, "tests"), { recursive: true });
    writeFileSync(path.join(sketch, "project.godot"), "config_version=5\n");
    const tests = { kept: [1, 1], missing: [1, 0], extra: [1, 2], unsaid: [0, 1] };
    for (const [name, [said]] of Object.entries(tests)) {
      const marker = said ? `# smoke: script-errors=${said} planted\n` : "";
      writeFileSync(path.join(sketch, "tests", `${name}_test.gd`), `${marker}extends SceneTree\n`);
    }
    const fake = path.join(dir, "godot");
    writeFileSync(
      fake,
      `#!${process.execPath}
const args = process.argv.slice(2);
if (args.includes("--version")) { console.log("fake"); process.exit(0); }
if (args.includes("--import")) process.exit(0);
const stem = args[args.indexOf("--script") + 1].split("/").pop().replace(/\\.gd$/, "");
const come = ${JSON.stringify(tests)}[stem.replace(/_test$/, "")][1];
for (let i = 0; i < come; i++) console.log("SCRIPT ERROR: planted " + i);
setTimeout(() => console.log(stem + ": PASS (1 checks)"), 300);
`,
      { mode: 0o755 },
    );
    const runCase = (name) =>
      new Promise((resolve, reject) => {
        const child = spawn(
          process.execPath,
          [
            path.join(dir, "scripts/sketch-smoke.mjs"),
            "--sketch",
            "core-loop",
            "--test",
            `${name}_test`,
          ],
          {
            stdio: ["ignore", "pipe", "pipe"],
            env: {
              ...process.env,
              GODOT_BIN: fake,
              SMOKE_JOBS: "1",
              SMOKE_SLOTS: "6",
              SCRAPKEEP_LOCK_DIR: path.join(dir, `lock-${name}`),
              SMOKE_LOG_DIR: path.join(dir, `logs-${name}`),
              SMOKE_FLAGS: "",
            },
          },
        );
        let stdout = "";
        let stderr = "";
        child.stdout.setEncoding("utf8");
        child.stderr.setEncoding("utf8");
        child.stdout.on("data", (chunk) => (stdout += chunk));
        child.stderr.on("data", (chunk) => (stderr += chunk));
        const timer = setTimeout(() => child.kill("SIGKILL"), 20_000);
        child.on("error", (error) => {
          clearTimeout(timer);
          reject(error);
        });
        child.on("close", (status) => {
          clearTimeout(timer);
          resolve({ name, status, stdout, stderr });
        });
      });
    const runs = await Promise.all(Object.keys(tests).map(runCase));
    for (const ran of runs) {
      assert.equal(
        ran.status,
        ran.name === "kept" ? 0 : 1,
        `${ran.name}\n${ran.stdout}${ran.stderr}`,
      );
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a test that leaves objects or resources behind is named in a warning, not turned red", () => {
  const objects =
    "WARNING: 4 ObjectDB instances were leaked at exit (run with `--verbose` for details).\n";
  assert.equal(smoke.leakedAtExit(`a_test: PASS\n${objects}`), true);
  assert.equal(smoke.leakedAtExit("ERROR: 1 resources still in use at exit.\n"), true);
  assert.equal(smoke.leakedAtExit('note: "ObjectDB instances leaked at exit"\n'), false);
  assert.equal(smoke.leakLine([]), null);
  assert.equal(
    smoke.leakLine(["tests/a_test.gd"], 2),
    "1 tests left objects or resources behind at exit (a warning, not red): a_test; 2 warm batches leaked too, tests not named",
  );
  const many = Array.from({ length: 12 }, (_, i) => `tests/t${i}_test.gd`);
  assert.match(smoke.leakLine(many), /^12 tests .*t9_test, \+2 more$/);

  const dir = mkdtempSync(path.join(os.tmpdir(), "smoke-leak-"));
  try {
    copySmokeScripts(dir);
    const sketch = path.join(dir, "sketches/core-loop");
    mkdirSync(path.join(sketch, "tests"), { recursive: true });
    writeFileSync(path.join(sketch, "project.godot"), "config_version=5\n");
    writeFileSync(path.join(sketch, "tests/drip_test.gd"), "extends SceneTree\n");
    const fake = path.join(dir, "godot");
    writeFileSync(
      fake,
      `#!${process.execPath}
const args = process.argv.slice(2);
if (args.includes("--version")) { console.log("fake"); process.exit(0); }
if (args.includes("--import")) process.exit(0);
console.log("drip_test: PASS (1 checks)");
console.log(${JSON.stringify(objects.trim())});
`,
      { mode: 0o755 },
    );
    const ran = spawnSync(
      process.execPath,
      [path.join(dir, "scripts/sketch-smoke.mjs"), "--sketch", "core-loop", "--test", "drip_test"],
      {
        encoding: "utf8",
        timeout: 20_000,
        env: {
          ...process.env,
          GODOT_BIN: fake,
          SMOKE_JOBS: "1",
          SMOKE_SLOTS: "6",
          SCRAPKEEP_LOCK_DIR: dir,
          SMOKE_LOG_DIR: path.join(dir, "logs"),
          SMOKE_FLAGS: "",
        },
      },
    );
    assert.equal(ran.status, 0, ran.stdout + ran.stderr);
    assert.match(ran.stdout, /a warning, not red\): drip_test$/m);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a test that counts its own frames plays alone only when the machine can change what it reads", () => {
  const alone = (rest) => smoke.isSolo(`# smoke: solo fixed-fps=60\n${rest}`);
  assert.equal(alone("extends SceneTree\n"), false);
  assert.equal(alone('extends SceneTree\nconst T := preload("res://tests/support/t.gd")\n'), false);
  assert.equal(
    alone("extends SceneTree\n# no OS.execute here\nvar a := OS.get_cmdline_user_args()\n"),
    false,
  );
  assert.equal(alone("extends SceneTree\nvar a := Time.get_unix_time_from_system()\n"), true);
  assert.equal(alone('extends SceneTree\nvar a := OS.create_process("x", [])\n'), true);
  assert.equal(
    alone('extends SceneTree\nconst R := preload("res://tests/support/rig.gd")\n'),
    true,
  );
  assert.equal(alone('extends "res://tests/other_test.gd"\n'), true);
  assert.equal(smoke.isSolo("# smoke: bots fixed-fps=60\nextends SceneTree\n"), true);
  assert.equal(smoke.isSolo("# smoke: solo\nextends SceneTree\n"), true);
});

test("a test with a measured time of up to two minutes shares a game start", () => {
  const source = "extends SceneTree\n";
  assert.equal(smoke.sharesStart(source, undefined), true);
  assert.equal(smoke.sharesStart(source, 100_000), true);
  assert.equal(smoke.sharesStart(source, 121_000), false);
  assert.equal(smoke.sharesStart(source, 100_000, "tests/on_the_hook_test.gd"), false);
  assert.equal(smoke.sharesStart(`# smoke: solo\n${source}`, 100_000), false);
  assert.equal(smoke.sharesStart(`# smoke: timeout=360s\n${source}`, 100_000), true);
  assert.equal(smoke.sharesStart(`# smoke: timeout=900s\n${source}`, 100_000), false);
});

test("a hung test in a shared start is stopped at its own limit, and only it and those after it run again", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "smoke-hung-batch-"));
  try {
    copySmokeScripts(dir);
    const runner = path.join(dir, "scripts/sketch-smoke.mjs");
    const source = readFileSync(runner, "utf8");
    assert.match(source, /const TIMEOUT_MS = 180_000;/);
    writeFileSync(
      runner,
      source.replace("const TIMEOUT_MS = 180_000;", "const TIMEOUT_MS = 1_000;"),
    );
    const names = ["a", "b", "c", "d"].map((name) => `tests/hang_${name}_test.gd`);
    writeFileSync(
      path.join(dir, "scripts/sketch-fast.timings.json"),
      JSON.stringify({ tests: Object.fromEntries(names.map((name, i) => [name, 5_000 - i])) }),
    );
    const sketch = path.join(dir, "sketches/core-loop");
    mkdirSync(path.join(sketch, "tests"), { recursive: true });
    mkdirSync(path.join(sketch, "tools"), { recursive: true });
    writeFileSync(path.join(sketch, "project.godot"), "config_version=5\n");
    writeFileSync(path.join(sketch, "tools/test_batch.gd"), "extends SceneTree\n");
    for (const name of names) writeFileSync(path.join(sketch, name), "extends SceneTree\n");
    const fake = path.join(dir, "godot");
    writeFileSync(
      fake,
      `#!${process.execPath}
import { appendFileSync } from "node:fs";
const args = process.argv.slice(2);
if (args.includes("--version")) { console.log("fake"); process.exit(0); }
if (args.includes("--import")) { process.exit(0); }
const script = args[args.indexOf("--script") + 1];
const stemOf = (rel) => rel.split("/").pop().replace(/\\.gd$/, "");
const note = (line) => appendFileSync(process.env.FIXTURE_LOG, line + "\\n");
if (script === "res://tools/test_batch.gd") {
  const list = process.env.SCRAPKEEP_TEST_BATCH.split(",");
  note("shared " + list.map(stemOf).join(","));
  for (const rel of list) {
    console.log("BATCH START " + rel);
    if (rel.includes("hang_b")) await new Promise((done) => setTimeout(done, 60_000));
    await new Promise((done) => setTimeout(done, 120));
    const red = rel.includes("hang_a");
    if (red) console.log("[the ball rolls on] stopped -> FAIL");
    console.log(stemOf(rel) + (red ? ": FAIL" : ": PASS (1 checks)"));
    console.log("BATCH END " + rel + " exit=" + (red ? 1 : 0) + " ms=120");
  }
  console.log("BATCH DONE " + list.length + " tests");
  process.exit(0);
}
note("alone " + stemOf(script));
if (script.includes("hang_b")) await new Promise((done) => setTimeout(done, 60_000));
console.log(stemOf(script) + ": PASS (1 checks)");
`,
      { mode: 0o755 },
    );
    const logFile = path.join(dir, "events.log");
    const ran = spawnSync(process.execPath, [runner, "--sketch", "core-loop", "--test", "hang_*"], {
      encoding: "utf8",
      timeout: 40_000,
      env: {
        ...process.env,
        GODOT_BIN: fake,
        SMOKE_JOBS: "1",
        SMOKE_SLOTS: "6",
        SCRAPKEEP_LOCK_DIR: dir,
        SMOKE_FLAGS: "",
        FIXTURE_LOG: logFile,
      },
    });
    assert.deepEqual(readFileSync(logFile, "utf8").trim().split("\n"), [
      "shared hang_a_test,hang_b_test,hang_c_test,hang_d_test",
      "alone hang_a_test",
      "alone hang_b_test",
      "shared hang_c_test,hang_d_test",
    ]);
    assert.match(
      ran.stdout,
      /^RED IN A SHARED START, GREEN ALONE \S+ res:\/\/tests\/hang_a_test\.gd\n(?: {2}>> .*\n)* {2}>> .*\[the ball rolls on\] stopped -> FAIL$/m,
    );
    assert.match(ran.stdout, /^1 tests were red in a shared start and green alone:$/m);
    const heads = ran.stdout.split("\n").filter((line) => /hang_\w_test\.gd/.test(line));
    for (const name of ["a", "c", "d"])
      assert.ok(
        heads.some((line) => line.startsWith("PASS") && line.includes(`hang_${name}`)),
        ran.stdout,
      );
    assert.ok(
      heads.some((line) => /^NO VERDICT .*hang_b/.test(line)),
      ran.stdout,
    );
    assert.notEqual(ran.status, 0);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("every '# smoke:' line stands where the runner reads it", () => {
  const dir = path.resolve(import.meta.dirname, "../sketches/core-loop/tests");
  const late = readdirSync(dir)
    .filter((name) => name.endsWith(".gd"))
    .filter((name) => {
      const lines = readFileSync(path.join(dir, name), "utf8").split("\n");
      return lines.slice(smoke.MARKER_LINES).some((line) => /^#\s*smoke:/.test(line));
    });
  assert.deepEqual(late, [], `move the line into the first ${smoke.MARKER_LINES}`);
});
