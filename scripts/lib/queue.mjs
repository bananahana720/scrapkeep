import { spawn } from "node:child_process";
import { once } from "node:events";
import { accessSync, constants, readFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { REPO_ROOT } from "./cli.mjs";

export const CORES = Object.freeze({ import: 3, fast: 4, headless: 2, drawn: 4 });

export function queueProgram(env = process.env, home = os.homedir()) {
  const file = path.join(home, ".local", "bin", "cpuq");
  try {
    accessSync(file, constants.X_OK);
    return file;
  } catch {
    return null;
  }
}

function jobName(label, root) {
  const name = `${label}-${path.basename(root).slice(0, 11)}`.replace(/[^\w.-]+/g, "_");
  return name.startsWith("trunk-") ? `wt-${name}` : name;
}

export function queueTicket(
  { cores, kind, label },
  { env = process.env, home = os.homedir(), root = REPO_ROOT, command = process.argv } = {},
) {
  if (env.CPUQ_HELD || env.CI || env.GITHUB_ACTIONS || env.NODE_TEST_CONTEXT) return null;
  const program = queueProgram(env, home);
  if (!program) return null;
  const knowsKinds = readFileSync(program, "utf8").includes("--kind)");
  return {
    program,
    args: [
      ...["--cores", String(cores), "--name", jobName(label, root)],
      ...(knowsKinds ? ["--kind", kind] : []),
      "--",
      ...command,
    ],
  };
}

export function descendants(pid) {
  let children;
  try {
    children = readFileSync(`/proc/${pid}/task/${pid}/children`, "utf8").trim();
  } catch {
    return [];
  }
  return children
    .split(" ")
    .filter(Boolean)
    .flatMap((child) => [Number(child), ...descendants(child)]);
}

export async function enterQueue(job, options = {}) {
  const ticket = queueTicket(job, {
    command: [process.execPath, ...process.execArgv, ...process.argv.slice(1)],
    ...options,
  });
  if (!ticket) return;
  console.error(
    `queue: this starts Godot, so it takes its turn (${job.cores} places). ${ticket.program} --list shows who is ahead.`,
  );
  const child = spawn(ticket.program, ticket.args, { stdio: "inherit" });
  const handlers = ["SIGINT", "SIGTERM", "SIGHUP"].map((signal) => {
    const handler = () => {
      if (signal === "SIGINT" && process.stdin.isTTY) return;
      for (const pid of [...descendants(child.pid).reverse(), child.pid]) {
        try {
          process.kill(pid, signal);
        } catch {}
      }
    };
    process.on(signal, handler);
    return [signal, handler];
  });
  const [code, signal] = await once(child, "exit");
  for (const [name, handler] of handlers) process.off(name, handler);
  if (signal) {
    process.kill(process.pid, signal);
    await new Promise((resolve) => setTimeout(resolve, 1000));
  }
  process.exit(code ?? 1);
}
