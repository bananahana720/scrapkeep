import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";

export const OWNED_MARK = ".made-by-this-run";
export const KEPT_MARK = ".keep-state";
export const KEEP_SWITCH = "--keep-state";

export interface ClaimStateOptions {
  readonly keep?: boolean;
  readonly borrowed?: boolean;
}

export interface SettleStateOptions {
  readonly ok?: boolean;
  readonly keep?: boolean;
  readonly logs?: readonly string[];
  readonly text?: string;
}

export function keepAsked(argv: readonly string[] = process.argv): boolean {
  return argv.includes(KEEP_SWITCH);
}

export function hasTrouble(text: string): boolean {
  return /SCRIPT ERROR|SHADER ERROR/.test(text);
}

function isCleanLog(logPath: string): boolean {
  return existsSync(logPath) && !hasTrouble(readFileSync(logPath, "utf8"));
}

// quirk: the marks live in the folder because one command can start a run and another end it.
export function claimState(dir: string, options: ClaimStateOptions = {}): void {
  const keep = options.keep ?? keepAsked();
  const borrowed = options.borrowed ?? false;
  const fresh = !existsSync(dir);
  mkdirSync(dir, { recursive: true });
  rmSync(path.join(dir, OWNED_MARK), { force: true });
  if (keep) writeFileSync(path.join(dir, KEPT_MARK), "");
  else if (fresh && !borrowed) writeFileSync(path.join(dir, OWNED_MARK), "");
}

function shouldRemoveState(dir: string, options: SettleStateOptions): boolean {
  if (!(options.ok ?? true)) return false;
  if (!existsSync(path.join(dir, OWNED_MARK))) return false;
  if (hasTrouble(options.text ?? "")) return false;
  return (options.logs ?? []).every(isCleanLog);
}

export function settleState(dir: string, options: SettleStateOptions = {}): boolean {
  if (options.keep ?? keepAsked()) {
    if (existsSync(dir)) writeFileSync(path.join(dir, KEPT_MARK), "");
    return false;
  }
  if (!shouldRemoveState(dir, options)) return false;
  // quirk: rmSync removes the shader_cache link itself, never the shared store behind it.
  rmSync(dir, { recursive: true, force: true });
  return true;
}
