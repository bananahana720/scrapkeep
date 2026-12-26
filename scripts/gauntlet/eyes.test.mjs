import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import {
  existsSync,
  mkdtempSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import { describe, test } from "node:test";
import { Worker } from "node:worker_threads";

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

const slotPlatforms = [
  ...(process.platform === "linux" && spawnSync("flock", ["--version"]).status === 0
    ? ["linux"]
    : []),
  ...(spawnSync("perl", ["-e", "0"]).status === 0 && spawnSync("flock", ["--version"]).status === 0
    ? ["darwin"]
    : []),
];

const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function stopChild(child, closed) {
  if (child.exitCode === null && child.signalCode === null && child.pid) {
    try {
      process.kill(-child.pid, "SIGTERM");
    } catch {
      try {
        child.kill("SIGTERM");
      } catch {}
    }
  }
  await closed;
}

async function startLockHolder(mode, lockPath, seconds = 10) {
  const child = spawn("flock", [mode, lockPath, "sh", "-c", `echo ready; exec sleep ${seconds}`], {
    detached: true,
    stdio: ["ignore", "pipe", "ignore"],
  });
  const closed = new Promise((resolve) => {
    child.once("close", resolve);
    child.once("error", resolve);
  });
  await new Promise((resolve, reject) => {
    let out = "";
    const onData = (chunk) => {
      out += chunk;
      if (out.includes("ready")) {
        child.stdout.off("data", onData);
        child.off("exit", onExit);
        child.off("error", onError);
        child.stdout.resume();
        resolve();
      }
    };
    const onExit = (code, signal) => {
      child.stdout.off("data", onData);
      child.off("error", onError);
      reject(new Error(`lock holder exited before ready (code=${code}, signal=${signal})`));
    };
    const onError = (err) => {
      child.stdout.off("data", onData);
      child.off("exit", onExit);
      reject(err);
    };
    child.stdout.on("data", onData);
    child.once("exit", onExit);
    child.once("error", onError);
  });
  return {
    child,
    closed,
    stop: () => stopChild(child, closed),
  };
}

function spawnAsync(command, args, options = {}) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { stdio: "pipe", ...options });
    let stdout = "";
    let stderr = "";
    child.stdout?.on("data", (chunk) => {
      stdout += chunk;
    });
    child.stderr?.on("data", (chunk) => {
      stderr += chunk;
    });
    child.once("error", reject);
    child.once("close", (status, signal) => {
      resolve({ status, signal, stdout, stderr });
    });
  });
}

async function waitForCondition(check, { timeoutMs = 8000, intervalMs = 10, onPoll = null } = {}) {
  const deadline = Date.now() + timeoutMs;
  while (!check()) {
    onPoll?.();
    if (Date.now() >= deadline) return false;
    await pause(intervalMs);
  }
  return true;
}

const EYES_MODULE_URL = new URL("./eyes.mjs", import.meta.url).href;
const EYES_WORKER_URL = new URL(
  "data:text/javascript," +
    encodeURIComponent(
      `import path from "node:path";
       import { parentPort } from "node:worker_threads";
       import * as eyes from ${JSON.stringify(EYES_MODULE_URL)};
       parentPort.on("message", (msg) => {
         const started = Date.now();
         try {
           let value;
           if (msg.fn === "runFilm") {
             const opts = { ...msg.opts };
             if (opts.slotDir) {
               const dir = opts.slotDir;
               delete opts.slotDir;
               opts.slotLock = (i) => path.join(dir, \`slot-\${i}.lock\`);
             }
             if (opts.tableAfterFirstLine !== undefined) {
               let calls = 0;
               const line = opts.tableAfterFirstLine;
               delete opts.tableAfterFirstLine;
               opts.table = () => (++calls === 1 ? "" : line);
             }
             const res = eyes.runFilm(msg.cmd, msg.cmdArgs, msg.spawnOpts, opts);
             value = {
               status: res.status,
               signal: res.signal,
               stdout: res.stdout,
               stderr: res.stderr,
             };
           } else if (msg.fn === "waitForQueuedReadings") {
             value = eyes.waitForQueuedReadings(msg.lock, msg.opts);
           } else {
             throw new Error("unknown worker fn: " + msg.fn);
           }
           parentPort.postMessage({ id: msg.id, ok: true, value, elapsedMs: Date.now() - started });
         } catch (err) {
           parentPort.postMessage({
             id: msg.id,
             ok: false,
             message: err?.message ?? String(err),
             elapsedMs: Date.now() - started,
           });
         }
       });
       parentPort.postMessage({ ready: true });`,
    ),
);

async function createEyesWorker() {
  const worker = new Worker(EYES_WORKER_URL);
  const pending = new Map();
  let nextId = 1;
  await new Promise((resolve, reject) => {
    const onReady = (msg) => {
      if (msg?.ready) {
        worker.off("message", onReady);
        worker.off("error", onErr);
        resolve();
      }
    };
    const onErr = (err) => {
      worker.off("message", onReady);
      reject(err);
    };
    worker.on("message", onReady);
    worker.once("error", onErr);
  });
  worker.on("message", (msg) => {
    const entry = pending.get(msg.id);
    if (!entry) return;
    pending.delete(msg.id);
    entry.resolve(msg);
  });
  worker.on("error", (err) => {
    for (const entry of pending.values()) entry.reject(err);
    pending.clear();
  });
  return {
    call(payload) {
      const id = nextId++;
      return new Promise((resolve, reject) => {
        pending.set(id, { resolve, reject });
        worker.postMessage({ id, ...payload }, []);
      });
    },
    close: () => worker.terminate(),
  };
}

describe("lock and slot contention", { concurrency: true }, () => {
  test(
    "a film takes any free film slot, and waits while every slot is busy, on Linux and macOS",
    { skip: slotPlatforms.length === 0 },
    async () => {
      const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-film-slots-"));
      try {
        await Promise.all(
          slotPlatforms.map(async (platform) => {
            const pDir = path.join(dir, platform);
            mkdirSync(pDir, { recursive: true });
            const lock = path.join(pDir, "perf.lock");
            const slotLock = (i) => path.join(pDir, `slot-${i}.lock`);
            const worker = await createEyesWorker();
            let first = null;
            let second = null;
            try {
              first = await startLockHolder("--exclusive", slotLock(0), 10);
              let res = await worker.call({
                fn: "runFilm",
                cmd: "sh",
                cmdArgs: ["-c", "echo filmed"],
                spawnOpts: { encoding: "utf8" },
                opts: { lock, slots: 2, slotDir: pDir, pauseMs: 25, platform },
              });
              assert.equal(res.ok, true, res.message);
              assert.equal(res.value.stdout.trim(), "filmed", platform);
              assert.ok(res.elapsedMs < 1000, `${platform}: the film queued on a busy slot`);

              second = await startLockHolder("--exclusive", slotLock(1), 0.75);
              res = await worker.call({
                fn: "runFilm",
                cmd: "sh",
                cmdArgs: ["-c", "echo filmed"],
                spawnOpts: { encoding: "utf8" },
                opts: { lock, slots: 2, slotDir: pDir, pauseMs: 25, platform },
              });
              assert.equal(res.ok, true, res.message);
              assert.equal(res.value.status, 0, platform);
              assert.equal(res.value.stdout.trim(), "filmed", platform);
              assert.ok(res.elapsedMs >= 500, `${platform}: a film ran while every slot was busy`);
            } finally {
              await Promise.all([first?.stop(), second?.stop(), worker.close()]);
            }
          }),
        );
      } finally {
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
      const [busy, worker] = await Promise.all([
        startLockHolder("--exclusive", slotLock(0), 10),
        createEyesWorker(),
      ]);
      try {
        const timedOut = await worker.call({
          fn: "runFilm",
          cmd: "true",
          cmdArgs: [],
          spawnOpts: {},
          opts: { lock, slots: 1, slotDir: dir, waitS: 1, pauseMs: 25 },
        });
        assert.equal(timedOut.ok, false, "expected busy slots to throw");
        assert.match(timedOut.message, /film slots stayed busy/);
        assert.ok(timedOut.elapsedMs < 2500, "the film waited past its limit");

        const inside = await worker.call({
          fn: "runFilm",
          cmd: "true",
          cmdArgs: [],
          spawnOpts: {},
          opts: { lock: null, slots: 1, slotDir: dir, waitS: 1 },
        });
        assert.equal(inside.ok, true, inside.message);
        assert.equal(inside.value.status, 0);
        assert.ok(inside.elapsedMs < 500, "a film inside a reading waited for a slot");
      } finally {
        await Promise.all([busy.stop(), worker.close()]);
        rmSync(dir, { recursive: true, force: true });
      }
    },
  );

  test(
    "a film waits while a perf reading holds the lock, and gives up instead of hanging",
    { skip: process.platform !== "linux" || spawnSync("flock", ["--version"]).status !== 0 },
    async () => {
      const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-perf-lock-"));
      try {
        await Promise.all(
          ["linux", "darwin"].flatMap((platform) => [
            (async () => {
              const lock = path.join(dir, `${platform}-wait.lock`);
              const reading = await startLockHolder("--exclusive", lock, 0.8);
              try {
                const film = sharedLockCommand(process.execPath, ["-e", "0"], { lock, platform });
                const started = Date.now();
                const res = await spawnAsync(film.command, film.args);
                assert.equal(res.status, 0, platform);
                assert.ok(
                  Date.now() - started >= 500,
                  `${platform}: the film started during the reading`,
                );
              } finally {
                await reading.stop();
              }
            })(),
            (async () => {
              const lock = path.join(dir, `${platform}-timeout.lock`);
              const reading = await startLockHolder("--exclusive", lock, 10);
              try {
                // quirk: Perl alarm $w truncates < 1 to 0, so timeout assertions must keep waitS >= 1.
                const film = sharedLockCommand(process.execPath, ["-e", "0"], {
                  lock,
                  platform,
                  waitS: 1,
                });
                const started = Date.now();
                const res = await spawnAsync(film.command, film.args);
                assert.notEqual(res.status, 0, platform);
                assert.ok(
                  Date.now() - started < 2500,
                  `${platform}: the film waited past its limit`,
                );
              } finally {
                await reading.stop();
              }
            })(),
          ]),
        );
      } finally {
        rmSync(dir, { recursive: true, force: true });
      }
    },
  );

  test(
    "a film retrying busy slots keeps its arrival snapshot and is not starved by newer queued readings",
    { skip: process.platform !== "linux" || spawnSync("flock", ["--version"]).status !== 0 },
    async () => {
      const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-slot-starve-"));
      let busy = null;
      const worker = await createEyesWorker();
      try {
        const lock = path.join(dir, "perf.lock");
        const slot0 = path.join(dir, "slot-0.lock");
        writeFileSync(lock, "");
        const key = lockTableKey(statSync(lock));
        busy = await startLockHolder("--exclusive", slot0, 0.3);
        const res = await worker.call({
          fn: "runFilm",
          cmd: process.execPath,
          cmdArgs: ["-e", "process.exit(0)"],
          spawnOpts: {},
          opts: {
            lock,
            slots: 1,
            slotDir: dir,
            waitS: 2,
            pauseMs: 25,
            tableAfterFirstLine: `1: -> FLOCK  ADVISORY  WRITE 999 ${key} 0 EOF`,
          },
        });
        await busy.closed;
        assert.equal(res.ok, true, res.message);
        assert.equal(res.value.status, 0);
        assert.ok(res.elapsedMs < 1500, "newly arrived writer starved slot-retry film");
      } finally {
        await Promise.all([busy?.stop(), worker.close()]);
        rmSync(dir, { recursive: true, force: true });
      }
    },
  );

  test(
    "a film holds back while a reading waits, though Linux would let it share the lock",
    { skip: process.platform !== "linux" || spawnSync("flock", ["--version"]).status !== 0 },
    async () => {
      const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-perf-queue-"));
      const stamp = (name) => `date +%s%3N > ${path.join(dir, name)}`;
      const read = (name) => Number(readFileSync(path.join(dir, name), "utf8"));
      const hasQueuedWriter = (lockPath) =>
        queuedReadings(readFileSync("/proc/locks", "utf8"), statSync(lockPath)).size > 0;
      try {
        await Promise.all([
          (async () => {
            const lock = path.join(dir, "perf-order.lock");
            const [film, worker] = await Promise.all([
              startLockHolder("--shared", lock, 10),
              createEyesWorker(),
            ]);
            let reading = null;
            let readingClosed = Promise.resolve();
            let releaseTimer = null;
            try {
              reading = spawn(
                "flock",
                [
                  "--exclusive",
                  lock,
                  "sh",
                  "-c",
                  `${stamp("reading-start")}; sleep 0.3; ${stamp("reading-end")}`,
                ],
                { detached: true, stdio: "ignore" },
              );
              readingClosed = new Promise((resolve) => {
                reading.once("close", resolve);
                reading.once("error", resolve);
              });
              await waitForCondition(() => hasQueuedWriter(lock), { timeoutMs: 500 });
              const waitPromise = worker.call({
                fn: "waitForQueuedReadings",
                lock,
                opts: { pauseMs: 25 },
              });
              const releaseDone = new Promise((resolve) => {
                releaseTimer = setTimeout(() => {
                  film.stop().then(resolve, resolve);
                }, 250);
              });
              const waited = await waitPromise;
              assert.equal(waited.ok, true, waited.message);
              const next = sharedLockCommand("sh", ["-c", stamp("next-film")], {
                lock,
                waitS: waited.value,
              });
              const nextRes = await spawnAsync(next.command, next.args);
              assert.equal(nextRes.status, 0);
              await Promise.all([releaseDone, readingClosed]);
              assert.ok(
                read("next-film") >= read("reading-end"),
                "the next film started before the queued reading finished",
              );
            } finally {
              if (releaseTimer !== null) clearTimeout(releaseTimer);
              await Promise.all([
                film.stop(),
                reading ? stopChild(reading, readingClosed) : Promise.resolve(),
                worker.close(),
              ]);
            }
          })(),
          (async () => {
            const lock = path.join(dir, "perf-timeout.lock");
            const [longFilm, worker] = await Promise.all([
              startLockHolder("--shared", lock, 10),
              createEyesWorker(),
            ]);
            const stuck = spawn("flock", ["--exclusive", lock, "true"], {
              detached: true,
              stdio: "ignore",
            });
            const stuckClosed = new Promise((resolve) => {
              stuck.once("close", resolve);
              stuck.once("error", resolve);
            });
            try {
              await waitForCondition(() => hasQueuedWriter(lock), { timeoutMs: 500 });
              const timedOut = await worker.call({
                fn: "waitForQueuedReadings",
                lock,
                opts: { waitS: 1, pauseMs: 25 },
              });
              assert.equal(timedOut.ok, false, "expected waitForQueuedReadings to time out");
              assert.match(timedOut.message, /stayed queued/);
              assert.ok(timedOut.elapsedMs < 2500, "the film waited past its limit");
            } finally {
              await Promise.all([longFilm.stop(), stopChild(stuck, stuckClosed), worker.close()]);
            }
          })(),
        ]);
      } finally {
        rmSync(dir, { recursive: true, force: true });
      }
    },
  );

  test(
    "contending films acquire busy slots in FIFO arrival order instead of starving in a random poll lottery",
    { skip: !slotPlatforms.includes("linux") },
    async () => {
      const dir = mkdtempSync(path.join(os.tmpdir(), "eyes-fifo-live-"));
      const lock = path.join(dir, "perf.lock");
      const slot0 = path.join(dir, "slot-0.lock");
      const q = path.join(dir, "q");
      const log = path.join(dir, "order.txt");
      const blocker = await startLockHolder("--exclusive", slot0, 10);
      const children = [];
      const ticketCount = () => {
        if (!existsSync(q)) return 0;
        return readdirSync(q).filter((f) => f.endsWith(".ticket")).length;
      };
      const spawnWorker = (label) => {
        const child = spawn(
          process.execPath,
          [
            "--input-type=module",
            "-e",
            `import { runFilm } from ${JSON.stringify(path.resolve("scripts/gauntlet/eyes.mjs"))};
             const res = runFilm("sh", ["-c", ${JSON.stringify(`echo ${label} >> ${log}; sleep 0.15`)}], {}, {
               lock: ${JSON.stringify(lock)},
               slots: 1,
               slotLock: () => ${JSON.stringify(slot0)},
               queueDir: ${JSON.stringify(q)},
               pauseMs: 25,
               waitS: 10,
             });
             process.exit(res.status ?? 1);`,
          ],
          { detached: true, stdio: "inherit" },
        );
        const closed = new Promise((resolve) => {
          child.once("close", resolve);
          child.once("error", resolve);
        });
        let exitCode = null;
        const done = new Promise((resolve, reject) => {
          child.once("exit", (code) => {
            exitCode = code ?? 1;
            if (code === 0) resolve();
            else reject(new Error(`${label}:${code}`));
          });
          child.once("error", reject);
        });
        children.push({ child, closed });
        return { done, getExitCode: () => exitCode };
      };
      try {
        const workers = [];
        for (const [index, label] of ["A", "B", "C"].entries()) {
          const w = spawnWorker(label);
          workers.push(w.done);
          const queued = await waitForCondition(() => ticketCount() >= index + 1, {
            timeoutMs: 8000,
            intervalMs: 10,
            onPoll: () => {
              const code = w.getExitCode();
              if (code !== null) throw new Error(`worker ${label} exited early: ${code}`);
            },
          });
          assert.ok(queued, `worker ${label} did not queue its ticket in time`);
          if (index < 2) await pause(15);
        }
        await blocker.stop();
        await Promise.all(workers);
        const order = readFileSync(log, "utf8").trim().split("\n");
        assert.deepEqual(order, ["A", "B", "C"], `expected strict FIFO order, got ${order}`);
      } finally {
        await Promise.all([
          blocker.stop(),
          ...children.map(({ child, closed }) => stopChild(child, closed)),
        ]);
        rmSync(dir, { recursive: true, force: true });
      }
    },
  );
});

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
