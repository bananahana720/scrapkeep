import { spawn } from "node:child_process";
import { once } from "node:events";
import { accessSync, constants, existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { REPO_ROOT } from "./cli.mjs";

export const CORES = Object.freeze({ import: 3, fast: 4, headless: 2, drawn: 4, timing: 4 });
export const LEAST_LIMIT_S = 2 * 3600;
export const NEVER_STARTED = 75;
const UNITS = { "": 1, s: 1, m: 60, h: 3600, d: 86400 };

function duration(argv) {
  for (let i = 1; i < argv.length; i++) {
    if (["-k", "-s", "--kill-after", "--signal"].includes(argv[i])) i++;
    else if (!argv[i].startsWith("-")) {
      const [, count, unit] = /^([\d.]+)([smhd]?)$/.exec(argv[i]) ?? [];
      return Number(count) > 0 ? Number(count) * UNITS[unit] : null;
    }
  }
  return null;
}

// quirk: the shortest `timeout` among the processes this one runs under, in seconds.
export function outerLimit(pid = process.ppid, read = (file) => readFileSync(file, "utf8")) {
  let least = null;
  for (let at = pid; at > 1;) {
    let argv;
    let stat;
    try {
      argv = read(`/proc/${at}/cmdline`).split("\0");
      stat = read(`/proc/${at}/stat`);
    } catch {
      break;
    }
    const limit = path.basename(argv[0]) === "timeout" ? duration(argv) : null;
    if (limit !== null) least = Math.min(least ?? limit, limit);
    at = Number(stat.slice(stat.lastIndexOf(")") + 2).split(" ")[1]);
  }
  return least;
}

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
  { cores, gb = null, kind, label },
  { env = process.env, home = os.homedir(), root = REPO_ROOT, command = process.argv } = {},
) {
  if (env.CPUQ_HELD || env.CI || env.GITHUB_ACTIONS || env.NODE_TEST_CONTEXT) return null;
  const program = queueProgram(env, home);
  if (!program) return null;
  const text = readFileSync(program, "utf8");
  // quirk: only a queue with time limits can let a timing job run alone; an older one gets it as a drawn job.
  const known = kind === "timing" && !text.includes("--limit)") ? "drawn" : kind;
  return {
    program,
    args: [
      ...["--cores", String(cores), "--name", jobName(label, root)],
      ...(text.includes("--kind)") ? ["--kind", known] : []),
      ...(gb && text.includes("--gb") ? ["--gb", String(gb)] : []),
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

export async function enterQueue(job, { limit = outerLimit, ...options } = {}) {
  const command = [process.execPath, ...process.execArgv, ...process.argv.slice(1)];
  if (!queueTicket(job, { command, ...options })) return;
  const cut = limit();
  if (cut !== null && cut < LEAST_LIMIT_S) {
    console.error(
      `queue: a 'timeout' of ${cut} s cuts this call off, and its turn can be further away than that. Allow two hours (timeout 7200) or drop the timeout. Nothing was started.`,
    );
    process.exit(NEVER_STARTED);
  }
  const marks = mkdtempSync(path.join(os.tmpdir(), "queue-started-"));
  const started = path.join(marks, "started");
  const ticket = queueTicket(job, {
    command: ["sh", "-c", ': > "$0" && exec "$@"', started, ...command],
    ...options,
  });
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
  const ran = existsSync(started);
  rmSync(marks, { recursive: true, force: true });
  if (!ran) {
    console.error(
      "queue: this job never started, so there is no result. Start it again and allow two hours.",
    );
    process.exit(NEVER_STARTED);
  }
  if (signal) {
    process.kill(process.pid, signal);
    await new Promise((resolve) => setTimeout(resolve, 1000));
  }
  process.exit(code ?? 1);
}
