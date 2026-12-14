import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import {
  captureArgs,
  evenTimes,
  loadLanes,
  markWindow,
  parseArgs,
  sealPair,
  sharedLockCommand,
  unseal,
} from "./eyes.mjs";

const markStep = (label, process) => ({ cmd: `mark ${label}`, ok: true, data: { label, process } });

test("the filmed window runs from the first start mark to the next end mark", () => {
  const receipt = {
    steps: [{ cmd: "wait 9", data: { frames: 9 } }, markStep("roll", 521), markStep("end", 701)],
  };
  assert.deepEqual(markWindow(receipt), { start: 521, end: 701, label: "roll" });
});

test("an end mark before the start does not close the window", () => {
  const receipt = { steps: [markStep("end", 10), markStep("go", 40)] };
  assert.deepEqual(markWindow(receipt), { start: 40, end: null, label: "go" });
});

test("a run with no marks films everything", () => {
  assert.deepEqual(markWindow({ steps: [] }), { start: 0, end: null, label: null });
});

test("sample times stay inside the clip and keep their order", () => {
  const times = evenTimes(6, 8);
  assert.equal(times.length, 8);
  assert.ok(times[0] > 0 && times.at(-1) < 6);
  assert.deepEqual(
    [...times].sort((a, b) => a - b),
    times,
  );
});

test("captures always render drawn video at the shared frame", () => {
  const args = captureArgs({ script: "@s.dev", out: "/tmp/o", ref: "main", seed: 7 });
  assert.ok(args.includes("--drawn"));
  assert.deepEqual(args.slice(args.indexOf("--movie"), args.indexOf("--movie") + 4), [
    "--movie",
    "/tmp/o/raw.avi",
    "--fps",
    "30",
  ]);
  assert.equal(args[args.indexOf("--size") + 1], "1280x720");
  assert.equal(args[args.indexOf("--ref") + 1], "main");
});

test("a film holds the perf lock shared, with a bounded wait, on Linux and macOS", () => {
  const linux = { platform: "linux", hasFlock: () => true };
  assert.deepEqual(sharedLockCommand("node", ["a"], { lock: "/tmp/l", ...linux }), {
    command: "flock",
    args: ["--shared", "--timeout", "1800", "/tmp/l", "node", "a"],
  });
  assert.deepEqual(sharedLockCommand("node", ["a"], { ...linux }), {
    command: "node",
    args: ["a"],
  });
  const mac = sharedLockCommand("node", ["a"], { lock: "/tmp/l", waitS: 60, platform: "darwin" });
  assert.equal(mac.command, "perl");
  assert.deepEqual(mac.args.slice(2), ["/tmp/l", "60", "node", "a"]);
  assert.deepEqual(
    sharedLockCommand("node", ["a"], { lock: "/tmp/l", platform: "linux", hasFlock: () => false }),
    { command: "node", args: ["a"] },
  );
});

test(
  "a film waits while a perf reading holds the lock, and gives up instead of hanging",
  { skip: process.platform !== "linux" || spawnSync("flock", ["--version"]).status !== 0 },
  async () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-perf-lock-"));
    const lock = path.join(dir, "perf.lock");
    const holdFor = async (seconds, body) => {
      const reading = spawn("flock", ["--exclusive", lock, "sleep", String(seconds)]);
      await new Promise((resolve) => setTimeout(resolve, 200));
      try {
        return body();
      } finally {
        await new Promise((resolve) => reading.on("exit", resolve));
      }
    };
    try {
      for (const platform of ["linux", "darwin"]) {
        await holdFor(1, () => {
          const film = sharedLockCommand(process.execPath, ["-e", "0"], { lock, platform });
          const started = Date.now();
          assert.equal(spawnSync(film.command, film.args).status, 0, platform);
          assert.ok(
            Date.now() - started >= 500,
            `${platform}: the film started during the reading`,
          );
        });
        await holdFor(3, () => {
          const film = sharedLockCommand(process.execPath, ["-e", "0"], {
            lock,
            platform,
            waitS: 1,
          });
          const started = Date.now();
          assert.notEqual(spawnSync(film.command, film.args).status, 0, platform);
          assert.ok(Date.now() - started < 2500, `${platform}: the film waited past its limit`);
        });
      }
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  },
);

test("every lane script marks its window and quits", () => {
  const lanes = loadLanes();
  assert.ok(lanes.length >= 6);
  assert.equal(new Set(lanes.map((l) => l.key)).size, lanes.length, "lane keys are unique");
});

test("a lane script without an end mark is refused", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-lanes-"));
  try {
    const file = path.join(dir, "lanes.json");
    writeFileSync(file, JSON.stringify({ lanes: [{ key: "x", script: "mark go; wait 5; quit" }] }));
    assert.throws(() => loadLanes(file), /mark a start and an end/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

function fakePack(dir) {
  mkdirSync(path.join(dir, "frames"), { recursive: true });
  for (const f of ["clip.mp4", "strip.png", "sheet.png"])
    writeFileSync(path.join(dir, f), `${path.basename(dir)}:${f}`);
}

test("a blind pack hides which source is which and the key unseals the pick", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-pair-"));
  try {
    fakePack(path.join(dir, "ours"));
    fakePack(path.join(dir, "bar"));
    const judge = path.join(dir, "judge");
    const key = path.join(dir, "keys", "k.json");
    sealPair({
      a: path.join(dir, "ours"),
      b: path.join(dir, "bar"),
      out: judge,
      key,
      flip: true,
      montage: () => {},
    });
    assert.equal(
      readFileSync(path.join(judge, "X", "clip.mp4"), "utf8"),
      "bar:clip.mp4",
      "flip puts b on the X side",
    );
    assert.equal(readFileSync(path.join(judge, "Y", "clip.mp4"), "utf8"), "ours:clip.mp4");
    assert.ok(!existsSync(path.join(judge, "key.json")), "no key inside the judged folder");
    const judged =
      readFileSync(path.join(judge, "X", "strip.png"), "utf8") +
      readFileSync(path.join(judge, "Y", "strip.png"), "utf8");
    assert.ok(!judged.includes(dir), "no source path leaks into the judged files");
    assert.equal(unseal({ key, pick: "X" }).winner, "b");
    assert.equal(unseal({ key, pick: "y" }).winner, "a");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("the key may not sit inside the folder the judge reads", () => {
  assert.throws(
    () => sealPair({ a: "/a", b: "/b", out: "/tmp/j", key: "/tmp/j/key.json" }),
    /outside/,
  );
});

test("unseal refuses anything but X or Y", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-key-"));
  try {
    const key = path.join(dir, "k.json");
    writeFileSync(key, JSON.stringify({ X: "a", Y: "b", a: "/a", b: "/b" }));
    assert.throws(() => unseal({ key, pick: "Z" }), /X or Y/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("flags parse into camelCase options", () => {
  const parsed = parseArgs(["capture", "--script", "x.dev", "--keep-raw", "--out", "o"]);
  assert.deepEqual(parsed, {
    command: "capture",
    flags: { script: "x.dev", keepRaw: true, out: "o" },
    positionals: [],
  });
});
