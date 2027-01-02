import { spawn, spawnSync } from "node:child_process";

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
  readonly killSignal?: NodeJS.Signals;
}

export type OutputAction = "kill" | "reset-timeout" | void;

export interface AsyncExecOptions extends ExecOptions {
  readonly onOutput?: (chunk: string, stream: "stdout" | "stderr") => OutputAction;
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
    killSignal: options.killSignal,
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

interface AsyncCloseContext {
  readonly timedOut: boolean;
  readonly timeoutMs: number | undefined;
  readonly code: number | null;
  readonly signal: NodeJS.Signals | null;
  readonly io: { readonly stdout: string; readonly stderr: string; readonly durationMs: number };
}

function classifyAsyncClose(ctx: AsyncCloseContext): ProcessResult {
  if (ctx.timedOut && ctx.timeoutMs !== undefined) {
    return { ok: false, kind: "timeout", timeoutMs: ctx.timeoutMs, ...ctx.io };
  }
  if (ctx.signal !== null) return { ok: false, kind: "signal", signal: ctx.signal, ...ctx.io };
  if (ctx.code !== 0) return { ok: false, kind: "exit", code: ctx.code ?? 1, ...ctx.io };
  return { ok: true, ...ctx.io };
}

interface OutputBuffer {
  chunks: Buffer[];
  bytes: number;
}

function appendBounded(buf: OutputBuffer, chunk: Buffer, limit: number): void {
  if (buf.bytes >= limit) return;
  const remaining = limit - buf.bytes;
  buf.chunks.push(chunk.length <= remaining ? chunk : chunk.subarray(0, remaining));
  buf.bytes += Math.min(chunk.length, remaining);
}

interface TimeoutHandle {
  readonly arm: () => void;
  readonly clear: () => void;
  readonly didTimeout: () => boolean;
}

function createChildTimeout(timeoutMs: number | undefined, onExpire: () => void): TimeoutHandle {
  let timedOut = false;
  let timer: ReturnType<typeof setTimeout> | undefined;
  const clear = (): void => {
    if (timer !== undefined) clearTimeout(timer);
    timer = undefined;
  };
  const arm = (): void => {
    clear();
    if (timeoutMs === undefined || timedOut) return;
    timer = setTimeout(() => {
      timedOut = true;
      onExpire();
    }, timeoutMs);
  };
  return { arm, clear, didTimeout: () => timedOut };
}

function makeIo(
  outBuf: OutputBuffer,
  errBuf: OutputBuffer,
  started: number,
): {
  readonly stdout: string;
  readonly stderr: string;
  readonly durationMs: number;
} {
  return {
    stdout: Buffer.concat(outBuf.chunks).toString("utf8"),
    stderr: Buffer.concat(errBuf.chunks).toString("utf8"),
    durationMs: Math.max(0, performance.now() - started),
  };
}

function pipeChildInput(
  stdin: { on(event: "error", cb: () => void): unknown; end(data: string): unknown } | null,
  input: string | undefined,
): void {
  if (input === undefined || !stdin) return;
  stdin.on("error", () => undefined);
  stdin.end(input);
}

export function execAsyncTyped(options: AsyncExecOptions): Promise<ProcessResult> {
  const started = performance.now();
  const maxBytes = options.maxBufferBytes ?? 32 * 1024 * 1024;
  const killSignal = options.killSignal ?? "SIGKILL";
  return new Promise((resolve) => {
    const child = spawn(options.command, options.args ?? [], {
      cwd: options.cwd,
      env: options.env,
      stdio: [options.input !== undefined ? "pipe" : "ignore", "pipe", "pipe"],
    });
    const outBuf: OutputBuffer = { chunks: [], bytes: 0 };
    const errBuf: OutputBuffer = { chunks: [], bytes: 0 };
    let settled = false;
    const timeout = createChildTimeout(options.timeoutMs, () => child.kill(killSignal));
    const finish = (result: ProcessResult): void => {
      if (settled) return;
      settled = true;
      timeout.clear();
      resolve(result);
    };
    const handleChunk = (buf: OutputBuffer, stream: "stdout" | "stderr", chunk: Buffer): void => {
      appendBounded(buf, chunk, maxBytes);
      const action = options.onOutput?.(chunk.toString("utf8"), stream);
      if (action === "kill") child.kill(killSignal);
      else if (action === "reset-timeout") timeout.arm();
    };
    timeout.arm();
    child.stdout?.on("data", (chunk: Buffer) => handleChunk(outBuf, "stdout", chunk));
    child.stderr?.on("data", (chunk: Buffer) => handleChunk(errBuf, "stderr", chunk));
    pipeChildInput(child.stdin, options.input);
    child.once("error", (err: Error) => {
      const durationMs = Math.max(0, performance.now() - started);
      finish({ ok: false, kind: "spawn_error", message: err.message, durationMs });
    });
    child.once("close", (code: number | null, signal: NodeJS.Signals | null) => {
      const io = makeIo(outBuf, errBuf, started);
      finish(
        classifyAsyncClose({
          timedOut: timeout.didTimeout(),
          timeoutMs: options.timeoutMs,
          code,
          signal,
          io,
        }),
      );
    });
  });
}
