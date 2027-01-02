import { randomUUID } from "node:crypto";
import { mkdirSync, rmSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT } from "./cli.ts";
import {
  assertNever,
  execAsyncTyped,
  execSyncTyped,
  formatProcessFailure,
  type AsyncExecOptions,
  type ExecOptions,
  type OutputAction,
  type ProcessResult,
} from "./exec.ts";
import {
  godotStateEnv,
  requireGodotBinary,
  testGodot,
  type GodotStateEnvOptions,
} from "./godot-runtime.ts";
import { claimState, hasTrouble, keepAsked, settleState } from "./run-state.ts";

export { assertNever, formatProcessFailure };
export type { AsyncExecOptions, ExecOptions, OutputAction, ProcessResult };

export interface TestFailure {
  readonly line: string;
}

export type TestVerdict =
  | { readonly status: "pass"; readonly suite: string; readonly durationMs: number }
  | {
      readonly status: "fail";
      readonly suite: string;
      readonly failures: readonly TestFailure[];
      readonly durationMs: number;
    }
  | { readonly status: "script_error"; readonly suite: string; readonly lines: readonly string[] }
  | { readonly status: "timeout"; readonly suite: string; readonly limitMs: number };

export type CleanupPolicy = "always" | "on_clean";

export interface GodotRunOptions {
  readonly label: string;
  readonly repoRoot?: string;
  readonly godotBin?: string;
  readonly useTestEngine?: boolean;
  readonly baseEnv?: NodeJS.ProcessEnv;
  readonly linkTemplates?: boolean;
  readonly keep?: boolean;
  readonly cleanup?: CleanupPolicy;
  readonly stateDir?: string;
  readonly prepareEnv?: (
    stateDir: string,
    options?: GodotStateEnvOptions,
  ) => Record<string, string | undefined>;
}

export interface GodotInvokeOptions {
  readonly cwd?: string;
  readonly env?: NodeJS.ProcessEnv;
  readonly timeoutMs?: number;
  readonly maxBufferBytes?: number;
  readonly killSignal?: NodeJS.Signals;
  readonly onOutput?: (chunk: string, stream: "stdout" | "stderr") => OutputAction;
}

export type GodotSyncInvokeOptions = Omit<GodotInvokeOptions, "onOutput">;

export interface GodotRunContext {
  readonly godotBin: string;
  readonly stateDir: string;
  readonly env: NodeJS.ProcessEnv;
  readonly run: (args: readonly string[], opts?: GodotInvokeOptions) => Promise<ProcessResult>;
  readonly runSync: (args: readonly string[], opts?: GodotSyncInvokeOptions) => ProcessResult;
  readonly markFailed: (reason?: string) => void;
}

export interface ClassifyVerdictOptions {
  readonly allowedScriptErrors?: number;
  readonly extraErrorPattern?: RegExp;
}

interface SessionState {
  readonly stateDir: string;
  readonly keep: boolean;
  readonly cleanup: CleanupPolicy;
  ok: boolean;
  troubleText: string;
}

interface PreparedSession {
  readonly state: SessionState;
  readonly ctx: GodotRunContext;
}

const SCRIPT_ERROR_LINE_RE =
  /^\s*(?:SCRIPT ERROR|SHADER ERROR|USER SCRIPT ERROR|Parse Error|Compile Error):/;
const FAIL_LINE_RE = /-> FAIL\b/;
const APP_USERDATA_SEGMENT_RE = /(?:^|[\\/])app_userdata(?:$|[\\/])/i;

function sanitizeLabel(label: string): string {
  const clean = label.replace(/[^A-Za-z0-9._-]+/g, "-").replace(/^[.-]+|[.-]+$/g, "");
  if (clean.length === 0 || clean === "." || clean === "..") return "godot-run";
  return clean;
}

function assertSafeStateDir(dir: string): string {
  if (!path.isAbsolute(dir)) {
    throw new Error(`godot-runner: stateDir must be absolute; got ${dir}`);
  }
  const resolved = path.resolve(dir);
  if (APP_USERDATA_SEGMENT_RE.test(dir) || APP_USERDATA_SEGMENT_RE.test(resolved)) {
    throw new Error(`godot-runner: stateDir must not target app_userdata; got ${dir}`);
  }
  return dir;
}

function allocateStateDir(options: GodotRunOptions): string {
  if (options.stateDir) return assertSafeStateDir(options.stateDir);
  const root = path.resolve(options.repoRoot ?? REPO_ROOT);
  const localBase = path.join(root, "artifacts", "local");
  const parent = path.resolve(localBase, sanitizeLabel(options.label));
  if (!parent.startsWith(`${localBase}${path.sep}`)) {
    throw new Error(`godot-runner: stateDir parent escaped artifacts/local; got ${parent}`);
  }
  mkdirSync(parent, { recursive: true });
  return path.join(parent, `run-${process.pid}-${randomUUID().slice(0, 8)}`);
}

function resolveBinaryAndEnv(options: GodotRunOptions): {
  readonly binary: string;
  readonly extraEnv: Readonly<Record<string, string>>;
} {
  const baseEnv = options.baseEnv ?? process.env;
  const stock = options.godotBin ?? requireGodotBinary({ env: baseEnv });
  if (!options.useTestEngine) return { binary: stock, extraEnv: {} };
  const resolved = testGodot(stock, { env: baseEnv });
  return { binary: resolved.binary, extraEnv: resolved.env };
}

function recordOutcome(state: SessionState, result: ProcessResult): void {
  if (!result.ok) {
    state.ok = false;
    if (result.kind !== "spawn_error") {
      state.troubleText += `\n${result.stdout}\n${result.stderr}`;
    }
    return;
  }
  const combined = `${result.stdout}\n${result.stderr}`;
  if (hasTrouble(combined) || extractScriptErrorLines(combined).length > 0) {
    state.ok = false;
    state.troubleText += `\n${combined}`;
  }
}

function buildRunContext(
  state: SessionState,
  binary: string,
  env: NodeJS.ProcessEnv,
): GodotRunContext {
  const mergeEnv = (extra: NodeJS.ProcessEnv | undefined): NodeJS.ProcessEnv =>
    extra ? { ...env, ...extra } : env;
  return {
    godotBin: binary,
    stateDir: state.stateDir,
    env,
    run: async (args, opts = {}): Promise<ProcessResult> => {
      const result = await execAsyncTyped({
        command: binary,
        args,
        ...opts,
        env: mergeEnv(opts.env),
      });
      recordOutcome(state, result);
      return result;
    },
    runSync: (args, opts = {}): ProcessResult => {
      const result = execSyncTyped({ command: binary, args, ...opts, env: mergeEnv(opts.env) });
      recordOutcome(state, result);
      return result;
    },
    markFailed: (reason?: string): void => {
      state.ok = false;
      if (reason) state.troubleText += `\n${reason}`;
    },
  };
}

function prepareSession(options: GodotRunOptions): PreparedSession {
  const keep = options.keep ?? keepAsked();
  const cleanup = options.cleanup ?? "always";
  const baseEnv = options.baseEnv ?? process.env;
  const { binary, extraEnv } = resolveBinaryAndEnv(options);
  const stateDir = allocateStateDir(options);
  const prepareEnv = options.prepareEnv ?? godotStateEnv;
  const mergedBaseEnv: NodeJS.ProcessEnv = { ...baseEnv, ...extraEnv };
  claimState(stateDir, { keep });
  try {
    const env: NodeJS.ProcessEnv = prepareEnv(stateDir, {
      baseEnv: mergedBaseEnv,
      env: mergedBaseEnv,
      ...(options.linkTemplates !== undefined ? { linkTemplates: options.linkTemplates } : {}),
    });
    const state: SessionState = { stateDir, keep, cleanup, ok: true, troubleText: "" };
    return { state, ctx: buildRunContext(state, binary, env) };
  } catch (error) {
    settleState(stateDir, { ok: true, keep });
    throw error;
  }
}

function finalizeSession(state: SessionState): void {
  if (state.cleanup === "on_clean") {
    settleState(state.stateDir, {
      ok: state.ok,
      keep: state.keep,
      text: state.troubleText,
    });
    return;
  }
  if (!state.keep) rmSync(state.stateDir, { recursive: true, force: true });
}

export async function withGodotRun<T>(
  options: GodotRunOptions,
  fn: (ctx: GodotRunContext) => Promise<T> | T,
): Promise<T> {
  const { state, ctx } = prepareSession(options);
  try {
    return await fn(ctx);
  } catch (error) {
    state.ok = false;
    throw error;
  } finally {
    finalizeSession(state);
  }
}

export function withGodotRunSync<T>(options: GodotRunOptions, fn: (ctx: GodotRunContext) => T): T {
  const { state, ctx } = prepareSession(options);
  try {
    return fn(ctx);
  } catch (error) {
    state.ok = false;
    throw error;
  } finally {
    finalizeSession(state);
  }
}

export function extractScriptErrorLines(output: string, extraPattern?: RegExp): string[] {
  const lines: string[] = [];
  for (const raw of output.split(/\r?\n/)) {
    const trimmed = raw.trim();
    if (!trimmed) continue;
    if (SCRIPT_ERROR_LINE_RE.test(trimmed) || (extraPattern?.test(trimmed) ?? false)) {
      lines.push(trimmed);
    }
  }
  return lines;
}

export function classifyGodotVerdict(
  suite: string,
  result: ProcessResult,
  options: ClassifyVerdictOptions = {},
): TestVerdict {
  if (!result.ok && result.kind === "timeout") {
    return { status: "timeout", suite, limitMs: result.timeoutMs };
  }
  const combined =
    !result.ok && result.kind === "spawn_error" ? "" : `${result.stdout}\n${result.stderr}`;
  const scriptErrors = extractScriptErrorLines(combined, options.extraErrorPattern);
  if (scriptErrors.length > (options.allowedScriptErrors ?? 0)) {
    return { status: "script_error", suite, lines: scriptErrors };
  }
  const failLines: TestFailure[] = combined
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => FAIL_LINE_RE.test(line))
    .map((line) => ({ line }));
  if (!result.ok) {
    return {
      status: "fail",
      suite,
      failures: [{ line: formatProcessFailure(result) }, ...failLines],
      durationMs: result.durationMs,
    };
  }
  if (failLines.length > 0) {
    return { status: "fail", suite, failures: failLines, durationMs: result.durationMs };
  }
  return { status: "pass", suite, durationMs: result.durationMs };
}
