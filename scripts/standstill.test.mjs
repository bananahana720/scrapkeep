import assert from "node:assert/strict";
import test from "node:test";
import {
  explain,
  firstStartVerdict,
  longFrames,
  mendRecording,
  parseSamples,
  standstills,
  standstillTable,
  threadLook,
} from "./lib/standstill.mjs";

test("only gaps longer than the limit are standstills", () => {
  assert.deepEqual(standstills([0, 300, 601, 700], 300), [{ from: 300, to: 601 }]);
  assert.deepEqual(standstills([], 300), []);
});

test("perf rows land on the launch clock with the library's bare name", () => {
  const text =
    "  12 100.500000:      7f00 (/usr/lib/libnvidia-gpucomp.so.1)\n" +
    "  34 100.750000:         0 ([unknown])\n";
  assert.deepEqual(parseSamples(text, 100000), [
    { tid: 12, at: 500, dso: "libnvidia-gpucomp.so.1" },
    { tid: 34, at: 750, dso: "[unknown]" },
  ]);
});

test("a main thread that waits while a worker compiles is told apart from one that compiles", () => {
  const looks = [1000, 1500].map((at) => ({
    at,
    state: "S",
    wait: "futex",
    readMb: at / 100,
  }));
  const samples = Array.from({ length: 100 }, (_, i) => ({
    tid: 9,
    at: 1000 + i * 10,
    dso: "libcompiler.so",
  }));
  const seen = {
    looks,
    samples,
    mainTid: 1,
    hz: 100,
    lines: [{ at: 1200, text: "loading" }],
  };
  const waits = explain({ from: 1000, to: 2000 }, seen);
  assert.deepEqual(waits.main, ["waits:futex 100%"]);
  assert.equal(waits.mainBusy, 0);
  assert.equal(waits.othersBusy, 1);
  assert.equal(waits.readMb, 5);
  assert.deepEqual(waits.log, ["loading"]);
  const compiles = explain({ from: 1000, to: 2000 }, { ...seen, mainTid: 9 });
  assert.equal(compiles.mainBusy, 1);
  assert.deepEqual(compiles.mainIn, ["libcompiler.so 100%"]);
});

test("a game name with spaces and brackets does not shift the thread's fields", () => {
  const files = {
    stat: "7 (a (b) c) S 1 1 1 0 -1 0 5 0 42 0 9 9",
    wchan: "do_poll",
    io: "rchar: 5\nread_bytes: 3000000\n",
  };
  const look = threadLook(7, (file) => files[file.split("/").at(-1)]);
  assert.deepEqual(look, {
    state: "S",
    wait: "do_poll",
    majorFaults: 42,
    readMb: 3,
  });
  assert.equal(
    threadLook(7, () => {
      throw new Error("gone");
    }),
    null,
  );
});

const run = (over = {}) => ({
  changes: [900, 1500, 2400, 3300],
  phases: [
    { name: "title", at: 0 },
    { name: "pilot", at: 1400 },
    { name: "change", at: 3000 },
  ],
  goal: "change",
  errors: 0,
  machines: [
    { load: 4, freeGb: 30 },
    { load: 5, freeGb: 30 },
  ],
  threads: 32,
  ...over,
});

test("a first start passes only when no picture stands longer than a second", () => {
  assert.equal(firstStartVerdict(run()).verdict, "PASS");
  const slow = firstStartVerdict(run({ changes: [900, 1500, 2501, 3300] }));
  assert.equal(slow.verdict, "FAIL");
  assert.deepEqual(slow.reasons, ["pilot: picture stood still 1001 ms at 1500 ms"]);
});

test("a run that never arrives, logs errors or shows nothing is no pass", () => {
  for (const over of [{ goal: "retry" }, { errors: 1 }, { changes: [] }, { changes: [5001] }])
    assert.equal(firstStartVerdict(run(over)).verdict, "FAIL");
});

test("a full machine excuses a slow run but still accepts a fast one", () => {
  const changes = [900, 1500, 3300];
  for (const full of [
    { load: 33, freeGb: 30 },
    { load: 4, freeGb: 11 },
  ]) {
    const machines = [{ load: 4, freeGb: 30 }, full];
    assert.equal(firstStartVerdict(run({ changes, machines })).verdict, "NOT MEASURABLE NOW");
    assert.equal(firstStartVerdict(run({ machines })).verdict, "PASS");
  }
});

test("the table counts a stop where it begins, and only stops over 0.3 s", () => {
  const phases = [
    { name: "title", at: 0 },
    { name: "park", at: 2000 },
    { name: "after", at: 9000 },
  ];
  assert.deepEqual(standstillTable([500, 900, 2100, 2300, 2700, 5000], phases, 5000), [
    { place: "title", seconds: 2, still: 1.6, longest: 1.2, overSecond: 1 },
    { place: "park", seconds: 3, still: 2.7, longest: 2.3, overSecond: 1 },
  ]);
});

test("a recording that dies while the game draws on is no standstill", () => {
  const log = [
    "LIVE_FRAME t=1200000 gap=60000 draw=1",
    "LIVE_FRAME t=6000000 gap=700000 draw=1",
    "SCRAPKEEP_BOOT menu frame gap=80000 draw=1 surface=0 ms=8000",
  ].join("\n");
  const { changes, lostAt } = mendRecording([900, 1000, 9000], longFrames(log));
  assert.equal(lostAt, 1000);
  assert.deepEqual(standstills(changes, 300), [{ from: 5300, to: 6000 }]);
});

test("a game that really stands still keeps its standstill", () => {
  const real = "LIVE_FRAME t=8900000 gap=7800000 draw=1";
  assert.deepEqual(mendRecording([500, 1000, 9000], longFrames(real)), {
    changes: [500, 1000, 9000],
  });
  assert.deepEqual(mendRecording([500, 1000, 9000], []), { changes: [500, 1000, 9000] });
});

test("a stop that begins just before a place counts for that place", () => {
  const phases = [
    { name: "ride", at: 0 },
    { name: "crossing", at: 1000 },
  ];
  const rows = standstillTable([500, 990, 9000], phases, 9000);
  assert.deepEqual(
    rows.map(({ still, longest }) => [still, longest]),
    [
      [0.49, 0.49],
      [8.01, 8.01],
    ],
  );
  const late = firstStartVerdict(run({ changes: [900, 1399, 3300] }));
  assert.deepEqual(late.reasons, ["pilot: picture stood still 1901 ms at 1399 ms"]);
});
