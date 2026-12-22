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
import { queueTicket } from "./queue.mjs";

const QUEUE = pathToFileURL(path.join(import.meta.dirname, "queue.mjs")).href;
const JOB = { cores: 3, kind: "import", label: "import" };

async function fakeHome(run, { kinds = true } = {}) {
  const home = mkdtempSync(path.join(os.tmpdir(), "queue-"));
  const cpuq = path.join(home, ".local", "bin", "cpuq");
  mkdirSync(path.dirname(cpuq), { recursive: true });
  writeFileSync(
    cpuq,
    `#!/usr/bin/env bash
# ${kinds ? "--kind) " : ""}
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

test("a script starts itself again through the queue and keeps its arguments and exit code", async () => {
  await fakeHome((home) => {
    const file = script(
      home,
      `await enterQueue({ cores: 2, kind: "headless", label: "t" });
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
await enterQueue({ cores: 2, kind: "headless", label: "t" });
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
