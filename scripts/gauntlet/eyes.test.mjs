import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { once } from "node:events";
import {
  existsSync,
  mkdtempSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import {
  captureArgs,
  COORD_FILM_SLOTS,
  coordSlotLock,
  evenTimes,
  FILM_SLOT_BUSY,
  hasActiveReader,
  holdForFilm,
  isTicketHead,
  loadLanes,
  markWindow,
  measureAudio,
  parseArgs,
  PERF_LOCK_WAIT_S,
  lockTableKey,
  queuedReadings,
  runFilm,
  sealPair,
  sharedLockCommand,
  unseal,
  waitForQueuedReadings,
  waitForWriterTurn,
} from "./eyes.mjs";
import { digest, selectHighlight } from "./gate.mjs";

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
    args: ["--shared", "--timeout", String(PERF_LOCK_WAIT_S), "/tmp/l", "node", "a"],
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
  const slotted = sharedLockCommand("node", ["a"], { lock: "/tmp/l", slot: "/tmp/s", ...linux });
  assert.deepEqual(slotted.args.slice(0, 6), [
    "--exclusive",
    "--nonblock",
    "--conflict-exit-code",
    String(FILM_SLOT_BUSY),
    "/tmp/s",
    "flock",
  ]);
  const macSlot = sharedLockCommand("node", ["a"], {
    lock: "/tmp/l",
    slot: "/tmp/s",
    waitS: 60,
    platform: "darwin",
  });
  assert.deepEqual(macSlot.args.slice(2, 4), ["/tmp/s", "perl"]);
  assert.deepEqual(macSlot.args.slice(6), ["/tmp/l", "60", "node", "a"]);
});

const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function holdLock(file, { mode = "--exclusive", body = "cat >/dev/null" } = {}) {
  const child = spawn("flock", [mode, file, "sh", "-c", `echo held; ${body}`], {
    stdio: ["pipe", "pipe", "inherit"],
  });
  const exited = once(child, "exit");
  await once(child.stdout, "data");
  return {
    exited,
    release() {
      child.stdin.end();
      return exited;
    },
  };
}

const slotPlatforms = [
  ...(process.platform === "linux" && spawnSync("flock", ["--version"]).status === 0
    ? ["linux"]
    : []),
  ...(spawnSync("perl", ["-e", "0"]).status === 0 && spawnSync("flock", ["--version"]).status === 0
    ? ["darwin"]
    : []),
];

test(
  "a film takes any free film slot, and waits while every slot is busy, on Linux and macOS",
  { skip: slotPlatforms.length === 0 },
  async () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-film-slots-"));
    const lock = path.join(dir, "perf.lock");
    const slotLock = (i) => path.join(dir, `slot-${i}.lock`);
    const film = (platform, command) =>
      runFilm(
        "sh",
        ["-c", command],
        { encoding: "utf8" },
        {
          lock,
          slots: 2,
          slotLock,
          pauseMs: 25,
          waitS: 10,
          platform,
        },
      );
    let first;
    let second;
    try {
      for (const platform of slotPlatforms) {
        first = await holdLock(slotLock(0));
        let res = film(platform, "echo filmed");
        assert.equal(res.stdout.trim(), "filmed", `${platform}: the film queued on a busy slot`);

        const freed = path.join(dir, `freed-${platform}`);
        second = await holdLock(slotLock(1), { body: `sleep 0.25; touch ${freed}` });
        res = film(platform, `test -e ${freed} && echo filmed`);
        assert.equal(res.status, 0, `${platform}: a film ran while every slot was busy`);
        assert.equal(res.stdout.trim(), "filmed", platform);
        await Promise.all([first.release(), second.exited]);
        first = null;
        second = null;
      }
    } finally {
      await Promise.all([first?.release(), second?.exited]);
      rmSync(dir, { recursive: true, force: true });
    }
  },
);

test(
  "a film gives up when every slot stays busy, and a film inside a reading skips the slots",
  { skip: !slotPlatforms.includes("linux") },
  async () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-film-slots-full-"));
    const lock = path.join(dir, "perf.lock");
    const slotLock = (i) => path.join(dir, `slot-${i}.lock`);
    const busy = await holdLock(slotLock(0));
    try {
      const started = Date.now();
      assert.throws(
        () => runFilm("true", [], {}, { lock, slots: 1, slotLock, waitS: 0.25, pauseMs: 25 }),
        /film slots stayed busy/,
      );
      assert.ok(Date.now() - started < 2500, "the film waited past its limit");
      const inside = runFilm("true", [], {}, { lock: null, slots: 1, slotLock, waitS: 0.25 });
      assert.equal(inside.status, 0, "a film inside a reading waited for a slot");
    } finally {
      await busy.release();
      rmSync(dir, { recursive: true, force: true });
    }
  },
);

test(
  "a film waits while a perf reading holds the lock, and gives up instead of hanging",
  { skip: process.platform !== "linux" || spawnSync("flock", ["--version"]).status !== 0 },
  async () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-perf-lock-"));
    const runAsync = async (command, args) => {
      const child = spawn(command, args, { stdio: "ignore" });
      const [code] = await once(child, "exit");
      return code;
    };
    const checkWait = async (platform) => {
      const lock = path.join(dir, `wait-${platform}.lock`);
      const read = path.join(dir, `read-${platform}`);
      const reading = await holdLock(lock, { body: `sleep 0.25; touch ${read}` });
      try {
        const film = sharedLockCommand("test", ["-e", read], { lock, platform });
        assert.equal(
          await runAsync(film.command, film.args),
          0,
          `${platform}: the film started during the reading`,
        );
      } finally {
        await reading.exited;
      }
    };
    const checkTimeout = async (platform) => {
      const lock = path.join(dir, `timeout-${platform}.lock`);
      const reading = await holdLock(lock);
      try {
        const film = sharedLockCommand(process.execPath, ["-e", "0"], {
          lock,
          platform,
          waitS: 1,
        });
        const started = Date.now();
        assert.notEqual(await runAsync(film.command, film.args), 0, platform);
        assert.ok(Date.now() - started < 2500, `${platform}: the film waited past its limit`);
      } finally {
        await reading.release();
      }
    };
    try {
      const results = await Promise.allSettled([
        ...["linux", "darwin"].map(checkWait),
        ...["linux", "darwin"].map(checkTimeout),
      ]);
      const failed = results.find((r) => r.status === "rejected");
      if (failed) throw failed.reason;
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  },
);

test("a film reads which readings are queued on the perf lock file and nothing else", () => {
  const table = [
    "27: FLOCK  ADVISORY  READ 1475695 00:3a:127696 0 EOF",
    "27: -> FLOCK  ADVISORY  WRITE 1396304 00:3a:127696 0 EOF",
    "27:  -> FLOCK  ADVISORY  WRITE 1483520 00:3a:127696 0 EOF",
    "28: FLOCK  ADVISORY  WRITE 2502 00:50:122 0 EOF",
    "28: -> FLOCK  ADVISORY  READ 2503 00:50:122 0 EOF",
    "29: -> FLOCK  ADVISORY  WRITE 9 103:03:42 0 EOF",
  ].join("\n");
  const lock = { dev: 0x3a, ino: 127696 };
  assert.deepEqual([...queuedReadings(table, lock)], [1396304, 1483520]);
  assert.equal(queuedReadings(table, { dev: 0x3a, ino: 127697 }).size, 0, "another file");
  assert.equal(queuedReadings(table, { dev: 0x50, ino: 127696 }).size, 0, "another device");
  assert.equal(
    queuedReadings(table, { dev: 0x50, ino: 122 }).size,
    0,
    "a held lock, a queued film",
  );
  const sdaThree = { dev: 3 | (259 << 8), ino: 42 };
  assert.equal(lockTableKey(sdaThree), "103:03:42", "a device past 255");
  assert.deepEqual([...queuedReadings(table, sdaThree)], [9]);
  const held = table
    .split("\n")
    .filter((l) => !l.includes("->"))
    .join("\n");
  assert.equal(queuedReadings(held, lock).size, 0, "held, none queued");
});

test("a film waits only for the readings queued before it arrived", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-perf-order-"));
  try {
    const lock = path.join(dir, "perf.lock");
    writeFileSync(lock, "");
    const key = lockTableKey(statSync(lock));
    const queued = (...pids) =>
      pids.map((pid) => `1: -> FLOCK  ADVISORY  WRITE ${pid} ${key} 0 EOF`).join("\n");
    const replay = (...tables) => {
      let reads = 0;
      const table = () => tables[Math.min(reads++, tables.length - 1)];
      table.reads = () => reads;
      return table;
    };
    const behind = replay(queued(101), queued(101, 202), queued(101, 202), queued(202));
    waitForQueuedReadings(lock, { table: behind, pauseMs: 1, waitS: 1 });
    assert.equal(behind.reads(), 4, "the film left as soon as the reading ahead of it started");

    const first = replay(queued(), queued(202));
    waitForQueuedReadings(lock, { table: first, pauseMs: 1, waitS: 1 });
    assert.equal(first.reads(), 2, "a reading that arrived later held the film back");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test(
  "a film retrying busy slots keeps its arrival snapshot and is not starved by newer queued readings",
  { skip: process.platform !== "linux" || spawnSync("flock", ["--version"]).status !== 0 },
  async () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-slot-starve-"));
    try {
      const lock = path.join(dir, "perf.lock");
      const slot0 = path.join(dir, "slot-0.lock");
      writeFileSync(lock, "");
      const key = lockTableKey(statSync(lock));
      let busy;
      try {
        busy = await holdLock(slot0, { body: "sleep 0.15" });
        let calls = 0;
        const table = () => {
          calls += 1;
          return calls === 1 ? "" : `1: -> FLOCK  ADVISORY  WRITE 999 ${key} 0 EOF`;
        };
        const started = Date.now();
        const res = runFilm(
          process.execPath,
          ["-e", "process.exit(0)"],
          {},
          { lock, slots: 1, slotLock: () => slot0, waitS: 2, pauseMs: 25, table },
        );
        assert.equal(res.status, 0);
        assert.ok(Date.now() - started < 1500, "newly arrived writer starved slot-retry film");
      } finally {
        await busy?.exited;
      }
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  },
);

test(
  "a film that already waited out the queue passes ahead=empty so it never re-stalls while holding a film tree",
  { skip: process.platform !== "linux" || spawnSync("flock", ["--version"]).status !== 0 },
  () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-prewaited-"));
    try {
      const lock = path.join(dir, "perf.lock");
      const slot0 = path.join(dir, "slot-0.lock");
      writeFileSync(lock, "");
      const key = lockTableKey(statSync(lock));
      const table = () => `1: -> FLOCK  ADVISORY  WRITE 999 ${key} 0 EOF`;
      const started = Date.now();
      const res = runFilm(
        process.execPath,
        ["-e", "process.exit(0)"],
        {},
        { lock, slots: 1, slotLock: () => slot0, waitS: 2, pauseMs: 50, table, ahead: new Set() },
      );
      assert.equal(res.status, 0);
      assert.ok(Date.now() - started < 1000, "pre-waited film stalled behind newly queued writer");
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  },
);

test(
  "a film holds back while a reading waits, though Linux would let it share the lock",
  { skip: process.platform !== "linux" || spawnSync("flock", ["--version"]).status !== 0 },
  async () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-perf-queue-"));
    const lock = path.join(dir, "perf.lock");
    const filmed = path.join(dir, "filmed");
    const read = path.join(dir, "read");
    const locks = () => readFileSync("/proc/locks", "utf8");
    const isQueued = (table) => queuedReadings(table, statSync(lock)).size > 0;
    const queueReading = async (body) => {
      const reading = spawn("flock", ["--exclusive", lock, "sh", "-c", body]);
      const exited = once(reading, "exit");
      const deadline = Date.now() + 5000;
      try {
        while (!isQueued(locks())) {
          assert.equal(reading.exitCode, null, "the reading never queued");
          if (Date.now() >= deadline) {
            const key = lockTableKey(statSync(lock));
            throw new Error(
              `queued reading did not appear in /proc/locks for ${lock} (${key}) within 5000ms (check TMPDIR; overlayfs /tmp can mismatch stat dev vs /proc/locks)`,
            );
          }
          await pause(10);
        }
      } catch (err) {
        if (reading.exitCode === null && reading.signalCode === null) reading.kill();
        await exited;
        throw err;
      }
      return { exited };
    };
    try {
      const film = await holdLock(lock, {
        mode: "--shared",
        body: `until [ -e ${filmed} ]; do sleep 0.02; done`,
      });
      let reading;
      try {
        reading = await queueReading(`sleep 0.15; touch ${read}`);
        const table = () => {
          const seen = locks();
          if (isQueued(seen)) writeFileSync(filmed, "");
          return seen;
        };
        const waitS = waitForQueuedReadings(lock, { pauseMs: 25, table });
        const next = sharedLockCommand("test", ["-e", read], { lock, waitS });
        assert.equal(
          spawnSync(next.command, next.args).status,
          0,
          "the next film started before the queued reading finished",
        );
      } finally {
        writeFileSync(filmed, "");
        await Promise.all([film.exited, reading?.exited]);
      }

      const longFilm = await holdLock(lock, { mode: "--shared" });
      let stuck;
      try {
        stuck = await queueReading("true");
        let clock = 0;
        const table = () => {
          clock += 250;
          return locks();
        };
        assert.throws(
          () => waitForQueuedReadings(lock, { waitS: 1, pauseMs: 1, table, now: () => clock }),
          /stayed queued/,
        );
        assert.equal(clock, 1000, "the film waited past its limit");
      } finally {
        await Promise.all([longFilm.release(), stuck?.exited]);
      }
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  },
);

test("a held film reports its command's exit status, even after a signal", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-perf-hold-"));
  const lock = path.join(dir, "perf.lock");
  try {
    const slotLock = (i) => path.join(dir, `slot-${i}.lock`);
    assert.equal(holdForFilm([process.execPath, "-e", "process.exit(3)"], { lock, slotLock }), 3);
    const killed = [process.execPath, "-e", "process.kill(process.pid, 'SIGTERM')"];
    for (const platform of ["linux", "darwin"]) {
      if (platform === "linux" && spawnSync("flock", ["--version"]).status !== 0) continue;
      const film = sharedLockCommand(killed[0], killed.slice(1), { lock, platform, waitS: 5 });
      assert.notEqual(
        spawnSync(film.command, film.args).status,
        0,
        `${platform}: a killed film passed`,
      );
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("frozen lane and manifest edits fail independently, even if the other hash is correct", (t) => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-lanes-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const file = path.join(dir, "lanes.json");
  const { manifest_sha256, ...doc } = JSON.parse(
    readFileSync(new URL("./lanes.json", import.meta.url)),
  );
  const write = () => writeFileSync(file, JSON.stringify({ ...doc, manifest_sha256: digest(doc) }));
  assert.equal(doc.lanes.length, 20);
  assert.equal(manifest_sha256, digest(doc));
  write();
  assert.equal(loadLanes(file).length, 20);
  writeFileSync(file, JSON.stringify({ ...doc, manifest_sha256: "wrong" }));
  assert.throws(() => loadLanes(file), /manifest_sha256/);
  const { frozen_sha256: _hash, ...roll } = doc.lanes[0];
  doc.lanes[0].judge += " tampered";
  write();
  assert.throws(() => loadLanes(file), /frozen_sha256/);
  for (const cmd of [
    "hud off",
    "god on",
    "calm on",
    "time 0.6",
    "freeze",
    "vel 1 0 0",
    "tune profile sitting",
    "cam spin 5",
    "shop open",
    "press left",
  ]) {
    const modified = { ...roll, script: roll.script.replace("hud on", cmd) };
    doc.lanes[0] = { ...modified, frozen_sha256: digest(modified) };
    write();
    assert.throws(() => loadLanes(file), /unsafe script/);
  }
  const duplicate = { ...roll, seeds: [7, 7, 19] };
  doc.lanes[0] = { ...duplicate, frozen_sha256: digest(duplicate) };
  write();
  assert.throws(() => loadLanes(file), /seeds/);
});

test("all seeds must run honestly and the best contiguous window wins", () => {
  const lane = loadLanes().find((l) => l.key === "roll");
  const flags = { profile: "default", hud_visible: true, god: false, calm: false };
  const runs = lane.seeds.map((seed, i) => ({
    lane: "roll",
    seed,
    flags,
    start: 50,
    samples: (i === 1 ? [0, 3, 4, 5, 0] : [6, 0, 0, 0, 5]).map((speed) => ({ speed })),
  }));
  const result = selectHighlight(lane, runs, 3);
  assert.equal(result.best_seed, 19);
  assert.equal(result.window_start_frame, 51);
  assert.equal(result.window_end_frame, 54);
  assert.equal(result.highlight_score, 12);
  assert.deepEqual(
    result.seed_scores.map((s) => s.highlight_score),
    [6, 12, 6],
  );
  assert.throws(() => selectHighlight(lane, runs.slice(1), 3), /missing/);
  for (const fault of [
    { profile: "sitting" },
    { god: true },
    { calm: true },
    { hud_visible: false },
    { hud_visible: undefined },
  ]) {
    runs[0].flags = { ...flags, ...fault };
    assert.throws(() => selectHighlight(lane, runs, 3), /runtime flags/);
  }
});

test("a crowd below 25 never wins the horde lane, and Sable cannot stand in for the cast", () => {
  const lanes = loadLanes();
  const horde = lanes.find((l) => l.key === "horde");
  const flags = { profile: "default", hud_visible: true, god: false, calm: false };
  const runs = horde.seeds.map((seed) => ({
    lane: "horde",
    seed,
    flags,
    start: 5,
    samples: [{ crowd: 24 }],
  }));
  assert.throws(() => selectHighlight(horde, runs, 1), /no crowd_25/);
  runs[2].samples[0].crowd = 25;
  assert.equal(selectHighlight(horde, runs, 1).best_seed, 31);
  const cast = lanes.find((l) => l.key === "pilots_cast");
  const pilots = runs.map((r) => ({
    ...r,
    lane: cast.key,
    pilot: "tarn",
    samples: [{ enemy_struck: 1 }],
  }));
  assert.equal(selectHighlight(cast, pilots, 1).best_seed, 7);
  pilots[2].pilot = "pylon_engineer";
  assert.throws(() => selectHighlight(cast, pilots, 1), /invalid sample/);
});

test("an audio stream containing only digital zero fails the decoded clip check", (t) => {
  if (
    spawnSync("ffmpeg", ["-version"]).status !== 0 ||
    spawnSync("ffprobe", ["-version"]).status !== 0
  )
    return t.skip("ffmpeg tools unavailable");
  const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-audio-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const file = path.join(dir, "clip.mp4");
  for (const input of ["sine=frequency=440", "anullsrc"]) {
    const res = spawnSync("ffmpeg", [
      "-y",
      "-f",
      "lavfi",
      "-i",
      input,
      "-t",
      "1",
      "-c:a",
      "aac",
      file,
    ]);
    assert.equal(res.status, 0);
    if (input === "anullsrc") assert.throws(() => measureAudio(file), /silent/);
    else assert.equal(measureAudio(file).non_silent, true);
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
  assert.deepEqual(parseArgs(["lane", "roll", "--no-perf-lock", "--out", "o"]).flags, {
    noPerfLock: true,
    out: "o",
  });
  assert.deepEqual(parseArgs(["capture", "--out", "o", "--no-perf-lock"]).flags, {
    out: "o",
    noPerfLock: true,
  });
});

test("queued film tickets serve strictly FIFO, prune dead holders, and leave coordinator slots independent", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-fifo-queue-"));
  try {
    const q = path.join(dir, "q");
    mkdirSync(q, { recursive: true });
    const dead = "1-00000000000001-0000999-aaaaaa.ticket";
    const first = "1-00000000000002-0000101-bbbbbb.ticket";
    const second = "1-00000000000003-0000202-cccccc.ticket";
    writeFileSync(path.join(q, dead), "999");
    writeFileSync(path.join(q, first), "101");
    writeFileSync(path.join(q, second), "202");
    const alive = (pid) => pid === 101 || pid === 202;
    assert.equal(isTicketHead(q, second, alive), false, "second must wait behind live first");
    assert.equal(existsSync(path.join(q, dead)), false, "stale dead-PID ticket was pruned");
    assert.equal(isTicketHead(q, first, alive), true, "live first is head of queue");
    rmSync(path.join(q, first));
    assert.equal(isTicketHead(q, second, alive), true, "second becomes head once first leaves");
    assert.ok(COORD_FILM_SLOTS >= 1 && coordSlotLock(0).includes("coord-0"));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test(
  "contending films acquire busy slots in FIFO arrival order instead of starving in a random poll lottery",
  { skip: !slotPlatforms.includes("linux") },
  async () => {
    const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-fifo-live-"));
    try {
      const lock = path.join(dir, "perf.lock");
      const slot0 = path.join(dir, "slot-0.lock");
      const q = path.join(dir, "q");
      const log = path.join(dir, "order.txt");
      const blocker = await holdLock(slot0);
      const tickets = () =>
        (existsSync(q) ? readdirSync(q) : []).filter((f) => f.endsWith(".ticket"));
      const children = [];
      const films = [];
      try {
        try {
          for (const label of ["A", "B", "C"]) {
            const film = spawn(
              process.execPath,
              [
                "--input-type=module",
                "-e",
                `import { runFilm } from ${JSON.stringify(path.resolve("scripts/gauntlet/eyes.mjs"))};
                 const res = runFilm("sh", ["-c", ${JSON.stringify(`echo ${label} >> ${log}; sleep 0.05`)}], {}, {
                   lock: ${JSON.stringify(lock)},
                   slots: 1,
                   slotLock: () => ${JSON.stringify(slot0)},
                   queueDir: ${JSON.stringify(q)},
                   pauseMs: 20,
                   waitS: 10,
                 });
                 process.exit(res.status ?? 1);`,
              ],
              { stdio: "inherit" },
            );
            children.push(film);
            films.push(once(film, "exit"));
            const deadline = Date.now() + 5000;
            while (tickets().length < films.length) {
              assert.equal(film.exitCode, null, `${label} never queued`);
              if (Date.now() >= deadline)
                throw new Error(`${label} ticket did not appear in ${q} within 5000ms`);
              await pause(10);
            }
          }
        } finally {
          await blocker.release();
        }
        assert.deepEqual(
          (await Promise.all(films)).map(([code]) => code),
          [0, 0, 0],
        );
        const order = readFileSync(log, "utf8").trim().split("\n");
        assert.deepEqual(order, ["A", "B", "C"], `expected strict FIFO order, got ${order}`);
      } finally {
        for (const film of children) {
          if (film.exitCode === null && film.signalCode === null) film.kill();
        }
        await Promise.all(films);
      }
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  },
);

test("waitForWriterTurn yields while active readers block a queued writer and resumes once the writer runs", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-writer-turn-"));
  try {
    const lock = path.join(dir, "perf.lock");
    writeFileSync(lock, "");
    const file = statSync(lock);
    const key = lockTableKey(file);
    const readersBlockingWriter = [
      `1: FLOCK  ADVISORY  READ  101 ${key} 0 EOF`,
      `1: -> FLOCK  ADVISORY  WRITE 202 ${key} 0 EOF`,
      `1:  -> FLOCK  ADVISORY  WRITE 303 ${key} 0 EOF`,
    ].join("\n");
    const writerActiveWithMoreQueued = [
      `1: FLOCK  ADVISORY  WRITE 202 ${key} 0 EOF`,
      `1: -> FLOCK  ADVISORY  WRITE 303 ${key} 0 EOF`,
    ].join("\n");
    assert.equal(hasActiveReader(readersBlockingWriter, file), true);
    assert.equal(hasActiveReader(writerActiveWithMoreQueued, file), false);
    let polls = 0;
    const table = () => {
      polls += 1;
      return polls < 3 ? readersBlockingWriter : writerActiveWithMoreQueued;
    };
    waitForWriterTurn(lock, { table, pauseMs: 1, waitS: 2 });
    assert.equal(polls, 3);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
