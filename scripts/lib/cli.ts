import { randomUUID } from "node:crypto";
import { mkdirSync, realpathSync, renameSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const REPO_ROOT: string = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  "..",
  "..",
);

export type CliFlagValue = string | boolean | string[];

export interface ParseCliArgsOptions {
  readonly flags?: readonly string[];
  readonly values?: readonly string[];
  readonly multi?: readonly string[];
  readonly allowPositionals?: boolean;
  readonly stopOnDoubleDash?: boolean;
  readonly allowDashValue?: boolean;
}

export interface ParsedCliArgs {
  readonly values: Record<string, CliFlagValue>;
  readonly positionals: string[];
  readonly rest: string[];
}

export interface ParseKeyValueOptions {
  readonly booleanFlags?: readonly string[];
  readonly multiFlags?: readonly string[];
}

interface LongToken {
  readonly name: string;
  readonly hasInline: boolean;
  readonly inlineValue: string | undefined;
}

interface ValueReadSpec {
  readonly name: string;
  readonly hasInline: boolean;
  readonly inlineValue: string | undefined;
  readonly allowDashValue: boolean;
}

export function isMain(
  metaUrl: string | undefined,
  argv1: string | undefined = process.argv[1],
): boolean {
  if (!metaUrl || !argv1) return false;
  const selfPath = fileURLToPath(metaUrl);
  try {
    return realpathSync(selfPath) === realpathSync(argv1);
  } catch {
    return path.resolve(selfPath) === path.resolve(argv1);
  }
}

function parseLongToken(token: string): LongToken {
  const eqAt = token.indexOf("=");
  const hasInline = eqAt >= 0;
  const name = (hasInline ? token.slice(2, eqAt) : token.slice(2)).trim();
  const inlineValue = hasInline ? token.slice(eqAt + 1) : undefined;
  return { name, hasInline, inlineValue };
}

function readNextValue(
  argv: readonly string[],
  index: number,
  spec: ValueReadSpec,
): { readonly value: string; readonly nextIndex: number } {
  if (spec.hasInline) {
    if (spec.inlineValue === undefined || spec.inlineValue === "") {
      throw new Error(`--${spec.name} requires a value`);
    }
    return { value: spec.inlineValue, nextIndex: index };
  }
  const next = argv[index + 1];
  if (next === undefined || next === "" || (!spec.allowDashValue && next.startsWith("-"))) {
    throw new Error(`--${spec.name} requires a value`);
  }
  return { value: next, nextIndex: index + 1 };
}

function storeCliValue(parsed: Record<string, CliFlagValue>, name: string, val: string): void {
  const existing = parsed[name];
  if (Array.isArray(existing)) {
    existing.push(val);
    return;
  }
  parsed[name] = val;
}

interface CliParseContext {
  readonly flagSet: ReadonlySet<string>;
  readonly valueSet: ReadonlySet<string>;
  readonly multiSet: ReadonlySet<string>;
  readonly allowPositionals: boolean;
  readonly allowDashValue: boolean;
  readonly parsed: Record<string, CliFlagValue>;
  readonly positionals: string[];
}

function stepCliToken(argv: readonly string[], index: number, ctx: CliParseContext): number {
  const token = argv[index] ?? "";
  if (!token.startsWith("--") || token === "--") {
    if (!ctx.allowPositionals) throw new Error(`unexpected argument: ${token}`);
    ctx.positionals.push(token);
    return index;
  }
  const { name, hasInline, inlineValue } = parseLongToken(token);
  if (ctx.flagSet.has(name)) {
    if (hasInline) throw new Error(`--${name} does not take a value`);
    ctx.parsed[name] = true;
    return index;
  }
  if (!ctx.valueSet.has(name) && !ctx.multiSet.has(name)) {
    throw new Error(`unknown argument: ${token}`);
  }
  const { value, nextIndex } = readNextValue(argv, index, {
    name,
    hasInline,
    inlineValue,
    allowDashValue: ctx.allowDashValue,
  });
  storeCliValue(ctx.parsed, name, value);
  return nextIndex;
}

function initCliContext(options: ParseCliArgsOptions): CliParseContext {
  const flagSet = new Set(options.flags ?? []);
  const valueSet = new Set(options.values ?? []);
  const multiSet = new Set(options.multi ?? []);
  const parsed: Record<string, CliFlagValue> = {};
  for (const name of flagSet) parsed[name] = false;
  for (const name of multiSet) parsed[name] = [];
  return {
    flagSet,
    valueSet,
    multiSet,
    allowPositionals: Boolean(options.allowPositionals),
    allowDashValue: Boolean(options.allowDashValue),
    parsed,
    positionals: [],
  };
}

export function parseCliArgs(
  argv: readonly string[],
  options: ParseCliArgsOptions = {},
): ParsedCliArgs {
  const ctx = initCliContext(options);
  const rest: string[] = [];
  for (let i = 0; i < argv.length; i++) {
    if (options.stopOnDoubleDash && argv[i] === "--") {
      rest.push(...argv.slice(i + 1));
      break;
    }
    i = stepCliToken(argv, i, ctx);
  }
  return { values: ctx.parsed, positionals: ctx.positionals, rest };
}

interface KeyValueContext {
  readonly boolSet: ReadonlySet<string>;
  readonly out: Record<string, CliFlagValue>;
}

function readInlineKeyValue(raw: string, eqAt: number): readonly [string, string] {
  const key = raw.slice(2, eqAt);
  const val = raw.slice(eqAt + 1);
  if (!key || val === "") throw new Error(`invalid argument: ${raw}`);
  return [key, val];
}

function stepKeyValueToken(argv: readonly string[], index: number, ctx: KeyValueContext): number {
  const raw = argv[index] ?? "";
  if (!raw.startsWith("--") || raw === "--") throw new Error(`unexpected argument: ${raw}`);
  const eqAt = raw.indexOf("=");
  if (eqAt >= 0) {
    const [key, val] = readInlineKeyValue(raw, eqAt);
    storeCliValue(ctx.out, key, val);
    return index;
  }
  const key = raw.slice(2);
  if (ctx.boolSet.has(key)) {
    ctx.out[key] = true;
    return index;
  }
  const next = argv[index + 1];
  if (!next || next.startsWith("--")) throw new Error(`--${key} requires a value`);
  storeCliValue(ctx.out, key, next);
  return index + 1;
}

export function parseKeyValueFlags(
  argv: readonly string[],
  options: ParseKeyValueOptions = {},
): Record<string, CliFlagValue> {
  const boolSet = new Set(options.booleanFlags ?? []);
  const out: Record<string, CliFlagValue> = {};
  for (const key of options.multiFlags ?? []) out[key] = [];
  const ctx: KeyValueContext = { boolSet, out };
  for (let i = 0; i < argv.length; i++) i = stepKeyValueToken(argv, i, ctx);
  return out;
}

export function formatJson(value: unknown): string {
  return JSON.stringify(value, null, 2) + "\n";
}

export function writeJsonAtomic(filePath: string, value: unknown): void {
  const absPath = path.resolve(filePath);
  mkdirSync(path.dirname(absPath), { recursive: true });
  const tempPath = `${absPath}.${process.pid}.${randomUUID().slice(0, 8)}.tmp`;
  try {
    writeFileSync(tempPath, formatJson(value));
    renameSync(tempPath, absPath);
  } catch (error) {
    rmSync(tempPath, { force: true });
    throw error;
  }
}

export function writeReceiptOutput(
  receipt: { readonly pass?: boolean },
  outPath: string | null = null,
): 0 | 1 {
  if (outPath) writeJsonAtomic(outPath, receipt);
  else process.stdout.write(formatJson(receipt));
  return receipt.pass ? 0 : 1;
}

export async function runPool<T>(
  tasks: readonly (() => Promise<T>)[],
  slots: number,
): Promise<T[]> {
  const results = new Array<T>(tasks.length);
  let next = 0;
  const workerCount = Math.max(0, Math.min(slots, tasks.length));
  await Promise.all(
    Array.from({ length: workerCount }, async (): Promise<void> => {
      while (next < tasks.length) {
        const i = next++;
        const task = tasks[i];
        if (task) results[i] = await task();
      }
    }),
  );
  return results;
}
