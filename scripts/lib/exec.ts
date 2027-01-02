import { spawnSync } from "node:child_process";

export type ProcessResult =
  | {
      readonly ok: true;
      readonly stdout: string;
      readonly stderr: string;
      readonly durationMs: number;
    }
  | {
      readonly ok: false;
      readonly kind: "exit";
      readonly code: number;
      readonly stdout: string;
      readonly stderr: string;
      readonly durationMs: number;
    }
  | {
      readonly ok: false;
      readonly kind: "signal";
      readonly signal: NodeJS.Signals;
      readonly stdout: string;
      readonly stderr: string;
      readonly durationMs: number;
    }
  | {
      readonly ok: false;
      readonly kind: "timeout";
      readonly timeoutMs: number;
      readonly stdout: string;
      readonly stderr: string;
      readonly durationMs: number;
    }
  | {
      readonly ok: false;
      readonly kind: "spawn_error";
      readonly message: string;
      readonly durationMs: number;
    };

export interface ExecOptions {
  readonly command: string;
  readonly args?: readonly string[];
  readonly cwd?: string;
  readonly env?: NodeJS.ProcessEnv;
  readonly input?: string;
  readonly timeoutMs?: number;
  readonly maxBufferBytes?: number;
}

export function assertNever(value: never): never {
  throw new Error(`Unhandled discriminated-union variant: ${JSON.stringify(value)}`);
}

export function formatProcessFailure(
  result: Exclude<ProcessResult, { readonly ok: true }>,
): string {
  switch (result.kind) {
    case "exit":
      return `exited ${result.code}: ${result.stderr.trim() || result.stdout.trim()}`;
    case "signal":
      return `killed by ${result.signal}`;
    case "timeout":
      return `timed out after ${result.timeoutMs}ms`;
    case "spawn_error":
      return `failed to start: ${result.message}`;
    default:
      return assertNever(result);
  }
}

function classifySpawnError(
  error: Error,
  timeoutMs: number | undefined,
  io: { readonly stdout: string; readonly stderr: string; readonly durationMs: number },
): ProcessResult {
  const code = "code" in error ? error.code : undefined;
  if (code === "ETIMEDOUT" && timeoutMs !== undefined) {
    return { ok: false, kind: "timeout", timeoutMs, ...io };
  }
  return { ok: false, kind: "spawn_error", message: error.message, durationMs: io.durationMs };
}

export function execSyncTyped(options: ExecOptions): ProcessResult {
  const started = performance.now();
  const raw = spawnSync(options.command, options.args ?? [], {
    cwd: options.cwd,
    env: options.env,
    input: options.input,
    timeout: options.timeoutMs,
    maxBuffer: options.maxBufferBytes ?? 32 * 1024 * 1024,
    encoding: "utf8",
  });
  const io = {
    stdout: raw.stdout ?? "",
    stderr: raw.stderr ?? "",
    durationMs: Math.max(0, performance.now() - started),
  };

  if (raw.error) return classifySpawnError(raw.error, options.timeoutMs, io);
  if (raw.signal !== null) return { ok: false, kind: "signal", signal: raw.signal, ...io };
  if (raw.status !== 0) return { ok: false, kind: "exit", code: raw.status ?? 1, ...io };
  return { ok: true, ...io };
}
