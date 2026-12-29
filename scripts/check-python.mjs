#!/usr/bin/env node

import { spawn, spawnSync } from "node:child_process";
import { readdirSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";

export const PYTHON_CHECKER_SCRIPT = path.join(REPO_ROOT, "scripts", "lib", "python-check.py");

const SKIP_DIRS = new Set([
  ".git",
  "node_modules",
  "__pycache__",
  ".venv",
  "venv",
  ".godot",
  "dist",
]);
const RUFF_SELECT = "E9,F601,F63,F7,F82";
const RUFF_EXCLUDE = [...SKIP_DIRS].join(",");

function countPyFiles(dir) {
  let count = 0;
  const entries = readdirSync(dir, { withFileTypes: true });
  for (const entry of entries) {
    if (entry.isDirectory()) {
      if (SKIP_DIRS.has(entry.name)) continue;
      count += countPyFiles(path.join(dir, entry.name));
    } else if (entry.isFile() && entry.name.endsWith(".py")) {
      count += 1;
    }
  }
  return count;
}

function mapRuffRule(code) {
  if (!code || code === "invalid-syntax" || code.startsWith("E9") || code.startsWith("F7")) {
    return "P1";
  }
  if (code.startsWith("F82")) return "P2";
  if (code === "F601") return "P3";
  if (code === "F632") return "P5";
  return "P4";
}

function parseRuffJson(rawJson, resolvedRoot) {
  const items = JSON.parse(rawJson || "[]");
  const findings = items.map((item) => ({
    rule: mapRuffRule(item.code),
    file: path.relative(resolvedRoot, item.filename).split(path.sep).join("/"),
    line: item.location?.row ?? 1,
    message: item.message ?? String(item.code ?? "python lint error"),
  }));
  findings.sort(
    (a, b) =>
      a.file.localeCompare(b.file) ||
      a.line - b.line ||
      a.rule.localeCompare(b.rule) ||
      a.message.localeCompare(b.message),
  );
  return { checkedFiles: countPyFiles(resolvedRoot), findings };
}

function ruffArgs(resolvedRoot) {
  return [
    "check",
    "--no-cache",
    "--isolated",
    "--select",
    RUFF_SELECT,
    "--exclude",
    RUFF_EXCLUDE,
    "--output-format",
    "json",
    resolvedRoot,
  ];
}

function tryRuffSync(resolvedRoot, ruffBin) {
  const ran = spawnSync(ruffBin, ruffArgs(resolvedRoot), {
    encoding: "utf8",
    maxBuffer: 32 * 1024 * 1024,
  });
  if (ran.error) {
    if (ran.error.code === "ENOENT") return null;
    throw new Error(`check-python failed to start ${ruffBin}: ${ran.error.message}`);
  }
  if (ran.status !== 0 && ran.status !== 1) {
    throw new Error(
      `check-python ruff exited ${ran.status}: ${String(ran.stderr ?? ran.stdout ?? "").trim()}`,
    );
  }
  return parseRuffJson(ran.stdout, resolvedRoot);
}

function tryRuffAsync(resolvedRoot, ruffBin) {
  return new Promise((resolve, reject) => {
    const child = spawn(ruffBin, ruffArgs(resolvedRoot), {
      stdio: ["ignore", "pipe", "pipe"],
    });
    const stdout = [];
    const stderr = [];
    child.stdout.on("data", (chunk) => stdout.push(chunk));
    child.stderr.on("data", (chunk) => stderr.push(chunk));
    child.once("error", (err) => {
      if (err.code === "ENOENT") {
        resolve(null);
        return;
      }
      reject(new Error(`check-python failed to start ${ruffBin}: ${err.message}`));
    });
    child.once("close", (code) => {
      const outText = Buffer.concat(stdout).toString("utf8");
      const errText = Buffer.concat(stderr).toString("utf8");
      if (code !== 0 && code !== 1) {
        reject(new Error(`check-python ruff exited ${code}: ${(errText || outText).trim()}`));
        return;
      }
      try {
        resolve(parseRuffJson(outText, resolvedRoot));
      } catch (err) {
        reject(new Error(`check-python ruff returned invalid JSON: ${err.message}`));
      }
    });
  });
}

function runPythonChecker(args, { input, pythonBin = "python3" } = {}) {
  const ran = spawnSync(pythonBin, ["-I", PYTHON_CHECKER_SCRIPT, ...args], {
    encoding: "utf8",
    input,
    maxBuffer: 32 * 1024 * 1024,
  });
  if (ran.error) {
    throw new Error(`check-python failed to start ${pythonBin}: ${ran.error.message}`);
  }
  if (ran.status !== 0) {
    throw new Error(
      `check-python exited ${ran.status}: ${String(ran.stderr ?? ran.stdout ?? "").trim()}`,
    );
  }
  return JSON.parse(ran.stdout);
}

export function checkPython(
  root = REPO_ROOT,
  { pythonBin = "python3", ruffBin = "ruff", backend = "auto" } = {},
) {
  const resolvedRoot = path.resolve(root);
  if (backend !== "stdlib" && pythonBin === "python3") {
    const fast = tryRuffSync(resolvedRoot, ruffBin);
    if (fast) return fast;
    if (backend === "ruff") {
      throw new Error(`check-python could not find ${ruffBin}`);
    }
  }
  return runPythonChecker([resolvedRoot], { pythonBin });
}

export async function checkPythonAsync(
  root = REPO_ROOT,
  { pythonBin = "python3", ruffBin = "ruff", backend = "auto" } = {},
) {
  const resolvedRoot = path.resolve(root);
  if (backend !== "stdlib" && pythonBin === "python3") {
    const fast = await tryRuffAsync(resolvedRoot, ruffBin);
    if (fast) return fast;
    if (backend === "ruff") {
      throw new Error(`check-python could not find ${ruffBin}`);
    }
  }
  return new Promise((resolve, reject) => {
    const child = spawn(pythonBin, ["-I", PYTHON_CHECKER_SCRIPT, resolvedRoot], {
      stdio: ["ignore", "pipe", "pipe"],
    });
    const stdout = [];
    const stderr = [];
    child.stdout.on("data", (chunk) => stdout.push(chunk));
    child.stderr.on("data", (chunk) => stderr.push(chunk));
    child.once("error", (err) => {
      reject(new Error(`check-python failed to start ${pythonBin}: ${err.message}`));
    });
    child.once("close", (code) => {
      const outText = Buffer.concat(stdout).toString("utf8");
      const errText = Buffer.concat(stderr).toString("utf8");
      if (code !== 0) {
        reject(new Error(`check-python exited ${code}: ${(errText || outText).trim()}`));
        return;
      }
      try {
        resolve(JSON.parse(outText));
      } catch (err) {
        reject(new Error(`check-python returned invalid JSON: ${err.message}`));
      }
    });
  });
}

export function checkPythonSource(source, relPath = "input.py", { pythonBin = "python3" } = {}) {
  return runPythonChecker(["--stdin", relPath], { input: source, pythonBin }).findings;
}

export function checkPythonBatch(items, { pythonBin = "python3" } = {}) {
  return runPythonChecker(["--stdin-batch"], {
    input: JSON.stringify(items),
    pythonBin,
  }).results;
}

export function formatPythonFindings(findings) {
  return findings.map((f) => `[${f.rule}] ${f.file}:${f.line} — ${f.message}`).join("\n");
}

if (isMain(import.meta.url)) {
  const { values } = parseCliArgs(process.argv.slice(2), {
    flags: ["json"],
    values: ["root", "backend"],
  });
  const root = path.resolve(values.root ?? REPO_ROOT);
  const result = checkPython(root, { backend: values.backend ?? "auto" });
  if (values.json) {
    console.log(JSON.stringify(result, null, 2));
    if (result.findings.length > 0) process.exitCode = 1;
  } else if (result.findings.length > 0) {
    console.error(`check-python failed (${result.findings.length} finding(s)):`);
    console.error(formatPythonFindings(result.findings));
    process.exitCode = 1;
  } else {
    console.log(`Python checks passed: ${result.checkedFiles} .py files (P1-P5).`);
  }
}
