#!/usr/bin/env node

import { spawn } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { execSyncTyped, formatProcessFailure } from "./lib/exec.ts";
import { walkFiles } from "./lib/fs-walk.mjs";
import { gitLines } from "./lib/git.mjs";

export const RUFF_P1_P5_RULES = "E9,F601,F631,F632,F701,F702,F706,F821,F822,F823";

const SKIP_DIRS = new Set([
  ".git",
  "node_modules",
  "__pycache__",
  ".venv",
  "venv",
  ".godot",
  "dist",
]);
const RUFF_MAX_BUFFER = 32 * 1024 * 1024;
const P1_CODES = new Set(["invalid-syntax", "F701", "F702", "F706"]);
const P2_CODES = new Set(["F821", "F822", "F823"]);
const PARITY_FLAGS = [
  "check",
  "--no-cache",
  "--isolated",
  "--quiet",
  "--select",
  RUFF_P1_P5_RULES,
  "--exclude",
  "artifacts/local",
  "--output-format",
  "json",
] as const;

export interface PythonFinding {
  readonly rule: string;
  readonly file: string;
  readonly line: number;
  readonly message: string;
}

export interface PythonCheckResult {
  readonly checkedFiles: number;
  readonly findings: readonly PythonFinding[];
}

export interface PythonCheckOptions {
  readonly ruffBin?: string;
}

export interface PythonStrictOptions extends PythonCheckOptions {
  readonly root?: string;
  readonly configPath?: string;
}

export interface PythonBatchItem {
  readonly relPath: string;
  readonly source: string;
}

interface RuffDiagnostic {
  readonly code: string | null;
  readonly filename: string;
  readonly location: { readonly row: number };
  readonly message: string;
}

function isRuffDiagnostic(v: unknown): v is RuffDiagnostic {
  if (typeof v !== "object" || v === null) return false;
  const r = v as Record<string, unknown>;
  const loc = r.location as Record<string, unknown> | null | undefined;
  return (
    (r.code === null || typeof r.code === "string") &&
    typeof r.filename === "string" &&
    typeof r.message === "string" &&
    typeof loc === "object" &&
    loc !== null &&
    typeof loc.row === "number"
  );
}

function parseRuffJson(raw: string): readonly RuffDiagnostic[] {
  const trimmed = raw.trim();
  if (!trimmed) return [];
  const parsed: unknown = JSON.parse(trimmed);
  if (!Array.isArray(parsed) || !parsed.every(isRuffDiagnostic)) {
    throw new Error("check-python: unexpected ruff JSON output");
  }
  return parsed;
}

function mapRuffRule(code: string | null, strict: boolean): string {
  if (strict) return code ?? "E9";
  if (code === null || P1_CODES.has(code) || code.startsWith("E9")) return "P1";
  if (P2_CODES.has(code)) return "P2";
  if (code === "F601") return "P3";
  if (code === "F631") return "P4";
  if (code === "F632") return "P5";
  return code;
}

function compareFindings(a: PythonFinding, b: PythonFinding): number {
  return (
    a.file.localeCompare(b.file) ||
    a.line - b.line ||
    a.rule.localeCompare(b.rule) ||
    a.message.localeCompare(b.message)
  );
}

function toFinding(d: RuffDiagnostic, file: string, strict: boolean): PythonFinding {
  return { rule: mapRuffRule(d.code, strict), file, line: d.location.row, message: d.message };
}

function normalizeDiagnostics(
  diagnostics: readonly RuffDiagnostic[],
  baseDir: string,
  strict: boolean,
): readonly PythonFinding[] {
  return diagnostics
    .map((d) =>
      toFinding(
        d,
        path.relative(baseDir, d.filename).split(path.sep).join("/") || path.basename(d.filename),
        strict,
      ),
    )
    .toSorted(compareFindings);
}

function canonicalDir(dir: string): string {
  const resolved = path.resolve(dir);
  return existsSync(resolved) ? realpathSync(resolved) : resolved;
}

function countPythonFiles(root: string): number {
  return walkFiles(root, {
    extensions: new Set([".py"]),
    skipDir: (rel: string, name: string): boolean =>
      SKIP_DIRS.has(name) || rel === "artifacts/local",
  }).length;
}

function runRuffSync(
  args: readonly string[],
  opts: { readonly ruffBin?: string; readonly input?: string } = {},
): readonly RuffDiagnostic[] {
  const ran = execSyncTyped({
    command: opts.ruffBin ?? "ruff",
    args,
    ...(opts.input !== undefined ? { input: opts.input } : {}),
    maxBufferBytes: RUFF_MAX_BUFFER,
  });
  if (ran.ok || (ran.kind === "exit" && ran.code === 1)) return parseRuffJson(ran.stdout);
  throw new Error(`check-python failed: ${formatProcessFailure(ran)}`);
}

function runRuffAsync(
  args: readonly string[],
  ruffBin: string,
): Promise<readonly RuffDiagnostic[]> {
  return new Promise((resolve, reject) => {
    const child = spawn(ruffBin, [...args], { stdio: ["ignore", "pipe", "pipe"] });
    const stdout: Buffer[] = [];
    const stderr: Buffer[] = [];
    child.stdout.on("data", (chunk: Buffer) => stdout.push(chunk));
    child.stderr.on("data", (chunk: Buffer) => stderr.push(chunk));
    child.once("error", (err: Error) =>
      reject(new Error(`check-python failed to start ${ruffBin}: ${err.message}`)),
    );
    child.once("close", (code: number | null, signal: NodeJS.Signals | null) => {
      const outText = Buffer.concat(stdout).toString("utf8");
      const errText = Buffer.concat(stderr).toString("utf8");
      if (code !== 0 && code !== 1) {
        const why = signal ? `signal ${signal}` : `exit ${String(code)}`;
        reject(new Error(`check-python failed (${why}): ${(errText || outText).trim()}`));
        return;
      }
      try {
        resolve(parseRuffJson(outText));
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        reject(new Error(`check-python returned invalid JSON: ${msg}`));
      }
    });
  });
}

export function checkPython(
  root: string = REPO_ROOT,
  opts: PythonCheckOptions = {},
): PythonCheckResult {
  const baseDir = canonicalDir(root);
  const checkedFiles = countPythonFiles(baseDir);
  if (checkedFiles === 0) return { checkedFiles: 0, findings: [] };
  const diags = runRuffSync([...PARITY_FLAGS, baseDir], opts);
  return { checkedFiles, findings: normalizeDiagnostics(diags, baseDir, false) };
}

export async function checkPythonAsync(
  root: string = REPO_ROOT,
  opts: PythonCheckOptions = {},
): Promise<PythonCheckResult> {
  const baseDir = canonicalDir(root);
  const checkedFiles = countPythonFiles(baseDir);
  if (checkedFiles === 0) return { checkedFiles: 0, findings: [] };
  const diags = await runRuffAsync([...PARITY_FLAGS, baseDir], opts.ruffBin ?? "ruff");
  return { checkedFiles, findings: normalizeDiagnostics(diags, baseDir, false) };
}

export function checkPythonSource(
  source: string,
  relPath: string = "input.py",
  opts: PythonCheckOptions = {},
): readonly PythonFinding[] {
  const diags = runRuffSync([...PARITY_FLAGS, "--stdin-filename", relPath, "-"], {
    ...opts,
    input: source,
  });
  return diags.map((d) => toFinding(d, relPath, false)).toSorted(compareFindings);
}

export function checkPythonBatch(
  items: readonly PythonBatchItem[],
  opts: PythonCheckOptions = {},
): readonly (readonly PythonFinding[])[] {
  if (items.length === 0) return [];
  const tmp = mkdtempSync(path.join(os.tmpdir(), "check-python-batch-"));
  try {
    const tmpReal = realpathSync(tmp);
    items.forEach((item, idx) => {
      const slotDir = path.join(tmpReal, String(idx));
      mkdirSync(slotDir, { recursive: true });
      writeFileSync(
        path.join(slotDir, path.posix.basename(item.relPath || "input.py")),
        item.source,
      );
    });
    const buckets: PythonFinding[][] = items.map(() => []);
    for (const d of runRuffSync([...PARITY_FLAGS, tmpReal], opts)) {
      const idx = Number(path.relative(tmpReal, d.filename).split(path.sep)[0]);
      const bucket = buckets[idx];
      const item = items[idx];
      if (bucket && item) bucket.push(toFinding(d, item.relPath, false));
    }
    return buckets.map((b) => b.toSorted(compareFindings));
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
}

export function checkPythonStrict(
  files: readonly string[],
  opts: PythonStrictOptions = {},
): PythonCheckResult {
  const baseDir = canonicalDir(opts.root ?? REPO_ROOT);
  const configPath = opts.configPath ?? path.join(baseDir, "ruff.toml");
  const targets = files
    .filter((f) => f.endsWith(".py"))
    .map((f) => (path.isAbsolute(f) ? f : path.resolve(baseDir, f)))
    .filter((f) => existsSync(f));
  if (targets.length === 0) return { checkedFiles: 0, findings: [] };
  const args = [
    "check",
    "--no-cache",
    "--quiet",
    "--config",
    configPath,
    "--output-format",
    "json",
    "--",
    ...targets,
  ];
  return {
    checkedFiles: targets.length,
    findings: normalizeDiagnostics(runRuffSync(args, opts), baseDir, true),
  };
}

export function formatPythonFindings(findings: readonly PythonFinding[]): string {
  return findings.map((f) => `[${f.rule}] ${f.file}:${f.line} — ${f.message}`).join("\n");
}

function runCli(): void {
  const { values, positionals } = parseCliArgs(process.argv.slice(2), {
    flags: ["json", "strict"],
    values: ["root", "base"],
    allowPositionals: true,
  });
  const root = path.resolve(typeof values.root === "string" ? values.root : REPO_ROOT);
  const base = typeof values.base === "string" ? values.base : null;
  const targets = base
    ? gitLines(["diff", "--no-renames", "--name-only", "--diff-filter=ACM", `${base}...HEAD`], {
        cwd: root,
      })
    : positionals;
  const result = values.strict ? checkPythonStrict(targets, { root }) : checkPython(root);
  if (values.json) {
    console.log(JSON.stringify(result, null, 2));
    if (result.findings.length > 0) process.exitCode = 1;
    return;
  }
  if (result.findings.length > 0) {
    console.error(`check-python failed (${result.findings.length} finding(s)):`);
    console.error(formatPythonFindings(result.findings));
    process.exitCode = 1;
    return;
  }
  console.log(
    `Python checks passed: ${result.checkedFiles} .py files (${values.strict ? "ruff.toml" : "P1-P5"}).`,
  );
}

if (isMain(import.meta.url)) runCli();
