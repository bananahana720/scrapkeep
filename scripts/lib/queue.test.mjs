import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { once } from "node:events";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { setTimeout as sleep } from "node:timers/promises";
import { pathToFileURL } from "node:url";
import { queueJob as consoleJob } from "../dev-console.mjs";
import { queueJob as playJob } from "../play.mjs";
import { outerLimit, queueTicket } from "./queue.mjs";

const QUEUE = pathToFileURL(path.join(import.meta.dirname, "queue.mjs")).href;
const JOB = { cores: 3, kind: "import", label: "import" };

async function fakeHome(run, { kinds = true, memory = false, limits = false } = {}) {
  const home = mkdtempSync(path.join(os.tmpdir(), "queue-"));
  const cpuq = path.join(home, ".local", "bin", "cpuq");
  mkdirSync(path.dirname(cpuq), { recursive: true });
  writeFileSync(
    cpuq,
    `#!/usr/bin/env bash
# ${kinds ? "--kind) " : ""}${memory ? "--gb) " : ""}${limits ? "--limit) " : ""}
echo "$*" > "$HOME/ticket"
while [ "$1" != "--" ]; do shift; done; shift
trap ': ' EXIT
CPUQ_HELD=1 "$@"
`,
  );
  chmodSync(cpuq, 0o755);
  try {
    return await run(home, cpuq);
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
}

const bare = (home) => {
  const env = { ...process.env, HOME: home };
  for (const key of ["CPUQ_HELD", "CI", "GITHUB_ACTIONS", "NODE_TEST_CONTEXT"]) delete env[key];
  return env;
};

function script(home, body) {
  const file = path.join(home, "job.mjs");
  writeFileSync(file, `import { enterQueue } from ${JSON.stringify(QUEUE)};\n${body}\n`);
  return file;
}

test("a job names its memory only to a queue that takes it", async () => {
  const asked = (home, job) => queueTicket(job, { env: {}, home, command: ["node"] }).args;
  const heavy = { ...JOB, gb: 8 };
  await fakeHome(
    (home) => {
      const args = asked(home, heavy);
      assert.equal(args[args.indexOf("--gb") + 1], "8");
      assert.ok(args.indexOf("--gb") < args.indexOf("--"));
      assert.ok(!asked(home, JOB).includes("--gb"));
    },
    { memory: true },
  );
  await fakeHome((home) => assert.ok(!asked(home, heavy).includes("--gb")));
});

test("a run takes a ticket only where there is a queue and no place is held yet", async () => {
  await fakeHome((home, cpuq) => {
    const root = "/w/t3-abcdef12-long-name";
    const command = ["node", "x.mjs"];
    const ticket = queueTicket(JOB, { env: {}, home, root, command });
    assert.equal(ticket.program, cpuq);
    assert.deepEqual(ticket.args, [
      ...["--cores", "3", "--name", "import-t3-abcdef12", "--kind", "import"],
      ...["--", "node", "x.mjs"],
    ]);
    for (const key of ["CPUQ_HELD", "CI", "GITHUB_ACTIONS", "NODE_TEST_CONTEXT"]) {
      assert.equal(queueTicket(JOB, { env: { [key]: "1" }, home, command }), null, key);
    }
    assert.equal(queueTicket(JOB, { env: {}, home: path.join(home, "none"), command }), null);
    const trunk = queueTicket({ ...JOB, label: "trunk-x" }, { env: {}, home, command });
    assert.match(trunk.args[3], /^wt-trunk-/);
  });
});

test("an older queue that knows no kinds is not given one", async () => {
  await fakeHome(
    (home) => {
      const { args } = queueTicket(JOB, { env: {}, home, command: ["node"] });
      assert.ok(!args.includes("--kind"));
    },
    { kinds: false },
  );
});

test("a timing job asks to run alone, and an older queue gets it as a drawn job", async () => {
  const kind = (home) => {
    const { args } = queueTicket(
      { cores: 4, kind: "timing", label: "frametime" },
      { env: {}, home, command: ["node"] },
    );
    return args[args.indexOf("--kind") + 1];
  };
  await fakeHome((home) => assert.equal(kind(home), "timing"), { limits: true });
  await fakeHome((home) => assert.equal(kind(home), "drawn"));
});

test("a script starts itself again through the queue and keeps its arguments and exit code", async () => {
  await fakeHome((home) => {
    const file = script(
      home,
      `await enterQueue({ cores: 2, kind: "headless", label: "t" }, { limit: () => null });
console.log("held=" + process.env.CPUQ_HELD, process.argv.slice(2).join(","));
process.exit(7);`,
    );
    const ran = spawnSync(process.execPath, [file, "a b", "--c"], {
      env: bare(home),
      encoding: "utf8",
    });
    assert.equal(ran.status, 7, ran.stderr);
    assert.equal(ran.stdout, "held=1 a b,--c\n");
    assert.match(ran.stderr, /queue: this starts Godot/);
    assert.match(readFileSync(path.join(home, "ticket"), "utf8"), /^--cores 2 --name t-/);
  });
});

test("stopping the outer script stops the queued run, leaving nothing behind", async (t) => {
  if (process.platform !== "linux") return t.skip("the queue runs on Linux");
  await fakeHome(async (home) => {
    const pidFile = path.join(home, "inner.pid");
    const file = script(
      home,
      `import { writeFileSync } from "node:fs";
await enterQueue({ cores: 2, kind: "headless", label: "t" }, { limit: () => null });
writeFileSync(${JSON.stringify(pidFile)}, String(process.pid));
setTimeout(() => {}, 30000);`,
    );
    const outer = spawn(process.execPath, [file], { env: bare(home), stdio: "ignore" });
    let inner = 0;
    try {
      for (let i = 0; i < 200 && !existsSync(pidFile); i++) await sleep(50);
      inner = Number(readFileSync(pidFile, "utf8"));
      outer.kill("SIGTERM");
      const stopped = await Promise.race([
        once(outer, "exit").then(() => true),
        sleep(5000, false, { ref: false }),
      ]);
      assert.ok(stopped, "the outer script ignored the signal");
      await sleep(200);
      assert.throws(() => process.kill(inner, 0), /ESRCH/, "the queued run lives on");
    } finally {
      outer.kill("SIGKILL");
      try {
        if (inner) process.kill(inner, "SIGKILL");
      } catch {}
    }
  });
});

test("only the commands that start a game ask for a place", () => {
  assert.equal(consoleJob(["send", "wait 1"]), null);
  assert.equal(consoleJob(["stop"]), null);
  assert.equal(consoleJob(["status"]), null);
  assert.equal(consoleJob(["visual-qa-pack", "a.png"]), null);
  assert.equal(consoleJob(["run", "quit"]).cores, 2);
  assert.equal(consoleJob(["serve", "--drawn"]).cores, 4);
  assert.equal(consoleJob(["recipe", "combat-visual-check"]).kind, "drawn");
  assert.equal(playJob(["test"]).cores, 4);
  assert.equal(playJob(["shot", "core-loop"]).kind, "drawn");
  assert.equal(playJob(["play", "core-loop"]), null);
  assert.equal(playJob(["core-loop"]), null);
  assert.equal(playJob([]), null);
});

test("the shortest timeout above the caller is found, in seconds", () => {
  const proc = {
    "/proc/30/cmdline": "node\0x.mjs\0",
    "/proc/30/stat": "30 (node) S 20 1",
    "/proc/20/cmdline": "/usr/bin/timeout\0-k\x005\x0010m\0npm\0",
    "/proc/20/stat": "20 (a ) b) S 10 1",
    "/proc/10/cmdline": "timeout\x003h\0sh\0",
    "/proc/10/stat": "10 (timeout) S 1 1",
  };
  assert.equal(
    outerLimit(30, (file) => proc[file]),
    600,
  );
  assert.equal(
    outerLimit(10, (file) => proc[file]),
    10800,
  );
  assert.equal(
    outerLimit(40, () => {
      throw new Error("no /proc");
    }),
    null,
  );
});

const enters = (options = "") =>
  `await enterQueue({ cores: 2, kind: "headless", label: "t" }${options});\nconsole.log("RAN");`;

test("a job the queue never starts says so and exits 75", async () => {
  await fakeHome((home, cpuq) => {
    writeFileSync(cpuq, "#!/usr/bin/env bash\n# --kind) \nexit 0\n");
    const run = spawnSync(process.execPath, [script(home, enters(", { limit: () => null }"))], {
      env: bare(home),
      encoding: "utf8",
    });
    assert.equal(run.status, 75, run.stderr);
    assert.match(run.stderr, /never started, so there is no result/);
    assert.doesNotMatch(run.stdout, /RAN/);
  });
});

test("a call cut off under two hours is refused at the start line", async (context) => {
  if (process.platform !== "linux") return context.skip("needs /proc and timeout");
  if (outerLimit(process.pid) !== null) return context.skip("this test run is under a timeout");
  await fakeHome((home) => {
    const run = (limit) =>
      spawnSync("timeout", [limit, process.execPath, script(home, enters())], {
        env: bare(home),
        encoding: "utf8",
      });
    const short = run("600");
    assert.equal(short.status, 75, short.stderr);
    assert.match(short.stderr, /Nothing was started/);
    const long = run("2h");
    assert.equal(long.status, 0, long.stderr);
    assert.match(long.stdout, /RAN/);
  });
});
