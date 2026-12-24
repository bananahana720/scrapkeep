import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";

export const OWNED_MARK = ".made-by-this-run";
export const KEPT_MARK = ".keep-state";
export const KEEP_SWITCH = "--keep-state";
export const keepAsked = (argv = process.argv) => argv.includes(KEEP_SWITCH);

export const hasTrouble = (text) => /SCRIPT ERROR|SHADER ERROR/.test(text);

// quirk: the marks live in the folder because one command can start a run and another end it.
export function claimState(dir, { keep = keepAsked(), borrowed = false } = {}) {
  const fresh = !existsSync(dir);
  mkdirSync(dir, { recursive: true });
  rmSync(path.join(dir, OWNED_MARK), { force: true });
  if (keep) writeFileSync(path.join(dir, KEPT_MARK), "");
  else if (fresh && !borrowed) writeFileSync(path.join(dir, OWNED_MARK), "");
}

export function settleState(dir, { ok = true, keep = keepAsked(), logs = [], text = "" } = {}) {
  if (keep) {
    if (existsSync(dir)) writeFileSync(path.join(dir, KEPT_MARK), "");
    return false;
  }
  if (!ok || !existsSync(path.join(dir, OWNED_MARK))) return false;
  const clean = (log) => existsSync(log) && !hasTrouble(readFileSync(log, "utf8"));
  if (hasTrouble(text) || !logs.every(clean)) return false;
  // quirk: rmSync removes the shader_cache link itself, never the shared store behind it.
  rmSync(dir, { recursive: true, force: true });
  return true;
}
