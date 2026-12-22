import assert from "node:assert/strict";
import test from "node:test";
import {
  explain,
  parseSamples,
  standstills,
  threadLook,
} from "./lib/standstill.mjs";

test("only gaps longer than the limit are standstills", () => {
  assert.deepEqual(standstills([0, 300, 601, 700], 300), [
    { from: 300, to: 601 },
  ]);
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
