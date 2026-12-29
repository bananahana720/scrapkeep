import { execFileSync, spawn } from "node:child_process";
import { once } from "node:events";
import { setTimeout as sleep } from "node:timers/promises";

// quirk: a separate process owns the module, so it still sees EOF when the recorder is killed. Stop the audio client before removing the sink.
export async function privateSink(env) {
  const name = "sk_cap_" + process.pid;
  let guard = null;
  const onSignal = () => {
    guard?.stdin.end();
  };
  process.once("SIGINT", onSignal);
  process.once("SIGTERM", onSignal);
  guard = spawn(process.execPath, [import.meta.filename, name], {
    env,
    detached: true,
    stdio: ["pipe", "pipe", "inherit"],
  });
  const closed = once(guard, "close");
  const loaded = await Promise.race([
    once(guard.stdout, "data").then(() => true),
    closed.then(() => false),
  ]);
  if (!loaded) {
    process.off("SIGINT", onSignal);
    process.off("SIGTERM", onSignal);
    throw new Error("Could not create private PulseAudio sink");
  }
  return {
    name,
    own(pid) {
      guard.stdin.write(String(pid) + "\n");
    },
    async close() {
      process.off("SIGINT", onSignal);
      process.off("SIGTERM", onSignal);
      guard.stdin.end();
      const [code] = await closed;
      if (code !== 0) throw new Error("Private sink cleanup failed");
    },
  };
}

if (import.meta.main) {
  const name = process.argv[2];
  const id = execFileSync(
    "pactl",
    [
      "load-module",
      "module-null-sink",
      "sink_name=" + name,
      "sink_properties=device.description=" + name,
    ],
    { encoding: "utf8" },
  ).trim();
  try {
    process.stdout.on("error", () => {});
    process.stdout.write("ready\n");
    let groups = "";
    for await (const chunk of process.stdin) groups += chunk;
    const pids = groups
      .trim()
      .split("\n")
      .map(Number)
      .filter((pid) => pid > 1);
    for (const signal of ["SIGTERM", "SIGKILL"]) {
      for (const pid of pids) {
        try {
          process.kill(-pid, signal);
        } catch (error) {
          if (error.code !== "ESRCH") throw error;
        }
      }
      if (signal === "SIGTERM" && pids.length) await sleep(700);
    }
  } finally {
    execFileSync("pactl", ["unload-module", id]);
  }
}
