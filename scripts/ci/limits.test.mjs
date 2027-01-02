import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { REPO_ROOT } from "../lib/cli.mjs";
import {
  addedWaits,
  check,
  constantLimits,
  headerLimits,
  jobsWithoutLimit,
  raised,
  readRaised,
  WORKFLOWS,
  workflowLimits,
} from "./limits.mjs";

const CI = ".github/workflows/ci.yml";
const LET_GO = ".github/workflows/let-go.yml";
const FILES = [
  CI,
  LET_GO,
  "scripts/sketch-fast.mjs",
  "scripts/sketch-smoke.mjs",
  "scripts/ci/check-budget.mjs",
  "scripts/ci/limits-raised.tsv",
];
const GAME_TEST = "sketches/core-loop/tests/old_test.gd";
const NODE_TEST = "scripts/old.test.mjs";
const WAIT = `await new Promise((r) => ${"setTimeout"}(r, 500));`;
const yaml = readFileSync(path.join(REPO_ROOT, CI), "utf8");

function repo(change) {
  const cwd = mkdtempSync(path.join(os.tmpdir(), "limits-"));
  const git = (...args) =>
    execFileSync("git", ["-c", "user.name=t", "-c", "user.email=t@t", ...args], { cwd });
  for (const file of FILES) {
    mkdirSync(path.dirname(path.join(cwd, file)), { recursive: true });
    cpSync(path.join(REPO_ROOT, file), path.join(cwd, file));
  }
  mkdirSync(path.join(cwd, path.dirname(GAME_TEST)), { recursive: true });
  writeFileSync(path.join(cwd, GAME_TEST), "extends SceneTree\n");
  writeFileSync(path.join(cwd, NODE_TEST), `${WAIT}\n`);
  git("init", "-q");
  git("add", ".");
  git("commit", "-qm", "base");
  const edit = (file, from, to) => {
    const full = path.join(cwd, file);
    const text = readFileSync(full, "utf8");
    assert.ok(text.includes(from), `${file} holds ${from}`);
    writeFileSync(full, text.replace(from, to));
  };
  change?.({ cwd, edit });
  git("add", ".");
  git("commit", "-qm", "change", "--allow-empty");
  try {
    return check("HEAD^1", { cwd });
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
}

test("a change that raises no limit is green, and a lower limit is too", () => {
  assert.deepEqual(repo(), []);
  assert.deepEqual(
    repo(({ edit }) => edit(CI, "timeout-minutes: 45", "timeout-minutes: 20")),
    [],
  );
});

test("each kind of limit is red when it goes up", () => {
  const cases = [
    [CI, "timeout-minutes: 45", "timeout-minutes: 60", /job godot-affected \(minutes\): 45 -> 60/],
    [
      CI,
      "--label lint:js --budget 5",
      "--label lint:js --budget 9",
      /check lint:js \(seconds\): 5 -> 9/,
    ],
    [
      CI,
      "budget=$((260 *",
      "budget=$((450 *",
      /game tests a machine picks in godot-affected.*260 -> 450/,
    ],
    [
      "scripts/sketch-fast.mjs",
      "PULL_LIMIT_MS = 900_000",
      "PULL_LIMIT_MS = 990_000",
      /PULL_LIMIT_MS: 900000 -> 990000/,
    ],
    [
      "scripts/sketch-smoke.mjs",
      "const TIMEOUT_MS = 180_000",
      "const TIMEOUT_MS = 300_000",
      /: TIMEOUT_MS: 180000 -> 300000/,
    ],
  ];
  cases.push(
    [CI, '/2" --budget 60', '/2" --budget 600', /check node-tests- \(seconds\): 60 -> 600/],
    [CI, "budget=1800; fi", "budget=9000; fi", /game tests of a batch.*1800 -> 9000/],
    [
      CI,
      "--label lint:js --budget 5",
      "--label lint:x --budget 50",
      /a limit is gone: check lint:js/,
    ],
    [CI, "check-budget.mjs --label lint:js --budget 5 -- ", "", /a limit is gone: check lint:js/],
    [
      "scripts/sketch-fast.mjs",
      "PULL_LIMIT_MS = 900_000",
      "PULL_LIMIT_MS = 30 * 60_000",
      /a limit is gone: PULL_LIMIT_MS/,
    ],
    [
      GAME_TEST,
      "extends",
      "# smoke: timeout=900s\nextends",
      /old_test\.gd \(seconds\): 180 -> 900/,
    ],
    [
      CI,
      "    timeout-minutes: 45\n",
      "",
      /a limit is gone: job godot-affected|has no timeout-minutes/,
    ],
    [NODE_TEST, WAIT, `${WAIT}\n${WAIT.replace("500", "900")}`, /waits for the clock/],
  );
  for (const [file, from, to, says] of cases) {
    const problems = repo(({ edit }) => edit(file, from, to));
    assert.ok(
      problems.some((line) => says.test(line)),
      `${to}: ${problems.join("; ")}`,
    );
  }
});

test("a job that never had a time limit is red in the whole check, and CI runs the check", () => {
  const problems = repo(({ edit }) =>
    edit(CI, "\njobs:\n", "\njobs:\n  slow:\n    runs-on: x\n    steps: []\n"),
  );
  assert.match(problems.join("\n"), /job slow has no timeout-minutes/);
  assert.match(
    yaml,
    /--label limits --budget \d+ -- node scripts\/ci\/limits\.mjs --base "\$PR_BASE_SHA"/,
  );
});

test("no job of any workflow is without a limit, and a call counts only when the called file is read too", () => {
  for (const file of WORKFLOWS)
    assert.deepEqual(jobsWithoutLimit(readFileSync(path.join(REPO_ROOT, file), "utf8")), [], file);
  const calls = (file) => `jobs:\n  take:\n    uses: ./.github/workflows/${file}.yml\n`;
  assert.deepEqual(jobsWithoutLimit(calls("nothing")), []);
  assert.deepEqual(jobsWithoutLimit(calls("other")), ["take"]);
});

test("every limit the check reads is found in today's files", () => {
  assert.ok(Object.keys(workflowLimits(yaml)).length > 25);
  assert.ok("game tests a machine picks in godot-affected (seconds)" in workflowLimits(yaml));
  for (const [file, name] of [
    ["scripts/sketch-fast.mjs", "PULL_LONG_MS"],
    ["scripts/sketch-smoke.mjs", "MAX_BOT_TIMEOUT_MS"],
    ["scripts/ci/check-budget.mjs", "REMEASURE_MAX_S"],
  ])
    assert.ok(constantLimits(readFileSync(path.join(REPO_ROOT, file), "utf8"), [name])[name], name);
});

test("a yes from Andrew covers the limit it names, and nothing above it", () => {
  const allowed = readRaised("name\tto\tyes\ncheck lint:js (seconds)\t8\thttps://claude.ai/x\n");
  const before = { "check lint:js (seconds)": 5 };
  assert.deepEqual(raised(before, { "check lint:js (seconds)": 8 }, allowed), []);
  assert.equal(raised(before, { "check lint:js (seconds)": 9 }, allowed).length, 1);
  assert.throws(() => readRaised("name\tto\tyes\ncheck lint:js (seconds)\t8\tbecause\n"), /link/);
});

test("a job without a time limit is red", () => {
  assert.deepEqual(jobsWithoutLimit(yaml), []);
  assert.deepEqual(jobsWithoutLimit("jobs:\n  slow:\n    runs-on: x\n    steps: []\n"), ["slow"]);
});

test("a game test's own longer limit is red, a new test's limit is not this check's", () => {
  const { before, after } = headerLimits(
    "--- a/tests/a_test.gd\n+++ b/tests/a_test.gd\n-# smoke: timeout=200s\n+# smoke: solo timeout=400s\n--- /dev/null\n+++ b/tests/b_test.gd\n+# smoke: timeout=300s\n",
  );
  assert.deepEqual(raised(before, after), ["a_test.gd (seconds): 200 -> 400"]);
});

test("a new fixed wait in a test is red, one with its reason is not", () => {
  const wait = WAIT;
  const diff = (line) => `+++ b/scripts/a.test.mjs\n+${line}\n`;
  assert.equal(addedWaits(diff(wait)).length, 1);
  assert.equal(addedWaits(diff(`\tOS.${"delay_msec"}(200)`)).length, 1);
  assert.deepEqual(addedWaits(diff(`${wait} // quirk: waits: the fake hangs on purpose`)), []);
  assert.equal(addedWaits(diff(`  ${"setTimeout"}(resolve, 500);`)).length, 1);
  assert.deepEqual(addedWaits(`-  ${wait}\n+    ${wait}\n`), []);
  assert.deepEqual(addedWaits(diff("const timer = setTimeout(() => child.kill(), 20_000);")), []);
  const tsProblems = repo(({ cwd }) => {
    writeFileSync(path.join(cwd, "scripts/new.test.ts"), `${wait}\n`);
  });
  assert.ok(
    tsProblems.some((line) => /waits for the clock.*new\.test\.ts/.test(line)),
    tsProblems.join("; "),
  );
});
