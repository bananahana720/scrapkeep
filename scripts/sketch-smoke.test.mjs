import assert from "node:assert/strict";
import { scratchGodotEnv, userDataEnv } from "./godot-home.mjs";
import { spawn, spawnSync } from "node:child_process";
import { once } from "node:events";
import {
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
import "./lib/proc.test.mjs";
import * as smoke from "./sketch-smoke.mjs";

process.env.SCRAPKEEP_QUIET_DIR = mkdtempSync(path.join(os.tmpdir(), "smoke-no-quiet-"));
test.after(() => rmSync(process.env.SCRAPKEEP_QUIET_DIR, { recursive: true, force: true }));
import {
  HEARTBEAT_MS,
  STALE_CLAIM_MS,
  MISSING_VERDICT,
  acquireMachine,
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
  noMatchMessage,
  parseArgs,
  failingLines,
  logFileName,
  timeScale,
  runPasses,
  receiptFileName,
  selectTests,
  splitFlags,
  validateRun,
  isSolo,
  isSoloScript,
  testTimeoutMs,
} from "./sketch-smoke.mjs";

test("a bot head marker has its own timeout bounded at 1800 s", () => {
  assert.equal(testTimeoutMs("# smoke: bots timeout=1500s\nextends SceneTree\n"), 1_500_000);
  assert.equal(testTimeoutMs("# smoke: bots timeout=9999s\n"), 1_800_000);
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

function copySmokeRuntime(dir) {
  mkdirSync(path.join(dir, "scripts/lib"), { recursive: true });
  for (const module of ["sketch-smoke.mjs", "import-stamp.mjs", "godot-home.mjs", "toolchain.json"])
    writeFileSync(
      path.join(dir, "scripts", module),
      readFileSync(new URL(`./${module}`, import.meta.url)),
    );
  for (const module of [
    "cli.mjs",
    "comment-lines.mjs",
    "git.mjs",
    "godot-test-runner.mjs",
    "machine-lock.mjs",
    "proc.mjs",
    "receipt.mjs",
  ])
    writeFileSync(
      path.join(dir, "scripts/lib", module),
      readFileSync(new URL(`./lib/${module}`, import.meta.url)),
    );
}

function botTierFixture(args, check) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "smoke-bot-tier-"));
  try {
    copySmokeRuntime(dir);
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

test("a head marker can raise one test's cap, bounded at 360 s", () => {
  assert.equal(testTimeoutMs("extends SceneTree\n"), 180_000);
  assert.equal(testTimeoutMs("# smoke: solo timeout=300s\nextends SceneTree\n"), 300_000);
  assert.equal(testTimeoutMs("# smoke: solo timeout=900s\nextends SceneTree\n"), 360_000);
  assert.equal(testTimeoutMs("# smoke: solo timeout=60s\nextends SceneTree\n"), 180_000);
  assert.equal(testTimeoutMs("extends SceneTree\n\n\n\n\n# smoke: solo timeout=300s\n"), 180_000);
  assert.equal(isSolo("# smoke: solo timeout=300s\nextends SceneTree\n"), true);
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
  assert.deepEqual(userDataEnv("/t/a", "linux"), { XDG_DATA_HOME: "/t/a" });
  assert.deepEqual(userDataEnv("/t/a", "win32"), { XDG_DATA_HOME: "/t/a" });
  assert.deepEqual(scratchGodotEnv("/t/b", { platform: "linux" }), {
    XDG_DATA_HOME: "/t/b/data",
    XDG_CONFIG_HOME: "/t/b/config",
    XDG_CACHE_HOME: "/t/b/cache",
  });
  assert.deepEqual(scratchGodotEnv("/t/b", { platform: "darwin" }), {
    HOME: "/t/b/data",
    XDG_DATA_HOME: "/t/b/data",
    XDG_CONFIG_HOME: "/t/b/config",
    XDG_CACHE_HOME: "/t/b/cache",
  });
});

test("no non-test script outside scripts/godot-home.mjs sets scratch XDG dirs by hand", () => {
  const scriptsDir = path.dirname(new URL(import.meta.url).pathname);
  const repoRoot = path.resolve(scriptsDir, "..");
  const walk = (dir) => {
    const out = [];
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) out.push(...walk(full));
      else if (entry.isFile() && entry.name.endsWith(".mjs") && !entry.name.endsWith(".test.mjs"))
        out.push(full);
    }
    return out;
  };
  const directXdgWrite =
    /\bXDG_(?:DATA|CONFIG|CACHE)_HOME\s*:|(?:\.XDG_(?:DATA|CONFIG|CACHE)_HOME|\[\s*["'`]XDG_(?:DATA|CONFIG|CACHE)_HOME["'`]\s*\]|\[\s*`XDG_\$\{[^}]+\}_HOME`\s*\])\s*=(?!=)/g;
  const allowlist = {
    "scripts/sketch-appimage.mjs": 1,
    "scripts/sketch-export.mjs": 1,
  };
  const bad = [];
  const seen = new Set();
  for (const file of walk(scriptsDir)) {
    const rel = path.relative(repoRoot, file).split(path.sep).join("/");
    if (rel === "scripts/godot-home.mjs") continue;
    const matches = [...readFileSync(file, "utf8").matchAll(directXdgWrite)].map((m) => m[0]);
    if (matches.length === 0) continue;
    if (rel in allowlist && matches.length <= allowlist[rel]) {
      seen.add(rel);
      if (rel === "scripts/sketch-export.mjs")
        assert.deepEqual(matches, ["XDG_DATA_HOME:"], "only templateDataHome override allowed");
    } else {
      bad.push(`${rel} (${matches.join(", ")})`);
    }
  }
  assert.deepEqual(
    bad,
    [],
    `manual XDG_*_HOME writes outside scripts/godot-home.mjs: ${bad.join("; ")}`,
  );
  assert.deepEqual(
    Object.keys(allowlist).filter((rel) => !seen.has(rel)),
    [],
    "stale XDG write allowlist entries must be removed",
  );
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

test("parseArgs refuses a bare argument, an unknown flag and a value flag with no value, and the command exits 2 on each", () => {
  assert.throws(
    () => parseArgs(["core-loop"]),
    /^Error: unknown argument core-loop; use --sketch NAME/,
  );
  assert.throws(() => parseArgs(["--sketch", "core-loop", "extra"]), /unknown argument extra/);
  assert.throws(() => parseArgs(["--nope"]), /unknown argument --nope/);
  assert.throws(
    () => parseArgs(["--sketch"]),
    /^Error: --sketch requires a name, as in --sketch core-loop/,
  );
  assert.throws(() => parseArgs(["--sketch", "--bots"]), /--sketch requires a name/);
  assert.throws(
    () => parseArgs(["--sketch", "core-loop", "--test"]),
    /--test requires a test name or glob/,
  );
  assert.throws(() => parseArgs(["--receipt"]), /--receipt requires a label/);
  assert.throws(() => parseArgs(["--flags"]), /--flags requires text/);
  assert.deepEqual(parseArgs(["--flags", ""]).flags, []);
  const smoke = path.join(path.dirname(new URL(import.meta.url).pathname), "sketch-smoke.mjs");
  for (const [args, said] of [
    [["core-loop"], "sketch:smoke: unknown argument core-loop;"],
    [["--sketch"], "sketch:smoke: --sketch requires a name, as in --sketch core-loop"],
    [["--sketch", "--test", "x"], "sketch:smoke: --sketch requires a name"],
    [["--sketch", "core-loop", "--test"], "sketch:smoke: --test requires a test name or glob"],
  ]) {
    const ran = spawnSync(process.execPath, [smoke, ...args], { encoding: "utf8" });
    assert.equal(ran.status, 2, `${args.join(" ")}: ${ran.stderr}`);
    assert.ok(ran.stderr.startsWith(said), `${args.join(" ")}: ${ran.stderr}`);
    assert.equal(ran.stdout, "");
  }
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

test("the machine pool defaults to two slots and validates SMOKE_SLOTS", () => {
  assert.equal(machineSlotCount({}), 2);
  assert.equal(machineSlotCount({ SMOKE_SLOTS: "3" }), 3);
  for (const value of ["0", "-1", "1.5", "nope", "", "Infinity"]) {
    assert.throws(() => machineSlotCount({ SMOKE_SLOTS: value }), /positive integer/);
  }
});

async function wouldWait(options) {
  const waited = new Error("a run would wait");
  try {
    const lease = await acquireSlot({
      ...options,
      log: () => {},
      sleep: async () => {
        throw waited;
      },
    });
    lease.release();
    return false;
  } catch (error) {
    if (error !== waited) throw error;
    return true;
  }
}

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
    assert.equal(await wouldWait(options), false);
    leases.push(await acquireSlot(options));
    assert.notEqual(leases[0].slot, leases[1].slot);
    assert.equal(await wouldWait(options), true);
    let sleeps = 0;
    leases.push(
      await acquireSlot({
        ...options,
        pollMs: 7,
        sleep: async (ms) => {
          assert.equal(ms, 7);
          assert.equal(++sleeps, 1);
          assert.equal(await wouldWait(options), true);
          leases[0].release();
        },
      }),
    );
    assert.equal(sleeps, 1);
    assert.equal(leases[2].slot, leases[0].slot);
    assert.equal(typeof leases[2].waitMs, "number");
    leases[0].release();
    assert.equal(await wouldWait(options), true, "an old release cannot delete the new claim");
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
    assert.equal(await wouldWait({ directory, slots: 1 }), true);
    lease.release();
    assert.equal(await wouldWait({ directory, slots: 1 }), false);
    assert.deepEqual(readdirSync(directory), []);
  } finally {
    lease?.release();
    rmSync(directory, { recursive: true, force: true });
  }
});

const FOREIGN_PID = 2147483646;

test("a fresh unkillable-pid claim holds its slot", async (t) => {
  const kill = process.kill.bind(process);
  t.mock.method(process, "kill", (pid, signal) => {
    if (pid === FOREIGN_PID && signal === 0)
      throw Object.assign(new Error("fixture EPERM"), { code: "EPERM" });
    return kill(pid, signal);
  });
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-foreign-young-"));
  try {
    assert.throws(() => process.kill(FOREIGN_PID, 0), { code: "EPERM" });
    const slot = path.join(directory, "slot-0");
    mkdirSync(slot);
    writeFileSync(path.join(slot, "claim-foreign"), String(FOREIGN_PID));
    assert.equal(await wouldWait({ directory, slots: 1 }), true);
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
    if (pid === FOREIGN_PID && signal === 0)
      throw Object.assign(new Error("fixture EPERM"), { code: "EPERM" });
    return kill(pid, signal);
  });
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-foreign-slot-"));
  let lease;
  try {
    assert.throws(() => process.kill(FOREIGN_PID, 0), { code: "EPERM" });
    const slot = path.join(directory, "slot-0");
    mkdirSync(slot);
    writeFileSync(path.join(slot, "claim-foreign"), String(FOREIGN_PID));
    const old = (Date.now() - STALE_CLAIM_MS - 60_000) / 1000;
    utimesSync(path.join(slot, "claim-foreign"), old, old);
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

test("the machine lock never signals a claim's process id that wraps, has a leading zero or an exponent, or is 0 or 1", async (t) => {
  const asked = [];
  t.mock.method(process, "kill", (pid, signal) => {
    asked.push([pid, signal]);
    throw Object.assign(new Error("fixture ESRCH"), { code: "ESRCH" });
  });
  const bad = [
    "4294967295",
    "4294967294",
    "4294967296",
    "2147483648",
    "012",
    "1e3",
    "1",
    "0",
    "-1",
    " 42",
    "42\n",
    "",
  ];
  for (const text of bad) {
    const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-bad-pid-"));
    try {
      const slot = path.join(directory, "slot-0");
      mkdirSync(slot);
      writeFileSync(path.join(slot, "claim-planted"), text);
      await assert.rejects(
        acquireSlot({
          directory,
          slots: 1,
          quietDirectory: directory,
          sleep: async () => assert.fail("a planted claim made the lock wait"),
        }),
        /invalid slot pid/,
        JSON.stringify(text),
      );
      writeFileSync(path.join(directory, smoke.QUIET_HOLD), text);
      assert.equal(smoke.quietHolder(directory), null, JSON.stringify(text));
    } finally {
      rmSync(directory, { recursive: true, force: true });
    }
  }
  assert.deepEqual(asked, []);
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-good-pid-"));
  try {
    writeFileSync(path.join(directory, smoke.QUIET_HOLD), String(FOREIGN_PID));
    assert.equal(smoke.quietHolder(directory), null);
    assert.deepEqual(
      asked,
      [[FOREIGN_PID, 0]],
      "a canonical id is still asked about, with signal 0",
    );
  } finally {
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
    assert.equal(await wouldWait({ directory, slots: 1 }), true);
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
    assert.equal(await wouldWait({ directory, slots: 1 }), true);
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

const slotNames = (directory) => readdirSync(directory).filter((name) => name.startsWith("slot-"));
const claimNames = (directory) =>
  readdirSync(directory).filter((name) => name.startsWith("claim-"));

const spinPastMillisecond = () => {
  const now = Date.now();
  while (Date.now() <= now);
};

function parkedWaiter(options) {
  const waiter = { wake: null };
  let parked;
  const nextPark = () => new Promise((resolve) => (parked = () => resolve("parked")));
  waiter.park = nextPark();
  waiter.lease = acquireSlot({
    ...options,
    log: () => {},
    sleep: () =>
      new Promise((resolve, reject) => {
        waiter.wake = { resolve, reject };
        parked();
      }),
  });
  waiter.next = () => Promise.race([waiter.park, waiter.lease.then(() => "acquired")]);
  waiter.poll = () => {
    const { resolve } = waiter.wake;
    waiter.wake = null;
    waiter.park = nextPark();
    resolve();
    return waiter.next();
  };
  waiter.stop = async () => {
    waiter.wake?.reject(new Error("the test stopped this waiter"));
    const lease = await waiter.lease.catch(() => null);
    lease?.release();
  };
  return waiter;
}

test("a freed slot goes to the waiter that has waited longest", { timeout: 5_000 }, async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-queue-order-"));
  const waiters = [];
  let first;
  try {
    first = await acquireSlot({
      directory,
      slots: 1,
      sleep: async () => assert.fail("unexpected wait"),
    });
    const older = parkedWaiter({ directory, slots: 1 });
    waiters.push(older);
    assert.equal(await older.next(), "parked");
    spinPastMillisecond();
    const newer = parkedWaiter({ directory, slots: 1 });
    waiters.push(newer);
    assert.equal(await newer.next(), "parked");
    first.release();
    assert.equal(await newer.poll(), "parked", "the newer waiter took the older one's slot");
    assert.deepEqual(slotNames(directory), []);
    assert.equal(await older.poll(), "acquired");
    const held = await older.lease;
    assert.equal(held.slot, path.join(directory, "slot-0"));
    assert.equal(await newer.poll(), "parked");
    held.release();
    assert.equal(await newer.poll(), "acquired");
    assert.equal((await newer.lease).slot, path.join(directory, "slot-0"));
  } finally {
    first?.release();
    for (const waiter of waiters) await waiter.stop();
    rmSync(directory, { recursive: true, force: true });
  }
});

test("a crashed or hung waiter does not hold the queue", { timeout: 5_000 }, async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-queue-recovery-"));
  let lease;
  try {
    const dead = spawnSync(process.execPath, ["-e", ""]);
    assert.equal(dead.status, 0);
    assert.throws(() => process.kill(dead.pid, 0), { code: "ESRCH" });
    const plant = (name, pid) => {
      const dir = path.join(directory, name);
      mkdirSync(dir);
      writeFileSync(path.join(dir, name), pid);
      return dir;
    };
    const crashed = plant("claim-1-dead", String(dead.pid));
    const hung = plant("claim-1-hung", String(process.pid));
    const old = (Date.now() - STALE_CLAIM_MS - 60_000) / 1000;
    utimesSync(hung, old, old);
    lease = await acquireSlot({
      directory,
      slots: 1,
      sleep: async () => assert.fail("a crashed or hung waiter held the queue"),
    });
    assert.equal(lease.slot, path.join(directory, "slot-0"));
    assert.equal(existsSync(hung), false);
    assert.equal(existsSync(crashed), true);
  } finally {
    lease?.release();
    rmSync(directory, { recursive: true, force: true });
  }
});

test(
  "a caller with more slots takes the ones an older waiter cannot use",
  { timeout: 5_000 },
  async () => {
    const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-queue-mixed-"));
    const leases = [];
    let older;
    try {
      const three = {
        directory,
        slots: 3,
        sleep: async () => assert.fail("a free slot no older waiter can use stayed idle"),
      };
      leases.push(await acquireSlot(three));
      leases.push(await acquireSlot(three));
      older = parkedWaiter({ directory, slots: 2 });
      assert.equal(await older.next(), "parked");
      spinPastMillisecond();
      leases.push(await acquireSlot(three));
      assert.equal(leases[2].slot, path.join(directory, "slot-2"));
    } finally {
      for (const lease of leases) lease.release();
      await older?.stop();
      rmSync(directory, { recursive: true, force: true });
    }
  },
);

test("a freed slot inside an older waiter's range is left for it", { timeout: 5_000 }, async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-queue-counts-"));
  const leases = [];
  const waiters = [];
  try {
    const three = { directory, slots: 3, sleep: async () => assert.fail("unexpected wait") };
    for (let index = 0; index < 3; index++) leases.push(await acquireSlot(three));
    const older = parkedWaiter({ directory, slots: 2 });
    waiters.push(older);
    assert.equal(await older.next(), "parked");
    spinPastMillisecond();
    const newer = parkedWaiter({ directory, slots: 3 });
    waiters.push(newer);
    assert.equal(await newer.next(), "parked");
    leases[1].release();
    assert.equal(
      await newer.poll(),
      "parked",
      "the newer 3-slot waiter took slot-1 from the older 2-slot one",
    );
    assert.deepEqual(slotNames(directory).sort(), ["slot-0", "slot-2"]);
    assert.equal(await older.poll(), "acquired");
    assert.equal((await older.lease).slot, path.join(directory, "slot-1"));
  } finally {
    for (const lease of leases) lease.release();
    for (const waiter of waiters) await waiter.stop();
    rmSync(directory, { recursive: true, force: true });
  }
});

test(
  "an older waiter with no readable pid is passed over, and a live one whose name is not a ticket blocks every slot",
  { timeout: 5_000 },
  async () => {
    const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-queue-names-"));
    try {
      const plant = (name, pid) => {
        const dir = path.join(directory, name);
        mkdirSync(dir);
        if (pid !== undefined) writeFileSync(path.join(dir, name), pid);
        return dir;
      };
      plant("claim-1-1-1-nopid");
      plant("claim-1-1-1-empty", "");
      plant("claim-1-1-1-bad", "x");
      const lease = await acquireSlot({
        directory,
        slots: 1,
        sleep: async () => assert.fail("a waiter with no readable pid held the queue"),
      });
      assert.equal(lease.slot, path.join(directory, "slot-0"));
      lease.release();
      for (const name of [
        "claim-1-2-345678",
        "claim-1-0-1-zero",
        "claim-12345-678901",
        "claim-54321-abc123",
      ]) {
        const dir = plant(name, String(process.pid));
        assert.equal(await wouldWait({ directory, slots: 3 }), true, name);
        rmSync(dir, { recursive: true, force: true });
      }
      assert.deepEqual(slotNames(directory), []);
    } finally {
      rmSync(directory, { recursive: true, force: true });
    }
  },
);

test("acquireMachine claims a slot and records wait duration", async () => {
  const directory = mkdtempSync(path.join(os.tmpdir(), "smoke-named-slot-"));
  const exitsBefore = new Set(process.listeners("exit"));
  const env = { lock: process.env.SCRAPKEEP_LOCK_DIR, slots: process.env.SMOKE_SLOTS };
  try {
    process.env.SCRAPKEEP_LOCK_DIR = directory;
    process.env.SMOKE_SLOTS = "1";
    const waited = await acquireMachine();
    assert.equal(typeof waited, "number");
    assert.equal(
      await wouldWait({
        directory: path.join(directory, "scrapkeep-sketch-smoke.slots"),
        slots: 1,
      }),
      true,
    );
  } finally {
    for (const [key, value] of [
      ["SCRAPKEEP_LOCK_DIR", env.lock],
      ["SMOKE_SLOTS", env.slots],
    ]) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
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
    const waitMs = await acquireMachine(Number(process.argv[1]));
    process.send({ kind: "acquired", waitMs });
  `;
  const start = (pollMs = 5) => {
    const child = spawn(process.execPath, ["--input-type", "module", "-e", source, `${pollMs}`], {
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
    const third = start(300);
    assert.equal((await once(third, "message"))[0].kind, "waiting");
    const fourth = start();
    assert.equal((await once(fourth, "message"))[0].kind, "waiting");
    const turns = Object.entries({ third, fourth }).map(([name, child]) =>
      once(child, "message").then(([message]) => [name, message.kind]),
    );
    first.kill("SIGKILL");
    assert.deepEqual(await Promise.race(turns), ["third", "acquired"]);
    assert.equal(
      readdirSync(path.join(directory, "scrapkeep-sketch-smoke.slots")).filter((name) =>
        name.startsWith("slot-"),
      ).length,
      2,
    );
    second.send("release");
    assert.deepEqual(await turns[1], ["fourth", "acquired"]);
    third.send("release");
    fourth.send("release");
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

test("a run passes only when every result passed", () => {
  assert.equal(
    runPasses([result("sketches/core-loop import", true), result(testLabel("c_test"), true)]),
    true,
  );
  assert.equal(runPasses([]), true);
  assert.equal(
    runPasses([result(testLabel("c_test"), true), result(testLabel("d_test"), false)]),
    false,
  );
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

test("the runner's public exports still exist", async () => {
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
    testTimeoutMs("# smoke: solo timeout=900s\n", 1.5),
    540_000,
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
    let ticket;
    let reads = 0;
    let sleeps = 0;
    const real = smoke.quietHolder;
    const lease = await acquireSlot({
      ...at,
      slots: 1,
      sleep: async () => {
        sleeps += 1;
        assert.deepEqual(slotNames(at.directory), [], "the slot was given back");
        assert.deepEqual(claimNames(at.directory), [ticket], "the waiter kept its ticket");
        hold.release();
      },
      log: (line) => {
        reads += 1;
        assert.match(line, /frame reading/);
      },
      pollMs: 1,
      heartbeatMs: 1000,
      beforePublish: () => {
        ticket ??= claimNames(at.directory)[0];
        assert.match(ticket, /^claim-\d+-1-\d+-/);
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
    for (const text of [` ${process.ppid}`, `0${process.ppid}`, `${process.ppid}\n`]) {
      writeFileSync(file, text);
      hold.release();
      assert.equal(readFileSync(file, "utf8"), text, `a release leaves ${JSON.stringify(text)}`);
    }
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
  const result = await smoke.spawnCollect(process.execPath, [
    "-e",
    "setTimeout(() => { console.log('done'); process.exit(3); }, 300)",
  ]);
  clearInterval(timer);
  assert.equal(result.status, 3);
  assert.match(result.output, /done/);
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
  assert.equal(smoke.batchable("# smoke: solo fixed-fps=90\nextends SceneTree\n"), false);
  assert.equal(
    smoke.batchable('extends SceneTree\nfunc f():\n\tmesh.take_over_path("res://a.tres")\n'),
    false,
  );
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
    copySmokeRuntime(dir);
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
    copySmokeRuntime(dir);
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
