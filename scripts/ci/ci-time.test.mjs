import test from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import {
  buildReport,
  formatReport,
  formatSeconds,
  ghReader,
  holdUp,
  median,
  mergeTimings,
  parseCiTimeArgs,
  parseGodotTimings,
  percentile,
  readRuns,
  reportExit,
  runCiTime,
} from "./ci-time.mjs";

const START = Date.parse("2026-12-20T10:00:00Z");
const at = (s) => new Date(START + s * 1000).toISOString();

function job(name, { created = 0, started = created, done, conclusion = "success", steps } = {}) {
  return {
    name,
    conclusion,
    created_at: at(created),
    started_at: at(started),
    completed_at: at(done),
    steps: steps ?? [
      { name: "Work", conclusion: "success", started_at: at(started), completed_at: at(done) },
    ],
  };
}

let nextId = 1;
function run(wallS, overrides = {}) {
  return {
    id: nextId++,
    event: "push",
    head_branch: "main",
    created_at: at(0),
    run_attempt: 1,
    conclusion: "success",
    jobs: [job("Lint", { done: wallS })],
    ...overrides,
  };
}

function fakeReader(runs, { firstAttempts = {}, logs = {} } = {}) {
  const asked = [];
  return {
    asked,
    listRuns: async () => runs,
    firstAttempt: async (id) => firstAttempts[id],
    firstAttemptJobs: async (id) => {
      asked.push(id);
      return runs.find((r) => r.id === id).jobs;
    },
    runLog: async (id) => {
      if (!(id in logs)) throw new Error("log not found");
      return logs[id];
    },
  };
}

async function report(runs, extra = {}, argv = ["report"]) {
  let text = "";
  const exit = await runCiTime(argv, {
    reader: fakeReader(runs, extra),
    out: (chunk) => (text += chunk),
    errLog: (line) => (text += `${line}\n`),
  });
  return { exit, text };
}

const logLine = (jobName, text) => `${jobName}\tUNKNOWN STEP\t2026-12-17T04:02:50.1088981Z ${text}`;
const GODOT_JOB = "Godot affected tests (3/4)";

test("percentile takes the nearest rank and never a value between two runs", () => {
  const ten = [10, 1, 9, 2, 8, 3, 7, 4, 6, 5];
  assert.equal(percentile(ten, 0.9), 9);
  assert.equal(percentile([...ten, 100], 0.9), 10);
  assert.equal(percentile([1, 2, 3, 4, 100], 0.9), 100);
  assert.equal(percentile([7], 0.9), 7);
  assert.equal(percentile([], 0.9), null);
  assert.equal(median([4, 1, 3, 2]), 2.5);
  assert.equal(formatSeconds(282), "4m42s");
  assert.equal(formatSeconds(59.6), "1m00s");
});

test("parseCiTimeArgs applies the defaults and refuses options of the other command", () => {
  assert.deepEqual(parseCiTimeArgs(["report"]), {
    command: "report",
    days: 7,
    limit: 100,
    branch: null,
    target: 300,
    json: false,
  });
  assert.deepEqual(parseCiTimeArgs(["timings", "--log-dir", "logs"]), {
    command: "timings",
    days: 7,
    logDir: "logs",
  });
  assert.throws(() => parseCiTimeArgs([]), /usage:/);
  assert.throws(() => parseCiTimeArgs(["timings", "--target", "1"]), /unknown argument/);
  assert.throws(() => parseCiTimeArgs(["report", "--limit", "1.5"]), /whole number/);
  assert.throws(() => parseCiTimeArgs(["report", "--days", "0"]), /positive/);
});

test("a cancelled run is counted and left out, and its jobs are not requested", async () => {
  const slow = run(900, { conclusion: "cancelled" });
  const runs = [run(100), run(100), run(100), run(100), run(100), slow];
  const reader = fakeReader(runs);
  const { events } = buildReport(await readRuns(reader, {}), 300);
  assert.equal(events.push.cancelled, 1);
  assert.equal(events.push.all.n, 5);
  assert.equal(events.push.all.p90S, 100);
  assert.equal(reader.asked.includes(slow.id), false);
});

test("a re-run counts with the result of its first attempt, not with the retry", async () => {
  const retried = run(200, { run_attempt: 2, conclusion: "success" });
  const runs = [run(100), run(100), run(100), run(100), run(100), retried];
  const reader = fakeReader(runs, { firstAttempts: { [retried.id]: { conclusion: "failure" } } });
  const { events } = buildReport(await readRuns(reader, {}), 300);
  assert.equal(events.push.retried, 1);
  assert.equal(events.push.green.n, 5);
  assert.equal(events.push.all.n, 6);
  assert.equal(events.push.all.p90S, 200);
});

test("a run in which no job ran is left out instead of counting as zero seconds", () => {
  const skipped = [job("Lint", { done: 0, conclusion: "skipped" })];
  const { events } = buildReport(
    [{ id: 1, event: "push", createdAt: at(0), conclusion: "failure", jobs: skipped }],
    300,
  );
  assert.equal(events.push.withoutJobs, 1);
  assert.equal(events.push.all.n, 0);
});

test("one planted slow run turns the exit code from 0 to 1", async () => {
  const fast = Array.from({ length: 5 }, () => run(299));
  assert.equal((await report(fast)).exit, 0);

  const planted = await report([...fast.slice(1), run(301)]);
  assert.equal(planted.exit, 1);
  assert.match(planted.text, /p90 over 5m00s: push green, push all/);

  const atTarget = await report([...fast.slice(1), run(300)]);
  assert.equal(atTarget.exit, 1, "a p90 equal to the target is not under it");
});

test("a slow failed run flips the exit code although every green run is fast", async () => {
  const fast = Array.from({ length: 5 }, () => run(100));
  const { exit, text } = await report([...fast, run(400, { conclusion: "failure" })]);
  assert.equal(exit, 1);
  assert.match(text, /p90 over 5m00s: push all/);
  assert.match(text, /p90 under 5m00s: push green/);
});

test("fewer than five runs are never a success, however fast", async () => {
  const four = await report(Array.from({ length: 4 }, () => run(1)));
  assert.equal(four.exit, 2);
  assert.match(four.text, /too few runs, not judged: .*push green, push all/);
  assert.doesNotMatch(four.text, /p90 under/);

  const mixed = await report([
    ...Array.from({ length: 5 }, () => run(1)),
    run(900, { event: "pull_request" }),
  ]);
  assert.equal(mixed.exit, 0);
  assert.match(mixed.text, /too few runs, not judged: pull_request green, pull_request all/);
});

test("a reader error exits 2 and names the cause", async () => {
  const errors = [];
  const exit = await runCiTime(["report"], {
    reader: { listRuns: async () => Promise.reject(new Error("HTTP 401")) },
    errLog: (line) => errors.push(line),
  });
  assert.equal(exit, 2);
  assert.match(errors[0], /HTTP 401/);
});

test("holdUp follows the jobs that waited for each other, not the longest job of the run", () => {
  const steps = [
    { name: "Checkout", conclusion: "success", started_at: at(12), completed_at: at(40) },
    { name: "Run tests", conclusion: "success", started_at: at(40), completed_at: at(320) },
    { name: "Upload", conclusion: "skipped", started_at: at(320), completed_at: at(900) },
  ];
  const jobs = [
    job("Select", { done: 10 }),
    job("Lint", { done: 315 }),
    job("Godot affected tests (1/1)", { created: 11, started: 12, done: 320, steps }),
    job("CI gate", { created: 321, started: 325, done: 330 }),
  ];
  assert.deepEqual(holdUp({ jobs }), {
    job: "Godot affected tests (1/1)",
    step: "Run tests",
    seconds: 280,
  });

  const queued = [
    job("Select", { done: 10 }),
    job("Lint", { created: 0, started: 300, done: 330 }),
  ];
  assert.deepEqual(holdUp({ jobs: queued }), {
    job: "Lint",
    step: "waiting for a runner",
    seconds: 300,
  });
});

test("matrix legs count as one job, by the slowest leg of each run", () => {
  const legs = (a, b) => [
    job("Node unit tests (1/2)", { done: a }),
    job("Node unit tests (2/2)", { done: b }),
  ];
  const runs = [legs(10, 50), legs(70, 20)].map((jobs, id) => ({
    id,
    event: "push",
    createdAt: at(0),
    conclusion: "success",
    jobs,
  }));
  const built = buildReport(runs, 60);
  assert.deepEqual(built.events.push.slowestJobs, [
    { name: "Node unit tests", n: 2, medianS: 60, p90S: 70 },
  ]);
  assert.equal(built.events.push.overTarget[0].heldUpBy.job, "Node unit tests (1/2)");
  assert.equal(reportExit(built), 2);
  assert.match(formatReport(built), /runs at or over 1m00s\n {4}1m10s/);
});

test("ghReader pages up to the limit, reads attempt 1 and repeats a server error", async () => {
  const calls = [];
  let failures = 1;
  const exec = async (_bin, args) => {
    calls.push(args.join(" "));
    if (failures-- > 0) throw Object.assign(new Error("gh"), { stderr: "HTTP 502" });
    const page = Number(/&page=(\d+)/.exec(args[1])?.[1]);
    const rows = Array.from({ length: 100 }, (_, i) => ({ id: page * 1000 + i }));
    return {
      stdout: JSON.stringify(args[1].includes("/jobs") ? { jobs: [] } : { workflow_runs: rows }),
    };
  };
  const reader = ghReader({ exec, now: () => START });
  const runs = await reader.listRuns({ days: 7, limit: 150, branch: "main" });
  assert.equal(runs.length, 150);
  assert.equal(calls.length, 3);
  assert.match(calls[0], /created=%3E%3D2026-12-13T10%3A00%3A00Z/);
  assert.match(calls[0], /branch=main/);
  await reader.firstAttemptJobs(5);
  assert.match(calls.at(-1), /runs\/5\/attempts\/1\/jobs/);

  let denied = 0;
  const refusing = ghReader({
    exec: async () => {
      denied++;
      throw Object.assign(new Error("gh"), { stderr: "HTTP 404" });
    },
  });
  await assert.rejects(refusing.firstAttempt(1), /HTTP 404/);
  assert.equal(denied, 1);
});

test("parseGodotTimings reads only passing tests of the Godot jobs", () => {
  const log = [
    logLine(GODOT_JOB, "PASS tests/a_test.gd exit=0 63.6s"),
    logLine(GODOT_JOB, "PASS tests/b_test.gd exit=0 2.0s (quarantined)"),
    logLine(GODOT_JOB, "FAIL tests/c_test.gd exit=1 5.0s"),
    logLine(GODOT_JOB, "PASS plant tests/d_test.gd --flag exit=1 5.0s"),
    logLine(GODOT_JOB, "echo PASS tests/e_test.gd exit=0 5.0s"),
    logLine("Node unit tests (1/4)", "PASS tests/f_test.gd exit=0 5.0s"),
    "",
  ].join("\n");
  assert.deepEqual(parseGodotTimings(log), [
    ["tests/a_test.gd", 63_600],
    ["tests/b_test.gd", 2000],
  ]);
});

test("mergeTimings takes the median, keeps older rows and drops rows of deleted tests", () => {
  const logs = [1.0, 9.0, 2.0].map((s, i) => ({
    id: String(30 - i),
    text: logLine(GODOT_JOB, `PASS tests/b_test.gd exit=0 ${s}s`),
  }));
  const previous = {
    source: "old",
    tests: { "tests/z_test.gd": 5, "tests/gone_test.gd": 6, "tests/b_test.gd": 7 },
  };
  const merged = mergeTimings(previous, logs, (name) => name !== "tests/gone_test.gd");
  assert.deepEqual(Object.entries(merged.timings.tests), [
    ["tests/b_test.gd", 2000],
    ["tests/z_test.gd", 5],
  ]);
  assert.match(merged.timings.source, /3 runs, 28 to 30/);
  assert.equal(merged.dropped, 1);
  assert.throws(() => mergeTimings(previous, [{ id: "1", text: "" }], () => true), /no Godot PASS/);
});

test("timings writes the file from saved or fetched logs and leaves it alone without any", async () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "ci-time-"));
  try {
    const timingsFile = path.join(dir, "timings.json");
    const errors = [];
    const options = {
      timingsFile,
      tests: () => new Set(["tests/a_test.gd"]),
      out: () => {},
      errLog: (line) => errors.push(line),
    };
    const read = () => JSON.parse(readFileSync(timingsFile, "utf8")).tests;
    writeFileSync(
      path.join(dir, "r_12.txt"),
      logLine(GODOT_JOB, "PASS tests/a_test.gd exit=0 1.5s"),
    );
    writeFileSync(
      path.join(dir, "f_13.txt"),
      logLine(GODOT_JOB, "PASS tests/a_test.gd exit=0 9.5s"),
    );
    assert.equal(await runCiTime(["timings", "--log-dir", dir], options), 0);
    assert.deepEqual(read(), { "tests/a_test.gd": 1500 });

    const logs = { 7: logLine(GODOT_JOB, "PASS tests/a_test.gd exit=0 4.0s") };
    const reader = fakeReader([{ id: 7 }, { id: 8 }], { logs });
    assert.equal(await runCiTime(["timings"], { ...options, reader }), 0);
    assert.deepEqual(read(), { "tests/a_test.gd": 4000 });
    assert.match(errors[0], /no log for run 8/);

    const empty = fakeReader([{ id: 8 }]);
    assert.equal(await runCiTime(["timings"], { ...options, reader: empty }), 2);
    assert.deepEqual(read(), { "tests/a_test.gd": 4000 });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
