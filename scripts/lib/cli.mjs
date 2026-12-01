import { randomUUID } from "node:crypto";
import { mkdirSync, realpathSync, renameSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");

export function isMain(metaUrl, argv1 = process.argv[1]) {
  if (!metaUrl || !argv1) return false;
  const selfPath = fileURLToPath(metaUrl);
  try {
    return realpathSync(selfPath) === realpathSync(argv1);
  } catch {
    return path.resolve(selfPath) === path.resolve(argv1);
  }
}

export function parseCliArgs(
  argv,
  {
    flags = [],
    values = [],
    multi = [],
    allowPositionals = false,
    stopOnDoubleDash = false,
    allowDashValue = false,
  } = {},
) {
  const flagSet = new Set(flags);
  const valueSet = new Set(values);
  const multiSet = new Set(multi);
  const parsed = {};
  for (const name of flagSet) parsed[name] = false;
  for (const name of multiSet) parsed[name] = [];
  const positionals = [];
  const rest = [];

  for (let i = 0; i < argv.length; i++) {
    const token = argv[i];
    if (stopOnDoubleDash && token === "--") {
      rest.push(...argv.slice(i + 1));
      break;
    }
    if (!token.startsWith("--") || token === "--") {
      if (!allowPositionals) throw new Error(`unexpected argument: ${token}`);
      positionals.push(token);
      continue;
    }
    const eqAt = token.indexOf("=");
    const hasInline = eqAt >= 0;
    const name = (hasInline ? token.slice(2, eqAt) : token.slice(2)).trim();
    const inlineValue = hasInline ? token.slice(eqAt + 1) : undefined;

    if (flagSet.has(name)) {
      if (hasInline) throw new Error(`--${name} does not take a value`);
      parsed[name] = true;
      continue;
    }
    if (valueSet.has(name) || multiSet.has(name)) {
      let val = inlineValue;
      if (!hasInline) {
        const next = argv[i + 1];
        if (next === undefined || next === "" || (!allowDashValue && next.startsWith("-"))) {
          throw new Error(`--${name} requires a value`);
        }
        val = argv[++i];
      } else if (val === "") {
        throw new Error(`--${name} requires a value`);
      }
      if (multiSet.has(name)) parsed[name].push(val);
      else parsed[name] = val;
      continue;
    }
    throw new Error(`unknown argument: ${token}`);
  }

  return { values: parsed, positionals, rest };
}

export function parseKeyValueFlags(argv, { booleanFlags = [], multiFlags = [] } = {}) {
  const boolSet = new Set(booleanFlags);
  const multiSet = new Set(multiFlags);
  const out = {};
  for (const key of multiSet) out[key] = [];

  for (let i = 0; i < argv.length; i++) {
    const raw = argv[i];
    if (!raw.startsWith("--") || raw === "--") {
      throw new Error(`unexpected argument: ${raw}`);
    }
    const eqAt = raw.indexOf("=");
    if (eqAt >= 0) {
      const key = raw.slice(2, eqAt);
      const val = raw.slice(eqAt + 1);
      if (!key || val === "") throw new Error(`invalid argument: ${raw}`);
      if (multiSet.has(key)) out[key].push(val);
      else out[key] = val;
      continue;
    }
    const key = raw.slice(2);
    if (boolSet.has(key)) {
      out[key] = true;
      continue;
    }
    const next = argv[i + 1];
    if (next === undefined || next === "" || next.startsWith("--")) {
      throw new Error(`--${key} requires a value`);
    }
    i += 1;
    if (multiSet.has(key)) out[key].push(next);
    else out[key] = next;
  }
  return out;
}

export function formatJson(value) {
  return JSON.stringify(value, null, 2) + "\n";
}

export function writeJsonAtomic(filePath, value) {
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

export function writeReceiptOutput(receipt, outPath = null) {
  if (outPath) writeJsonAtomic(outPath, receipt);
  else process.stdout.write(formatJson(receipt));
  return receipt.pass ? 0 : 1;
}

export async function runPool(tasks, slots) {
  const results = new Array(tasks.length);
  let next = 0;
  await Promise.all(
    Array.from({ length: Math.min(slots, tasks.length) }, async () => {
      while (next < tasks.length) {
        const i = next++;
        results[i] = await tasks[i]();
      }
    }),
  );
  return results;
}
